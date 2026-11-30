#!/usr/bin/env python3
"""Usage: stuck-workers.py [minutes=20] [--panes FILE] [--projects DIR] [--now EPOCH]
Flags STUCK: a worker pane whose session log has not grown for N minutes and that sent no GO. Reports only.
Idea from cursor/plugins pstack (MIT), the autopilot-full stuck-after watchdog.
Env: TEAM_TRANSCRIPT_GLOB (this project's transcript folders, default *<repo folder>*)."""
import argparse, glob, json, os, re, subprocess, time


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


ap = argparse.ArgumentParser()
ap.add_argument('minutes', nargs='?', type=float, default=20)
ap.add_argument('--panes', help='list-panes.sh output to read instead of asking iTerm')
ap.add_argument('--projects', default=os.path.expanduser('~/.claude/projects'))
ap.add_argument('--now', type=float, default=None)
a = ap.parse_args()
now = a.now or time.time()

if a.panes:
    panes = open(a.panes).read()
else:
    panes = subprocess.run([os.path.join(os.path.dirname(os.path.abspath(__file__)), 'list-panes.sh')],
                           capture_output=True, text=True, check=True).stdout

# Only logs touched in the last day are candidates; a pane's log is the newest one naming its session.
logs = [f for f in glob.glob(f'{a.projects}/{project_glob()}/*.jsonl') if now - os.path.getmtime(f) < 86400]
logs.sort(key=os.path.getmtime, reverse=True)

def find_log(name):
    tag = f'"agentName":"{name}"'
    for f in logs:
        with open(f, errors='ignore') as fh:
            if any(tag in line for line in fh):
                return f
    return None

def sent_go(f):
    for line in open(f, errors='ignore'):
        if '"SendMessage"' not in line:
            continue
        try: d = json.loads(line)
        except ValueError: continue
        for c in (d.get('message') or {}).get('content') or []:
            if isinstance(c, dict) and c.get('name') == 'SendMessage':
                if str((c.get('input') or {}).get('message', '')).lstrip().startswith('GO'):
                    return True
    return False

stuck = 0
print('pane   session                  idle   GO   flag')
for row in panes.splitlines():
    cols = row.split('\t')
    if len(cols) < 4 or cols[2] == 'claude=none' or 'coordinator tab' in row:
        continue
    key, name = cols[0], cols[3].strip()
    f = find_log(name) if name not in ('-', 'idle') else None
    if not f:
        print(f'{key:6} {name[:24]:24}     ?   ?    NOLOG')
        continue
    idle = (now - os.path.getmtime(f)) / 60
    go = sent_go(f)
    flag = 'STUCK' if idle >= a.minutes and not go else ''
    stuck += flag == 'STUCK'
    print(f'{key:6} {name[:24]:24} {idle:4.0f}m  {"yes" if go else "no ":3}  {flag}')
print(f'{stuck} stuck (log idle >= {a.minutes:g} min, no GO)')
