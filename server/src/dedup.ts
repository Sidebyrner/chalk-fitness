import { family, SPORT_LABEL } from './sports.js';
import type { Data, Rec, Store } from './store.js';
import { newId } from './time.js';

/**
 * Deduplication (ARCHITECTURE.md section 8). Every imported workout is an
 * `activitySources` record; this groups them into canonical `activities`.
 *
 * 1. A Health workout written by the Strava or Whoop app is that provider's copy when
 *    the provider's own record starts within 10 minutes of it.
 * 2. Otherwise two sources are one activity when they are the same sport family (or one
 *    is unknown) and they overlap by at least 70% of the shorter, or start within 5 minutes.
 * 3. Fields come from the source best placed to know them: distance and elevation from
 *    Strava, heart rate (average, max, zones), strain and calories from Whoop, times from the recorder (a watch
 *    writing to Health, then Strava, then Whoop).
 * 4. An activity that overlaps a workout logged in Chalk links to it and is counted once,
 *    as the log. Each log takes one activity, except that a log with swims in it can also
 *    take one swim (a lift, then the pool, logged as one workout).
 *
 * Two Health workouts written by different apps (Garmin Connect and the Whoop app
 * both saving the same session) are different recorders, so they can match like any
 * other pair. Only two records from the same recorder never match.
 *
 * Grouping is incremental: a source already in a live activity stays there, so
 * activity ids are stable and the phone sees few changes. Two activities that turn out
 * to be one (say, before the rule above) are merged into the one that started first.
 */

const MIN = 60_000;

export interface Interval {
  start: number;
  end: number;
}

export const span = (d: Data): Interval => ({ start: Date.parse(d.startAt), end: Math.max(Date.parse(d.endAt), Date.parse(d.startAt)) });

/** Overlap as a share of the shorter interval, or 1 when they start within 5 minutes. */
export function closeInTime(a: Interval, b: Interval): boolean {
  if (Math.abs(a.start - b.start) <= 5 * MIN) return true;
  const overlap = Math.min(a.end, b.end) - Math.max(a.start, b.start);
  const shorter = Math.min(a.end - a.start, b.end - b.start);
  return shorter > 0 && overlap / shorter >= 0.7;
}

const copyOf = (d: Data): string | null => {
  if (d.source !== 'health') return null;
  const bundle = String(d.healthSourceBundleId ?? '').toLowerCase();
  if (bundle.includes('strava')) return 'strava';
  if (bundle.includes('whoop')) return 'whoop';
  return null;
};

/** Who recorded it: the provider, or for Health the app that wrote the workout. */
export const recorder = (d: Data): string =>
  d.source === 'health' ? `health:${String(d.healthSourceBundleId ?? '').toLowerCase()}` : String(d.source);

export function sameActivity(a: Data, b: Data): boolean {
  if (recorder(a) === recorder(b)) return false;
  const sa = span(a), sb = span(b);
  if ((copyOf(a) === b.source || copyOf(b) === a.source) && Math.abs(sa.start - sb.start) <= 10 * MIN) return true;
  const fa = family(a.sport), fb = family(b.sport);
  if (fa !== fb && fa !== 'other' && fb !== 'other') return false;
  return closeInTime(sa, sb);
}

/** Higher is better placed to know the field. */
const rank = {
  times: (d: Data) => (d.source === 'health' ? (copyOf(d) ? 1 : 3) : d.source === 'strava' ? 2 : 0),
  distance: (d: Data) => (d.source === 'strava' ? 3 : d.source === 'health' ? 2 : 1),
  body: (d: Data) => (d.source === 'whoop' ? 3 : d.source === 'health' ? 2 : 1),
  sport: (d: Data) => (d.sport === 'other' ? 0 : d.source === 'strava' ? 3 : d.source === 'health' ? 2 : 1),
};

function best(sources: Data[], by: (d: Data) => number, field: string): any {
  const withValue = sources.filter((s) => s[field] != null);
  if (!withValue.length) return null;
  return withValue.sort((a, b) => by(b) - by(a))[0][field];
}

export function mergeSources(sources: Data[], current?: Data): Data {
  const timer = [...sources].sort((a, b) => rank.times(b) - rank.times(a))[0];
  const sport = best(sources, rank.sport, 'sport') ?? 'other';
  const stravaName = sources.find((s) => s.source === 'strava' && s.name)?.name;
  return {
    sport,
    sportFamily: family(sport),
    name: stravaName ?? SPORT_LABEL[sport] ?? 'Activity',
    startAt: timer.startAt,
    endAt: timer.endAt,
    movingSeconds: timer.movingSeconds ?? Math.round((span(timer).end - span(timer).start) / 1000),
    distanceM: best(sources, rank.distance, 'distanceM'),
    elevationM: best(sources, rank.distance, 'elevationM'),
    avgHR: best(sources, rank.body, 'avgHR'),
    maxHR: best(sources, rank.body, 'maxHR'),
    hrZoneSeconds: best(sources, rank.body, 'hrZoneSeconds'),
    strain: best(sources, rank.body, 'strain'),
    calories: best(sources, rank.body, 'calories'),
    sources: [...new Set(sources.map((s) => s.source))].sort(),
    countsTowardConsistency: current?.countsTowardConsistency ?? true,
    workoutLogId: current?.workoutLogId ?? null,
  };
}

