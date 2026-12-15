import { readFileSync } from 'node:fs';
import { describe, expect, test } from 'vitest';
import { credit, estimatedMax, importedSessions, isMilestone, nextMilestone, run, streak, strengthByPattern, targetReached, weekScore } from '../src/metrics.js';
import { Ops } from '../src/ops.js';
import { Store } from '../src/store.js';
import { pull, push } from '../src/sync.js';
import { Clock, scheduledId, stableId } from '../src/time.js';
import { mutation, phoneSeed } from './fixture.js';

const vectors = (name: string) => JSON.parse(readFileSync(new URL(`../../shared/vectors/${name}.json`, import.meta.url), 'utf8'));

// Tuesday 24 November 2026, 10 am in New York.
const clock = new Clock('America/New_York', () => new Date('2026-11-24T15:00:00Z'));

function setup() {
  const store = new Store(':memory:');
  const seed = phoneSeed();
  const results = push(store, seed.mutations);
  expect(results.every((r) => r.status === 'applied')).toBe(true);
  return { store, seed, ops: new Ops(store, clock) };
}

describe('the day ends at 4 am', () => {
  function at(iso: string) {
    const store = new Store(':memory:');
    const seed = phoneSeed();
    push(store, seed.mutations);
    // Monday's Upper pull, never logged.
    push(store, [mutation('scheduledSessions', scheduledId(seed.sessions.upper, '2026-11-23'), {
      plannedSessionId: seed.sessions.upper, date: '2026-11-23T05:00:00Z', status: 'planned', origin: 'plan', startAt: null, endAt: null, plannerEventId: null,
    }, '2026-11-23T12:00:00Z')]);
    return { store, ops: new Ops(store, new Clock('America/New_York', () => new Date(iso))) };
  }
  const log = (id: string, start: string, end: string) =>
    mutation('workoutLogs', id, { kind: 'lift', startedAt: start, endedAt: end, isMinimum: false, notes: '' }, end);

  test('a 1 am workout fills the unanswered day before', () => {
    // Wednesday 25 November, 10:00 in New York. Wednesday has nothing planned, so it rests.
    const { store, ops } = at('2026-11-25T15:00:00Z');
    push(store, [log('TUE', '2026-11-24T23:00:00Z', '2026-11-25T00:30:00Z')]); // Tuesday 18:00
    expect(ops.dayState(ops.trainingDay().minus({ days: 2 }))).toBe('missed');
    expect(ops.currentStreak()).toBe(2);
    push(store, [log('LATE', '2026-11-24T06:00:00Z', '2026-11-24T06:50:00Z')]); // Tuesday 01:00 counts for Monday
    expect(ops.currentStreak()).toBe(3);
  });

  test('before 4 am, yesterday is still today', () => {
    // Tuesday 24 November, 02:00 in New York: the training day is still Monday.
    const { ops } = at('2026-11-24T07:00:00Z');
    expect(ops.trainingDay().toISODate()).toBe('2026-11-23');
    expect(ops.streakRun().lost).toBe(0);
  });
});

describe('shared vectors', () => {
  test('streak', () => {
    for (const v of vectors('consistency').streak) expect(streak(v.states)).toBe(v.expect);
  });

  test('small-hours workouts', () => {
    for (const v of vectors('consistency').credit) expect(credit(v.states, v.late)).toEqual(v.expect);
  });

  test('streak run with a freeze', () => {
    for (const v of vectors('consistency').run) expect(run(v.days)).toEqual(v.expect);
  });

  test('target reached and milestones', () => {
    for (const v of vectors('consistency').targetReached) expect(targetReached(v.target, v.sessionsByDay)).toBe(v.expect);
    for (const v of vectors('consistency').milestones) {
      expect(isMilestone(v.streak)).toBe(v.is);
      expect(nextMilestone(v.streak)).toBe(v.next);
    }
  });

  test('week score', () => {
    for (const v of vectors('consistency').week) {
      const s = weekScore(v.input);
      expect(s.target).toBe(v.expect.target);
      expect(s.adherence).toBeCloseTo(v.expect.adherence);
      expect(s.rawAdherence).toBeCloseTo(v.expect.rawAdherence);
    }
  });

  test('imported sessions', () => {
    for (const v of vectors('consistency').imported) expect(importedSessions(v.items)).toBe(v.expect);
  });

  test('scheduled ids match the app', () => {
    for (const v of vectors('ids').scheduled) expect(scheduledId(v.plannedSessionId, v.day)).toBe(v.expect);
    for (const v of vectors('ids').named) expect(stableId(v.key)).toBe(v.expect);
  });
});

