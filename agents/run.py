#!/usr/bin/env python3
"""Supervisor / control panel.

  python run.py start [app ...]   run apps (default: all), each its own process
  python run.py once  [app ...]   one cycle each, then exit
  python run.py status            print the digest + heartbeats
  python run.py stop  [app]       kill switch (all, or one app)
  python run.py resume [app]      human-only: clear kill switch
  python run.py verify            check ledger hash chain

Env: ARCHON_OFFLINE=1 forces default data. ARCHON_VAR=<dir> moves runtime state.
"""
import json
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))
from common.agent import VAR, now, registry  # noqa: E402

# Sentinel first, so it's watching before anything else starts.
ORDER = ["sentinel", "ledger", "herald", "scout"]


def apps(args):
    names = args or [*ORDER, *(a for a in registry() if a not in ORDER)]
    bad = [a for a in names if a not in registry()]
    if bad:
        sys.exit(f"unknown app(s): {bad}")
    return names


def spawn(name, once=False):
    cmd = [sys.executable, "-m", f"apps.{name}.agent"] + (["--once"] if once else [])
    return subprocess.Popen(cmd, cwd=ROOT)


def start(names, once=False):
    VAR.mkdir(exist_ok=True)
    if (VAR / "STOP").exists() and not once:
        sys.exit(f"global STOP is set: {(VAR / 'STOP').read_text()}\n  -> python run.py resume")
    procs = {}
    for n in names:
        procs[n] = spawn(n, once)
        if n == "sentinel":
            time.sleep(1)
    try:
        if once:
            for p in procs.values():
                p.wait()
            return
        while procs:
            time.sleep(5)
            for n, p in list(procs.items()):
                if p.poll() is None:
                    continue
                halted = (VAR / "STOP").exists() or (VAR / f"STOP.{n}").exists()
                if halted:
                    print(f"{now()} [run] {n} halted; not restarting")
                    del procs[n]
                else:
                    print(f"{now()} [run] {n} exited ({p.returncode}); restarting in 10s")
                    time.sleep(10)
                    procs[n] = spawn(n)
    except KeyboardInterrupt:
        pass
    finally:
        for p in procs.values():
            if p.poll() is None:
                p.terminate()


def main():
    cmd, args = (sys.argv[1] if len(sys.argv) > 1 else "status"), sys.argv[2:]
    if cmd == "start":
        start(apps(args))
    elif cmd == "once":
        start(apps(args), once=True)
    elif cmd == "stop":
        VAR.mkdir(exist_ok=True)
        f = VAR / (f"STOP.{args[0]}" if args else "STOP")
        f.write_text(f"{now()} human: stop")
        print(f"wrote {f}")
    elif cmd == "resume":
        targets = [VAR / f"STOP.{args[0]}"] if args else list(VAR.glob("STOP*"))
        for f in targets:
            if f.exists():
                print(f"cleared {f.name}: {f.read_text()}")
                f.unlink()
    elif cmd == "verify":
        from apps.ledger.agent import verify
        ok, n = verify()
        print(f"ledger {'OK' if ok else 'BROKEN at line'} {n}")
        sys.exit(0 if ok else 1)
    elif cmd == "status":
        d = VAR / "digest.md"
        print(d.read_text() if d.exists() else "no digest yet (is herald running?)")
        for p in sorted((VAR / "heartbeats").glob("*.json")) if (VAR / "heartbeats").exists() else []:
            hb = json.loads(p.read_text())
            print(f"{hb['app']:10} {hb['status']:8} {hb.get('source') or '':8} {hb['t']}  {hb.get('error') or ''}")
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