const FIELDS = ['sport', 'sportFamily', 'name', 'startAt', 'endAt', 'movingSeconds', 'distanceM', 'elevationM', 'avgHR', 'maxHR', 'hrZoneSeconds', 'strain', 'calories', 'sources', 'countsTowardConsistency', 'workoutLogId'];
const differs = (a: Data, b: Data) => FIELDS.some((f) => JSON.stringify(a[f] ?? null) !== JSON.stringify(b[f] ?? null));

export interface DedupResult {
  created: number;
  updated: number;
  removed: number;
}

export function dedup(store: Store): DedupResult {
  return store.transaction(() => run(store));
}

function run(store: Store): DedupResult {
  const result: DedupResult = { created: 0, updated: 0, removed: 0 };
  const activities = new Map(store.all('activities').map((a) => [a.id, a]));
  const sources = store.all('activitySources').sort((a, b) => Date.parse(a.data.startAt) - Date.parse(b.data.startAt));
  const groups = new Map<string, Rec[]>();
  const assign: { source: Rec; activityId: string }[] = [];

  // Sources already placed stay where they are.
  const unplaced: Rec[] = [];
  for (const s of sources) {
    const id = s.data.activityId;
    if (id && activities.has(id)) {
      if (!groups.has(id)) groups.set(id, []);
      groups.get(id)!.push(s);
    } else unplaced.push(s);
  }

  for (const s of unplaced) {
    let target: string | null = null;
    for (const [id, members] of groups) {
      if (members.some((m) => recorder(m.data) === recorder(s.data))) continue;
      if (members.some((m) => sameActivity(m.data, s.data))) {
        target = id;
        break;
      }
    }
    if (!target) {
      target = newId();
      groups.set(target, []);
    }
    groups.get(target)!.push(s);
    assign.push({ source: s, activityId: target });
  }

  // Activities that are one workout merge into the earliest. Each pass joins one pair;
  // groups are few, so this stays cheap.
  const canJoin = (a: Rec[], b: Rec[]) =>
    !a.some((m) => b.some((n) => recorder(m.data) === recorder(n.data))) && a.some((m) => b.some((n) => sameActivity(m.data, n.data)));
  const first = (members: Rec[]) => Math.min(...members.map((m) => Date.parse(m.data.startAt)));
  for (let joined = true; joined; ) {
    joined = false;
    const ordered = [...groups].sort((a, b) => first(a[1]) - first(b[1]));
    outer: for (let i = 0; i < ordered.length; i++) {
      for (let j = i + 1; j < ordered.length; j++) {
        if (!canJoin(ordered[i][1], ordered[j][1])) continue;
        const [keep, members] = ordered[i];
        const [drop, moving] = ordered[j];
        members.push(...moving);
        groups.delete(drop);
        for (const m of moving) {
          const pending = assign.find((x) => x.source.id === m.id);
          if (pending) pending.activityId = keep;
          else assign.push({ source: m, activityId: keep });
        }
        joined = true;
        break outer;
      }
    }
  }

  for (const { source, activityId } of assign) {
    // Grouping keeps the source's own time, so a later edit from the phone still wins.
    store.put('activitySources', source.id, { ...source.data, activityId }, { actor: 'import', note: 'grouped', updatedAt: source.updatedAt });
  }

  const logs = store.all('workoutLogs').filter((l) => l.data.endedAt);
  // A log claims one activity. A log with swims logged in it may also claim one swim, so
  // the pool after a lift counts once, as the log, beside the strength workout.
  const withSwims = new Set(store.all('swimLogs').map((w) => w.data.workoutLogId));
  const claimed = new Set<string>();
  const claimKey = (logId: string, sportFamily: string) => (sportFamily === 'swim' && withSwims.has(logId) ? `${logId}|swim` : logId);
  for (const [id, members] of [...groups].sort((a, b) => Date.parse(a[1][0].data.startAt) - Date.parse(b[1][0].data.startAt))) {
    const current = activities.get(id);
    const merged = mergeSources(members.map((m) => m.data), current?.data);
    const activitySpan = span(merged);
    const fam = String(merged.sportFamily ?? '');
    const close = (l: Rec) => closeInTime(activitySpan, { start: Date.parse(l.data.startedAt), end: Date.parse(l.data.endedAt) });
    // A swim prefers a log that has swims in it.
    const log = (fam === 'swim' ? logs.find((l) => withSwims.has(l.id) && !claimed.has(claimKey(l.id, fam)) && close(l)) : undefined)
      ?? logs.find((l) => !claimed.has(claimKey(l.id, fam)) && close(l));
    merged.workoutLogId = log?.id ?? null;
    if (log) claimed.add(claimKey(log.id, fam));
    if (!current) {
      store.put('activities', id, { ...merged, updatedAt: new Date().toISOString() }, { actor: 'import', note: 'new activity' });
      result.created++;
    } else if (differs(current.data, merged)) {
      store.put('activities', id, { ...current.data, ...merged, updatedAt: new Date().toISOString() }, { actor: 'import', note: 'sources changed' });
      result.updated++;
    }
  }

  // Activities left with no live source are gone.
  for (const [id, a] of activities) {
    if (!groups.has(id) && !a.deletedAt) {
      store.remove('activities', id, 'import', 'no sources left');
      result.removed++;
    }
  }
  return result;
}
