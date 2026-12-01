#!/usr/bin/env python3
"""Agents-team hooks. Usage: team_hooks.py read|merge|bash|compact < hook JSON.
read, merge, bash: PreToolUse guards. compact: SessionStart (matcher "compact") counter.
No-op unless cwd is in a repo whose git common dir has claude-locks/. Never rewrites input."""
import json
import os
import re
import shlex
import sys
import tempfile

IMAGE_EXT = (".png", ".jpg", ".jpeg", ".webp")
MAX_EDGE = 1600
ASSIGN = re.compile(r"^[A-Za-z_]\w*=")
WRAPPERS = {"env", "exec", "command", "nohup", "time", "rtk", "proxy", "caffeinate"}
CHASE_MSG = "No chasing main (AGENTS.md): merge main once, right before the suite."
HANDOVER_MSG = ("Compaction %d of this session (AGENTS.md: second compaction = new session): take no new work. "
                "Push your branch, write a 3-line resume point (branch, SHA, next step) in your HANDOFF block or on "
                "the issue, message the coordinator, then stop; a fresh session takes over.")


def emit(out, event="PreToolUse"):
    sys.stdout.write(json.dumps({"hookSpecificOutput": dict(hookEventName=event, **out)}))
    sys.exit(0)


def deny(reason):
    emit({"permissionDecision": "deny", "permissionDecisionReason": reason})


def common_dir(start):
    d = os.path.abspath(start or os.getcwd())
    while True:
        g = os.path.join(d, ".git")
        if os.path.isdir(g):
            return g
        if os.path.isfile(g):
            with open(g, encoding="utf-8") as f:
                line = f.read().strip()
            if not line.startswith("gitdir:"):
                return None
            gd = os.path.normpath(os.path.join(d, line[7:].strip()))
            cd = os.path.join(gd, "commondir")
            if os.path.isfile(cd):
                with open(cd, encoding="utf-8") as f:
                    return os.path.normpath(os.path.join(gd, f.read().strip()))
            return gd
        parent = os.path.dirname(d)
        if parent == d:
            return None
        d = parent


def team_locks(cwd):
    c = common_dir(cwd)
    locks = c and os.path.join(c, "claude-locks")
    return locks if locks and os.path.isdir(locks) else None


def scratch(data):
    s = data.get("scratchpad_dir")
    return s if s and os.path.isdir(s) else tempfile.gettempdir()


# --- 1. image size -------------------------------------------------------

def image_size(path):
    with open(path, "rb") as f:
        head = f.read(32)
        if head[:8] == b"\x89PNG\r\n\x1a\n":
            return int.from_bytes(head[16:20], "big"), int.from_bytes(head[20:24], "big")
        if head[:4] == b"RIFF" and head[8:12] == b"WEBP":
            kind = head[12:16]
            f.seek(20)
            b = f.read(10)
            if kind == b"VP8 ":
                return int.from_bytes(b[6:8], "little") & 0x3FFF, int.from_bytes(b[8:10], "little") & 0x3FFF
            if kind == b"VP8L":
                v = int.from_bytes(b[1:5], "little")
                return (v & 0x3FFF) + 1, ((v >> 14) & 0x3FFF) + 1
            if kind == b"VP8X":
                return int.from_bytes(b[4:7], "little") + 1, int.from_bytes(b[7:10], "little") + 1
            return None
        if head[:2] == b"\xff\xd8":
            f.seek(2)
            while True:
                m = f.read(2)
                if len(m) < 2 or m[0] != 0xFF:
                    return None
                if m[1] in (0xD8, 0x01) or 0xD0 <= m[1] <= 0xD7:
                    continue
                ln = int.from_bytes(f.read(2), "big")
                if m[1] in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                    b = f.read(5)
                    return int.from_bytes(b[3:5], "big"), int.from_bytes(b[1:3], "big")
                f.seek(ln - 2, 1)
    return None


def check_read(data):
    path = (data.get("tool_input") or {}).get("file_path") or ""
    if not path.lower().endswith(IMAGE_EXT) or not os.path.isfile(path):
        return
    if not team_locks(data.get("cwd")):
        return
    size = image_size(path)
    if not size or max(size) <= MAX_EDGE:
        return
    base = os.path.splitext(os.path.basename(path))[0]
    out = os.path.join(scratch(data), base + "_s.jpg")
    if sys.platform == "darwin":
        cmd = "sips -Z 1200 -s format jpeg %s --out %s" % (shlex.quote(path), shlex.quote(out))
    else:
        vf = "scale='min(1200,iw)':'min(1200,ih)':force_original_aspect_ratio=decrease"
        cmd = 'ffmpeg -y -loglevel error -i "%s" -vf "%s" "%s"' % (path, vf, out)
    deny("Image is %dx%d (long edge > %d px). Images are read at <= 1200 px (AGENTS.md). "
         "Resize, then Read the copy: %s . For a detail call, crop a <= 1600 px region instead."
         % (size[0], size[1], MAX_EDGE, cmd))


