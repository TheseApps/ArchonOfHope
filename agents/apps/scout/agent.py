"""Scout: is live data reachable right now? Others can check latest('scout','connectivity')."""
from common.agent import Agent


class Scout(Agent):
    name = "scout"

    def live(self):
        self.fetch_json("https://api.sunrise-sunset.org/json?lat=0&lng=0")
        return {"online": True}

    def cycle(self, data, source):
        online = source == "live"
        last = self.latest(self.name, "connectivity")
        if not last or last["payload"]["online"] != online:
            self.publish("connectivity", {"online": online})


if __name__ == "__main__":
    Scout().main()
