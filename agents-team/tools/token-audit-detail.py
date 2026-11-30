#!/usr/bin/env python3
"""Token audit of Claude Code transcripts for a date range. Weights: input 1, cache read .1, write 1.25 (5 min) or 2 (1 h), output 5.
Usage: token-audit-detail.py 2026-10-26 2026-11-02 [--detail]   (local time; --detail adds per-session, per-task and per-trigger cuts)
Env: TEAM_TRANSCRIPTS (default ~/.claude/projects), TEAM_TRANSCRIPT_GLOB (default *<repo folder>*)."""
import glob, json, os, re, subprocess, sys, collections
C0 = collections.Counter
from datetime import datetime


def project_glob():
    """Transcript folders of this repo and its worktrees: TEAM_TRANSCRIPT_GLOB, else *<repo folder>*."""
    if os.environ.get('TEAM_TRANSCRIPT_GLOB'):
        return os.environ['TEAM_TRANSCRIPT_GLOB']
    try:
        common = subprocess.run(['git', '-C', os.path.dirname(os.path.abspath(__file__)), 'rev-parse', '--path-format=absolute',
                                 '--git-common-dir'], capture_output=True, text=True).stdout.strip()
    except OSError:
        common = ''
    name = os.path.basename(os.path.dirname(common)) if common else ''
    return '*' + re.sub(r'[^A-Za-z0-9]', '-', name) + '*' if name else '*'


START = datetime.fromisoformat(sys.argv[1]).timestamp()  # naive = local time
END = datetime.fromisoformat(sys.argv[2]).timestamp()
proj = os.environ.get('TEAM_TRANSCRIPTS') or os.path.expanduser('~/.claude/projects')
DETAIL = '--detail' in sys.argv
PATH_RE = re.compile(r'([\w./-]+\.(?:md|json|log|txt|xml|gd|tscn|tres|cs|py|sh|ts|csv|yaml))')


def ts(s):
    return datetime.fromisoformat(s.replace('Z', '+00:00')).timestamp()


def label_of(text):
    t = text.strip()
    m = re.search(r'<cross-session-message[^>]*from-name="([^"]+)"', t)
    if m:
        return 'peer-msg'
    if t.startswith('<task-notification'):
        return 'task-notification'
    if t.startswith('<system-reminder'):
        return 'system-reminder'
    if t.startswith('<command-'):
        m = re.search(r'<command-name>([^<]+)', t)
        return 'cmd:' + (m.group(1) if m else '?')
    return re.sub(r'\s+', ' ', t)[:40]


def result_size(c):
    if isinstance(c, str):
        return len(c), 0
    size, imgs = 0, 0
    if isinstance(c, list):
        for b in c:
            if not isinstance(b, dict):
                continue
            if b.get('type') == 'image':
                imgs += 1
            elif b.get('type') == 'text':
                size += len(b.get('text', ''))
    return size, imgs


