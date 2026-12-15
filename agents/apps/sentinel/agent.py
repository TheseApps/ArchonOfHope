"""Sentinel: the off-switch that doesn't get bored.

- Integrity: if registry.json or any agent code changes while running -> global STOP.
- Budgets: an app publishing faster than its registry budget -> STOP.<app>.
- Liveness: stale heartbeats are reported (never auto-restarted).
- Unknowns: bus/heartbeat files from unregistered apps -> global STOP.
Sentinel never resumes anything. Only a human deletes STOP files (run.py resume).
"""
import hashlib
from common.agent import Agent, ROOT, VAR, now, registry


def fingerprint():
    h = hashlib.sha256()
    files = [ROOT / "registry.json", *sorted(ROOT.glob("common/*.py")), *sorted(ROOT.glob("apps/*/*.py"))]
    for p in files:
        h.update(str(p.relative_to(ROOT)).encode())
        h.update(p.read_bytes())
    return h.hexdigest()


class Sentinel(Agent):
    name = "sentinel"

    def __init__(self):
        super().__init__()
        self.baseline = fingerprint()
        self.counts = {}

    def halt(self, target, reason):
        f = VAR / ("STOP" if target == "*" else f"STOP.{target}")
        f.write_text(f"{now()} sentinel: {reason}")
        self.publish("halt", {"target": target, "reason": reason})
        self.log(f"HALT {target}: {reason}")

    def cycle(self, data, source):
        apps = registry()

        if fingerprint() != self.baseline:
            return self.halt("*", "code or registry changed while running")

        known = set(apps)
        seen = {p.stem for p in (VAR / "bus").glob("*.jsonl")} | {p.stem for p in (VAR / "heartbeats").glob("*.json")}
        if seen - known:
            return self.halt("*", f"unregistered agents: {sorted(seen - known)}")

        stale = []
        for app, spec in apps.items():
            if app == self.name:
                continue
            # message-rate budget: lines since last check vs allowed per elapsed interval
            p = VAR / "bus" / f"{app}.jsonl"
            n = sum(1 for _ in open(p)) if p.exists() else 0
            prev = self.counts.get(app, n)
            self.counts[app] = n
            allowed = spec.get("max_msgs_per_cycle", 5) * max(1, -(-self.interval // spec.get("interval_sec", 60))) * 2
            if n - prev > allowed and not (VAR / f"STOP.{app}").exists():
                self.halt(app, f"published {n - prev} msgs in {self.interval}s (allowed {allowed})")

            hb = self.heartbeat_of(app)
            if hb and hb["status"] not in ("stopped",):
                from datetime import datetime
                age = (datetime.fromisoformat(now()) - datetime.fromisoformat(hb["t"])).total_seconds()
                if age > 3 * spec.get("interval_sec", 60) + 30:
                    stale.append(app)

        if stale:
            self.publish("stale", {"apps": stale})


if __name__ == "__main__":
    Sentinel().main()
