import { readFileSync } from 'node:fs';
import { describe, expect, test } from 'vitest';
import { dedup } from '../src/dedup.js';
import { css, formatPace, longestContinuous, per100, swimMetres } from '../src/metrics.js';
import { Ops } from '../src/ops.js';
import { Store } from '../src/store.js';
import { push } from '../src/sync.js';
import { Clock, stableId } from '../src/time.js';
import { mutation, phoneSeed } from './fixture.js';

const vectors = JSON.parse(readFileSync(new URL('../../shared/vectors/swim.json', import.meta.url), 'utf8'));

// Tuesday 24 November 2026, 10 am in New York.
const clock = new Clock('America/New_York', () => new Date('2026-11-24T15:00:00Z'));

function setup() {
  const store = new Store(':memory:');
  push(store, phoneSeed().mutations);
  return { store, ops: new Ops(store, clock) };
}

describe('swim vectors (shared with ChalkKit)', () => {
  test('CSS', () => {
    for (const c of vectors.css) expect(css(c.t400, c.t200)).toBe(c.expect);
  });
  test('pace per 100 m', () => {
    for (const c of vectors.per100) expect(per100(c.distanceM, c.seconds)).toBe(c.expect);
  });
  test('format', () => {
    for (const c of vectors.format) expect(formatPace(c.seconds)).toBe(c.expect);
  });
  test('metres and longest swim without stopping', () => {
    for (const c of vectors.progress) {
      expect(swimMetres(c.entries)).toBe(c.expectMetres);
      expect(longestContinuous(c.entries)).toBe(c.expectLongest);
    }
  });
});