# --- 2. main merges (no chasing main) -------------------------------------

def tokens(seg):
    try:
        return shlex.split(seg, comments=False, posix=True)
    except ValueError:
        return seg.split()


def segments(cmd):
    """Split on ; | && || and newlines outside quotes only (quoted text is never a command)."""
    out, cur, q, i = [], [], None, 0
    while i < len(cmd):
        c = cmd[i]
        if q:
            if c == "\\" and q == '"' and i + 1 < len(cmd):
                cur.append(cmd[i:i + 2]); i += 2; continue
            if c == q:
                q = None
        elif c in "'\"":
            q = c
        elif c in ";|\n" or cmd.startswith("&&", i):
            out.append("".join(cur)); cur = []
            i += 2 if cmd.startswith(("&&", "||"), i) else 1
            continue
        cur.append(c); i += 1
    out.append("".join(cur))
    return out


def exe_index(toks):
    i = 0
    while i < len(toks) and (ASSIGN.match(toks[i]) or toks[i] in WRAPPERS):
        i += 1
    if i < len(toks) and toks[i] == "timeout":
        i += 2
    return i


def is_main_merge(cmd):
    for seg in segments(cmd):
        toks = tokens(seg)
        i = exe_index(toks)
        if i >= len(toks) or os.path.basename(toks[i]) != "git":
            continue
        rest = toks[i + 1:]
        while rest and rest[0] in ("-C", "-c"):
            rest = rest[2:]
        if rest[:1] == ["merge"] and "origin/main" in rest[1:] \
                and not any(a in ("--abort", "--continue", "--quit") for a in rest):
            return True
    return False


def head_branch(cwd):
    c = cwd or os.getcwd()
    d = os.path.abspath(c)
    while True:
        g = os.path.join(d, ".git")
        if os.path.exists(g):
            break
        parent = os.path.dirname(d)
        if parent == d:
            return None
        d = parent
    gd = g
    if os.path.isfile(g):
        with open(g, encoding="utf-8") as f:
            gd = os.path.normpath(os.path.join(d, f.read().strip()[7:].strip()))
    try:
        with open(os.path.join(gd, "HEAD"), encoding="utf-8") as f:
            ref = f.read().strip()
    except OSError:
        return None
    return ref.rsplit("/", 1)[-1] if ref.startswith("ref: refs/heads/") else None


def count(locks, kind, data):
    """Add 1 to claude-locks/<kind>/<session id> and return the new count."""
    sid = re.sub(r"[^\w.-]", "_", data.get("session_id") or "unknown")
    d = os.path.join(locks, kind)
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, sid)
    try:
        with open(p, encoding="utf-8") as f:
            n = int(f.read().strip() or 0)
    except (OSError, ValueError):
        n = 0
    n += 1
    with open(p, "w", encoding="utf-8") as f:
        f.write(str(n))
    return n


def check_bash(data, mode):
    cmd = (data.get("tool_input") or {}).get("command") or ""
    want_merge = mode in ("bash", "merge") and "merge" in cmd and "origin/main" in cmd
    if not want_merge:
        return
    locks = team_locks(data.get("cwd"))
    if not locks:
        return
    if is_main_merge(cmd) and head_branch(data.get("cwd")) != "main":
        if count(locks, "merges", data) >= 2:
            emit({"additionalContext": CHASE_MSG})


# --- 3. compactions (second compaction = new session) ----------------------

def check_compact(data):
    """SessionStart after a compaction: from the 2nd, a worker hands over. Sessions on branch main
    (coordinators) compact in place and are left alone."""
    if not data.get("session_id") or data.get("source", "compact") != "compact":
        return
    locks = team_locks(data.get("cwd"))
    if not locks or head_branch(data.get("cwd")) == "main":
        return
    n = count(locks, "compactions", data)
    if n >= 2:
        emit({"additionalContext": HANDOVER_MSG % n}, event="SessionStart")


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    try:
        data = json.loads(sys.stdin.buffer.read().decode("utf-8", "replace"))
        if mode == "read":
            check_read(data)
        elif mode in ("bash", "merge"):
            check_bash(data, mode)
        elif mode == "compact":
            check_compact(data)
    except SystemExit:
        raise
    except Exception:
        pass
    sys.exit(0)


if __name__ == "__main__":
    main()
