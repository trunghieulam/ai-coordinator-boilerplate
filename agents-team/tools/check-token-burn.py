#!/usr/bin/env python3
"""Token-burn rules (agents-team/AGENTS.md, "Token and context budget") checked against Claude Code transcripts.
Weights: input 1, cache read .1, cache write 1.25 (5 m) / 2 (1 h), output 5.
Usage: check-token-burn.py                  this session ($CLAUDE_CODE_SESSION_ID, else the newest transcript for the cwd)
       check-token-burn.py --session <id>   one session by id prefix
       check-token-burn.py --since 2026-11-22T08:00 [--until ...] [--rows 15]   fleet table + re-measure totals (local time)
Env: TEAM_TRANSCRIPTS (default ~/.claude/projects), TEAM_TRANSCRIPT_GLOB (this project's transcript folders, default
     *<repo folder>*), TEAM_TEST_CMD (counts as a full suite), TEAM_HEAVY_RE (jobs the coordinator should hand off)."""
import collections, glob, json, os, re, statistics, subprocess, sys
from datetime import datetime

PROJ = os.environ.get('TEAM_TRANSCRIPTS') or os.path.expanduser('~/.claude/projects')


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


CODE = re.compile(r'([\w./-]+\.(?:py|js|jsx|ts|tsx|go|rs|java|kt|swift|c|cc|cpp|h|hpp|cs|rb|php|md|json|sh|yaml|yml|toml|sql|csv|svg|html|css))\b')
READERS = re.compile(r'^\s*(?:rtk\s+)?(?:read|cat|sed -n|head|tail|awk)\b')
IMG = ('.png', '.jpg', '.jpeg', '.webp')
REFUSED = ('gave no verdict', 'hook changed this call')
# segment starts a command-rewriting hook (e.g. rtk) rewrites; a pipe's right side and $(...) are left alone
REWRITTEN = re.compile(r'(?:^|[;\n]|&&|\|\|)\s*(?:\w+=\S*\s+)*(cat|head|tail|grep|rg|git|gh|find|wc|ls|du|ps|curl|diff|tree|make|pytest)\b')
VERIFY = re.compile(r'merge-go\.sh\s+(?:--?\S+\s+)*\S+\s+([0-9a-f]{7,40})\b')  # one merge-go run per GO SHA
SUITE = re.compile(re.escape(os.environ['TEAM_TEST_CMD']) if os.environ.get('TEAM_TEST_CMD') else
                   r'\b(?:npm (?:run )?test|pnpm test|yarn test|pytest|vitest run|jest|go test|cargo test|make test|mvn test|gradle test|dotnet test)\b')
FILTERED = re.compile(r'(?:\s-k\s|\s-t\s|--filter|--file=|--testNamePattern|::|\s-run\s)')
HEAVY = re.compile(os.environ.get('TEAM_HEAVY_RE') or r'\b(?:docker build|xcodebuild|cargo build --release|gradle assemble|ffmpeg)\b')


MERGE = re.compile(r'git (?:merge(?=\s)(?![^;&|]*--abort)[^;&|]*origin/main|pull\b)')


def arg(name, default=None):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else default


def text_of(c):
    if isinstance(c, str):
        return c
    if isinstance(c, list):
        return ''.join(x.get('text', '') for x in c if isinstance(x, dict))
    return ''


