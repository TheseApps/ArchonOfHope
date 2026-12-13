"""SunCycles: sunrise / sunset / day length.
Live: api.sunrise-sunset.org. Fallback: local NOAA-style calculation (no network needed)."""
import math
from datetime import date, datetime, timedelta, timezone
from common.agent import Agent


def solar_times(lat, lng, d):
    """Approximate UTC sunrise/sunset (minutes past midnight). None if polar day/night."""
    n = d.timetuple().tm_yday
    g = 2 * math.pi / 365 * (n - 1)
    eqt = 229.18 * (0.000075 + 0.001868 * math.cos(g) - 0.032077 * math.sin(g)
                    - 0.014615 * math.cos(2 * g) - 0.040849 * math.sin(2 * g))
    decl = (0.006918 - 0.399912 * math.cos(g) + 0.070257 * math.sin(g) - 0.006758 * math.cos(2 * g)
            + 0.000907 * math.sin(2 * g) - 0.002697 * math.cos(3 * g) + 0.00148 * math.sin(3 * g))
    phi = math.radians(lat)
    cos_ha = math.cos(math.radians(90.833)) / (math.cos(phi) * math.cos(decl)) - math.tan(phi) * math.tan(decl)
    if abs(cos_ha) > 1:
        return None
    ha = math.degrees(math.acos(cos_ha))
    return 720 - 4 * (lng + ha) - eqt, 720 - 4 * (lng - ha) - eqt


class SunCycles(Agent):
    name = "suncycles"

    def live(self):
        d = self.default()
        r = self.fetch_json(f"https://api.sunrise-sunset.org/json?lat={d['lat']}&lng={d['lng']}&formatted=0")
        res = r["results"]
        return {**d, "sunrise": res["sunrise"], "sunset": res["sunset"], "day_length_sec": res["day_length"]}

    def cycle(self, data, source):
        if source != "live":
            today = date.today()
            t = solar_times(data["lat"], data["lng"], today)
            if t is None:
                data = {**data, "sunrise": None, "sunset": None, "day_length_sec": None}
            else:
                base = datetime(today.year, today.month, today.day, tzinfo=timezone.utc)
                rise, sset = (base + timedelta(minutes=m) for m in t)
                if sset < rise:
                    sset += timedelta(days=1)
                data = {**data, "sunrise": rise.isoformat(timespec="minutes"), "sunset": sset.isoformat(timespec="minutes"),
                        "day_length_sec": int((sset - rise).total_seconds())}
        last = self.latest(self.name, "sun")
        if not last or last["payload"].get("sunrise") != data.get("sunrise"):
            self.publish("sun", {k: data.get(k) for k in ("lat", "lng", "sunrise", "sunset", "day_length_sec")} | {"source": source})


if __name__ == "__main__":
    SunCycles().main()
