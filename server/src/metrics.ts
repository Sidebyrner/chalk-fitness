/**
 * The consistency arithmetic, mirroring ChalkKit's Consistency.swift. Both are checked
 * against shared/vectors/consistency.json.
 */

export type DayState = 'met' | 'rest' | 'missed' | 'open';

/** Days in a row on plan, today first. Rest keeps and counts; a miss ends it; today counts once met. */
export function streak(states: DayState[]): number {
  let count = 0;
  for (const [i, state] of states.entries()) {
    if (state === 'met' || state === 'rest') count++;
    else if (state === 'open' && i === 0) continue;
    else return count;
  }
  return count;
}

export interface WeekInput {
  planned: number;
  /** Imported activities that count: one per day per sport family, not already a log. */
  imported?: number;
  engineRested: number;
  done: number;
  minimum: number;
  minutes: number;
  trainingDays: number;
}

export interface WeekScore extends WeekInput {
  target: number;
  adherence: number;
  rawAdherence: number;
}

export function weekScore(i: WeekInput): WeekScore {
  const target = Math.max(0, i.planned - i.engineRested);
  return {
    ...i,
    imported: i.imported ?? 0,
    target,
    adherence: target === 0 ? 0 : Math.min(1, i.done / target),
    rawAdherence: i.planned === 0 ? 0 : Math.min(1, i.done / i.planned),
  };
}

/** Imported activities count once per local day per sport family. */
export function importedSessions(items: { day: string; family: string }[]): number {
  return new Set(items.map((i) => `${i.day}|${i.family}`)).size;
}

/** Epley. A single is its own one-rep max. */
export const oneRepMax = (weight: number, reps: number) => (reps > 1 ? weight * (1 + reps / 30) : weight);

/** Rounds half away from zero, as Swift's `rounded()` does. */
const roundAway = (x: number) => Math.sign(x) * Math.round(Math.abs(x));

/** Estimated max counting the reps left in the tank (10 - RPE, 0 to 4, rounded). Mirrors `Progression.estimatedMax`. */
export function estimatedMax(set: { reps: number; weight: number; rpe?: number | null }): number {
  const reserve = set.rpe == null ? 0 : roundAway(Math.max(0, Math.min(4, 10 - set.rpe)));
  return oneRepMax(set.weight, set.reps + reserve);
}

export interface StrengthSample { week: number; pattern: string; reps: number; weight: number; rpe?: number | null; isWarmup?: boolean }
export interface PatternTrend { pattern: string; weekly: (number | null)[]; change4: number | null; change8: number | null; stalled: boolean }

/** Strength by movement type. Mirrors `StrengthTrend.byPattern`; both are checked against shared/vectors/strength.json. */
export function strengthByPattern(samples: StrengthSample[], weeks: number): PatternTrend[] {
  const tenth = (v: number) => roundAway(v * 10) / 10;
  const loaded = samples.filter((s) => !s.isWarmup && s.weight > 0 && s.week >= 0 && s.week < weeks);
  const patterns = [...new Set(loaded.map((s) => s.pattern))];
  const change = (weekly: (number | null)[], back: number): number | null => {
    let latestIndex = -1;
    for (let i = weekly.length - 1; i >= 0; i--) if (weekly[i] != null) { latestIndex = i; break; }
    if (latestIndex < 0 || latestIndex - back < 0) return null;
    let earlier: number | null = null;
    for (let i = latestIndex - back; i >= 0; i--) if (weekly[i] != null) { earlier = weekly[i]; break; }
    if (earlier == null || earlier <= 0) return null;
    return roundAway((weekly[latestIndex]! / earlier - 1) * 1000) / 1000;
  };
  return patterns
    .map((pattern) => {
      const items = loaded.filter((s) => s.pattern === pattern);
      const weekly = Array.from({ length: weeks }, (_, w) => {
        const values = items.filter((s) => s.week === w).map((s) => tenth(estimatedMax(s)));
        return values.length ? Math.max(...values) : null;
      });
      if (weekly.filter((v) => v != null).length < 2) return null;
      const change4 = change(weekly, 4);
      return { pattern, weekly, change4, change8: change(weekly, 8), stalled: change4 != null && change4 < 0.01 };
    })
    .filter((p): p is PatternTrend => p != null)
    .sort((a, b) => (b.change4 ?? -1) - (a.change4 ?? -1) || b.pattern.localeCompare(a.pattern));
}

export const V_SCALE = ['VB', ...Array.from({ length: 13 }, (_, i) => `V${i}`)];
export const YDS = ['5.6', '5.7', '5.8', '5.9', ...[10, 11, 12, 13].flatMap((n) => ['a', 'b', 'c', 'd'].map((l) => `5.${n}${l}`))];

export function gradeIndex(label: string, system: 'v' | 'yds'): number | null {
  const i = (system === 'v' ? V_SCALE : YDS).indexOf(label);
  return i < 0 ? null : i;
}

// Swimming (SWIMMING.md sections 2 and 6), mirroring ChalkKit's SwimPace and SwimProgress.
// Both are checked against shared/vectors/swim.json.

/** CSS in seconds per 100 m: (400 time - 200 time) / 2. Null unless the 400 is slower than twice the 200. */
export function css(seconds400: number, seconds200: number): number | null {
  if (!(seconds200 > 0) || !(seconds400 > 2 * seconds200)) return null;
  return (seconds400 - seconds200) / 2;
}

/** Seconds per 100 m, or null with no distance or time. */
export function per100(distanceM: number, seconds: number): number | null {
  if (!(distanceM > 0) || !(seconds > 0)) return null;
  return (seconds / distanceM) * 100;
}

/** "2:20" for 140 seconds. */
export function formatPace(seconds: number): string {
  const whole = roundAway(seconds);
  return `${Math.floor(whole / 60)}:${String(whole % 60).padStart(2, '0')}`;
}

export interface SwimEntry { day: string; reps: number; distanceM: number; continuous?: boolean }

/** A single repeat counts as continuous unless marked otherwise. */
const isContinuous = (e: SwimEntry) => e.continuous ?? Math.max(1, e.reps) <= 1;

export function swimMetres(entries: SwimEntry[]): number {
  return entries.reduce((sum, e) => sum + Math.max(1, e.reps) * Math.max(0, e.distanceM), 0);
}

export function longestContinuous(entries: SwimEntry[]): number {
  return entries.filter(isContinuous).reduce((best, e) => Math.max(best, e.distanceM), 0);
}