describe('sync', () => {
  test('pull returns everything pushed, in pages', () => {
    const { store, seed } = setup();
    const first = pull(store, 0, 10);
    expect(first.records).toHaveLength(10);
    expect(first.more).toBe(true);
    const rest = pull(store, first.cursor, 1000);
    expect(first.records.length + rest.records.length).toBe(seed.mutations.length);
    expect(rest.more).toBe(false);
  });

  test('a replayed mutation changes nothing', () => {
    const { store, seed } = setup();
    const rev = store.latestRev;
    const again = push(store, [seed.mutations[0]]);
    expect(again[0].status).toBe('duplicate');
    expect(store.latestRev).toBe(rev);
  });

  test('logs: the later write wins, an older one is stale', () => {
    const { store } = setup();
    const logId = 'LOG-1';
    push(store, [mutation('workoutLogs', logId, { name: 'Upper pull', notes: 'new' }, '2026-11-24T18:00:00Z')]);
    const old = push(store, [mutation('workoutLogs', logId, { name: 'Upper pull', notes: 'old' }, '2026-11-24T17:00:00Z')]);
    expect(old[0].status).toBe('stale');
    expect(store.get('workoutLogs', logId)!.data.notes).toBe('new');
  });

  test('plan: the server copy wins when Claude changed it after the phone last looked', () => {
    const { store, seed, ops } = setup();
    const before = store.get('plannedSessions', seed.sessions.lower)!;
    ops.upsertSession(seed.weekId, {
      dayOffset: 3, name: 'Lower body, heavier', kind: 'lift', intensity: 'hard', estimatedMinutes: 60,
      blocks: [{ type: 'mainLift', exercises: [{ exercise: 'Safety-bar squat', sets: 4, repMin: 4, repMax: 6, rpeTarget: 8 }] }],
    }, seed.sessions.lower);
    const result = push(store, [mutation('plannedSessions', seed.sessions.lower, { ...before.data, name: 'Lower body (phone edit)' }, '2026-11-24T19:00:00Z', before.rev)]);
    expect(result[0].status).toBe('conflict');
    expect(result[0].record!.data.name).toBe('Lower body, heavier');
    const losing = store.db.prepare("SELECT losing FROM change_log WHERE note LIKE 'conflict%'").get() as { losing: string };
    expect(JSON.parse(losing.losing).name).toBe('Lower body (phone edit)');
  });

  test('two writers: Claude sets the time, the phone marks it done, both survive', () => {
    const { store, seed, ops } = setup();
    // The phone created Tuesday's entry and synced it.
    const entryId = scheduledId(seed.sessions.climb, '2026-11-24');
    const [created] = push(store, [mutation('scheduledSessions', entryId, {
      plannedSessionId: seed.sessions.climb, date: '2026-11-24T05:00:00Z', status: 'planned', origin: 'plan', startAt: null, endAt: null, plannerEventId: null,
    }, '2026-11-24T12:00:00Z')]);
    const baseRev = created.record!.rev;

    // Claude books it at 6 pm.
    const booked = ops.scheduleSession({ plannedSessionId: seed.sessions.climb, date: '2026-11-24', start: '18:00', plannerEventId: 'evt-1' });
    expect(booked.scheduledSessionId).toBe(entryId);

    // The phone, not having pulled yet, pushes the session as done with its old view.
    const [result] = push(store, [mutation('scheduledSessions', entryId, {
      plannedSessionId: seed.sessions.climb, date: '2026-11-24T05:00:00Z', status: 'done', origin: 'plan', startAt: null, endAt: null, plannerEventId: null,
    }, '2026-11-24T21:00:00Z', baseRev)]);
    expect(result.status).toBe('merged');
    const merged = store.get('scheduledSessions', entryId)!.data;
    expect(merged.status).toBe('done');
    expect(merged.plannerEventId).toBe('evt-1');
    expect(merged.startAt).toBe('2026-11-24T23:00:00Z');
  });

  test('the phone sets a time with nothing newer on the server: the phone\'s time stands', () => {
    const { store, seed } = setup();
    const entryId = scheduledId(seed.sessions.lower, '2026-11-26');
    const [a] = push(store, [mutation('scheduledSessions', entryId, { plannedSessionId: seed.sessions.lower, date: '2026-11-26T05:00:00Z', status: 'planned', startAt: null }, '2026-11-24T12:00:00Z')]);
    const [b] = push(store, [mutation('scheduledSessions', entryId, { plannedSessionId: seed.sessions.lower, date: '2026-11-26T05:00:00Z', status: 'planned', startAt: '2026-11-26T19:00:00Z' }, '2026-11-24T13:00:00Z', a.record!.rev)]);
    expect(b.status).toBe('applied');
    expect(store.get('scheduledSessions', entryId)!.data.startAt).toBe('2026-11-26T19:00:00Z');
  });
});

