import { gameDay, noise } from './content';
export interface Env { rain: number; cloud: number; wind: number; temp: number; live: boolean; }
// Live Miami weather from Open-Meteo, shared by all worlds for 20 minutes, with a generated fallback.
export function weather(nk: nkruntime.Nakama, now: number): Env {
  const c = nk.localcacheGet('weather'); if (c) return JSON.parse(c);
  const n = noise('w' + Math.floor(now / 1200000));
  let e: Env = { rain: n > 0.82 ? 1 : 0, cloud: n, wind: 5 + n * 20, temp: 24 + Math.round(noise('t' + gameDay(now)) * 8), live: false };
  try {
    const r = nk.httpRequest('https://api.open-meteo.com/v1/forecast?latitude=25.77&longitude=-80.19&current=temperature_2m,precipitation,cloud_cover,wind_speed_10m', 'get', {}, undefined, 1500);
    if (r.code === 200) { const q = JSON.parse(r.body).current; e = { rain: q.precipitation > 0 ? Math.min(3, 1 + q.precipitation) : 0, cloud: q.cloud_cover / 100, wind: q.wind_speed_10m, temp: Math.round(q.temperature_2m), live: true }; }
  } catch (_) { /* offline: keep the fallback */ }
  nk.localcachePut('weather', JSON.stringify(e), 1200);
  return e;
}
