import { describe, expect, test } from 'vitest';
import { dedup, sameActivity } from '../src/dedup.js';
import { Integrations } from '../src/integrations/index.js';
import { mapActivity } from '../src/integrations/strava.js';
import { mapRecovery, mapWorkout } from '../src/integrations/whoop.js';
import { Ops } from '../src/ops.js';
import { Store } from '../src/store.js';
import { push } from '../src/sync.js';
import { Clock, stableId } from '../src/time.js';
import { mutation, phoneSeed } from './fixture.js';

// Tuesday 24 November 2026, 10 am in New York.
const NOW = new Date('2026-11-24T15:00:00Z');
const clock = new Clock('America/New_York', () => NOW);

const source = (source: string, externalId: string, sport: string, startAt: string, minutes: number, extra: Record<string, unknown> = {}) => ({
  source, externalId, sport, startAt, endAt: new Date(Date.parse(startAt) + minutes * 60_000).toISOString(), movingSeconds: minutes * 60,
  healthSourceBundleId: null, activityId: null, ...extra,
});

function put(store: Store, data: ReturnType<typeof source>) {
  store.put('activitySources', stableId(`source|${data.source}|${data.externalId}`), data, { actor: 'import' });
}

describe('deduplication', () => {
  test('a run on Strava, the watch in Health and Whoop is one activity, with each field from its best source', () => {
    const store = new Store(':memory:');
    put(store, source('strava', 's1', 'run', '2026-11-22T14:00:00Z', 40, { name: 'Sunday run', distanceM: 8000, elevationM: 60, avgHR: 150, maxHR: 181 }));
    put(store, source('health', 'h1', 'run', '2026-11-22T13:59:30Z', 41, { healthSourceBundleId: 'com.garmin.connect.mobile', distanceM: 7950, avgHR: 151, maxHR: 182 }));
    put(store, source('whoop', 'w1', 'other', '2026-11-22T14:02:00Z', 37, { avgHR: 149, maxHR: 179, hrZoneSeconds: [60, 300, 600, 900, 300, 60], strain: 11.2, calories: 520 }));
    expect(dedup(store).created).toBe(1);
    const [a] = store.all('activities');
    expect(a.data).toMatchObject({
      sport: 'run', name: 'Sunday run', distanceM: 8000, elevationM: 60, avgHR: 149, maxHR: 179, hrZoneSeconds: [60, 300, 600, 900, 300, 60], strain: 11.2, calories: 520,
      startAt: '2026-11-22T13:59:30Z', movingSeconds: 41 * 60, sources: ['health', 'strava', 'whoop'],
    });
    expect(store.all('activitySources').every((s) => s.data.activityId === a.id)).toBe(true);
  });

  test('Garmin and the Whoop app each saving one session to Health make one activity', () => {
    const store = new Store(':memory:');
    put(store, source('health', 'g1', 'strength', '2026-11-04T15:00:00Z', 28, { healthSourceBundleId: 'com.garmin.connect.mobile', avgHR: 99 }));
    put(store, source('health', 'w1', 'strength', '2026-11-04T15:01:00Z', 27, { healthSourceBundleId: 'com.whoop.iphone', avgHR: 99, calories: 113 }));
    put(store, source('health', 'g2', 'strength', '2026-11-04T15:20:00Z', 10, { healthSourceBundleId: 'com.garmin.connect.mobile' }));
    dedup(store);
    const activities = store.all('activities');
    // The second Garmin workout overlaps the first pair but comes from the same app, so it stays apart.
    expect(activities).toHaveLength(2);
    const pair = activities.find((a) => a.data.startAt === '2026-11-04T15:00:00Z')!;
    expect(pair.data).toMatchObject({ movingSeconds: 28 * 60, calories: 113, sources: ['health'] });
    expect(store.get('activitySources', stableId('source|health|w1'))!.data.activityId).toBe(pair.id);
  });

  test('two activities that are one workout merge into the earlier one', () => {
    const store = new Store(':memory:');
    store.put('activities', 'A', { sport: 'strength', startAt: '2026-11-04T15:00:00Z', endAt: '2026-11-04T15:28:00Z', countsTowardConsistency: true }, { actor: 'import' });
    store.put('activities', 'B', { sport: 'strength', startAt: '2026-11-04T15:01:00Z', endAt: '2026-11-04T15:28:00Z', countsTowardConsistency: true }, { actor: 'import' });
    put(store, source('health', 'g1', 'strength', '2026-11-04T15:00:00Z', 28, { healthSourceBundleId: 'com.garmin.connect.mobile', activityId: 'A' }));
    put(store, source('health', 'w1', 'strength', '2026-11-04T15:01:00Z', 27, { healthSourceBundleId: 'com.whoop.iphone', activityId: 'B' }));
    expect(dedup(store)).toMatchObject({ removed: 1 });
    expect(store.all('activities').map((a) => a.id)).toEqual(['A']);
    expect(store.all('activitySources').every((s) => s.data.activityId === 'A')).toBe(true);
  });

  test("Strava's own copy in Health matches even when the times drift", () => {
    const strava = source('strava', 's1', 'ride', '2026-11-22T14:00:00Z', 90);
    const copy = source('health', 'h1', 'cardio', '2026-11-22T14:08:00Z', 30, { healthSourceBundleId: 'com.strava.stravaride' });
    expect(sameActivity(strava, copy)).toBe(true);
    expect(sameActivity(strava, { ...copy, healthSourceBundleId: 'com.garmin.connect.mobile' })).toBe(false);
  });

  test('different sports at the same time stay apart; the same sport later in the day is its own activity', () => {
    const store = new Store(':memory:');
    put(store, source('strava', 's1', 'snowboard', '2026-11-22T15:00:00Z', 180));
    put(store, source('whoop', 'w1', 'strength', '2026-11-22T15:10:00Z', 60));
    put(store, source('whoop', 'w2', 'snowboard', '2026-11-22T21:00:00Z', 60));
    dedup(store);
    expect(store.all('activities')).toHaveLength(3);
  });

  test('ids stay put when a new source joins, and an activity with no sources goes', () => {
    const store = new Store(':memory:');
    put(store, source('strava', 's1', 'run', '2026-11-22T14:00:00Z', 40));
    dedup(store);
    const id = store.all('activities')[0].id;
    put(store, source('whoop', 'w1', 'run', '2026-11-22T14:01:00Z', 39, { strain: 9 }));
    expect(dedup(store)).toMatchObject({ created: 0, updated: 1 });
    expect(store.all('activities').map((a) => a.id)).toEqual([id]);
    expect(dedup(store)).toMatchObject({ created: 0, updated: 0, removed: 0 });
    for (const s of store.all('activitySources')) store.remove('activitySources', s.id, 'app');
    expect(dedup(store).removed).toBe(1);
    expect(store.all('activities')).toHaveLength(0);
  });

  test('an activity overlapping a workout logged in Chalk links to it and does not count again', () => {
    const store = new Store(':memory:');
    const seed = phoneSeed();
    push(store, seed.mutations);
    push(store, [mutation('workoutLogs', 'LOG-1', { kind: 'climb', startedAt: '2026-11-24T00:00:00Z', endedAt: '2026-11-24T01:40:00Z', isMinimum: false, notes: '' }, '2026-11-24T02:00:00Z')]);
    put(store, source('whoop', 'w1', 'climb', '2026-11-24T00:05:00Z', 95, { strain: 12 }));
    put(store, source('strava', 's9', 'run', '2026-11-22T14:00:00Z', 45));
    dedup(store);
    const ops = new Ops(store, clock);
    const climb = store.all('activities').find((a) => a.data.sport === 'climb')!;
    expect(climb.data.workoutLogId).toBe('LOG-1');
    const week = ops.weekScoreFor(clock.weekStart());
    expect(week.imported).toBe(0);
    const last = ops.weekScoreFor(clock.weekStart().minus({ weeks: 1 }));
    expect(last).toMatchObject({ imported: 1, minutes: 45, trainingDays: 1 });
    expect(ops.dayState(clock.day('2026-11-22'))).toBe('met');
  });
});