def scan(path):
    d0 = os.path.basename(os.path.dirname(path))
    s = dict(path=path, sid=os.path.basename(path)[:8], where=d0.split('-worktrees-')[-1] if '-worktrees-' in d0 else 'main-checkout',
             usage={}, tools=collections.defaultdict(list), ctx=[], comp=0, first_edit=None, reads=collections.Counter(),
             images=0, merges=0, suites=0, writes_big=0, sends=0, engine=0, big_results=0, refused=0, refused_later=0, refused_w=0, refused_heads=collections.Counter(), cmds={}, verifies=collections.Counter(), seen=set(), merge_ids=set(), timeouts=0, t0=None, t1=None, title='')
    for line in open(path, errors='ignore'):
        try:
            d = json.loads(line)
        except ValueError:
            continue
        ts = d.get('timestamp')
        if ts:
            s['t0'] = s['t0'] or ts; s['t1'] = ts
        if d.get('type') in ('ai-title', 'agent-name'):
            s['title'] = d.get('agentName') or d.get('aiTitle') or s['title']
        if d.get('isCompactSummary'):
            s['comp'] += 1
        m = d.get('message') or {}
        if d.get('type') == 'assistant':
            mid = m.get('id')
            u = m.get('usage')
            if u and mid:
                if mid not in s['usage']:
                    s['ctx'].append(u.get('input_tokens', 0) + u.get('cache_read_input_tokens', 0) + u.get('cache_creation_input_tokens', 0))
                s['usage'][mid] = u
            for c in m.get('content') or []:
                if not isinstance(c, dict) or c.get('type') != 'tool_use':
                    continue
                n, inp = c.get('name', ''), c.get('input') or {}
                s['tools'][mid].append(n)
                if n in ('Edit', 'Write', 'MultiEdit') and s['first_edit'] is None and s['ctx']:
                    s['first_edit'] = s['ctx'][-1]
                if n == 'Write' and len(inp.get('content', '')) > 8000 and inp.get('file_path') in s['seen']:
                    s['writes_big'] += 1
                if n == 'SendMessage':
                    s['sends'] += 1
                if n == 'Read':
                    p = inp.get('file_path', '')
                    s['seen'].add(p)
                    if p.lower().endswith(IMG):
                        s['images'] += 1
                    else:
                        s['reads'][os.path.basename(p)] += 1
                if n == 'Bash':
                    cmd = inp.get('command', '')
                    s['cmds'][c.get('id')] = cmd
                    for seg in re.split(r'[;&|]+', cmd):
                        if READERS.search(seg):
                            for p in set(CODE.findall(seg)):
                                s['reads'][os.path.basename(p)] += 1
                    if MERGE.search(cmd):
                        s['merges'] += 1
                        s['merge_ids'].add(c.get('id'))
                    if SUITE.search(cmd) and not FILTERED.search(cmd):
                        s['suites'] += 1
                    for vid in set(VERIFY.findall(cmd)):
                        s['verifies'][vid] += 1
                    if HEAVY.search(cmd):
                        s['engine'] += 1
        elif d.get('type') == 'user' and isinstance(m.get('content'), list):
            for c in m['content']:
                if isinstance(c, dict) and c.get('type') == 'tool_result':
                    t = text_of(c.get('content'))
                    if len(t) > 25000:
                        s['big_results'] += 1
                    if c.get('is_error') and any(r in t for r in REFUSED):
                        s['refused'] += 1
                        cmd = s['cmds'].get(c.get('tool_use_id'), '')
                        s['refused_heads'].update(set(REWRITTEN.findall(cmd)))
                        if not REWRITTEN.match(re.split(r'[;\n]|&&|\|\|', cmd.strip())[0]):
                            s['refused_later'] += 1
                        for vid in set(VERIFY.findall(cmd)):
                            s['verifies'][vid] -= 1
                        if c.get('tool_use_id') in s['merge_ids']:
                            s['merges'] -= 1  # a refused merge is re-sent, not run twice
                        s['refused_w'] += .1 * (s['ctx'][-1] if s['ctx'] else 0) + 500
                    if 'timed out' in t[:400].lower():
                        s['timeouts'] += 1
    w = o = 0
    for u in s['usage'].values():
        cc = u.get('cache_creation') or {}
        h1 = cc.get('ephemeral_1h_input_tokens', 0)
        w += u.get('input_tokens', 0) + .1 * u.get('cache_read_input_tokens', 0) + 2 * h1 + 1.25 * (u.get('cache_creation_input_tokens', 0) - h1) + 5 * u.get('output_tokens', 0)
        o += 5 * u.get('output_tokens', 0)
    s['weighted'], s['out_share'] = w, (o / w if w else 0)
    resp = [v for v in s['tools'].values() if v]
    s['responses'], s['single'] = len(resp), (sum(len(v) == 1 for v in resp) / len(resp) if resp else 0)
    s['coord'] = s['where'] == 'main-checkout'
    return s