describe('ops', () => {
  test('today lists template sessions the phone has not scheduled yet', () => {
    const { ops } = setup();
    const today = ops.today();
    expect(today.date).toBe('2026-11-24');
    expect(today.sessions.map((s) => s.name)).toEqual(['Limit climbing']);
    expect(today.sessions[0].scheduledSessionId).toBeNull();
    expect(today.sessions[0].session!.blocks[0].hang!.edgeMm).toBe(20);
  });

  test('scheduling a template session creates the entry with the shared id, once', () => {
    const { ops, seed, store } = setup();
    const r = ops.scheduleSession({ sessionName: 'Lower body', date: '2026-11-26', start: '13:00' });
    expect(r.scheduledSessionId).toBe(scheduledId(seed.sessions.lower, '2026-11-26'));
    expect(r.end).toBe('2026-11-26T13:55:00.000-05:00');
    ops.scheduleSession({ sessionName: 'Lower body', date: '2026-11-26', start: '14:00' });
    expect(store.all('scheduledSessions')).toHaveLength(1);
    const week = ops.week();
    expect(week.days[3].sessions[0].startAt).toBe('2026-11-26T14:00:00.000-05:00');
  });

  test('a moved session does not reappear on its old day', () => {
    const { ops, seed } = setup();
    const r = ops.scheduleSession({ plannedSessionId: seed.sessions.lower, date: '2026-11-26', start: '13:00' });
    ops.moveSession({ scheduledSessionId: r.scheduledSessionId, toDate: '2026-11-28', start: '10:00' });
    const week = ops.week();
    expect(week.days[3].sessions).toHaveLength(0);
    expect(week.days[5].sessions[0].name).toBe('Lower body');
  });

  test('create_plan resolves exercises, deactivates the old plan and refuses unknown names', () => {
    const { ops, seed, store } = setup();
    expect(() =>
      ops.createPlan({ name: 'Bad', startDate: '2026-11-30', weeks: [{ index: 0, sessions: [{ dayOffset: 0, name: 'X', kind: 'lift', intensity: 'hard', estimatedMinutes: 50, blocks: [{ type: 'mainLift', exercises: [{ exercise: 'Bench press', sets: 3, repMin: 5 }] }] }] }] }),
    ).toThrow(/No single exercise/);
    expect(store.all('plans')).toHaveLength(1);

    const plan = ops.createPlan({
      name: 'Strength block', startDate: '2026-12-02', weeks: [
        { index: 0, sessions: [{ dayOffset: 0, name: 'Pull', kind: 'lift', intensity: 'hard', estimatedMinutes: 50, blocks: [{ type: 'mainLift', exercises: [{ exercise: 'weighted pull', sets: 4, repMin: 4, repMax: 6 }] }] }] },
        { index: 1, isDeload: true, sessions: [] },
      ],
    });
    expect(plan.startDate).toBe('2026-11-30');
    expect(store.get('plans', seed.planId)!.data.isActive).toBe(false);
    expect(ops.plan().name).toBe('Strength block');
    expect(plan.weeks[0].sessions[0].blocks[0].exercises[0].exercise).toBe('Weighted pull-up');
  });

  test('a new active plan takes the old plan\'s upcoming entries off, and leaves history alone', () => {
    const { ops, seed, store } = setup();
    const done = ops.scheduleSession({ plannedSessionId: seed.sessions.upper, date: '2026-11-23', start: '14:00' });
    store.patch('scheduledSessions', done.scheduledSessionId, { status: 'done' }, 'app');
    const upcoming = ops.scheduleSession({ plannedSessionId: seed.sessions.lower, date: '2026-11-26', start: '13:00' });
    const plan = ops.createPlan({ name: 'New', startDate: '2026-11-23', weeks: [{ index: 0, sessions: [] }] });
    expect(plan.upcomingEntriesFromOldPlanRemoved).toBe(1);
    expect(store.get('scheduledSessions', upcoming.scheduledSessionId)!.deletedAt).not.toBeNull();
    expect(store.get('scheduledSessions', done.scheduledSessionId)!.deletedAt).toBeNull();
  });

  test('a shoulder-risk exercise needs a substitute', () => {
    const { ops } = setup();
    expect(() => ops.upsertExercise({ name: 'Behind-the-neck press', category: 'lift', shoulderRisk: 'avoid' })).toThrow(/substitute/);
    const ok = ops.upsertExercise({ name: 'Behind-the-neck press', category: 'lift', shoulderRisk: 'avoid', substitutes: ['Landmine press'] });
    expect(ok!.substitutes).toEqual(['Landmine press']);
  });

  test('log_workout links to the day\'s entry and counts toward the week', () => {
    const { ops, seed } = setup();
    ops.scheduleSession({ plannedSessionId: seed.sessions.upper, date: '2026-11-23', start: '14:00' });
    const log = ops.logWorkout({
      startedAt: '2026-11-23T14:05:00-05:00', minutes: 55, plannedSessionId: seed.sessions.upper,
      sets: [{ exercise: 'Weighted pull-up', reps: 6, weightLb: 25, rpe: 7 }], climbs: [],
    });
    expect(log.exercises[0].sets[0]).toBe('6 × 25 lb @7');
    const week = ops.week();
    expect(week.score.done).toBe(1);
    expect(week.score.planned).toBe(3);
    expect(week.days[0].sessions[0].status).toBe('done');
    expect(ops.prs().lifting[0].estimatedOneRepMax).toBe(30);
  });
});

