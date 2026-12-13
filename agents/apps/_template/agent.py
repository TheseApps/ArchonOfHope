"""__TITLE__: __ROLE__

Copy this folder to apps/<name>/, add <name> to registry.json, fill in live() and cycle()."""
from common.agent import Agent


class __CLASS__(Agent):
    name = "__NAME__"

    def live(self):
        # Return live data, or None. Use self.fetch_json(url) — host must be in registry "hosts".
        return None

    def cycle(self, data, source):
        # data = live data, or apps/__NAME__/data/default.json when live isn't available.
        # Peers: self.peers(), self.latest("suncycles", "sun"), self.heartbeat_of("scout")
        # TODO: real work.
        self.publish("tick", {"source": source, "keys": sorted(data)})


if __name__ == "__main__":
    __CLASS__().main()
