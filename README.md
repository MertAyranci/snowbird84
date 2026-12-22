# Snowbird '84

A violent multiplayer 2D crime sandbox set in the cocaine war of 1980s Miami, played in the browser. Godot 4 client, Nakama server.

## Put it online (Render)

New > Blueprint in the Render dashboard, pick this repository, Apply. `render.yaml` describes the rest.
The free plan sleeps after 15 idle minutes, and its database is deleted after 30 days unless upgraded.

## Run it locally

Needs Node 22, PostgreSQL, the Nakama 3.43.1 binary and Godot 4.7.2 with web export templates.

```
cd server && npm ci && cd ..
NAKAMA=/path/to/nakama tools/dev-server.sh      # server on :7350
tools/build-web.sh                              # exports to client/build
python3 -m http.server 8080 -d client/build     # open http://localhost:8080/?port=7350
```

`GROW_SPEED=10` in front of `dev-server.sh` makes crops grow ten times faster.

## Test

```
cd tests && npm ci
node server.test.mjs        # 18 scenarios over real sockets
node load.mjs 30            # 30 players in one world
node cpu.mjs                # server load with players in several worlds
node restart.mjs before     # restart the server, then: node restart.mjs after
```

## Change something

- Items, prices, recipes, zones: `shared/content/*.json`
- Rules: `server/src/`
- Art and sound: `tools/make_art.py`, `tools/make_audio.py`
- After a client change: `tools/build-web.sh && node deploy/pack.mjs`, then commit `deploy/web`.

More in `docs/`: architecture, dependencies, roadmap, risks, content.

## Quick try-out in GitHub Codespaces

Open https://codespaces.new/MertAyranci/snowbird84 and click **Create codespace**. `deploy/codespace.sh` builds the game, starts it with its own database, makes port 10000 public and prints the link to share. The game is online only while the codespace runs; accounts and progress are kept until the codespace is deleted.