rows = []
files = [f for f in glob.glob(f'{proj}/{project_glob()}/**/*.jsonl', recursive=True) if os.path.getmtime(f) >= START]
for f in files:
    rel = f[len(proj) + 1:]
    d = rel.split('/')[0]
    role = d.split('--claude-worktrees-')[1] if '--claude-worktrees-' in d else 'main-checkout'
    sub = '/subagents/' in rel
    r = dict(file=rel, role=role, sub=sub, first=None, name=None, models=collections.Counter(), calls=0, inp=0, cr=0, cw5=0, cw1h=0, out=0,
             maxctx=0, firstctx=0, ctxsum=0, over200=0, days=collections.Counter(), labels=collections.Counter(), labelcalls=collections.Counter(),
             gaprewrite=0, gaps=0, compacts=0, toolchars=collections.Counter(), toolcount=collections.Counter(), toolimgs=collections.Counter(),
             carry=collections.Counter(), bash=collections.Counter(), bashchars=collections.Counter(), small=0,
             sid=os.path.basename(f)[:8], branch=collections.Counter(), coord=False, msgtools={}, trig=collections.Counter(), trigcalls=collections.Counter(),
             docs=collections.Counter(), docn=collections.Counter(), big=collections.Counter(), cum=0.0, atpush=None, tail_trig=collections.Counter(), go_in=0, bounce=0)
    seen, label, last_t, id2tool = set(), 'start', None, {}
    r['curtrig'] = 'start'
    pending = []  # (key, tokens) carried until a compaction
    try:
        fh = open(f, errors='ignore')
    except OSError:
        continue
    for line in fh:
        try:
            e = json.loads(line)
        except ValueError:
            continue
        m = e.get('message')
        if not isinstance(m, dict):
            continue
        t = e.get('timestamp')
        tt = ts(t) if t else None
        if e.get('gitBranch'):
            r['branch'][e['gitBranch']] += 1
        if e.get('isCompactSummary'):
            r['compacts'] += 1
            pending = []
        if e.get('type') == 'user':
            c = m.get('content')
            texts = [c] if isinstance(c, str) else [b.get('text', '') for b in c if isinstance(b, dict) and b.get('type') == 'text'] if isinstance(c, list) else []
            if isinstance(c, list):
                for b in c:
                    if isinstance(b, dict) and b.get('type') == 'tool_result':
                        size, imgs = result_size(b.get('content'))
                        tool = id2tool.get(b.get('tool_use_id'), ('?', ''))
                        if tt and START <= tt < END and len(tool) > 2:
                            if tool[2]:
                                r['docs'][tool[2]] += size; r['docn'][tool[2]] += 1
                            if size > 20000:
                                r['big'][tool[0] if tool[0] != 'Bash' else 'Bash:' + tool[1]] += 1
                        if tt and START <= tt < END:
                            r['toolchars'][tool[0]] += size
                            r['toolimgs'][tool[0]] += imgs
                            if tool[0] == 'Bash':
                                r['bashchars'][tool[1]] += size
                        pending.append((tool[0] if tool[0] != 'Bash' else 'Bash:' + tool[1], size / 4 + imgs * 1500))
            joined = ' '.join(x for x in texts if x)
            if joined.strip():
                if r['first'] is None and not e.get('isMeta'):
                    idx = joined.find('\n\n')
                    r['firstfull'] = re.sub(r'\s+', ' ', joined[idx + 2:] if re.match(r'[^\n]{0,80} team session \(', joined) and idx > 0 else joined)
                    r['first'] = r['firstfull'][:160]
                if not e.get('isMeta') and not e.get('isCompactSummary'):
                    label = label_of(joined)
                if re.search(r'resume-coordinator|Resume the coordinator', joined[:300]) and not e.get('isMeta'):
                    r['coord'] = True
                if not e.get('isCompactSummary') and not joined.startswith('This session is being continued'):
                    o = e.get('origin') or {}
                    k = o.get('kind') if isinstance(o, dict) else None
                    trig = k or ('cron' if e.get('isMeta') and e.get('promptSource') == 'system' else 'meta' if e.get('isMeta') else 'human')
                    if trig == 'peer' and tt and START <= tt < END and re.search(r'\bGO\b', re.sub(r'^.*?<cross-session-message[^>]*>', '', joined, flags=re.S)[:200]):
                        r['go_in'] += 1
                    if trig in ('peer', 'task-notification', 'cron', 'human'):
                        r['curtrig'] = 'cron' if joined.startswith(('Team tick', 'Heartbeat')) and trig != 'human' else trig
        if e.get('type') == 'assistant':
            c = m.get('content')
            if isinstance(c, list):
                for b in c:
                    if isinstance(b, dict) and b.get('type') == 'tool_use':
                        n = b.get('name', '?')
                        cmd = ''
                        if n == 'Bash':
                            s = (b.get('input') or {}).get('command', '')
                            s = re.sub(r'^(\s*(cd [^;&]+[;&]+|[A-Z_]+=\S+\s+))*', '', s).strip()
                            cmd = ' '.join(s.split()[:2])[:32]
                        inp = b.get('input') or {}
                        doc = inp.get('file_path', '') if n == 'Read' else ''
                        if n == 'Bash' and not doc:
                            pm = PATH_RE.search(inp.get('command', ''))
                            doc = pm.group(1) if pm and cmd.split(' ')[0] in ('cat', 'sed', 'head', 'tail', 'grep', 'awk', 'rtk', '/usr/bin/grep') else ''
                        doc = re.sub(r'^.*?/(docs|agents-team|\.claude|design|Assets|design-studio|tmp)/', r'\1/', doc)
                        id2tool[b.get('id')] = (n, cmd, doc)
                        if tt and START <= tt < END:
                            r['msgtools'][m.get('id')] = r['msgtools'].get(m.get('id'), 0) + 1
                            if n == 'SendMessage' and re.search(r'not merged|re-?send (the|a|your) GO|precheck (failed|FAIL)', json.dumps(inp), re.I):
                                r['bounce'] += 1
                            if (n == 'Bash' and 'git push' in inp.get('command', '')) or (n == 'SendMessage' and re.search(r'\bGO\b', json.dumps(inp))):
                                r['atpush'] = r['cum'] + 0.0
                                r['tail_trig'] = C0()
                            r['toolcount'][n] += 1
                            if n == 'Bash':
                                r['bash'][cmd] += 1
            u = m.get('usage')
            if not u or not t or (m.get('id'), e.get('requestId')) in seen:
                continue
            seen.add((m.get('id'), e.get('requestId')))
            ctx = u.get('input_tokens', 0) + u.get('cache_read_input_tokens', 0) + u.get('cache_creation_input_tokens', 0)
            if r['firstctx'] == 0:
                r['firstctx'] = ctx
            if not (START <= tt < END):
                last_t = tt
                continue
            cc = u.get('cache_creation') or {}
            w1 = cc.get('ephemeral_1h_input_tokens', 0)
            w5 = u.get('cache_creation_input_tokens', 0) - w1
            weight = u.get('input_tokens', 0) + u.get('cache_read_input_tokens', 0) * .1 + w5 * 1.25 + w1 * 2 + u.get('output_tokens', 0) * 5
            r['calls'] += 1
            r['cum'] += weight
            r['trig'][r['curtrig']] += weight
            r['trigcalls'][r['curtrig']] += 1
            if r['atpush'] is not None:
                r['tail_trig'][r['curtrig']] += weight
            r['inp'] += u.get('input_tokens', 0)
            r['cr'] += u.get('cache_read_input_tokens', 0)
            r['cw5'] += w5
            r['cw1h'] += w1
            r['out'] += u.get('output_tokens', 0)
            r['ctxsum'] += ctx
            r['maxctx'] = max(r['maxctx'], ctx)
            r['over200'] += ctx > 200000
            r['small'] += u.get('output_tokens', 0) < 60
            r['models'][m.get('model', '?')] += weight
            r['days'][datetime.fromtimestamp(tt).strftime('%m-%d')] += weight
            r['labels'][label] += weight
            r['labelcalls'][label] += 1
            if last_t and tt - last_t > 300 and u.get('cache_creation_input_tokens', 0) > 20000:
                r['gaps'] += 1
                r['gaprewrite'] += u.get('cache_creation_input_tokens', 0)
            for key, tokens in pending:
                r['carry'][key] += tokens * .1
            last_t = tt
    if r['calls']:
        r['w'] = r['inp'] + r['cr'] * .1 + r['cw5'] * 1.25 + r['cw1h'] * 2 + r['out'] * 5
        rows.append(r)
