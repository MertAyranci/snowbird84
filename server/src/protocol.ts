// Op codes shared with client/scripts/net.gd. Keep both files in step.
export const C = { MOVE: 1, PUNCH: 2, USE: 3, CHAT: 4, ACT: 5 } as const;
export const S = { SNAP: 20, TILES: 21, JOIN: 22, LEAVE: 23, CHAT: 24, SELF: 25, FX: 26, DROPS: 27, UI: 28, TOAST: 29, WORLD: 30, CORRECT: 31, GO: 32, LOOK: 33, ENV: 34 } as const;
export const TILE = 32, TICK = 10, PW = 20, PH = 40;