describe('sync rules for activities', () => {
  test('the phone may only switch counting on or off, and cannot create activities', () => {
    const store = new Store(':memory:');
    put(store, source('strava', 's1', 'walk', '2026-11-22T14:00:00Z', 20));
    dedup(store);
    const a = store.all('activities')[0];
    const [r] = push(store, [mutation('activities', a.id, { ...a.data, sport: 'run', countsTowardConsistency: false }, '2026-11-24T10:00:00Z', a.rev)]);
    expect(r.status).toBe('merged');
    expect(store.get('activities', a.id)!.data).toMatchObject({ sport: 'walk', countsTowardConsistency: false });
    expect(dedup(store).updated).toBe(0);
    expect(push(store, [mutation('activities', 'NEW', { sport: 'run' }, '2026-11-24T10:00:00Z')])[0].status).toBe('rejected');
  });

  test("a Health source from the phone keeps the activity the server grouped it into", () => {
    const store = new Store(':memory:');
    const h = source('health', 'h1', 'run', '2026-11-22T14:00:00Z', 30, { healthSourceBundleId: 'com.apple.health' });
    push(store, [mutation('activitySources', 'H1', h, '2026-11-22T15:00:00Z')]);
    dedup(store);
    const grouped = store.get('activitySources', 'H1')!.data.activityId;
    expect(grouped).toBeTruthy();
    push(store, [mutation('activitySources', 'H1', { ...h, movingSeconds: 1700 }, '2026-11-22T16:00:00Z')]);
    expect(store.get('activitySources', 'H1')!.data).toMatchObject({ activityId: grouped, movingSeconds: 1700 });
  });
});

