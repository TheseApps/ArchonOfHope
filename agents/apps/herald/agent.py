"""Herald: one human-readable page of who's up, what they last said, what's halted."""
from common.agent import Agent, VAR, now, registry


class Herald(Agent):
    name = "herald"

    def cycle(self, data, source):
        rows = ["# Archon status", f"_{now()}_", "", "| app | status | source | cycle | last heartbeat | last message |", "|---|---|---|---|---|---|"]
        for app in registry():
            hb = self.heartbeat_of(app) or {}
            msg = self.latest(app)
            last = f"{msg['kind']}: {str(msg['payload'])[:60]}" if msg else ""
            rows.append(f"| {app} | {hb.get('status', '—')} | {hb.get('source') or ''} | {hb.get('cycle', '')} | {hb.get('t', '')} | {last} |")
        stops = sorted(p.name for p in VAR.glob("STOP*"))
        rows += ["", "**Halted:** " + (", ".join(stops) if stops else "none")]
        (VAR / "digest.md").write_text("\n".join(rows) + "\n")


if __name__ == "__main__":
    Herald().main()