def verdicts(s):
    """(level, rule, evidence, fix); levels FAIL > WARN. Thresholds are the audit targets."""
    v, coord = [], s['coord']
    now = s['ctx'][-1] if s['ctx'] else 0
    if coord and now >= 300e3:
        v.append(('FAIL', 'coordinator compacts at 300k', f'context {now/1e3:.0f}k', 'update HANDOFF, then /compact in place at this pause'))
    if not coord and s['comp'] >= 2:
        v.append(('FAIL', 'second compaction = new session', f'{s["comp"]} compactions', 'push, 3-line resume point, message the coordinator, stop'))
    if not coord and s['first_edit'] and s['first_edit'] > 110e3:
        v.append(('WARN', 'lean orientation: first edit < 110k', f'first edit at {s["first_edit"]/1e3:.0f}k', 'grep -n ^func, read only the ranges you change'))
    # Single-tool share and output share are fleet measures only.
    rr = [(f, n) for f, n in s['reads'].most_common(3) if n > 5]
    if rr:
        v.append(('WARN', 'three reads, then plan (flag > 5)', ', '.join(f'{f} {n}x' for f, n in rr), 'list the functions you need, read those ranges once'))
    if s['big_results']:
        v.append(('WARN', 'bound every output', f'{s["big_results"]} results > 25k chars', '| tail -n 40, grep, Read with offset/limit'))
    if s['images'] > (10 if coord else 6):
        v.append(('WARN', 'images: one sheet, read once', f'{s["images"]} image reads', 'one <=1600 px contact sheet; a sub-agent scores it'))
    if not coord and s['merges'] > 1:
        v.append(('FAIL', 'no chasing main: merge once, before the pre-GO suite', f'{s["merges"]} main merges', 'GO now; the coordinator verify gates the merged tree'))
    if not coord and s['suites'] > s['merges'] + 1:
        v.append(('WARN', 'one pre-GO suite', f'{s["suites"]} full suites', 'iterate with --file=<area>; suite once before the GO'))
    if s['writes_big']:
        v.append(('WARN', 'move code with a script', f'{s["writes_big"]} rewrites > 8k chars of a read file', 'sed/Python cuts, then edit the seams'))
    if s['refused']:
        heads = ', '.join(f'{h} {n}' for h, n in s['refused_heads'].most_common(4))
        v.append(('FAIL' if s['refused'] >= 5 else 'WARN', 'no hook-rewritten calls', f'{s["refused"]} refusals (~{s["refused_w"]/1e6:.1f}M, {s["refused_later"]} in a later segment): {heads}',
                  'write the form your rewrite hook leaves alone in every segment, also after ; and && (rtk: rtk read/grep/git, /bin/ls, sed -n; rtk hook check "<cmd>")'))
    extra = sum(n - 1 for n in s['verifies'].values() if n > 1)
    if coord and extra:
        v.append(('WARN', 'one verify per GO', f'{extra} extra merge-go runs on {sum(n > 1 for n in s["verifies"].values())} GOs',
                  'push the verified merge before building the next; GOs that wait together get one train verify'))
    if s['timeouts']:
        v.append(('WARN', 'no hangs: bound long runs', f'{s["timeouts"]} timeouts', 'give long runs their own timeout; never pipe code into an interpreter REPL'))
    if not coord and s['sends'] > 2:
        v.append(('WARN', 'two messages per ticket', f'{s["sends"]} SendMessage', 'only the GO or a blocker'))
    if coord and s['engine']:
        v.append(('WARN', 'coordinator runs no heavy jobs', f'{s["engine"]} heavy runs', 'hand builds, renders and benches to a task session or a log-only script'))
    if not coord and s['weighted'] > 2.5e6:
        v.append(('WARN', 'ticket < 1.2M weighted (target)', f'{s["weighted"]/1e6:.1f}M so far', 'narrow the scope; split the rest into a new ticket'))
    return v