describe('moves (Phase 7)', () => {
  test('an exercise keeps its movement pattern through upsert and the list', () => {
    const { ops } = setup();
    const added = ops.upsertExercise({ name: 'Hip thrust', category: 'lift', pattern: 'hinge', muscleGroups: ['glutes'] });
    expect(added?.pattern).toBe('hinge');
    // Updating without a pattern keeps it.
    expect(ops.upsertExercise({ name: 'Hip thrust', category: 'lift', cue: 'Ribs down.' })?.pattern).toBe('hinge');
    expect(ops.exerciseList().find((e) => e.name === 'Hip thrust')?.pattern).toBe('hinge');
  });

  test('workout changes from the phone sync like logs: last write wins', () => {
    const { store } = setup();
    const item = { workoutLogId: 'LOG-1', kind: 'add', order: 0, exerciseId: 'EX-1', replacesStepId: null, sets: 3, repMin: 8, repMax: 12, rpeTarget: null, restSeconds: 90 };
    expect(push(store, [mutation('workoutLogItems', 'ITEM-1', item, '2026-11-24T15:00:00Z')])[0].status).toBe('applied');
    push(store, [mutation('workoutLogItems', 'ITEM-1', { ...item, sets: 4 }, '2026-11-24T15:05:00Z')]);
    push(store, [mutation('workoutLogItems', 'ITEM-1', { ...item, sets: 2 }, '2026-11-24T15:01:00Z')]);
    expect(store.get('workoutLogItems', 'ITEM-1')?.data.sets).toBe(4);
    expect(pull(store, 0).records.some((r) => r.entity === 'workoutLogItems')).toBe(true);
  });
});

