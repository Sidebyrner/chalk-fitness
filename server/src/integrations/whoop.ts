import { whoopSport } from '../sports.js';
import type { Clock } from '../time.js';
import { form, requestJSON, round, type DayRecovery, type Fetch, type ProviderApi, type SourceWorkout, type Tokens } from './types.js';

/**
 * Whoop Developer API v2. Recovery becomes a `recoverySnapshots` record per day (source
 * whoop); workouts become activity sources. v1 paths are gone and never tried.
 * Chalk has its own Whoop app registration, separate from Nocturne's, so the two never
 * rotate each other's refresh tokens.
 */

const AUTH = 'https://api.prod.whoop.com/oauth/oauth2/auth';
const TOKEN = 'https://api.prod.whoop.com/oauth/oauth2/token';
const API = 'https://api.prod.whoop.com/developer';

function tokens(body: any, previous?: Tokens): Tokens {
  return {
    accessToken: body.access_token,
    refreshToken: body.refresh_token ?? previous?.refreshToken ?? '',
    expiresAt: Date.now() + Number(body.expires_in ?? 3600) * 1000,
  };
}

async function collection(fetchFn: Fetch, token: string, path: string, since: Date, until: Date): Promise<any[]> {
  const out: any[] = [];
  let next: string | undefined;
  for (let page = 0; page < 40; page++) {
    const url = new URL(API + path);
    url.searchParams.set('start', since.toISOString());
    url.searchParams.set('end', until.toISOString());
    url.searchParams.set('limit', '25');
    if (next) url.searchParams.set('nextToken', next);
    const body = await requestJSON(fetchFn, url.toString(), { headers: { Authorization: `Bearer ${token}` } });
    out.push(...(body.records ?? []));
    next = body.next_token ?? undefined;
    if (!next) break;
  }
  return out;
}

const scored = (r: any) => r?.score_state === 'SCORED' && r.score;

export const whoop: ProviderApi = {
  scopes: 'offline read:recovery read:sleep read:workout read:cycles',

  authorizeUrl(config, redirectUri, state) {
    const url = new URL(AUTH);
    url.searchParams.set('response_type', 'code');
    url.searchParams.set('client_id', config.clientId);
    url.searchParams.set('redirect_uri', redirectUri);
    url.searchParams.set('scope', this.scopes);
    url.searchParams.set('state', state);
    return url.toString();
  },

  async exchange(config, code, redirectUri, fetchFn) {
    const body = await requestJSON(fetchFn, TOKEN, form({
      grant_type: 'authorization_code', code, redirect_uri: redirectUri, client_id: config.clientId, client_secret: config.clientSecret,
    }));
    return { tokens: tokens(body), athlete: null };
  },

  async refresh(config, previous, fetchFn) {
    const body = await requestJSON(fetchFn, TOKEN, form({
      grant_type: 'refresh_token', refresh_token: previous.refreshToken, client_id: config.clientId, client_secret: config.clientSecret, scope: 'offline',
    }));
    return tokens(body, previous);
  },

  async fetchSince(token, since, until, clock, fetchFn) {
    const [cycles, recoveries, sleeps, workouts] = await Promise.all([
      collection(fetchFn, token, '/v2/cycle', since, until),
      collection(fetchFn, token, '/v2/recovery', since, until),
      collection(fetchFn, token, '/v2/activity/sleep', since, until),
      collection(fetchFn, token, '/v2/activity/workout', since, until),
    ]);
    return { recovery: mapRecovery(cycles, recoveries, sleeps, clock), workouts: workouts.map(mapWorkout).filter((w): w is SourceWorkout => !!w) };
  },
};

/**
 * A recovery belongs to the day you wake up: the local date the sleep ended, or the
 * cycle's start when the sleep is missing. Prior-day strain is the cycle before.
 */
export function mapRecovery(cycles: any[], recoveries: any[], sleeps: any[], clock: Clock): DayRecovery[] {
  const sortedCycles = [...cycles].sort((a, b) => Date.parse(a.start) - Date.parse(b.start));
  const sleepById = new Map(sleeps.map((s) => [String(s.id), s]));
  const byDay = new Map<string, DayRecovery>();
  for (const r of recoveries) {
    if (!scored(r) || r.score.recovery_score == null) continue;
    const sleep = r.sleep_id != null ? sleepById.get(String(r.sleep_id)) : undefined;
    const cycleIndex = sortedCycles.findIndex((c) => String(c.id) === String(r.cycle_id));
    const cycle = cycleIndex >= 0 ? sortedCycles[cycleIndex] : undefined;
    const woke = sleep?.end ?? cycle?.start ?? r.created_at;
    if (!woke) continue;
    const day = clock.dayKey(clock.instant(woke));
    const stages = scored(sleep) ? sleep.score.stage_summary : null;
    const asleep = stages ? (stages.total_in_bed_time_milli ?? 0) - (stages.total_awake_time_milli ?? 0) : null;
    const prior = cycleIndex > 0 ? sortedCycles[cycleIndex - 1] : undefined;
    byDay.set(day, {
      day,
      score: Math.round(r.score.recovery_score),
      hrvMs: round(r.score.hrv_rmssd_milli),
      restingHR: round(r.score.resting_heart_rate, 0),
      sleepSeconds: asleep != null && asleep > 0 ? Math.round(asleep / 1000) : null,
      sleepPerformance: scored(sleep) ? round(sleep.score.sleep_performance_percentage, 0) : null,
      priorDayStrain: scored(prior) ? round(prior.score.strain) : null,
    });
  }
  return [...byDay.values()];
}

const ZONE_KEYS = ['zone_zero_milli', 'zone_one_milli', 'zone_two_milli', 'zone_three_milli', 'zone_four_milli', 'zone_five_milli'];

/** Whoop's six zone durations as whole seconds, or null when it sent none. */
function zones(z: any): number[] | null {
  if (!z || !ZONE_KEYS.some((k) => z[k] != null)) return null;
  return ZONE_KEYS.map((k) => Math.round(Number(z[k] ?? 0) / 1000));
}

export function mapWorkout(w: any): SourceWorkout | null {
  if (!w?.id || !w.start || !w.end) return null;
  const s = scored(w) ? w.score : {};
  return {
    externalId: String(w.id),
    sport: whoopSport(w.sport_name),
    name: null,
    startAt: new Date(w.start).toISOString(),
    endAt: new Date(w.end).toISOString(),
    movingSeconds: Math.round((Date.parse(w.end) - Date.parse(w.start)) / 1000),
    distanceM: round(s.distance_meter, 0),
    elevationM: round(s.altitude_gain_meter, 0),
    avgHR: round(s.average_heart_rate, 0),
    maxHR: round(s.max_heart_rate, 0),
    hrZoneSeconds: zones(s.zone_durations),
    strain: round(s.strain),
    calories: s.kilojoule != null ? Math.round(s.kilojoule / 4.184) : null,
  };
}
