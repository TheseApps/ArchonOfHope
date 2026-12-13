# Archon agents

Ten small, independent Python programs that run on your computer in a loop. They know about each other and fall back to default data when live data isn't available. Some of them exist only to keep the others in check.

Uses only the Python standard library (3.10+). There's nothing to install.

## Run

```
python run.py start            # all apps, each its own process (Ctrl-C to end)
python run.py start suncycles  # just one
python run.py once             # one cycle each, then exit
python run.py status           # digest + heartbeats
python run.py stop [app]       # kill switch
python run.py resume [app]     # clear kill switch (human only)
python run.py verify           # check the audit ledger is untampered
```

`ARCHON_OFFLINE=1` forces default data for every app.

## Docker (recommended: no Python version issues)

Install Docker Desktop. Then from this folder:

```
docker compose up -d --build                # start all apps in the background
docker compose logs -f                      # watch
docker compose exec archon python run.py status
docker compose stop                         # hard kill switch, from outside the agents' reach
docker compose run --rm archon resume       # clear a STOP left by sentinel or `run.py stop`
docker compose down                         # remove container (data volume kept; add -v to wipe)
```

Inside the container:

- Python is pinned to 3.13.
- The agents run as an unprivileged user.
- Code is read-only.
- Memory, CPU and process counts are capped, and the container never restarts itself.
- Runtime data lives in the `archon-data` volume.
- To cut off the internet, uncomment `network_mode: none` in `docker-compose.yml`.

## Apps

| App | Role |
|---|---|
| sentinel | Watchdog: budgets, kill switches, integrity checks |
| ledger | Hash-chained, append-only audit log of every message |
| herald | Human-readable status page: `var/digest.md` |
| scout | Is live data reachable right now? |
| suncycles | Sunrise, sunset and day length. Uses a live API, or calculates locally |
| tacsman, iop, taparks, infraup, arvr | Stubs: TODO |

`registry.json` is the single list of apps, intervals and permissions.

## How it fits

```
registry.json        who exists, how often they run, what they're allowed
common/agent.py      base class: loop, live→default data, bus, heartbeat, stop
apps/<name>/agent.py one app
apps/<name>/data/default.json   fallback / test / historical data
var/                 runtime (git-ignored): bus/, heartbeats/, state/, logs/, ledger.jsonl, STOP*
```

- **Cycle:** load data (`live()`, else `default.json`) → `cycle()` → heartbeat → sleep.
- **Talk:** `publish(kind, payload)`. Read peers with `latest(app, kind)` and `heartbeat_of(app)`.
- **Add an app:** copy `apps/_template`, rename it, add it to `registry.json`.

## Safety ("in case of terminator")

- **Kill switch.** Any file `var/STOP` stops everything, and `var/STOP.<app>` stops one app. Every app checks for it about once a second.
- **No auto-resume.** The supervisor won't restart a halted app. Only `run.py resume` clears a stop.
- **Default deny on network.** `fetch_json` refuses any app without `"net": true`, and any host not in its `"hosts"`.
- **Budgets.** Each app may publish only `max_msgs_per_cycle` messages. Sentinel halts any app that goes over.
- **Integrity tripwire.** If `registry.json` or any code changes while running, Sentinel stops everything.
- **Unknown agents.** A bus or heartbeat file from an app that isn't registered triggers a global stop.
- **Audit.** Ledger hash-chains every message. `run.py verify` finds any edit.

**Limits, honestly:** these guards only hold if the agents play by the rules. A program running as your user can delete STOP files. For real containment, use OS-level measures:

- Run the agents as a separate low-privilege user.
- Give that user read-only code and no write access to `var/STOP*`.
- Firewall its network.
- Keep the kill switch somewhere the agents can't touch.

TODO: build these out as the agents gain real capabilities.