describe('growth (Phase 8)', () => {
  test('strength vectors match the phone', () => {
    const v = vectors('strength');
    for (const c of v.estimatedMax) expect(Math.round(estimatedMax(c.set) * 10) / 10).toBe(c.expect);
    for (const c of v.byPattern) {
      const got = strengthByPattern(c.samples, c.weeks);
      expect(got.map((g) => g.pattern)).toEqual(c.expect.map((e: { pattern: string }) => e.pattern));
      got.forEach((g, i) => {
        expect(g.change4).toBe(c.expect[i].change4);
        expect(g.change8).toBe(c.expect[i].change8);
        expect(g.stalled).toBe(c.expect[i].stalled);
      });
    }
  });

  test('a block sets the phase of each week and shows in the plan', () => {
    const { ops } = setup();
    // Plan starts Monday 23 November; the default block makes this week (the 23rd) week 1, building.
    expect(ops.plan().block.thisWeek).toEqual({ phase: 'build', week: 1, of: 4 });
    const block = ops.setBlock({ phases: ['intensify', 'deload', 'maintain'], blockStart: '2026-11-16', focus: 'Finish preseason' });
    // From 16 November, the week of the 23rd is the second: deload.
    expect(block.thisWeek).toEqual({ phase: 'deload', week: 2, of: 3 });
    expect(block.blockStart).toBe('2026-11-16');
    expect(block.focus).toBe('Finish preseason');
    expect(() => ops.setBlock({ phases: [] })).toThrow();
  });

  test('a template week phase overrides the block', () => {
    const { ops } = setup();
    const planId = ops.plan().id;
    ops.setWeek(planId, { index: 0, phase: 'deload', sessions: [] });
    expect(ops.plan().block.thisWeek.phase).toBe('deload');
  });

  test('set_week keeps saved sessions with no day unless asked', () => {
    const { ops, store } = setup();
    const plan = ops.plan();
    const weekId = plan.weeks[0].id;
    ops.upsertSession(weekId, { name: 'Pull strength', kind: 'lift', intensity: 'hard', estimatedMinutes: 55, dayOffset: null,
      blocks: [{ type: 'mainLift', exercises: [{ exercise: 'Weighted pull-up', sets: 4, repMin: 4, repMax: 6 }] }] });
    ops.setWeek(plan.id, { index: 0, sessions: [] });
    const names = () => store.where('plannedSessions', 'weekId', weekId).filter((s) => !s.deletedAt).map((s) => s.data.name);
    expect(names()).toContain('Pull strength');
    expect(names()).not.toContain('Upper pull');
    ops.setWeek(plan.id, { index: 0, replaceSaved: true, sessions: [] });
    expect(names()).not.toContain('Pull strength');
  });

  test('block review reports strength by movement from logged sets', () => {
    const { ops, store, seed } = setup();
    const pullId = store.all('exercises').find((e) => e.data.name === 'Weighted pull-up')!.id;
    store.patch('exercises', pullId, { pattern: 'verticalPull' }, 'app');
    const log = (id: string, when: string, weight: number) => {
      push(store, [mutation('workoutLogs', id, { scheduledSessionId: null, plannedSessionId: null, name: 'Pull', kind: 'lift', startedAt: when, endedAt: when, notes: '', isMinimum: false, entryMode: 'live' }, when)]);
      push(store, [mutation('setLogs', `${id}-S`, { workoutLogId: id, exerciseId: pullId, order: 0, reps: 5, weightLb: weight, rpe: 8, isWarmup: false, loggedAt: when }, when)]);
    };
    log('L1', '2026-10-27T15:00:00Z', 40);
    log('L2', '2026-11-24T14:00:00Z', 50);
    const review = ops.blockReview(8);
    expect(review.strengthByMovement[0].pattern).toBe('verticalPull');
    expect(review.strengthByMovement[0].change4Weeks).toBeCloseTo(0.25, 2);
    expect(review.block.thisWeek.phase).toBe('build');
    expect(seed).toBeTruthy();
  });

  test('progression steps sync last-write-wins', () => {
    const { store } = setup();
    const step = { exerciseId: 'A', toExerciseId: 'B', kind: 'up', reason: 'r', status: 'suggested', changedPlannedExerciseIds: [], createdAt: '2026-11-24T15:00:00Z', decidedAt: null };
    push(store, [mutation('progressionSteps', 'P1', step, '2026-11-24T15:00:00Z')]);
    push(store, [mutation('progressionSteps', 'P1', { ...step, status: 'accepted' }, '2026-11-24T15:02:00Z')]);
    push(store, [mutation('progressionSteps', 'P1', { ...step, status: 'dismissed' }, '2026-11-24T15:01:00Z')]);
    expect(store.get('progressionSteps', 'P1')?.data.status).toBe('accepted');
  });
});

describe('climbing circuits', () => {
  test('a circuit block keeps its style and numbers through upsert and the plan', () => {
    const { ops } = setup();
    const weekId = ops.plan().weeks[0].id;
    ops.upsertSession(weekId, {
      name: '4x4 bouldering', kind: 'climb', intensity: 'hard', estimatedMinutes: 60, dayOffset: null, stressesFingers: true,
      blocks: [
        { type: 'circuit', targetGrade: 'V2', circuit: { style: 'rounds', rounds: 4, perRound: 4, roundRestSeconds: 240 } },
        { type: 'openClimb', targetMinutes: 30 },
      ],
    });
    const session = ops.plan().weeks[0].sessions.find((s: { name: string }) => s.name === '4x4 bouldering')!;
    expect(session.blocks[0].circuit).toEqual({ style: 'rounds', rounds: 4, perRound: 4, workSeconds: undefined, restSeconds: undefined, roundRestSeconds: 240 });
    expect(session.blocks[1].type).toBe('openClimb');
  });

  test('a circuit block without its numbers, or a clocked one without work time, is refused', () => {
    const { ops } = setup();
    const weekId = ops.plan().weeks[0].id;
    expect(() => ops.upsertSession(weekId, { name: 'X', kind: 'climb', intensity: 'hard', estimatedMinutes: 30, dayOffset: null, blocks: [{ type: 'circuit' }] })).toThrow();
    expect(() => ops.upsertSession(weekId, { name: 'Y', kind: 'climb', intensity: 'hard', estimatedMinutes: 30, dayOffset: null,
      blocks: [{ type: 'circuit', circuit: { style: 'everyInterval', rounds: 2, perRound: 8 } }] })).toThrow();
  });
});
