import type { Clock } from '../time.js';

export const PROVIDERS = ['whoop', 'strava'] as const;
export type Provider = (typeof PROVIDERS)[number];
export const isProvider = (s: string): s is Provider => (PROVIDERS as readonly string[]).includes(s);

export interface ProviderConfig {
  clientId: string;
  clientSecret: string;
}

export interface Tokens {
  accessToken: string;
  refreshToken: string;
  /** Milliseconds since the epoch. */
  expiresAt: number;
}

export type Fetch = typeof fetch;

/** A workout as one source saw it, before deduplication. Field names match `activitySources`. */
export interface SourceWorkout {
  externalId: string;
  sport: string;
  name?: string | null;
  startAt: string;
  endAt: string;
  movingSeconds: number;
  distanceM?: number | null;
  elevationM?: number | null;
  avgHR?: number | null;
  maxHR?: number | null;
  /** Seconds in heart-rate zones 0 to 5 (Whoop's zones, by share of max heart rate). */
  hrZoneSeconds?: number[] | null;
  strain?: number | null;
  calories?: number | null;
}

export interface DayRecovery {
  /** Local day, YYYY-MM-DD. */
  day: string;
  score: number;
  hrvMs: number | null;
  restingHR: number | null;
  sleepSeconds: number | null;
  sleepPerformance: number | null;
  priorDayStrain: number | null;
}

export interface Imported {
  workouts: SourceWorkout[];
  recovery: DayRecovery[];
}

export interface ProviderApi {
  readonly scopes: string;
  authorizeUrl(config: ProviderConfig, redirectUri: string, state: string): string;
  exchange(config: ProviderConfig, code: string, redirectUri: string, fetch: Fetch): Promise<{ tokens: Tokens; athlete: string | null }>;
  refresh(config: ProviderConfig, tokens: Tokens, fetch: Fetch): Promise<Tokens>;
  fetchSince(token: string, since: Date, until: Date, clock: Clock, fetch: Fetch): Promise<Imported>;
}

/** The provider said the sign-in is no longer good. Reconnecting fixes it. */
export class NeedsReconnect extends Error {}

export async function requestJSON(fetchFn: Fetch, url: string, init: RequestInit = {}): Promise<any> {
  const res = await fetchFn(url, { ...init, headers: { Accept: 'application/json', ...(init.headers ?? {}) } });
  if (res.status === 401 || res.status === 403) throw new NeedsReconnect(`${new URL(url).host} answered ${res.status}.`);
  if (!res.ok) {
    const body = await res.text().catch(() => '');
    throw new Error(`${new URL(url).host} answered ${res.status}${body ? `: ${body.slice(0, 200)}` : ''}`);
  }
  return res.json();
}

export function form(values: Record<string, string>): RequestInit {
  return {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams(values).toString(),
  };
}

export const round = (n: number | null | undefined, places = 1): number | null =>
  n == null || !Number.isFinite(n) ? null : Math.round(n * 10 ** places) / 10 ** places;