describe('provider mapping', () => {
  test('Whoop recovery lands on the day you woke, with sleep and the strain of the day before', () => {
    const cycles = [
      { id: 1, start: '2026-11-22T12:00:00Z', score_state: 'SCORED', score: { strain: 14.26 } },
      { id: 2, start: '2026-11-23T13:00:00Z', score_state: 'SCORED', score: { strain: 6 } },
    ];
    const sleeps = [{ id: 'sl-2', start: '2026-11-23T06:00:00Z', end: '2026-11-23T13:00:00Z', score_state: 'SCORED',
      score: { sleep_performance_percentage: 81, stage_summary: { total_in_bed_time_milli: 25_200_000, total_awake_time_milli: 1_800_000 } } }];
    const recoveries = [
      { cycle_id: 2, sleep_id: 'sl-2', score_state: 'SCORED', score: { recovery_score: 58.4, hrv_rmssd_milli: 61.234, resting_heart_rate: 54 } },
      { cycle_id: 3, sleep_id: 'x', score_state: 'PENDING_SCORE' },
    ];
    expect(mapRecovery(cycles, recoveries, sleeps, clock)).toEqual([
      { day: '2026-11-23', score: 58, hrvMs: 61.2, restingHR: 54, sleepSeconds: 23_400, sleepPerformance: 81, priorDayStrain: 14.3 },
    ]);
  });

  test('Strava activities map sport, times and distance', () => {
    expect(mapActivity({ id: 99, name: 'Laps', sport_type: 'Snowboard', start_date: '2026-11-22T15:00:00Z', elapsed_time: 7200, moving_time: 5400, distance: 20123.4, total_elevation_gain: 0, has_heartrate: false }))
      .toMatchObject({ externalId: '99', sport: 'snowboard', endAt: '2026-11-22T17:00:00.000Z', movingSeconds: 5400, distanceM: 20123, avgHR: null, maxHR: null });
    expect(mapActivity({ id: 100, sport_type: 'Run', start_date: '2026-11-22T15:00:00Z', elapsed_time: 1800, has_heartrate: true, average_heartrate: 151.6, max_heartrate: 177.2 }))
      .toMatchObject({ avgHR: 152, maxHR: 177, hrZoneSeconds: null });
  });

  test('Whoop workouts carry max heart rate and the six zone times in seconds', () => {
    const w = mapWorkout({ id: 'w-1', sport_name: 'running', start: '2026-11-22T14:00:00Z', end: '2026-11-22T14:40:00Z', score_state: 'SCORED',
      score: { strain: 11.24, average_heart_rate: 149, max_heart_rate: 179, kilojoule: 2176,
        zone_durations: { zone_zero_milli: 60_400, zone_one_milli: 300_000, zone_two_milli: 600_000, zone_three_milli: 900_000, zone_four_milli: 280_000, zone_five_milli: 0 } } });
    expect(w).toMatchObject({ avgHR: 149, maxHR: 179, hrZoneSeconds: [60, 300, 600, 900, 280, 0], strain: 11.2, calories: 520 });
    expect(mapWorkout({ id: 'w-2', sport_name: 'running', start: '2026-11-22T14:00:00Z', end: '2026-11-22T14:40:00Z', score_state: 'PENDING_SCORE' }))
      .toMatchObject({ maxHR: null, hrZoneSeconds: null });
  });
});

