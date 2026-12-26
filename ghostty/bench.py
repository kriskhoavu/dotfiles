#!/usr/bin/env python3
"""Compare Ghostty and WezTerm, each in a new process with its own config.

Usage: python3 ghostty/bench.py [rounds]     default 3, about 35 s each

Leave the keyboard and mouse alone while it runs. Not measured: the time from
a key press to the screen, which needs a camera or a tool such as Typometer.
"""
import json, os, statistics, subprocess, sys, tempfile, termios, time, tty

COLS, ROWS, IDLE = 160, 45, 8
GHOSTTY = "/Applications/Ghostty.app/Contents/MacOS/ghostty"
WEZTERM = "/Applications/WezTerm.app/Contents/MacOS/wezterm-gui"


def inside(out):
    """Runs in the terminal under test."""
    fd = os.open("/dev/tty", os.O_RDWR)
    tty.setraw(fd)

    def ping():  # the terminal answers once it has parsed everything before it
        os.write(fd, b"\x1b[6n")
        reply = b""
        while not reply.endswith(b"R"):
            reply += os.read(fd, 32)

    def send(data):
        start = time.perf_counter()
        view = memoryview(data)
        while view:
            view = view[os.write(fd, view[:65536]):]
        ping()
        return len(data) / 1e6 / (time.perf_counter() - start)

    time.sleep(2)
    size = os.get_terminal_size(fd)
    ascii_ = (b"The quick brown fox jumps over the lazy dog 0123456789 " * 2 + b"\r\n") * 270000
    colour = b"".join(b"\x1b[38;2;%d;%d;%dmword%d\x1b[0m " % (i % 256, i * 7 % 256, i * 13 % 256, i % 1000)
                      + (b"\r\n" if i % 14 == 0 else b"") for i in range(500000))
    uni = ("Tiếng Việt có dấu ─│┌┐ 日本語 ✓ " * 3 + "\r\n").encode() * 100000
    r = {"cols": size.columns, "rows": size.lines}
    ping()
    r["ascii"], r["colour"], r["unicode"] = send(ascii_), send(colour), send(uni)
    pings = []
    for _ in range(300):
        start = time.perf_counter(); ping(); pings.append((time.perf_counter() - start) * 1000)
        time.sleep(0.002)
    r["ping"] = statistics.median(pings)
    os.write(fd, b"\x1b[2J\x1b[Hidle...")
    with open(out + ".tmp", "w") as f:
        json.dump(r, f)
    os.rename(out + ".tmp", out)
    time.sleep(60)


def cpu(pid):
    t = subprocess.check_output(["ps", "-o", "cputime=", "-p", str(pid)], text=True).strip()
    s = 0.0
    for part in t.replace("-", ":").split(":"):
        s = s * 60 + float(part)
    return s


def mem(pid):
    out = subprocess.check_output(["top", "-l", "1", "-pid", str(pid), "-stats", "mem"], text=True)
    v = out.strip().splitlines()[-1].strip().rstrip("+-")
    return float(v[:-1]) * {"K": 1 / 1024, "M": 1, "G": 1024}[v[-1]]


def run(app):
    d = tempfile.mkdtemp()
    out, launch = d + "/out.json", d + "/run.sh"
    with open(launch, "w") as f:
        f.write(f'#!/bin/sh\nexec "{sys.executable}" "{os.path.abspath(__file__)}" --inside "{out}"\n')
    os.chmod(launch, 0o755)
    if app == "Ghostty":
        cmd = [GHOSTTY, "--auto-update=off", "--window-save-state=never",
               f"--window-width={COLS}", f"--window-height={ROWS}", f"--command={launch}"]
    else:
        cmd = [WEZTERM, "--config", f"initial_cols={COLS}", "--config", f"initial_rows={ROWS}",
               "start", "--always-new-process", "--", launch]
    p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        end = time.time() + 60
        while not os.path.exists(out):
            if time.time() > end or p.poll() is not None:
                raise SystemExit(f"{app}: no result (did its window open?)")
            time.sleep(0.2)
        r = json.load(open(out))
        r["cpu"] = cpu(p.pid)
        time.sleep(2)
        a, t = cpu(p.pid), time.time()
        time.sleep(IDLE)
        r["idle"] = (cpu(p.pid) - a) / (time.time() - t) * 100
        r["mem"] = mem(p.pid)
        return r
    finally:
        p.terminate()
        try:
            p.wait(5)
        except subprocess.TimeoutExpired:
            p.kill()


if len(sys.argv) > 2 and sys.argv[1] == "--inside":
    inside(sys.argv[2])
    sys.exit()

rounds = int(sys.argv[1]) if len(sys.argv) > 1 else 3
res = {"Ghostty": [], "WezTerm": []}
for i in range(rounds):
    for app in (list(res) if i % 2 == 0 else list(res)[::-1]):   # swap the order each round
        res[app].append(run(app))
        print(app, {k: round(v, 2) for k, v in res[app][-1].items()}, file=sys.stderr, flush=True)
print(f"\n{'median of ' + str(rounds):<34}{'Ghostty':>10}{'WezTerm':>10}")
for k, label in (("ascii", "plain text, MB/s (more is better)"), ("colour", "true colour, MB/s"), ("unicode", "Unicode, MB/s"),
                 ("ping", "reply time, ms (less is better)"), ("cpu", "CPU for the whole test, s"),
                 ("idle", "CPU idle, %"), ("mem", "memory after the test, MB")):
    print(f"{label:<34}" + "".join(f"{statistics.median(r[k] for r in res[a]):>10.2f}" for a in res))
