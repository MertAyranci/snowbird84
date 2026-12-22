# Technical risks

| Risk | Mitigation |
| --- | --- |
| Free hosting sleeps after 15 idle minutes | The client retries and shows a waking message. A paid plan removes it. |
| Free Render database expires after 30 days | Upgrade it, or point `DATABASE_URL` at another PostgreSQL. Back up with `pg_dump`. |
| Item duplication | One writer per player, versioned atomic saves, tests for trades and world changes. |
| Speed or teleport cheats | Server speed and collision checks. |
| JavaScript match cost with many players | State kept in memory, 40 players per world. Move hot code to a Go module if needed. |
| Web download size | Precompressed build, no threads, generated art. |
| Browser audio needs a click | Music starts after the first input. |
| Moderation | Reports are stored; chat is rate limited. A real public launch needs moderators and a chat filter. |
| Dice | Play money only. Nothing can be bought with or cashed out to real money, and that must not change. |