def one(path):
    s = scan(path)
    now = s['ctx'][-1] if s['ctx'] else 0
    role = 'coordinator' if s['coord'] else f'worker ({s["where"][:30]})'
    print(f'{s["sid"]} {role}: {s["weighted"]/1e6:.2f}M weighted, ctx {now/1e3:.0f}k (peak {max(s["ctx"] or [0])/1e3:.0f}k), '
          f'{s["comp"]} comp, {s["responses"]} tool responses ({s["single"]:.0%} single), output {s["out_share"]:.0%}')
    v = verdicts(s)
    v.sort(key=lambda x: x[0] != 'FAIL')
    for lvl, rule, ev, fix in [x for x in v if x[0] == 'FAIL'] + [x for x in v if x[0] == 'WARN'][:3]:
        print(f'{lvl} {rule}: {ev} -> {fix}')
    print('OK: no rule broken' if not v else f'{sum(x[0] == "FAIL" for x in v)} FAIL, {sum(x[0] == "WARN" for x in v)} WARN')


def stamp(s):
    return datetime.fromisoformat(s).timestamp() if s else None  # naive = local time


def fleet():
    t0, t1 = stamp(arg('--since')), stamp(arg('--until'))
    rows = []
    for f in glob.glob(f'{PROJ}/{project_glob()}/*.jsonl'):
        m = os.path.getmtime(f)
        if m < t0 or (t1 and os.path.getctime(f) > t1):
            continue
        s = scan(f)
        if s['usage']:
            rows.append((s, verdicts(s)))
    if not rows:
        print('no sessions in the window'); return
    rows.sort(key=lambda r: -r[0]['weighted'])
    hits = collections.Counter(rule for _, v in rows for _, rule, _, _ in v)
    print(f'{"id":8} {"where":24} {"W":>6} {"comp":>4} {"1tool":>5} {"merg":>4} {"img":>4}  verdicts')
    for s, v in rows[:int(arg('--rows', 15))]:
        print(f'{s["sid"]} {s["where"][:24]:24} {s["weighted"]/1e6:5.1f}M {s["comp"]:4} {s["single"]:5.0%} {s["merges"]:4} {s["images"]:4}  '
              + ' | '.join(f'{l[0]}:{r[:28]}' for l, r, _, _ in v))
    wk = [s for s, _ in rows if not s['coord']]
    co = [s for s, _ in rows if s['coord']]
    tot = sum(s['weighted'] for s, _ in rows)
    print(f'--- {len(rows)} sessions, {tot/1e6:.1f}M weighted; coordinators {sum(s["weighted"] for s in co)/1e6:.1f}M '
          f'(mean ctx {statistics.mean([statistics.mean(s["ctx"]) for s in co if s["ctx"]] or [0])/1e3:.0f}k)')
    if wk:
        fe = [s['first_edit'] for s in wk if s['first_edit']]
        print(f'workers {len(wk)}: merging main 2+ {sum(s["merges"] > 1 for s in wk)}, compactions median {statistics.median([s["comp"] for s in wk])}, '
              f'>2 comp {sum(s["comp"] > 2 for s in wk)}, first edit median {statistics.median(fe)/1e3 if fe else 0:.0f}k, '
              f'single-tool {statistics.mean([s["single"] for s in wk]):.0%}, output {sum(s["out_share"]*s["weighted"] for s in wk)/max(1, sum(s["weighted"] for s in wk)):.0%}, '
              f'refusals {sum(s["refused"] for s in wk)} (~{sum(s["refused_w"] for s in wk)/1e6:.1f}M), timeouts {sum(s["timeouts"] for s in wk)}')
    print('rule hits: ' + ', '.join(f'{r} {n}' for r, n in hits.most_common(8)))


if __name__ == '__main__':
    if '--since' in sys.argv:
        fleet()
    else:
        sid = arg('--session') or os.environ.get('CLAUDE_CODE_SESSION_ID', '')
        hits = [f for f in glob.glob(f'{PROJ}/*/{sid}*.jsonl')] if sid else []
        if not hits:
            slug = re.sub(r'[^A-Za-z0-9]', '-', os.getcwd())
            hits = sorted(glob.glob(f'{PROJ}/{slug}/*.jsonl'), key=os.path.getmtime)[-1:]
        if not hits:
            sys.exit('no transcript found; pass --session <id>')
        one(max(hits, key=os.path.getmtime))
