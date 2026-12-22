# Dependencies and repositories reviewed

| Dependency | Version | Licence | Why |
| --- | --- | --- | --- |
| Godot | 4.7.2 stable | MIT | Client engine. Exported without threads, so no special hosting headers are needed. |
| Nakama | 3.43.1 | Apache-2.0 | Accounts, sockets, authoritative matches, storage, leaderboards. |
| nakama-godot | 3.4.0 | Apache-2.0 | Official client SDK. |
| PostgreSQL | 16+ | PostgreSQL | Nakama's database. |
| Caddy | 2 | Apache-2.0 | Serves the web build and proxies the socket on one address. |
| esbuild, TypeScript | dev only | MIT, Apache-2.0 | Server module build. |
| Open-Meteo | API | CC BY 4.0 | Live Miami weather. Falls back to generated weather. |
| Monoton, Righteous, Rubik | fonts | OFL 1.1 | Title, headings, text. |

Reviewed: `heroiclabs/nakama-godot` (used), `heroiclabs/fishgame-godot` (peer-relayed, so not suitable
when items must be server-owned), Heroic Labs' Pocketbound sample (match structure).
Godot's own `TileMapLayer` is used for drawing instead of a custom tile renderer.

**Godot MCP / GladeKit MCP** drive an open Godot editor on a desktop. This project was built on a
headless machine, where the Godot command line does the same work (import, run, export). Either MCP can be
added on your own computer by opening `client/project.godot`; nothing in the project depends on it.
