#!/usr/bin/env python3
# Usage: token-audit.py [since YYYY-MM-DD] [dir-glob]   Per session: weighted tokens, ctx per call, single-tool share, images, compactions, cost per GO.
# Weights: input 1, cache read 0.1, cache write 1.25, output 5. dir-glob defaults to TEAM_TRANSCRIPT_GLOB, else *<repo folder>*.
import json, sys, glob, os, re, subprocess, collections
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


since = sys.argv[1] if len(sys.argv) > 1 else '2000-01-01'
pat = sys.argv[2] if len(sys.argv) > 2 else project_glob()
proj = os.environ.get('TEAM_TRANSCRIPTS') or os.path.expanduser('~/.claude/projects')
W = lambda u: (u.get('input_tokens', 0) or 0) + 0.1 * (u.get('cache_read_input_tokens', 0) or 0) + 1.25 * (u.get('cache_creation_input_tokens', 0) or 0) + 5 * (u.get('output_tokens', 0) or 0)
rows = []
for f in glob.glob(f'{proj}/{pat}/*.jsonl'):
    seen, msgs = set(), collections.Counter(); w = ctx = calls = imgs = comp = gos = 0; name = t0 = t1 = None
    for line in open(f, errors='ignore'):
        try: e = json.loads(line)
        except ValueError: continue
        ts = e.get('timestamp')
        if ts: t0 = t0 or ts; t1 = ts
        if e.get('isCompactSummary'): comp += 1
        name = e.get('customTitle') or name
        m = e.get('message') or {}
        if e.get('type') == 'assistant':
            mid = m.get('id'); u = m.get('usage') or {}
            if mid not in seen:
                seen.add(mid); calls += 1; w += W(u)
                ctx += (u.get('input_tokens', 0) or 0) + (u.get('cache_read_input_tokens', 0) or 0) + (u.get('cache_creation_input_tokens', 0) or 0)
            for c in m.get('content') or []:
                if c.get('type') == 'tool_use':
                    msgs[mid] += 1
                    if c['name'] == 'SendMessage' and str(c['input'].get('message', '')).lstrip().startswith('GO'): gos += 1
        if e.get('type') == 'user' and isinstance(m.get('content'), list):
            for c in m['content']:
                if c.get('type') == 'tool_result' and isinstance(c.get('content'), list):
                    imgs += sum(1 for p in c['content'] if p.get('type') == 'image')
    if not calls or (t1 or '') < since: continue
    tm = [v for v in msgs.values() if v]
    rows.append((w, os.path.basename(f)[:8], name or '-', calls, ctx // calls, 100 * sum(v == 1 for v in tm) // max(1, len(tm)), imgs, comp, gos, (t0 or '')[:16]))
print(f"{'weighted':>9} {'id':8} {'name':28} {'calls':>5} {'ctx/call':>8} {'1-tool%':>7} {'imgs':>4} {'cmp':>3} {'GOs':>3} {'per GO':>7} start")
for r in sorted(rows, reverse=True):
    print(f"{r[0]/1e6:8.1f}M {r[1]} {r[2][:28]:28} {r[3]:5} {r[4]//1000:7}k {r[5]:6}% {r[6]:4} {r[7]:3} {r[8]:3} {(r[0]/r[8]/1e6 if r[8] else 0):6.2f}M {r[9]}")
print(f"total {sum(r[0] for r in rows)/1e6:.1f}M weighted, {sum(r[8] for r in rows)} GOs")