C = collections
T = sum(r['w'] for r in rows)
m = lambda x: f'{x/1e6:7.1f}M'
print(f'transcripts {len(rows)}  weighted {T/1e6:.0f}M  calls {sum(r["calls"] for r in rows)}')
print('tokens: input', m(sum(r['inp'] for r in rows)), 'cache-read', m(sum(r['cr'] for r in rows)), 'write5m', m(sum(r['cw5'] for r in rows)), 'write1h', m(sum(r['cw1h'] for r in rows)), 'output', m(sum(r['out'] for r in rows)))
parts = dict(input=sum(r['inp'] for r in rows), read=sum(r['cr'] for r in rows)*.1, w5=sum(r['cw5'] for r in rows)*1.25, w1h=sum(r['cw1h'] for r in rows)*2, out=sum(r['out'] for r in rows)*5)
print('weighted share:', {k: f'{v/T:.0%}' for k, v in parts.items()})
days = C.Counter(); models = C.Counter(); roles = C.Counter(); rolecalls = C.Counter(); rolen = C.Counter()
for r in rows:
    for k, v in r['days'].items(): days[k] += v
    for k, v in r['models'].items(): models[k] += v
    key = r['role'] + (' [sub]' if r['sub'] else '')
    roles[key] += r['w']; rolecalls[key] += r['calls']; rolen[key] += 1
print('\nby day'); [print(' ', k, m(v), f'{v/T:.0%}') for k, v in sorted(days.items())]
print('\nby model'); [print(' ', k, m(v), f'{v/T:.0%}') for k, v in models.most_common(6)]
print('\nby worktree'); [print(f'  {k:32} {m(v)} {v/T:4.0%} calls {rolecalls[k]:6} sessions {rolen[k]}') for k, v in roles.most_common(20)]
print('\nsub-agents total', m(sum(r['w'] for r in rows if r['sub'])), f"{sum(r['w'] for r in rows if r['sub'])/T:.0%}")
print('\ntop transcripts')
for r in sorted(rows, key=lambda r: -r['w'])[:22]:
    print(f"  {m(r['w'])} {r['w']/T:4.0%} calls {r['calls']:5} avgctx {r['ctxsum']/r['calls']/1e3:4.0f}k max {r['maxctx']/1e3:4.0f}k first {r['firstctx']/1e3:3.0f}k >200k {r['over200']:4} comp {r['compacts']:2} gap {r['gaprewrite']/1e6:4.1f}M {r['role'][:16]:16} {(r['first'] or '')[:88]}")
