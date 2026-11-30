import { stravaSport } from '../sports.js';
import { form, requestJSON, round, type ProviderApi, type SourceWorkout, type Tokens } from './types.js';

/**
 * Strava API v3: the athlete's activities, read only. Refresh tokens rotate; the newest
 * one is always kept.
 */

const AUTH = 'https://www.strava.com/oauth/authorize';
const TOKEN = 'https://www.strava.com/oauth/token';
const API = 'https://www.strava.com/api/v3';

const tokens = (body: any, previous?: Tokens): Tokens => ({
  accessToken: body.access_token,
  refreshToken: body.refresh_token ?? previous?.refreshToken ?? '',
  expiresAt: Number(body.expires_at ?? 0) * 1000 || Date.now() + Number(body.expires_in ?? 21600) * 1000,
});

export const strava: ProviderApi = {
  scopes: 'read,activity:read_all',

  authorizeUrl(config, redirectUri, state) {
    const url = new URL(AUTH);
    url.searchParams.set('client_id', config.clientId);
    url.searchParams.set('response_type', 'code');
    url.searchParams.set('redirect_uri', redirectUri);
    url.searchParams.set('approval_prompt', 'auto');
    url.searchParams.set('scope', this.scopes);
    url.searchParams.set('state', state);
    return url.toString();
  },

  async exchange(config, code, _redirectUri, fetchFn) {
    const body = await requestJSON(fetchFn, TOKEN, form({
      client_id: config.clientId, client_secret: config.clientSecret, code, grant_type: 'authorization_code',
    }));
    const a = body.athlete;
    return { tokens: tokens(body), athlete: a ? [a.firstname, a.lastname].filter(Boolean).join(' ') || String(a.id) : null };
  },

  async refresh(config, previous, fetchFn) {
    const body = await requestJSON(fetchFn, TOKEN, form({
      client_id: config.clientId, client_secret: config.clientSecret, grant_type: 'refresh_token', refresh_token: previous.refreshToken,
    }));
    return tokens(body, previous);
  },

  async fetchSince(token, since, until, _clock, fetchFn) {
    const workouts: SourceWorkout[] = [];
    for (let page = 1; page <= 20; page++) {
      const url = new URL(`${API}/athlete/activities`);
      url.searchParams.set('after', String(Math.floor(since.getTime() / 1000)));
      url.searchParams.set('before', String(Math.floor(until.getTime() / 1000)));
      url.searchParams.set('per_page', '100');
      url.searchParams.set('page', String(page));
      const list = await requestJSON(fetchFn, url.toString(), { headers: { Authorization: `Bearer ${token}` } });
      if (!Array.isArray(list) || !list.length) break;
      for (const a of list) {
        const w = mapActivity(a);
        if (w) workouts.push(w);
      }
      if (list.length < 100) break;
    }
    return { workouts, recovery: [] };
  },
};

export function mapActivity(a: any): SourceWorkout | null {
  if (a?.id == null || !a.start_date) return null;
  const start = Date.parse(a.start_date);
  const elapsed = Number(a.elapsed_time ?? a.moving_time ?? 0);
  return {
    externalId: String(a.id),
    sport: stravaSport(a.sport_type ?? a.type),
    name: a.name ?? null,
    startAt: new Date(start).toISOString(),
    endAt: new Date(start + elapsed * 1000).toISOString(),
    movingSeconds: Number(a.moving_time ?? elapsed),
    distanceM: a.distance ? round(a.distance, 0) : null,
    elevationM: a.total_elevation_gain != null ? round(a.total_elevation_gain, 0) : null,
    avgHR: a.has_heartrate && a.average_heartrate ? round(a.average_heartrate, 0) : null,
    maxHR: a.has_heartrate && a.max_heartrate ? round(a.max_heartrate, 0) : null,
    hrZoneSeconds: null,
    strain: null,
    calories: a.calories ? Math.round(a.calories) : a.kilojoules ? Math.round(a.kilojoules) : null, // a ride's work in kJ is close to the kcal burned,
  };
}
