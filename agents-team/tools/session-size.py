#!/usr/bin/env python3
"""Live sessions' context size from their transcripts. Usage: session-size.py [minutes=30]
RELOAD: a main-checkout session (the coordinator) at 300k+ (400k window); NEW: a worktree session past its 2nd compaction.
Env: TEAM_TRANSCRIPTS (default ~/.claude/projects), TEAM_TRANSCRIPT_GLOB (default *<repo folder>*)."""
import glob, json, os, re, subprocess, sys, time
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

mins = float(sys.argv[1]) if len(sys.argv) > 1 else 30
proj = os.environ.get('TEAM_TRANSCRIPTS') or os.path.expanduser('~/.claude/projects')
rows = []
for f in glob.glob(f'{proj}/{project_glob()}/*.jsonl'):
    if time.time() - os.path.getmtime(f) > mins * 60:
        continue
    d0 = os.path.basename(os.path.dirname(f))
    where = d0.split('-worktrees-')[-1] if '-worktrees-' in d0 else 'main-checkout'
    ctx = mx = comp = 0; name = title = branch = ''; t0 = None; ids = set()
    for line in open(f, errors='ignore'):
        try: d = json.loads(line)
        except ValueError: continue
        t0 = t0 or d.get('timestamp')
        branch = d.get('gitBranch') or branch
        if d.get('type') == 'agent-name': name = d.get('agentName', '')
        if d.get('type') == 'ai-title': title = d.get('aiTitle', '')
        if d.get('isCompactSummary'): comp += 1
        u = (d.get('message') or {}).get('usage') if d.get('type') == 'assistant' else None
        if u:
            ctx = u.get('input_tokens', 0) + u.get('cache_read_input_tokens', 0) + u.get('cache_creation_input_tokens', 0)
            mx = max(mx, ctx); ids.add(d['message'].get('id'))
    age = (time.time() - datetime.fromisoformat(t0.replace('Z', '+00:00')).timestamp()) / 60 if t0 else 0
    flag = 'RELOAD' if where == 'main-checkout' and ctx >= 300e3 else 'NEW' if where != 'main-checkout' and comp >= 2 else ''
    rows.append((where, os.path.basename(f)[:8], ctx, mx, len(ids), comp, age, flag, name or title or branch))
print('where                     id       ctx  max calls comp  age  flag   title')
for r in sorted(rows, key=lambda r: -r[2]):
    print(f"{r[0][:25]:25} {r[1]} {r[2]/1e3:4.0f}k {r[3]/1e3:4.0f}k {r[4]:5} {r[5]:4} {r[6]/60:4.1f}h {r[7]:6} {r[8][:40]}")