describe('swims (Phase 10)', () => {
  test('swim blocks keep their set through upsert and the plan, after a lift or in a swim-only session', () => {
    const { ops } = setup();
    const weekId = ops.plan().weeks[0].id;
    ops.upsertSession(weekId, {
      name: 'Legs and the pool', kind: 'lift', intensity: 'hard', estimatedMinutes: 85, dayOffset: null,
      blocks: [
        { type: 'mainLift', exercises: [{ exercise: 'Weighted pull-up', sets: 3, repMin: 5 }] },
        { type: 'swim', swim: { role: 'warmup', distanceM: 200 } },
        { type: 'swim', swim: { role: 'drill', reps: 4, distanceM: 25, restSeconds: 15, drill: 'catch-up' } },
        { type: 'swim', swim: { role: 'main', stroke: 'pull', reps: 6, distanceM: 100, restSeconds: 20, effort: 'steady', gear: ['pullBuoy'] } },
      ],
    });
    ops.upsertSession(weekId, {
      name: 'Long swim', kind: 'swim', intensity: 'easy', estimatedMinutes: 40, dayOffset: null,
      blocks: [{ type: 'swim', swim: { role: 'main', distanceM: 800, effort: 'steady' } }],
    });
    const sessions = ops.plan().weeks[0].sessions;
    const legs = sessions.find((s: { name: string }) => s.name === 'Legs and the pool')!;
    expect(legs.blocks[1].swim).toEqual({ role: 'warmup', stroke: 'free', reps: 1, distanceM: 200, restSeconds: 0, sendOffSeconds: undefined, effort: 'easy', gear: undefined, drill: undefined });
    expect(legs.blocks[2].swim).toMatchObject({ role: 'drill', stroke: 'drill', reps: 4, drill: 'catch-up' });
    expect(legs.blocks[3].swim).toMatchObject({ stroke: 'pull', reps: 6, distanceM: 100, restSeconds: 20, effort: 'steady', gear: ['pullBuoy'] });
    const long = sessions.find((s: { name: string }) => s.name === 'Long swim')!;
    expect(long.kind).toBe('swim');
    expect(long.blocks[0].swim?.distanceM).toBe(800);
  });

  test('a swim block without its set is refused', () => {
    const { ops } = setup();
    const weekId = ops.plan().weeks[0].id;
    expect(() => ops.upsertSession(weekId, { name: 'X', kind: 'swim', intensity: 'easy', estimatedMinutes: 30, dayOffset: null, blocks: [{ type: 'swim' }] })).toThrow();
  });

  test('log_workout records swims, and the summary counts metres and the longest swim', () => {
    const { ops } = setup();
    const log = ops.logWorkout({
      startedAt: '2026-11-23T18:00:00-05:00', minutes: 35, kind: 'swim',
      swims: [{ distanceM: 200 }, { reps: 6, distanceM: 50, rpe: 5 }, { distanceM: 300, seconds: 420 }],
    });
    expect(log.name).toBe('Swim');
    expect(log.swims).toEqual(['200 free, without stopping', '6 × 50 free, RPE 5', '300 free, 7:00, without stopping']);
    expect(log.swimMetres).toBe(800);
    const summary = ops.swimSummary(2);
    expect(summary.weeks[1]).toMatchObject({ weekStart: '2026-11-23', metres: 800, swims: 1, longestContinuousM: 300 });
    expect(summary.longestContinuousM).toBe(300);
    expect(summary.bestPacePer100).toBe('2:20');
  });

  test('log_workout records a drill and how it felt, and refuses a feel without a drill', () => {
    const { store, ops } = setup();
    const log = ops.logWorkout({
      startedAt: '2026-11-23T18:00:00-05:00', minutes: 30, kind: 'swim',
      swims: [{ reps: 4, distanceM: 25, drill: 'front-scull', feel: 4 }, { distanceM: 200 }],
    });
    expect(log.swims).toEqual(['4 × 25 front scull, felt smooth', '200 free, without stopping']);
    const drill = store.all('swimLogs').find((w) => w.data.drill);
    expect(drill?.data).toMatchObject({ stroke: 'drill', drill: 'front-scull', feel: 4, continuous: false });
    expect(() => ops.logWorkout({ startedAt: '2026-11-24T18:00:00-05:00', minutes: 20, kind: 'swim', swims: [{ distanceM: 100, feel: 3 }] })).toThrow(/feel/);
    expect(() => ops.logWorkout({ startedAt: '2026-11-24T18:00:00-05:00', minutes: 20, kind: 'swim', swims: [{ distanceM: 100, drill: 'butterfly' }] })).toThrow(/Unknown drill/);
    expect(store.all('workoutLogs')).toHaveLength(1);
  });

  test('CSS comes from a 400 and a 200 logged against test blocks on one day', () => {
    const { store, ops } = setup();
    const weekId = ops.plan().weeks[0].id;
    ops.upsertSession(weekId, {
      name: 'Tests', kind: 'swim', intensity: 'hard', estimatedMinutes: 40, dayOffset: null,
      blocks: [
        { type: 'swim', swim: { role: 'test', distanceM: 400, effort: 'test' } },
        { type: 'swim', swim: { role: 'test', distanceM: 200, effort: 'test' } },
        { type: 'swim', swim: { role: 'test', distanceM: 100, effort: 'test' } },
      ],
    });
    const blocks = store.all('plannedBlocks').filter((b) => b.data.swimRole === 'test').sort((a, b) => a.data.order - b.data.order);
    const at = '2026-11-24T00:30:00Z';
    push(store, [
      mutation('workoutLogs', 'SWIM-1', { kind: 'swim', name: 'Tests', startedAt: '2026-11-24T00:00:00Z', endedAt: '2026-11-24T00:40:00Z', isMinimum: false, notes: '' }, at),
      ...[[400, 520], [200, 240], [100, 118]].map(([d, s], i) => mutation('swimLogs', `SWIM-1-${i}`, {
        workoutLogId: 'SWIM-1', plannedBlockId: blocks[i].id, order: i, stroke: 'free', reps: 1, distanceM: d, seconds: s,
        continuous: true, note: '', loggedAt: `2026-11-24T00:${10 + i * 10}:00Z`,
      }, at)),
    ]);
    const summary = ops.swimSummary(1);
    expect(summary.cssTests).toEqual([{ date: '2026-11-23', t400: '8:40', t200: '4:00', cssPer100: '2:20', valid: true }]);
    expect(summary.hundredTests).toEqual([{ date: '2026-11-23', time: '1:58' }]);
  });

  test('the pool after a lift, logged as one workout, links both the strength and the swim activity to it', () => {
    const { store } = setup();
    const at = '2026-11-24T02:00:00Z';
    push(store, [
      mutation('workoutLogs', 'LOG-1', { kind: 'lift', startedAt: '2026-11-23T23:00:00Z', endedAt: '2026-11-24T00:40:00Z', isMinimum: false, notes: '' }, at),
      mutation('swimLogs', 'SW-1', { workoutLogId: 'LOG-1', plannedBlockId: null, order: 0, stroke: 'free', reps: 1, distanceM: 800, continuous: true, note: '', loggedAt: '2026-11-24T00:30:00Z' }, at),
    ]);
    const put = (source: string, id: string, sport: string, startAt: string, minutes: number, bundle: string | null) =>
      store.put('activitySources', stableId(`source|${source}|${id}`), {
        source, externalId: id, sport, startAt, endAt: new Date(Date.parse(startAt) + minutes * 60_000).toISOString(),
        movingSeconds: minutes * 60, healthSourceBundleId: bundle, activityId: null,
      }, { actor: 'import' });
    put('whoop', 'w-lift', 'strength', '2026-11-23T23:02:00Z', 60, null);
    put('health', 'g-swim', 'swim', '2026-11-24T00:05:00Z', 32, 'com.garmin.connect.mobile');
    dedup(store);
    const acts = store.all('activities');
    expect(acts.find((a) => a.data.sport === 'strength')!.data.workoutLogId).toBe('LOG-1');
    expect(acts.find((a) => a.data.sport === 'swim')!.data.workoutLogId).toBe('LOG-1');
  });

  test('a log without swims still takes only one activity', () => {
    const { store } = setup();
    const at = '2026-11-24T02:00:00Z';
    push(store, [mutation('workoutLogs', 'LOG-2', { kind: 'lift', startedAt: '2026-11-23T23:00:00Z', endedAt: '2026-11-24T00:40:00Z', isMinimum: false, notes: '' }, at)]);
    const put = (source: string, id: string, sport: string, startAt: string, minutes: number) =>
      store.put('activitySources', stableId(`source|${source}|${id}`), {
        source, externalId: id, sport, startAt, endAt: new Date(Date.parse(startAt) + minutes * 60_000).toISOString(),
        movingSeconds: minutes * 60, healthSourceBundleId: null, activityId: null,
      }, { actor: 'import' });
    put('whoop', 'w-lift', 'strength', '2026-11-23T23:02:00Z', 60);
    put('strava', 's-swim', 'swim', '2026-11-24T00:05:00Z', 32);
    dedup(store);
    const acts = store.all('activities');
    expect(acts.find((a) => a.data.sport === 'strength')!.data.workoutLogId).toBe('LOG-2');
    expect(acts.find((a) => a.data.sport === 'swim')!.data.workoutLogId).toBeNull();
  });
});