# Context bands
bands = C.Counter()
for r in rows:
    a = r['ctxsum']/r['calls']
    bands['<100k' if a < 1e5 else '100-200k' if a < 2e5 else '200-300k' if a < 3e5 else '300k+'] += r['w']
print('\nweighted by session avg context', {k: f'{v/T:.0%}' for k, v in bands.items()})
print('first-call context: median', sorted(r['firstctx'] for r in rows if not r['sub'])[len([r for r in rows if not r['sub']])//2], 'sub median', sorted(r['firstctx'] for r in rows if r['sub'])[len([r for r in rows if r['sub']])//2] if any(r['sub'] for r in rows) else 0)
print('gap rewrites', m(sum(r['gaprewrite'] for r in rows)), 'x2 weighted share', f"{sum(r['gaprewrite'] for r in rows)*2/T:.0%}", 'count', sum(r['gaps'] for r in rows))
print('small-output calls', sum(r['small'] for r in rows), 'of', sum(r['calls'] for r in rows))
tc = C.Counter(); tn = C.Counter(); ti = C.Counter(); carry = C.Counter(); bc = C.Counter(); bn = C.Counter(); labels = C.Counter(); lc = C.Counter()
for r in rows:
    for k, v in r['toolchars'].items(): tc[k] += v
    for k, v in r['toolcount'].items(): tn[k] += v
    for k, v in r['toolimgs'].items(): ti[k] += v
    for k, v in r['carry'].items(): carry[k] += v
    for k, v in r['bashchars'].items(): bc[k] += v
    for k, v in r['bash'].items(): bn[k] += v
    for k, v in r['labels'].items(): labels[k] += v
    for k, v in r['labelcalls'].items(): lc[k] += v
print('\ntools: chars returned, count, images')
for k, v in tc.most_common(12): print(f'  {k:28} {v/1e6:7.1f}Mch n={tn[k]:6} img={ti[k]}')
print('\ncarry cost of tool results (cached re-reads, weighted, approx)')
for k, v in carry.most_common(22): print(f'  {k:40} {m(v)} {v/T:4.0%}')
print('\nbash output by command')
for k, v in bc.most_common(16): print(f'  {k:34} {v/1e6:6.1f}Mch n={bn[k]}')
print('\nturn labels (what prompted the work)')
for k, v in labels.most_common(25): print(f'  {k:42} {m(v)} {v/T:4.0%} calls {lc[k]}')

if not DETAIL:
    sys.exit()
root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
briefs = {}
for pf in glob.glob(f'{root}/agents-team/prompts/*.md'):
    txt = open(pf, errors='ignore').read()
    body = txt.split('\n---\n', 1)[1] if '\n---\n' in txt[:400] else txt
    key = re.sub(r'\s+', ' ', body).strip()[:600]
    if len(key) > 40:
        briefs[key] = os.path.basename(pf)[:-3]
def group(r):
    if r['sub']:
        return 'sub-agent'
    if r['coord']:
        return 'coordinator'
    f = r.get('firstfull') or ''
    m = re.match(r'[^\n]{0,80}? team session \(([\w-]+)\)', f)  # start-role.sh's preamble names the role
    if m:
        return m.group(1)
    if 'Chrome session' in f[:200]:
        return 'chrome one-off'
    m = re.search(r'You are the ([A-Z][\w-]*(?: [A-Z][\w-]*)?)', f[:200])
    return m.group(1) if m else 'other one-off'
def task(r):
    f = (r.get('firstfull') or '')[:600]
    best, n = None, 80
    for k, v in briefs.items():
        common = len(os.path.commonprefix([k, f]))
        if common > n:
            best, n = v, common
    if best:
        return best
    m2 = re.search(r'prompts/(task-[\w-]+)\.md', f)
    if m2:
        return m2.group(1)
    return 'branch:' + (r['branch'].most_common(1)[0][0] if r['branch'] else '?')
def pct(xs, q=.5):
    xs = sorted(xs)
    return xs[int(len(xs) * q)] if xs else 0
for r in rows:
    r['group'] = group(r); r['task'] = task(r)
    r['tail'] = sum(r['tail_trig'].values()) if r['atpush'] is not None else 0
print('\n== by group: weighted, calls, mean ctx per call, startup ctx median, Sonnet share, compactions')
G = C.defaultdict(list)
for r in rows: G[r['group']].append(r)
for g, rs in sorted(G.items(), key=lambda kv: -sum(r['w'] for r in kv[1])):
    w = sum(r['w'] for r in rs); calls = sum(r['calls'] for r in rs)
    son = sum(v for r in rs for k, v in r['models'].items() if 'sonnet' in k)
    print(f"  {g:16} {m(w)} {w/T:4.0%} sessions {len(rs):3} calls {calls:5} ctx/call {sum(r['ctxsum'] for r in rs)/calls/1e3:4.0f}k start {pct([r['firstctx'] for r in rs])/1e3:3.0f}k sonnet {son/w:4.0%} comp {sum(r['compacts'] for r in rs)}")
mt = [n for r in rows for n in r['msgtools'].values()]
print(f"\n== tool responses: {len(mt)}, single-tool share {sum(1 for n in mt if n == 1)/max(1, len(mt)):.0%}")
for g, rs in G.items():
    mt = [n for r in rs for n in r['msgtools'].values()]
    if len(mt) > 200: print(f'  {g:16} {sum(1 for n in mt if n == 1)/len(mt):4.0%} of {len(mt)}')
print('\n== top 15 sessions: id, group, task, calls, ctx/call, comp, weighted, images, tail after last push/GO')
for r in sorted(rows, key=lambda r: -r['w'])[:15]:
    imgs = sum(r['toolimgs'].values())
    print(f"  {r['sid']} {r['group'][:14]:14} {r['task'][:34]:34} calls {r['calls']:4} ctx {r['ctxsum']/r['calls']/1e3:4.0f}k comp {r['compacts']:2} {m(r['w'])} img {imgs:4} tail {m(r['tail'])}")
print('\n== by task (brief or branch), top 25')
TK = C.defaultdict(list)
for r in rows: TK[r['task']].append(r)
for t, rs in sorted(TK.items(), key=lambda kv: -sum(r['w'] for r in kv[1]))[:25]:
    w = sum(r['w'] for r in rs)
    son = sum(v for r in rs for k, v in r['models'].items() if 'sonnet' in k)
    print(f"  {t[:44]:44} {m(w)} {w/T:4.0%} sessions {len(rs):2} calls {sum(r['calls'] for r in rs):5} comp {sum(r['compacts'] for r in rs):2} sonnet {son/w:4.0%}")
print('\n== what triggered the call (turn origin): weighted, calls')
tr = C.Counter(); trc = C.Counter()
for r in rows:
    for k, v in r['trig'].items(): tr[(r['group'] == 'coordinator', k)] += v
    for k, v in r['trigcalls'].items(): trc[(r['group'] == 'coordinator', k)] += v
for (co, k), v in tr.most_common(): print(f"  {'coord' if co else 'other':5} {k:18} {m(v)} {v/T:4.0%} calls {trc[(co, k)]}")
print('\n== tail: weighted after the last git push or GO message', m(sum(r['tail'] for r in rows if r['group'] != 'coordinator')), '(non-coordinator)')
for r in sorted(rows, key=lambda r: -r['tail'])[:8]:
    if r['group'] != 'coordinator': print(f"  {r['sid']} {r['task'][:34]:34} {m(r['tail'])} of {m(r['w'])} triggers {dict((k, round(v/1e6, 1)) for k, v in r['tail_trig'].most_common(3))}")
print('\n== docs read: chars returned, reads, sessions (Read plus cat/sed/grep/head/tail)')
dc = C.Counter(); dn = C.Counter(); ds = C.Counter()
for r in rows:
    for k, v in r['docs'].items(): dc[k] += v; dn[k] += r['docn'][k]; ds[k] += 1
for k, v in dc.most_common(15): print(f'  {k[-60:]:60} {v/1e3:6.0f}kch n={dn[k]:4} sessions {ds[k]}')
print('\n== results over 20k chars')
bg = C.Counter()
for r in rows:
    for k, v in r['big'].items(): bg[k] += v
print(' ', dict(bg.most_common(10)))
print('\n== images per session (Read + Chrome), top 8')
for r in sorted(rows, key=lambda r: -sum(r['toolimgs'].values()))[:8]:
    print(f"  {r['sid']} {r['group'][:14]:14} {r['task'][:34]:34} img {sum(r['toolimgs'].values()):4} calls {r['calls']:4} {m(r['w'])} carry {m(r['carry']['Read'] + r['carry']['mcp__claude-in-chrome__computer'] + r['carry']['mcp__claude-in-chrome__browser_batch'])}")
co = [r for r in rows if r['group'] == 'coordinator']
print(f"\n== quality: GO messages into the coordinator {sum(r['go_in'] for r in co)}, coordinator replies bouncing a GO (not merged / re-send / precheck failed) {sum(r['bounce'] for r in co)}")
