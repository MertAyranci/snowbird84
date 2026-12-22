# Architecture

SNOWBIRD '84 is a persistent multiplayer 2D sandbox set in 1980s Miami: tile worlds in the
tradition of Growtopia, with the economy-and-society depth of İktisab 1858. All names, art,
sound and text are original.

```
 Browser                              One container (Render)                    PostgreSQL
+--------------------+  HTTPS / WSS  +-------------------------------------+   +----------+
| Godot 4 web client | <-----------> | Caddy                               |   | accounts |
|  presentation only |               |  /            -> static web build   |   | players  |
|  - rendering       |               |  /v2/*, /ws   -> Nakama             |<->| worlds   |
|  - input, UI       |               | Nakama + TypeScript module          |   | news ... |
|  - prediction      |               |  one authoritative match per world  |   +----------+
+--------------------+               +-------------------------------------+
```

## Folders

| Path | Purpose |
| --- | --- |
| `shared/content/` | Items, prices, recipes, zones. The single source of truth for client and server. |
| `server/src/` | Nakama TypeScript module: all game rules. |
| `client/` | Godot project: rendering, input, UI, prediction. |
| `client/addons/` | Official Nakama Godot SDK (Apache-2.0). |
| `tools/` | Generators for art and sound, build and dev scripts. |
| `tests/` | Server tests with real sockets, and browser tests with two real clients. |
| `deploy/` | Docker image, Caddy config, start script. |
| `docs/` | This file, roadmap, risks, dependencies, content parity. |

## Rules that must stay true

1. **The client sends intentions, never results.** It says "punch tile 40,20" or "buy 3 of item 150".
   The server checks range, cooldown, permission, stock and money, then broadcasts the outcome.
2. **One writer per player.** A player's document is only changed by the match they are in.
   `enter_world` signals the previous match to save and let go before the next one loads the player.
3. **One match per world.** The storage object `world_lock/<name>` names the live match, and is
   written with a version check, so two matches can never own one world.
4. **Transfers are atomic.** A world and all its changed players are saved in one storage
   transaction every 5 seconds, on leave and on shutdown. A crash can lose seconds, never duplicate items.
5. **Movement is predicted locally and checked on the server** for speed and solid tiles; a
   failed check sends the player back to the last good position.

## Messages

JSON over Nakama match data. Op codes live in `server/src/protocol.ts` and `client/scripts/net.gd`.
The match ticks 10 times a second. Clients draw other players about 150 ms in the past and interpolate.

## Match state

Nakama copies a JavaScript match's returned state on every tick. World state is therefore kept in
module memory (each match has its own VM), and only a stub is returned to Nakama.