describe('connecting and importing', () => {
  const KEY = Buffer.alloc(32, 7).toString('base64');

  function fakeProviders() {
    const calls: string[] = [];
    let refreshes = 0;
    const json = (body: unknown) => new Response(JSON.stringify(body), { status: 200, headers: { 'content-type': 'application/json' } });
    const fetchFn = (async (input: string | URL | Request, init?: RequestInit) => {
      const url = new URL(String(input));
      calls.push(`${init?.method ?? 'GET'} ${url.host}${url.pathname}`);
      if (url.pathname === '/oauth/token') {
        const body = new URLSearchParams(String(init?.body));
        if (body.get('grant_type') === 'refresh_token') refreshes++;
        return json({ access_token: `strava-access-${refreshes}`, refresh_token: `strava-refresh-${refreshes}`, expires_at: Math.floor(NOW.getTime() / 1000) + (refreshes ? 21600 : 60), athlete: { id: 1, firstname: 'Connor' } });
      }
      if (url.pathname === '/api/v3/athlete/activities') {
        return json(url.searchParams.get('page') === '1'
          ? [{ id: 5, name: 'Morning ride', sport_type: 'Ride', start_date: '2026-11-21T14:00:00Z', elapsed_time: 3600, moving_time: 3300, distance: 30000 }]
          : []);
      }
      return new Response('nope', { status: 404 });
    }) as typeof fetch;
    return { fetchFn, calls, refreshes: () => refreshes };
  }

  test('a one-time link, the callback, an import, and a quiet second import', async () => {
    const store = new Store(':memory:');
    const fake = fakeProviders();
    const integrations = new Integrations(store, clock, {
      baseUrl: 'https://chalk.example.ts.net:8443', key: KEY, fetch: fake.fetchFn, now: () => NOW,
      strava: { clientId: '123', clientSecret: 'secret' },
    });
    expect(integrations.status().find((s) => s.provider === 'whoop')).toMatchObject({ configured: false, connected: false });
    expect(() => integrations.link('whoop')).toThrow(/not set up/);

    const link = new URL(integrations.link('strava'));
    expect(link.host).toBe('www.strava.com');
    expect(link.searchParams.get('redirect_uri')).toBe('https://chalk.example.ts.net:8443/integrations/strava/callback');
    const state = link.searchParams.get('state')!;

    expect((await integrations.callback('strava', { code: 'c', state: 'forged' })).ok).toBe(false);
    expect((await integrations.callback('strava', { code: 'c', state, scope: 'read,activity:read_all' })).ok).toBe(true);
    expect((await integrations.callback('strava', { code: 'c', state })).ok).toBe(false);

    const row = store.db.prepare('SELECT tokens FROM integrations').get() as { tokens: string };
    expect(row.tokens).not.toContain('strava-access');

    const [result] = await integrations.pollAll();
    expect(result).toMatchObject({ provider: 'strava', workouts: 1 });
    expect(fake.refreshes()).toBe(1);
    expect(store.all('activities')[0].data).toMatchObject({ sport: 'ride', name: 'Morning ride', distanceM: 30000 });

    const rev = store.latestRev;
    await integrations.pollAll();
    expect(store.latestRev).toBe(rev);
    expect(fake.refreshes()).toBe(1);
    expect(integrations.status().find((s) => s.provider === 'strava')).toMatchObject({ connected: true, athlete: 'Connor', lastError: null });
  });

  test('a provider that refuses the token asks to be connected again', async () => {
    const store = new Store(':memory:');
    let first = true;
    const fetchFn = (async (input: string | URL | Request) => {
      const url = new URL(String(input));
      if (url.pathname === '/oauth/oauth2/token' && first) {
        first = false;
        return new Response(JSON.stringify({ access_token: 'a', refresh_token: 'r', expires_in: 3600 }), { status: 200 });
      }
      return new Response('', { status: 401 });
    }) as typeof fetch;
    const integrations = new Integrations(store, clock, { baseUrl: 'https://x', key: KEY, fetch: fetchFn, now: () => NOW, whoop: { clientId: 'w', clientSecret: 's' } });
    const state = new URL(integrations.link('whoop')).searchParams.get('state')!;
    expect((await integrations.callback('whoop', { code: 'c', state })).ok).toBe(true);
    const [r] = await integrations.pollAll();
    expect(r.error).toBe('Whoop needs to be connected again.');
  });
});
