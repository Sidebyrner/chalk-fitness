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

export const V_SCALE = ['VB', ...Array.from({ length: 13 }, (_, i) => `V${i}`)];
export const YDS = ['5.6', '5.7', '5.8', '5.9', ...[10, 11, 12, 13].flatMap((n) => ['a', 'b', 'c', 'd'].map((l) => `5.${n}${l}`))];

export function gradeIndex(label: string, system: 'v' | 'yds'): number | null {
  const i = (system === 'v' ? V_SCALE : YDS).indexOf(label);
  return i < 0 ? null : i;
}
