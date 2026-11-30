#!/usr/bin/env python3
# Usage: time-audit.py <since YYYY-MM-DD>. Per session: wall and active time, tool waits, errors, background jobs, wake-ups.
# Env: TEAM_TRANSCRIPTS (default ~/.claude/projects), TEAM_TRANSCRIPT_GLOB (default *<repo folder>*), TEAM_TEST_CMD.
import glob, json, os, re, subprocess, sys, collections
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


C = collections.Counter
since = sys.argv[1]
proj = os.environ.get('TEAM_TRANSCRIPTS') or os.path.expanduser('~/.claude/projects')
SUITE = re.compile(re.escape(os.environ['TEAM_TEST_CMD']) if os.environ.get('TEAM_TEST_CMD') else
                   r'\b(?:npm (?:run )?test|pnpm test|yarn test|pytest|vitest|jest|go test|cargo test|make test|mvn test|gradle test|dotnet test)\b')
FILTERED = re.compile(r'(?:\s-k\s|\s-t\s|--filter|--file=|--testNamePattern|::|\s-run\s)')
def ts(s): return datetime.fromisoformat(s.replace('Z', '+00:00')).timestamp()
def kind(name, inp):
    if name != 'Bash': return name.replace('mcp__claude-in-chrome__', 'chrome:')
    c = (inp.get('command') or '').strip()
    if 'merge-go.sh' in c: return 'Bash:merge-go'
    if SUITE.search(c): return 'Bash:test' if FILTERED.search(c) else 'Bash:test-full'
    if re.search(r'\bbench', c): return 'Bash:bench'
    if re.match(r'(rtk proxy )?git (fetch|merge|push|rebase|pull)', c): return 'Bash:git-net'
    if c.startswith('gh '): return 'Bash:gh'
    if re.search(r'npm|npx|wrangler|node ', c): return 'Bash:node'
    return 'Bash:other'
tot = dict(tool=C(), n=C(), err=C(), errk=C())
rows = []
for f in glob.glob(f'{proj}/{project_glob()}/*.jsonl'):
    first = last = None; pend = {}; toolw = C(); tooln = C(); errs = C(); bg = 0; trig = C(); reads = C(); calls = 0; seen = set()
    name = os.path.basename(f)[:8]; branch = C(); bigrun = []; active = 0.0; prev = None; comp = 0
    for line in open(f, errors='ignore'):
        try: e = json.loads(line)
        except ValueError: continue
        t = e.get('timestamp'); tt = ts(t) if t else None
        if tt:
            if first is None: first = tt
            if prev and tt - prev < 600: active += tt - prev
            prev = tt; last = tt
        if e.get('gitBranch'): branch[e['gitBranch']] += 1
        if e.get('type') == 'system' and 'compact' in str(e.get('subtype', '')): comp += 1
        m = e.get('message')
        if not isinstance(m, dict): continue
        if e.get('type') == 'assistant':
            mid = m.get('id')
            if mid and mid not in seen: seen.add(mid); calls += 1
            for b in m.get('content') or []:
                if isinstance(b, dict) and b.get('type') == 'tool_use':
                    inp = b.get('input') or {}
                    k = kind(b['name'], inp); pend[b['id']] = (k, tt, inp)
                    if inp.get('run_in_background'): bg += 1
                    p = inp.get('file_path') or ''
                    if b['name'] == 'Read' and p: reads[os.path.basename(p)] += 1
        elif e.get('type') == 'user':
            c = m.get('content')
            if isinstance(c, str):
                s = c.strip()
                lab = 'peer' if '<cross-session-message' in s or 'teammate-message' in s else 'notif' if s.startswith('<task-notification') else 'human'
                trig[lab] += 1
            elif isinstance(c, list):
                for b in c:
                    if isinstance(b, dict) and b.get('type') == 'tool_result' and b.get('tool_use_id') in pend:
                        k, t0, inp = pend.pop(b['tool_use_id'])
                        if t0 and tt: toolw[k] += tt - t0
                        tooln[k] += 1
                        txt = json.dumps(b.get('content'))[:600]
                        if b.get('is_error'):
                            if 'classifier' in txt or 'no verdict' in txt: errs['autoMode-noVerdict'] += 1
                            elif 'denied' in txt.lower() or 'rejected' in txt.lower(): errs['denied'] += 1
                            elif 'no matches found' in txt: errs['zsh-glob'] += 1
                            elif 'command not found' in txt: errs['cmd-not-found'] += 1
                            elif 'has not been read' in txt or 'File has not been read' in txt or 'must Read' in txt: errs['edit-before-read'] += 1
                            elif 'String to replace not found' in txt or 'not found in file' in txt: errs['edit-miss'] += 1
                            elif 'Exit code' in txt: errs['nonzero-exit'] += 1
                            else: errs['other:' + txt[:50]] += 1
                    elif isinstance(b, dict) and b.get('type') == 'text':
                        s = b.get('text', '').strip()
                        if s.startswith('<task-notification'): trig['notif'] += 1
                        elif '<cross-session-message' in s or 'teammate-message' in s: trig['peer'] += 1
    if not first or last < datetime.fromisoformat(since).timestamp(): continue
    br = branch.most_common(1)[0][0] if branch else '?'
    rows.append((name, br, calls, (last - first) / 60, active / 60, sum(toolw.values()) / 60, toolw, tooln, errs, bg, trig, reads, comp))
rows.sort(key=lambda r: -r[4])
print(f"{'id':8} {'branch':38} {'calls':>5} {'wall':>6} {'active':>6} {'toolwait':>8} {'errs':>4} {'bg':>3} trig / top tool waits (min)")
for r in rows[:45]:
    tw = ' '.join(f"{k}:{v/60:.0f}" for k, v in r[6].most_common(3))
    print(f"{r[0]} {r[1][:38]:38} {r[2]:5} {r[3]:6.0f} {r[4]:6.0f} {r[5]:8.0f} {sum(r[8].values()):4} {r[9]:3} {dict(r[10])} | {tw}")
agg_w, agg_n, agg_e = C(), C(), C()
for r in rows:
    agg_w.update(r[6]); agg_n.update(r[7]); agg_e.update(r[8])
print('\nsessions', len(rows), 'active h', round(sum(r[4] for r in rows) / 60, 1), 'tool-wait h', round(sum(r[5] for r in rows) / 60, 1), 'calls', sum(r[2] for r in rows))
print('\ntool wait by kind (min, n, mean s)')
for k, v in agg_w.most_common(15): print(f"  {k:32} {v/60:7.0f} n={agg_n[k]:5} mean={v/max(agg_n[k],1):6.1f}s")
print('\nerrors by kind'); [print(f"  {k[:70]:70} {v}") for k, v in agg_e.most_common(20)]
print('\nbackground launches', sum(r[9] for r in rows), ' notifications', sum(r[10]['notif'] for r in rows), ' peer msgs in', sum(r[10]['peer'] for r in rows))
rr = C()
for r in rows:
    for k, v in r[11].items():
        if v > 2: rr[k] += v - 1
print('\nre-reads (Read of same file >2x in a session, extra reads)', rr.most_common(12))
