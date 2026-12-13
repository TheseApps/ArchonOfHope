"""Base class every agent inherits. Stdlib only.

Each agent: loads data (live -> default fallback), runs one cycle,
publishes to its own bus file, writes a heartbeat, sleeps, repeats.
Stops whenever var/STOP or var/STOP.<name> exists.
"""
import json
import os
import sys
import time
import traceback
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
VAR = Path(os.environ.get("ARCHON_VAR", ROOT / "var"))
REGISTRY_PATH = ROOT / "registry.json"


def now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def registry():
    return json.loads(REGISTRY_PATH.read_text())["apps"]


class Agent:
    name: str = ""

    def __init__(self):
        self.spec = registry()[self.name]
        self.dir = ROOT / "apps" / self.name
        self.interval = self.spec.get("interval_sec", 60)
        self.cycle_no = 0
        self._sent = 0
        for d in ("heartbeats", "bus", "state", "logs"):
            (VAR / d).mkdir(parents=True, exist_ok=True)

    # ---------- override these ----------
    def live(self):
        """Return live data, or None if not available."""
        return None

    def cycle(self, data, source):
        raise NotImplementedError

    # ---------- data ----------
    def default(self):
        p = self.dir / "data" / "default.json"
        return json.loads(p.read_text()) if p.exists() else {}

    def load(self):
        if self.spec.get("net") and not os.environ.get("ARCHON_OFFLINE"):
            try:
                d = self.live()
                if d is not None:
                    return d, "live"
            except Exception as e:
                self.log(f"live unavailable: {e}")
        return self.default(), "default"

    def fetch_json(self, url, timeout=10):
        """The only sanctioned way out to the network. Registry must grant it."""
        if not self.spec.get("net"):
            raise PermissionError(f"{self.name}: net not granted")
        host = urlparse(url).hostname
        if host not in self.spec.get("hosts", []):
            raise PermissionError(f"{self.name}: host {host} not allowlisted")
        req = urllib.request.Request(url, headers={"User-Agent": "archon-agent"})
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.loads(r.read().decode())

    # ---------- state (private, survives restarts) ----------
    def state(self):
        p = VAR / "state" / f"{self.name}.json"
        return json.loads(p.read_text()) if p.exists() else {}

    def save_state(self, s):
        (VAR / "state" / f"{self.name}.json").write_text(json.dumps(s, indent=2))

    # ---------- bus ----------
    def publish(self, kind, payload):
        if self._sent >= self.spec.get("max_msgs_per_cycle", 5):
            raise PermissionError(f"{self.name}: message budget exceeded")
        self._sent += 1
        rec = {"t": now(), "app": self.name, "cycle": self.cycle_no, "kind": kind, "payload": payload}
        with open(VAR / "bus" / f"{self.name}.jsonl", "a") as f:
            f.write(json.dumps(rec) + "\n")

    def peers(self):
        return [n for n in registry() if n != self.name]

    def latest(self, app, kind=None):
        """Most recent message from another app (optionally of a kind)."""
        p = VAR / "bus" / f"{app}.jsonl"
        if not p.exists():
            return None
        for line in reversed(p.read_text().splitlines()):
            rec = json.loads(line)
            if kind is None or rec["kind"] == kind:
                return rec
        return None

    def heartbeat_of(self, app):
        p = VAR / "heartbeats" / f"{app}.json"
        return json.loads(p.read_text()) if p.exists() else None

    # ---------- plumbing ----------
    def log(self, msg):
        line = f"{now()} [{self.name}] {msg}"
        print(line, flush=True)
        with open(VAR / "logs" / f"{self.name}.log", "a") as f:
            f.write(line + "\n")

    def heartbeat(self, status, source=None, error=None):
        hb = {"app": self.name, "t": now(), "pid": os.getpid(), "cycle": self.cycle_no,
              "status": status, "source": source, "interval_sec": self.interval, "error": error}
        (VAR / "heartbeats" / f"{self.name}.json").write_text(json.dumps(hb, indent=2))

    def stopped(self):
        for f in (VAR / "STOP", VAR / f"STOP.{self.name}"):
            if f.exists():
                return f.read_text().strip() or f.name
        return None

    def run(self, once=False):
        self.log(f"start (interval {self.interval}s)")
        while True:
            why = self.stopped()
            if why:
                self.heartbeat("stopped", error=why)
                self.log(f"stopped: {why}")
                return
            self.cycle_no += 1
            self._sent = 0
            try:
                data, source = self.load()
                self.cycle(data, source)
                self.heartbeat("ok", source)
            except Exception as e:
                self.heartbeat("error", error=str(e))
                self.log(traceback.format_exc())
            if once:
                return
            # sleep in short steps so a STOP is honored quickly
            end = time.time() + self.interval
            while time.time() < end and not self.stopped():
                time.sleep(1)

    def main(self):
        self.run(once="--once" in sys.argv)
