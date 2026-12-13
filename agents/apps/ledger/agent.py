"""Ledger: copies every bus message into one hash-chained, append-only log.
Any edit to past entries breaks the chain (run.py verify)."""
import hashlib
import json
from common.agent import Agent, VAR, registry

LEDGER = VAR / "ledger.jsonl"


def link(prev, rec):
    return hashlib.sha256((prev + json.dumps(rec, sort_keys=True)).encode()).hexdigest()


def verify():
    prev = "genesis"
    if not LEDGER.exists():
        return True, 0
    for i, line in enumerate(LEDGER.read_text().splitlines(), 1):
        try:
            e = json.loads(line)
        except ValueError:
            return False, i
        if e["prev"] != prev or link(prev, e["rec"]) != e["hash"]:
            return False, i
        prev = e["hash"]
    return True, i


class Ledger(Agent):
    name = "ledger"

    def cycle(self, data, source):
        s = self.state()
        offsets, prev = s.get("offsets", {}), s.get("prev", "genesis")
        added = 0
        with open(LEDGER, "a") as out:
            for app in registry():
                p = VAR / "bus" / f"{app}.jsonl"
                if not p.exists():
                    continue
                with open(p) as f:
                    f.seek(offsets.get(app, 0))
                    for line in f:
                        rec = json.loads(line)
                        h = link(prev, rec)
                        out.write(json.dumps({"prev": prev, "hash": h, "rec": rec}) + "\n")
                        prev, added = h, added + 1
                    offsets[app] = f.tell()
        self.save_state({"offsets": offsets, "prev": prev})
        if added:
            self.log(f"recorded {added}")


if __name__ == "__main__":
    Ledger().main()
