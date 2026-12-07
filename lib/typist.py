#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Fouad Atwi
"""Human-like typing via ydotool. Text inside {{...}} is sent instantly (looks pasted).
Usage: typist.py "text"   |  TYPIST_DRY=1 to only print timing."""
import os, random, re, signal, subprocess, sys, time

MEAN = float(os.environ.get("TYPIST_MS", "85")) / 1000  # mean ms per key
rows = [("qwertyuiop", "qaz"), ]
FINGER = {}
for f, keys in enumerate(["`1qaz", "2wsx", "3edc", "4rfv5tgb", "6yhn7ujm", "8ik,", "9ol.", "0p;/-['"]):
    for k in keys: FINGER[k] = f if f < 4 else f   # left: 0-3 (+thumb-less), right: 4-7
LEFT = lambda f: f <= 3
FAST = {"th","he","in","er","an","re","on","at","en","nd","ti","es","or","te","of","ed","is","it","al","ar","st","to","nt","ng","se","ha","as","ou","io","le","ve","co","me","de","hi","ri","ro","ic","ne","ea","ra","ce","li","ch","ll","be","ma","si","om","ur"}
SHIFTED = set('~!@#$%^&*()_+{}|:"<>?ABCDEFGHIJKLMNOPQRSTUVWXYZ')

STATE_DIR = os.environ.get("DEMO_TYPIST_STATE") or os.path.expanduser("~/.local/state/demo-typist")
PAUSE_FLAG = os.path.join(STATE_DIR, "paused")
PID_FILE = os.path.join(STATE_DIR, "typist.pid")
def wait_while_held():
    while os.path.exists(PAUSE_FLAG): time.sleep(0.02)

RUN = random.uniform(0.75, 1.35)   # overall speed for this command
DRIFT = 1.0                        # slowly wandering rhythm within the command
def delay(prev, c):
    global DRIFT
    DRIFT = min(1.7, max(0.6, 0.92 * DRIFT + 0.08 * random.lognormvariate(0, 0.5) + 0.0 * DRIFT))
    d = random.lognormvariate(0, 0.42) * MEAN * RUN * DRIFT
    lp, lc = prev.lower(), c.lower()
    if prev:
        fp, fc = FINGER.get(lp), FINGER.get(lc)
        if lp + lc in FAST: d *= 0.65
        elif fp is not None and fc is not None:
            if fp == fc and lp != lc: d *= 1.35
            elif LEFT(fp) != LEFT(fc): d *= 0.85
        if lp == lc: d *= 1.15
        if prev == " ": d *= 1.9 * random.uniform(0.8, 1.5)   # word start
        elif c == " ": d *= 1.3                           # end of word
        elif random.random() < 0.04: d += random.uniform(0.08, 0.22)   # mid-word hesitation
        elif random.random() < 0.06: d *= 0.5                          # quick burst
        if prev == " " and random.random() < 0.05: d += random.uniform(0.3, 0.8)  # think
    if c == "-" and prev == " ": d += random.uniform(0.25, 0.65)   # thinking about the next option
    elif c == "-" and prev == "-": d = 0.045 + random.uniform(0, 0.02)                        # second dash comes quickly
    if c in SHIFTED: d += 0.03
    return max(0.025, min(d, 1.2))

def send(s, key_delay):
    if os.environ.get("TYPIST_DRY"): return
    subprocess.run(["ydotool", "type", "--key-delay", str(key_delay), "--", s], check=False)

def _get(*args):
    return subprocess.run(["wl-paste", "--no-newline", *args], capture_output=True, text=True).stdout

def paste(s):
    if os.environ.get("TYPIST_DRY"): return
    time.sleep(random.uniform(1.5, 2.3))   # pause before pasting a link
    for _ in range(20):
        subprocess.run(["wl-copy", "--", s], check=False)
        subprocess.run(["wl-copy", "--primary", "--", s], check=False)
        if _get() == s and _get("--primary") == s: break
        time.sleep(0.05)
    subprocess.run(["ydotool", "key", "-d", "20", "42:1", "110:1", "110:0", "42:0"], check=False)  # Shift+Insert
    time.sleep(random.uniform(0.8, 1.6))   # pause after pasting a link

def tab(n):
    dry = os.environ.get("TYPIST_DRY")
    pre = random.uniform(0.04, 0.14) if n == 1 else random.uniform(0.15, 0.35)   # single tab: a quick tap
    post = random.uniform(0.08, 0.22) if n == 1 else random.uniform(1.3, 2.3)    # double tab: reading the options
    if dry: return pre + post
    time.sleep(pre); wait_while_held()
    subprocess.run(["ydotool", "key", "-d", "20", "15:1", "15:0"], check=False)
    if n == 2:
        time.sleep(random.uniform(0.12, 0.22)); wait_while_held()
        subprocess.run(["ydotool", "key", "-d", "20", "15:1", "15:0"], check=False)
    time.sleep(post)
    return pre + post

def comment_out():
    pre = random.uniform(0.9, 1.6)                      # deciding not to run it
    if os.environ.get("TYPIST_DRY"): return pre + 0.9
    time.sleep(pre); wait_while_held()
    subprocess.run(["ydotool", "key", "-d", "20", "102:1", "102:0"], check=False)   # Home
    time.sleep(random.uniform(0.3, 0.6))
    for c in "# ":
        time.sleep(random.uniform(0.12, 0.25)); send(c, 0)
    return pre + 0.9

SPLIT = re.compile(r"(\{\{.*?\}\}|\{tab2?\}|\{comment\})")

def parse(text):
    out = []
    for seg in SPLIT.split(text):
        if not seg: continue
        if seg == "{comment}": out.append(("comment", ""))
        elif seg == "{tab}": out.append(("tab", ""))
        elif seg == "{tab2}": out.append(("tab2", ""))
        elif seg.startswith("{{") and seg.endswith("}}"): out.append(("paste", seg[2:-2]))
        else: out.append(("text", seg))
    return out

def main(text):
    total = 0.0; prev = ""
    for kind, seg in parse(text):
        if kind == "comment":
            total += comment_out()
        elif kind in ("tab", "tab2"):
            total += tab(1 if kind == "tab" else 2); prev = " "
        elif kind == "paste":   # instant segment
            wait_while_held(); paste(seg); prev = seg[-1:] or prev; total += 0.15
        else:
            for c in seg:
                d = delay(prev, c); total += d
                if not os.environ.get("TYPIST_DRY"):
                    time.sleep(d); wait_while_held(); send(c, 0)
                prev = c
    if os.environ.get("TYPIST_DRY"): print(f"{total:.1f}s for {len(text)} chars")

def cleanup():
    try: os.remove(PID_FILE)
    except FileNotFoundError: pass

if __name__ == "__main__":
    os.makedirs(STATE_DIR, exist_ok=True)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    with open(PID_FILE, "w") as f: f.write(str(os.getpid()))
    try:
        main(" ".join(sys.argv[1:]))
    finally:
        cleanup()
