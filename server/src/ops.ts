import type { DateTime } from 'luxon';
import {
  credit, css, DAY_END_HOUR, formatPace, gradeIndex, importedSessions, longestContinuous, oneRepMax, per100, run, strengthByPattern, swimMetres,
  targetReached, weekScore,
  type DayState, type SwimEntry,
} from './metrics.js';
import drillCatalogue from '../../shared/swim-drills.json' with { type: 'json' };
import { SPORT_LABEL } from './sports.js';
import type { Data, Entity, Rec, Store } from './store.js';
import { Clock, newId, scheduledId, stableId, UserError } from './time.js';

/**
 * Every operation Claude can perform, in one place, over the same records the phone syncs.
 * The MCP tools are thin wrappers over this. Rules here match the app's:
 * - the plan is a repeating cycle of template weeks from the active plan's start date;
 * - the engine on the phone overlays the plan, it never rewrites it, and so neither does this;
 * - Claude owns a scheduled session's clock time and Planner link, the phone owns its status.
 */

export const SESSION_KINDS = ['lift', 'climb', 'prehab', 'minimum', 'swim'] as const;
export const INTENSITIES = ['hard', 'moderate', 'easy'] as const;
export const BLOCK_TYPES = [
  'warmup', 'mainLift', 'accessory', 'shoulderAccessory', 'limitBoulder', 'volume', 'routes', 'hangboard', 'board', 'campus',
  'circuit', 'openClimb', 'swim', 'cooldown',
] as const;
/** Swim sets (SWIMMING.md, ADAPTATION.md section 14). Mirror ChalkKit's SwimRole, SwimStroke, SwimEffort, SwimGear. */
export const SWIM_ROLES = ['warmup', 'drill', 'main', 'kick', 'cooldown', 'test'] as const;
export const SWIM_STROKES = ['free', 'back', 'breast', 'kick', 'pull', 'drill', 'choice'] as const;
export const SWIM_EFFORTS = ['easy', 'steady', 'css', 'fast', 'test'] as const;
export const SWIM_GEAR = ['kickboard', 'pullBuoy', 'snorkel', 'paddles'] as const;
/** Drill card ids, from shared/swim-drills.json (the catalogue ChalkKit's SwimDrill is generated from). */
export const SWIM_DRILLS = drillCatalogue.drills.map((d) => d.id) as [string, ...string[]];
const DRILL_NAMES = new Map(drillCatalogue.drills.map((d) => [d.id, d.name.charAt(0).toLowerCase() + d.name.slice(1)]));
/** How a drill felt, 1 to 5, as ChalkKit's SwimDrill.feelScale. */
export const SWIM_FEEL = ['fell apart', 'shaky', 'getting there', 'smooth', 'clicked'] as const;
/** How a climbing circuit runs (ADAPTATION.md section 13). Mirrors ChalkKit `CircuitStyle`. */
export const CIRCUIT_STYLES = ['rounds', 'everyInterval', 'timed'] as const;
export const PROGRESSIONS = ['doubleProgression', 'overload', 'linear', 'rpeAutoregulated', 'hangLoadStep', 'prehabStage', 'none'] as const;
export const CATEGORIES = ['lift', 'climbStrength', 'prehab', 'mobility'] as const;
export const RISKS = ['none', 'caution', 'avoid'] as const;
/** Movement patterns; each picks an animated figure in the app (MovementPattern in ChalkKit). */
/** A training week's phase (ADAPTATION.md section 11). Mirrors ChalkKit `Phase`. */
export const PHASES = ['build', 'intensify', 'deload', 'maintain'] as const;
export const DEFAULT_PHASES = ['build', 'build', 'intensify', 'deload'];

export const PATTERNS = [
  'squat', 'hinge', 'lunge', 'horizontalPush', 'pushUp', 'verticalPush', 'horizontalPull', 'verticalPull', 'hang', 'campus',
  'carry', 'curl', 'tricepsExtension', 'lateralRaise', 'externalRotation', 'pullApart', 'trunkFlexion', 'antiRotation', 'plank', 'stretch',
] as const;
export const GRIPS = ['halfCrimp', 'openHand', 'threeFingerDrag', 'fullCrimp', 'sloper', 'jug'] as const;
export const DISCIPLINES = ['boulder', 'topRope', 'lead', 'sprayWall'] as const;

const COUNTS = new Set(['done', 'partial', 'minimum']);
const ACTIVE_STATUSES = new Set(['planned', 'inProgress', 'done', 'partial']);

export interface ExerciseSpec {
  exercise: string;
  sets: number;
  repMin: number;
  repMax?: number;
  targetLoadLb?: number | null;
  rpeTarget?: number | null;
  restSeconds?: number;
  progression?: (typeof PROGRESSIONS)[number];
}

export interface BlockSpec {
  type: (typeof BLOCK_TYPES)[number];
  notes?: string;
  targetGrade?: string | null;
  targetMinutes?: number | null;
  hang?: {
    edgeMm: number;
    grip: (typeof GRIPS)[number];
    loadLb?: number;
    hangSeconds: number;
    restSeconds: number;
    reps: number;
    sets: number;
    setRestSeconds?: number;
  } | null;
  /** Circuit blocks: style, rounds, problems or intervals per round, and timing. */
  circuit?: {
    style: (typeof CIRCUIT_STYLES)[number];
    rounds: number;
    perRound: number;
    workSeconds?: number;
    restSeconds?: number;
    roundRestSeconds?: number;
  } | null;
  /** Swim blocks: one set, reps × distanceM with restSeconds after each repeat. */
  swim?: SwimSpec | null;
  exercises?: ExerciseSpec[];
}

export interface SwimSpec {
  role: (typeof SWIM_ROLES)[number];
  stroke?: (typeof SWIM_STROKES)[number];
  reps?: number;
  distanceM: number;
  restSeconds?: number;
  sendOffSeconds?: number;
  effort?: (typeof SWIM_EFFORTS)[number];
  gear?: (typeof SWIM_GEAR)[number][];
  drill?: (typeof SWIM_DRILLS)[number];
}

export interface SessionSpec {
  dayOffset: number | null;
  name: string;
  detail?: string;
  kind: (typeof SESSION_KINDS)[number];
  intensity: (typeof INTENSITIES)[number];
  priority?: number;
  estimatedMinutes: number;
  stressesShoulder?: boolean;
  stressesFingers?: boolean;
  place?: string;
  notes?: string;
  blocks: BlockSpec[];
}

export interface WeekSpec {
  index: number;
  focus?: string;
  isDeload?: boolean;
  /** Phase override for this template week. */
  phase?: (typeof PHASES)[number];
  /** Also remove sessions with no day (saved sessions and routines). Off by default. */
  replaceSaved?: boolean;
  sessions: SessionSpec[];
}

export class Ops {
  constructor(
    readonly store: Store,
    readonly clock: Clock,
  ) {}

  private now = () => new Date().toISOString();
  private put = (entity: Entity, id: string, data: Data, note?: string) =>
    this.store.put(entity, id, { ...data, updatedAt: this.now() }, { actor: 'mcp', note });

  // MARK: Lookups

  exercises(): Rec[] {
    return this.store.all('exercises').sort((a, b) => String(a.data.name).localeCompare(String(b.data.name)));
  }

  /** By id, exact name, or a name that only one exercise contains. */
  exercise(ref: string): Rec {
    const all = this.exercises();
    const byId = all.find((e) => e.id === ref.toUpperCase());
    if (byId) return byId;
    const lower = ref.trim().toLowerCase();
    const exact = all.find((e) => String(e.data.name).toLowerCase() === lower);
    if (exact) return exact;
    const partial = all.filter((e) => String(e.data.name).toLowerCase().includes(lower));
    if (partial.length === 1) return partial[0];
    const hint = partial.length ? ` It matches ${partial.map((e) => e.data.name).join(', ')}.` : ' Use list_exercises, or add it with upsert_exercise.';
    throw new UserError(`No single exercise called "${ref}".${hint}`);
  }

  exerciseName = (id: string | null | undefined) => (id ? (this.store.get('exercises', id)?.data.name as string | undefined) ?? 'Unknown exercise' : '');

  activePlan(): Rec | null {
    const plans = this.store.all('plans').filter((p) => p.data.isActive);
    return plans.sort((a, b) => Date.parse(b.data.startDate) - Date.parse(a.data.startDate))[0] ?? null;
  }

  private sortBy = <T extends Rec>(recs: T[], ...keys: string[]) =>
    recs.sort((a, b) => {
      for (const k of keys) {
        const x = a.data[k] ?? 99, y = b.data[k] ?? 99;
        if (x !== y) return x < y ? -1 : 1;
      }
      return 0;
    });

  weeks(planId: string) {
    return this.sortBy(this.store.where('planWeeks', 'planId', planId), 'index');
  }
  sessions(weekId: string) {
    return this.sortBy(this.store.where('plannedSessions', 'weekId', weekId), 'dayOffset', 'order');
  }
  blocks(sessionId: string) {
    return this.sortBy(this.store.where('plannedBlocks', 'sessionId', sessionId), 'order');
  }
  plannedExercises(blockId: string) {
    return this.sortBy(this.store.where('plannedExercises', 'blockId', blockId), 'order');
  }

  /** The template week of the active plan that applies to a day (cycling from the start date). */
  templateWeek(day: DateTime): { plan: Rec; week: Rec } | null {
    const plan = this.activePlan();
    if (!plan) return null;
    const weeks = this.weeks(plan.id);
    if (!weeks.length) return null;
    const first = this.clock.weekStart(this.clock.day(plan.data.startDate));
    const offset = Math.floor(this.clock.weekStart(day).diff(first, 'days').days / 7);
    return { plan, week: weeks[offset <= 0 ? 0 : offset % weeks.length] };
  }

  sessionTree(s: Rec) {
    return {
      id: s.id,
      name: s.data.name,
      detail: s.data.detail,
      kind: s.data.kind,
      intensity: s.data.intensity,
      priority: s.data.priority,
      dayOffset: s.data.dayOffset,
      estimatedMinutes: s.data.estimatedMinutes,
      stressesShoulder: s.data.stressesShoulder,
      stressesFingers: s.data.stressesFingers,
      place: s.data.place,
      notes: s.data.notes,
      blocks: this.blocks(s.id).map((b) => ({
        id: b.id,
        type: b.data.type,
        notes: b.data.notes,
        targetGrade: b.data.targetGrade ?? undefined,
        targetMinutes: b.data.targetMinutes ?? undefined,
        hang: b.data.type === 'hangboard'
          ? { edgeMm: b.data.edgeMm, grip: b.data.grip, loadLb: b.data.loadLb, hangSeconds: b.data.hangSeconds, restSeconds: b.data.restSeconds, reps: b.data.reps, sets: b.data.sets, setRestSeconds: b.data.setRestSeconds }
          : undefined,
        circuit: b.data.type === 'circuit'
          ? { style: b.data.circuit ?? 'rounds', rounds: b.data.sets, perRound: b.data.reps, workSeconds: b.data.hangSeconds ?? undefined, restSeconds: b.data.restSeconds ?? undefined, roundRestSeconds: b.data.setRestSeconds ?? undefined }
          : undefined,
        swim: b.data.type === 'swim' ? this.swimSet(b.data) : undefined,
        exercises: this.plannedExercises(b.id).map((pe) => {
          const ex = this.store.get('exercises', pe.data.exerciseId);
          return {
            id: pe.id,
            exercise: ex?.data.name ?? 'Unknown',
            shoulderRisk: ex?.data.shoulderRisk !== 'none' ? ex?.data.shoulderRisk : undefined,
            sets: pe.data.sets,
            reps: pe.data.repMin === pe.data.repMax ? pe.data.repMin : `${pe.data.repMin}-${pe.data.repMax}`,
            unit: ex?.data.measure === 'seconds' ? 'seconds' : 'reps',
            rpeTarget: pe.data.rpeTarget ?? undefined,
            targetLoadLb: pe.data.targetLoadLb ?? undefined,
            restSeconds: pe.data.restSeconds,
            progression: pe.data.progression,
          };
        }),
      })),
    };
  }

  // MARK: Days and weeks

  private sameDay = (iso: string | null | undefined, day: DateTime) => !!iso && Date.parse(iso) === day.toMillis();

  scheduledOn(day: DateTime): Rec[] {
    return this.store.all('scheduledSessions').filter((s) => this.sameDay(s.data.date, day));
  }

  /**
   * What is on a day: the scheduled entries that exist, plus template sessions the phone
   * has not turned into entries yet (it does so when the week is first opened).
   */
  dayEntries(day: DateTime): { scheduled: Rec | null; session: Rec }[] {
    const out: { scheduled: Rec | null; session: Rec }[] = [];
    for (const s of this.scheduledOn(day)) {
      const session = this.store.get('plannedSessions', s.data.plannedSessionId);
      if (session && !session.deletedAt) out.push({ scheduled: s, session });
    }
    const template = this.templateWeek(day);
    if (template) {
      const offset = day.weekday - 1;
      for (const session of this.sessions(template.week.id).filter((s) => s.data.dayOffset === offset)) {
        const id = scheduledId(session.id, this.clock.dayKey(day));
        // An entry with the template's id exists somewhere (it may have been moved), or one is already listed.
        if (this.store.get('scheduledSessions', id) || out.some((e) => e.session.id === session.id)) continue;
        out.push({ scheduled: null, session });
      }
    }
    return out;
  }

  logsBetween(from: DateTime, to: DateTime): Rec[] {
    return this.store
      .all('workoutLogs')
      .filter((l) => {
        const t = Date.parse(l.data.startedAt);
        return t >= from.toMillis() && t < to.toMillis();
      })
      .sort((a, b) => Date.parse(a.data.startedAt) - Date.parse(b.data.startedAt));
  }

  logSummary(log: Rec) {
    const sets = this.store.where('setLogs', 'workoutLogId', log.id).filter((s) => !s.data.isWarmup);
    const climbs = this.store.where('climbLogs', 'workoutLogId', log.id);
    const hangs = this.store.where('hangLogs', 'workoutLogId', log.id);
    const swims = this.store.where('swimLogs', 'workoutLogId', log.id).sort((a, b) => a.data.order - b.data.order);
    const minutes = log.data.endedAt ? Math.max(0, Math.round((Date.parse(log.data.endedAt) - Date.parse(log.data.startedAt)) / 60000)) : null;
    const byExercise = new Map<string, Rec[]>();
    for (const s of sets) byExercise.set(s.data.exerciseId, [...(byExercise.get(s.data.exerciseId) ?? []), s]);
    return {
      id: log.id,
      name: log.data.name,
      kind: log.data.kind,
      startedAt: this.clock.instant(log.data.startedAt).toISO(),
      minutes,
      inProgress: !log.data.endedAt,
      minimum: !!log.data.isMinimum,
      sessionRPE: log.data.sessionRPE ?? undefined,
      notes: log.data.notes || undefined,
      exercises: [...byExercise.entries()].map(([id, list]) => ({
        exercise: this.exerciseName(id),
        sets: list.sort((a, b) => a.data.order - b.data.order).map((s) => `${s.data.reps} × ${s.data.weightLb} lb${s.data.rpe != null ? ` @${s.data.rpe}` : ''}`),
        swappedFrom: list[0].data.substitutedForExerciseId ? this.exerciseName(list[0].data.substitutedForExerciseId) : undefined,
      })),
      climbs: climbs.length ? climbs.map((c) => `${c.data.gradeLabel} ${c.data.discipline}, ${c.data.attempts} tr${c.data.attempts === 1 ? 'y' : 'ies'}, ${c.data.sendStyle}`) : undefined,
      hangs: hangs.length ? hangs.map((h) => `${h.data.edgeMm} mm ${h.data.grip} +${h.data.loadLb} lb, ${h.data.repsDone}/${h.data.repsPlanned} reps`) : undefined,
      swims: swims.length ? swims.map((w) => this.swimLine(w.data)) : undefined,
      swimMetres: swims.length ? swimMetres(swims.map((w) => w.data as SwimEntry)) : undefined,
    };
  }

  private bestRecovery(day: DateTime) {
    const pref: Record<string, number> = { whoop: 3, manual: 2, estimate: 1 };
    const snaps = this.store.all('recoverySnapshots').filter((r) => this.sameDay(r.data.date, day));
    const best = snaps.sort((a, b) => (pref[b.data.source] ?? 0) - (pref[a.data.source] ?? 0))[0];
    if (!best) return null;
    return {
      score: best.data.score,
      band: best.data.band,
      source: best.data.source,
      sleepHours: best.data.sleepSeconds != null ? Math.round((best.data.sleepSeconds / 3600) * 10) / 10 : undefined,
      hrvMs: best.data.hrvMs ?? undefined,
      restingHR: best.data.restingHR ?? undefined,
    };
  }

  private eventsFor(scheduledId: string, activeOnly = true) {
    return this.store
      .where('adaptationEvents', 'scheduledSessionId', scheduledId)
      .filter((e) => !activeOnly || !e.data.undoneAt)
      .map((e) => ({ rule: e.data.ruleId, kind: e.data.kind, message: e.data.message, undone: !!e.data.undoneAt }));
  }

  private entryView(e: { scheduled: Rec | null; session: Rec }, withTree: boolean) {
    const s = e.scheduled;
    return {
      scheduledSessionId: s?.id ?? null,
      status: s?.data.status ?? 'planned',
      startAt: s?.data.startAt ? this.clock.instant(s.data.startAt).toISO() : null,
      endAt: s?.data.endAt ? this.clock.instant(s.data.endAt).toISO() : null,
      plannerEventId: s?.data.plannerEventId ?? null,
      movedByEngine: s?.data.origin === 'engine' || undefined,
      plannedSessionId: e.session.id,
      name: e.session.data.name,
      kind: e.session.data.kind,
      intensity: e.session.data.intensity,
      estimatedMinutes: e.session.data.estimatedMinutes,
      adaptations: s ? this.eventsFor(s.id) : [],
      session: withTree ? this.sessionTree(e.session) : undefined,
    };
  }

  // MARK: Reads

  today(date?: string) {
    const day = this.clock.day(date);
    const entries = this.dayEntries(day);
    const recoveryApplied = entries.some((e) => e.scheduled && this.eventsFor(e.scheduled.id, false).some((x) => ['scale', 'swap', 'minimum', 'rest'].includes(x.kind)));
    return {
      date: this.clock.dayKey(day),
      label: this.clock.label(day),
      recovery: this.bestRecovery(day),
      phoneAdjustedToday: recoveryApplied,
      note: recoveryApplied
        ? 'The phone has adjusted today for recovery; the adaptations list says how.'
        : 'No recovery adjustment recorded yet. The phone makes them when the app is opened; until then this is the plan as written.',
      sessions: entries.map((e) => this.entryView(e, true)),
      workouts: this.logsBetween(day, day.plus({ days: 1 })).map((l) => this.logSummary(l)),
    };
  }

  week(weekOf?: string) {
    const start = this.clock.weekStart(weekOf);
    const days = Array.from({ length: 7 }, (_, i) => start.plus({ days: i }));
    return {
      weekStart: this.clock.dayKey(start),
      score: this.weekScoreFor(start),
      streak: this.currentStreak(),
      days: days.map((d) => ({
        date: this.clock.dayKey(d),
        weekday: d.toFormat('cccc'),
        sessions: this.dayEntries(d).map((e) => this.entryView(e, false)),
        workouts: this.logsBetween(d, d.plus({ days: 1 })).map((l) => {
          const s = this.logSummary(l);
          return { id: s.id, name: s.name, minutes: s.minutes, minimum: s.minimum };
        }),
      })),
    };
  }

  plan(planId?: string) {
    const plan = planId ? this.store.get('plans', planId) : this.activePlan();
    if (!plan || plan.deletedAt) throw new UserError(planId ? `No plan ${planId}.` : 'There is no active plan.');
    // Each plan can carry its own 12 minute workout (the app's templates do); prefer this plan's.
    const weekIds = new Set(this.weeks(plan.id).map((w) => w.id));
    const minimums = this.store.where('plannedSessions', 'kind', 'minimum');
    const minimum = minimums.find((s) => weekIds.has(s.data.weekId)) ?? minimums[0];
    return {
      id: plan.id,
      name: plan.data.name,
      goal: plan.data.goal,
      startDate: this.clock.dayKey(this.clock.day(plan.data.startDate)),
      isActive: plan.data.isActive,
      notes: plan.data.notes,
      cycle: 'Template weeks repeat in order from the start date. The block (phases) repeats from blockStart.',
      block: this.blockSummary(plan),
      weeks: this.weeks(plan.id).map((w) => ({
        id: w.id,
        index: w.data.index,
        focus: w.data.focus,
        isDeload: w.data.isDeload,
        phase: w.data.phase ?? undefined,
        sessions: this.sessions(w.id).filter((s) => s.data.kind !== 'minimum').map((s) => this.sessionTree(s)),
      })),
      minimumWorkout: minimum ? this.sessionTree(minimum) : null,
      otherPlans: this.store.all('plans').filter((p) => p.id !== plan.id).map((p) => ({ id: p.id, name: p.data.name, isActive: p.data.isActive })),
    };
  }

  logs(from?: string, to?: string, limit = 30) {
    const end = to ? this.clock.day(to).plus({ days: 1 }) : this.clock.now().plus({ days: 1 }).startOf('day');
    const start = from ? this.clock.day(from) : end.minus({ days: 28 });
    return this.logsBetween(start, end).slice(-limit).reverse().map((l) => this.logSummary(l));
  }

  exerciseHistory(ref: string, limit = 10) {
    const ex = this.exercise(ref);
    const sets = this.store.where('setLogs', 'exerciseId', ex.id).filter((s) => !s.data.isWarmup);
    const byLog = new Map<string, Rec[]>();
    for (const s of sets) byLog.set(s.data.workoutLogId, [...(byLog.get(s.data.workoutLogId) ?? []), s]);
    const sessions = [...byLog.entries()]
      .map(([logId, list]) => ({ log: this.store.get('workoutLogs', logId), list }))
      .filter((x) => x.log && !x.log.deletedAt)
      .sort((a, b) => Date.parse(b.log!.data.startedAt) - Date.parse(a.log!.data.startedAt))
      .slice(0, limit);
    return {
      exercise: ex.data.name,
      shoulderRisk: ex.data.shoulderRisk,
      sessions: sessions.map(({ log, list }) => ({
        date: this.clock.dayKey(this.clock.instant(log!.data.startedAt)),
        sets: list.sort((a, b) => a.data.order - b.data.order).map((s) => ({ reps: s.data.reps, weightLb: s.data.weightLb, rpe: s.data.rpe ?? undefined })),
        bestOneRepMax: Math.round(Math.max(...list.map((s) => oneRepMax(s.data.weightLb, s.data.reps))) * 10) / 10,
      })),
    };
  }

  private liveLogIds = () => new Set(this.store.all('workoutLogs').map((l) => l.id));

  prs() {
    const live = this.liveLogIds();
    const sets = this.store.all('setLogs').filter((s) => live.has(s.data.workoutLogId) && !s.data.isWarmup);
    const lifting = new Map<string, Rec>();
    for (const s of sets) {
      const best = lifting.get(s.data.exerciseId);
      if (!best || oneRepMax(s.data.weightLb, s.data.reps) > oneRepMax(best.data.weightLb, best.data.reps)) lifting.set(s.data.exerciseId, s);
    }
    const climbs = this.store.all('climbLogs').filter((c) => live.has(c.data.workoutLogId) && c.data.sent);
    const hardest = (system: string, flashOnly = false) => {
      const list = climbs.filter((c) => c.data.gradeSystem === system && (!flashOnly || c.data.sendStyle === 'flash'));
      return list.sort((a, b) => b.data.gradeIndex - a.data.gradeIndex)[0]?.data.gradeLabel ?? null;
    };
    const hangs = this.store.all('hangLogs').filter((h) => live.has(h.data.workoutLogId) && h.data.repsDone >= h.data.repsPlanned);
    const hangBest = new Map<string, number>();
    for (const h of hangs) {
      const key = `${h.data.edgeMm} mm ${h.data.grip}`;
      hangBest.set(key, Math.max(hangBest.get(key) ?? -Infinity, h.data.loadLb));
    }
    return {
      lifting: [...lifting.entries()].map(([id, s]) => ({
        exercise: this.exerciseName(id),
        bestSet: `${s.data.reps} × ${s.data.weightLb} lb`,
        estimatedOneRepMax: Math.round(oneRepMax(s.data.weightLb, s.data.reps) * 10) / 10,
        date: this.clock.dayKey(this.clock.instant(s.data.loggedAt)),
      })),
      climbing: {
        hardestBoulderSend: hardest('v'),
        hardestBoulderFlash: hardest('v', true),
        hardestRouteSend: hardest('yds'),
      },
      hangboard: [...hangBest.entries()].map(([setup, load]) => ({ setup, heaviestFullSetLb: load })),
    };
  }

  climbingSummary(weeks = 8) {
    const live = this.liveLogIds();
    const out = [];
    const thisWeek = this.clock.weekStart();
    for (let i = weeks - 1; i >= 0; i--) {
      const start = thisWeek.minus({ weeks: i });
      const end = start.plus({ weeks: 1 });
      const inWeek = (iso: string) => Date.parse(iso) >= start.toMillis() && Date.parse(iso) < end.toMillis();
      const climbs = this.store.all('climbLogs').filter((c) => live.has(c.data.workoutLogId) && inWeek(c.data.loggedAt));
      const sends = climbs.filter((c) => c.data.sent);
      const top = (system: string) => sends.filter((c) => c.data.gradeSystem === system).sort((a, b) => b.data.gradeIndex - a.data.gradeIndex)[0]?.data.gradeLabel ?? null;
      const hangs = this.store.all('hangLogs').filter((h) => live.has(h.data.workoutLogId) && inWeek(h.data.loggedAt));
      out.push({
        weekStart: this.clock.dayKey(start),
        climbs: climbs.length,
        sends: sends.length,
        flashes: sends.filter((c) => c.data.sendStyle === 'flash').length,
        hardestBoulder: top('v'),
        hardestRoute: top('yds'),
        hangSets: hangs.length,
      });
    }
    return out;
  }

  /** A planned swim block as a set, for get_week and get_plan. */
  private swimSet(d: Data) {
    return {
      role: d.swimRole ?? 'main', stroke: d.swimStroke ?? 'free', reps: d.reps ?? 1, distanceM: d.swimDistanceM ?? 0,
      restSeconds: d.restSeconds ?? 0, sendOffSeconds: d.hangSeconds ?? undefined, effort: d.swimEffort ?? 'easy',
      gear: d.swimGear?.length ? d.swimGear : undefined, drill: d.swimDrill ?? undefined,
    };
  }

  /** "6 × 50 free, 5:40, RPE 6" for a logged swim set. */
  private swimLine(d: Data) {
    const amount = d.reps > 1 ? `${d.reps} × ${d.distanceM}` : `${d.distanceM}`;
    const what = d.stroke === 'drill' && d.drill ? DRILL_NAMES.get(d.drill) ?? d.drill : d.stroke;
    const parts = [`${amount} ${what}`];
    if (d.feel) parts.push(`felt ${SWIM_FEEL[d.feel - 1] ?? d.feel}`);
    if (d.seconds) parts.push(formatPace(d.seconds));
    if (d.rpe != null) parts.push(`RPE ${d.rpe}`);
    if (d.continuous && d.reps <= 1) parts.push('without stopping');
    if (d.note) parts.push(d.note);
    return parts.join(', ');
  }

  /**
   * Swimming by week (SWIMMING.md section 6): metres, swims, the longest swim without
   * stopping, and the tests. CSS comes from a 400 and a 200 logged against test blocks on
   * the same day; 100 m times from a 100 test.
   */
  swimSummary(weeks = 8) {
    const live = this.liveLogIds();
    const swims = this.store.all('swimLogs').filter((w) => live.has(w.data.workoutLogId));
    const role = (w: Rec) => (w.data.plannedBlockId ? this.store.get('plannedBlocks', w.data.plannedBlockId)?.data.swimRole : null);
    const thisWeek = this.clock.weekStart();
    const byWeek = [];
    for (let i = weeks - 1; i >= 0; i--) {
      const start = thisWeek.minus({ weeks: i });
      const end = start.plus({ weeks: 1 });
      const inWeek = swims.filter((w) => Date.parse(w.data.loggedAt) >= start.toMillis() && Date.parse(w.data.loggedAt) < end.toMillis());
      const entries = inWeek.map((w) => w.data as SwimEntry);
      byWeek.push({
        weekStart: this.clock.dayKey(start),
        metres: swimMetres(entries),
        swims: new Set(inWeek.map((w) => w.data.workoutLogId)).size,
        longestContinuousM: longestContinuous(entries),
      });
    }
    const tests = swims.filter((w) => role(w) === 'test' && w.data.seconds);
    const day = (w: Rec) => this.clock.dayKey(this.clock.instant(w.data.loggedAt));
    const cssTests = [...new Set(tests.map(day))].sort().flatMap((d) => {
      const t400 = tests.find((w) => day(w) === d && w.data.distanceM === 400);
      const t200 = tests.find((w) => day(w) === d && w.data.distanceM === 200);
      if (!t400 || !t200) return [];
      const pace = css(t400.data.seconds, t200.data.seconds);
      return [{ date: d, t400: formatPace(t400.data.seconds), t200: formatPace(t200.data.seconds), cssPer100: pace == null ? null : formatPace(pace), valid: pace != null }];
    });
    const hundreds = tests.filter((w) => w.data.distanceM === 100).sort((a, b) => Date.parse(a.data.loggedAt) - Date.parse(b.data.loggedAt))
      .map((w) => ({ date: day(w), time: formatPace(w.data.seconds) }));
    const timed = swims.filter((w) => w.data.seconds && w.data.reps <= 1 && w.data.distanceM >= 100);
    const bestPace = timed.map((w) => per100(w.data.distanceM, w.data.seconds)).filter((p): p is number => p != null).sort((a, b) => a - b)[0];
    return {
      weeks: byWeek,
      longestContinuousM: longestContinuous(swims.map((w) => w.data as SwimEntry)),
      bestPacePer100: bestPace == null ? null : formatPace(bestPace),
      cssTests,
      hundredTests: hundreds,
    };
  }

  recovery(days = 14) {
    const today = this.clock.day();
    return Array.from({ length: days }, (_, i) => today.minus({ days: i }))
      .map((d) => ({ date: this.clock.dayKey(d), ...(this.bestRecovery(d) ?? { score: null }) }))
      .filter((r) => r.score != null);
  }

  // MARK: Consistency (mirrors Stats.swift on the phone)

  weekScoreFor(start: DateTime) {
    const end = start.plus({ weeks: 1 });
    const inWeek = this.store.all('scheduledSessions').filter((s) => {
      const t = Date.parse(s.data.date);
      const session = this.store.get('plannedSessions', s.data.plannedSessionId);
      return t >= start.toMillis() && t < end.toMillis() && session?.data.kind !== 'minimum';
    });
    const planned = new Set(inWeek.map((s) => s.data.plannedSessionId));
    // Template sessions not yet turned into entries still count as planned.
    for (let i = 0; i < 7; i++) for (const e of this.dayEntries(start.plus({ days: i }))) if (!e.scheduled && e.session.data.kind !== 'minimum') planned.add(e.session.id);
    const done = new Set(inWeek.filter((s) => COUNTS.has(s.data.status)).map((s) => s.data.plannedSessionId));
    const rested = new Set(inWeek.filter((s) => this.eventsFor(s.id).some((e) => e.kind === 'rest')).map((s) => s.data.plannedSessionId));
    const logs = this.logsBetween(start, end).filter((l) => l.data.endedAt);
    const imported = this.countedActivities(start, end);
    const days = new Set([
      ...logs.map((l) => this.clock.dayKey(this.clock.instant(l.data.startedAt))),
      ...imported.map((a) => this.clock.dayKey(this.clock.instant(a.data.startAt))),
    ]);
    return weekScore({
      planned: planned.size,
      engineRested: rested.size,
      done: done.size,
      imported: importedSessions(imported.map((a) => ({ day: this.clock.dayKey(this.clock.instant(a.data.startAt)), family: a.data.sportFamily }))),
      minimum: inWeek.filter((s) => s.data.status === 'minimum').length,
      minutes:
        logs.reduce((m, l) => m + Math.round((Date.parse(l.data.endedAt) - Date.parse(l.data.startedAt)) / 60000), 0) +
        imported.reduce((m, a) => m + Math.round(Number(a.data.movingSeconds ?? 0) / 60), 0),
      trainingDays: days.size,
    });
  }

  /** The training day now belongs to: today, or yesterday until 4 am. */
  trainingDay(): DateTime {
    return this.clock.now().minus({ hours: DAY_END_HOUR }).startOf('day');
  }

  /** Something that counts was done between two instants: a finished log or a counted activity. */
  private didSomething(from: DateTime, to: DateTime): boolean {
    return this.logsBetween(from, to).some((l) => l.data.endedAt) || this.countedActivities(from, to).length > 0;
  }

  /**
   * A day's state. Workouts started before 4 am are left to `credit` (they may belong to the
   * day before), so only 4 am to midnight counts here.
   */
  dayState(day: DateTime): DayState {
    const today = this.trainingDay();
    const entries = this.scheduledOn(day).filter((s) => this.store.get('plannedSessions', s.data.plannedSessionId)?.data.kind !== 'minimum');
    const logged = this.didSomething(day.plus({ hours: DAY_END_HOUR }), day.plus({ days: 1 }));
    if (logged || entries.some((s) => COUNTS.has(s.data.status))) return 'met';
    if (day.toMillis() === today.toMillis()) {
      const open = entries.filter((s) => s.data.status === 'planned' || s.data.status === 'inProgress');
      return open.length === 0 && entries.every((s) => s.data.status === 'dropped') ? 'rest' : 'open';
    }
    if (entries.some((s) => s.data.status === 'missed' || s.data.status === 'planned')) return 'missed';
    return 'rest';
  }

  /** Imported activities that count on their own: switched on, and not a workout logged in Chalk. */
  countedActivities(from: DateTime, to: DateTime): Rec[] {
    return this.store.all('activities').filter((a) => {
      const t = Date.parse(a.data.startAt);
      return t >= from.toMillis() && t < to.toMillis() && a.data.countsTowardConsistency !== false && !a.data.workoutLogId;
    });
  }

  activities(from?: string, to?: string) {
    const start = from ? this.clock.day(from) : this.clock.day().minus({ days: 27 });
    const end = (to ? this.clock.day(to) : this.clock.day()).plus({ days: 1 });
    return this.store
      .all('activities')
      .filter((a) => {
        const t = Date.parse(a.data.startAt);
        return t >= start.toMillis() && t < end.toMillis();
      })
      .sort((a, b) => Date.parse(a.data.startAt) - Date.parse(b.data.startAt))
      .map((a) => ({
        id: a.id,
        date: this.clock.dayKey(this.clock.instant(a.data.startAt)),
        start: this.clock.instant(a.data.startAt).toFormat('HH:mm'),
        sport: SPORT_LABEL[a.data.sport] ?? a.data.sport,
        name: a.data.name,
        minutes: Math.round(Number(a.data.movingSeconds ?? 0) / 60),
        distanceKm: a.data.distanceM != null ? Math.round(a.data.distanceM / 100) / 10 : undefined,
        elevationM: a.data.elevationM ?? undefined,
        avgHR: a.data.avgHR ?? undefined,
        maxHR: a.data.maxHR ?? undefined,
        hrZoneMinutes: Array.isArray(a.data.hrZoneSeconds) ? a.data.hrZoneSeconds.map((s: number) => Math.round(s / 6) / 10) : undefined,
        strain: a.data.strain ?? undefined,
        sources: a.data.sources,
        counts: a.data.countsTowardConsistency !== false,
        loggedInChalk: a.data.workoutLogId ? 'Also logged in Chalk; counted once, as the log.' : undefined,
      }));
  }

  setActivityCounts(activityId: string, counts: boolean) {
    const a = this.store.get('activities', activityId);
    if (!a || a.deletedAt) throw new UserError(`No activity ${activityId}. list_activities gives the ids.`);
    this.store.patch('activities', activityId, { countsTowardConsistency: counts }, 'mcp', counts ? 'counts again' : 'excluded from consistency');
    return { id: activityId, counts };
  }

  currentStreak(): number {
    return this.streakRun().current;
  }

  /** The streak with the 4 am day end and the earned freeze (metrics.ts `credit` and `run`). */
  streakRun() {
    const starts = [...this.store.all('plans').map((p) => Date.parse(p.data.startDate)), ...this.store.all('workoutLogs').map((l) => Date.parse(l.data.startedAt))];
    if (!starts.length) return run([]);
    const first = this.clock.day(new Date(Math.min(...starts)).toISOString());
    const days: DateTime[] = [];
    for (let d = this.trainingDay(); d >= first && days.length < 400; d = d.minus({ days: 1 })) days.push(d);
    const late = days.map((d) => this.didSomething(d.plus({ days: 1 }), d.plus({ days: 1, hours: DAY_END_HOUR })));
    const states = credit(days.map((d) => this.dayState(d)), late);
    // A freeze is earned on the day a week reaches its session target.
    const earns = new Set<string>();
    for (const weekStart of new Set(days.map((d) => this.clock.dayKey(this.clock.weekStart(d))))) {
      const start = this.clock.day(weekStart);
      const target = this.weekScoreFor(start).target;
      const perDay = Array.from({ length: 7 }, (_, i) => {
        const d = start.plus({ days: i });
        const done = this.scheduledOn(d).filter(
          (s) => COUNTS.has(s.data.status) && this.store.get('plannedSessions', s.data.plannedSessionId)?.data.kind !== 'minimum',
        ).length;
        const other = importedSessions(this.countedActivities(d, d.plus({ days: 1 })).map((a) => ({ day: weekStart, family: a.data.sportFamily })));
        return done + other;
      });
      const reached = targetReached(target, perDay);
      if (reached != null) earns.add(this.clock.dayKey(start.plus({ days: reached })));
    }
    return run(days.map((d, i) => ({ state: states[i], earnsFreeze: earns.has(this.clock.dayKey(d)) })).reverse());
  }

  consistency(weeks = 8) {
    const thisWeek = this.clock.weekStart();
    const s = this.streakRun();
    return {
      streak: s.current,
      longestStreak: s.longest,
      freezeHeld: s.freezeHeld,
      weeks: Array.from({ length: weeks }, (_, i) => thisWeek.minus({ weeks: weeks - 1 - i })).map((start) => ({
        weekStart: this.clock.dayKey(start),
        ...this.weekScoreFor(start),
      })),
    };
  }

  adaptations(from?: string, to?: string) {
    const end = to ? this.clock.day(to).plus({ days: 1 }) : this.clock.now().plus({ days: 1 });
    const start = from ? this.clock.day(from) : this.clock.weekStart();
    return this.store
      .all('adaptationEvents')
      .filter((e) => Date.parse(e.data.createdAt) >= start.toMillis() && Date.parse(e.data.createdAt) < end.toMillis())
      .sort((a, b) => Date.parse(a.data.createdAt) - Date.parse(b.data.createdAt))
      .map((e) => ({
        at: this.clock.instant(e.data.createdAt).toISO(),
        rule: e.data.ruleId,
        kind: e.data.kind,
        message: e.data.message,
        undone: !!e.data.undoneAt,
        scheduledSessionId: e.data.scheduledSessionId,
      }));
  }

  weeklyReview(weekOf?: string) {
    const start = this.clock.weekStart(weekOf);
    const end = start.plus({ weeks: 1 });
    const week = this.week(this.clock.dayKey(start));
    const live = this.liveLogIds();
    const before = (iso: string) => Date.parse(iso) < start.toMillis();
    const inWeek = (iso: string) => Date.parse(iso) >= start.toMillis() && Date.parse(iso) < end.toMillis();

    const records: string[] = [];
    const sets = this.store.all('setLogs').filter((s) => live.has(s.data.workoutLogId) && !s.data.isWarmup);
    for (const [exerciseId, list] of Object.entries(Object.groupBy(sets.filter((s) => inWeek(s.data.loggedAt)), (s) => s.data.exerciseId as string))) {
      const history = sets.filter((s) => s.data.exerciseId === exerciseId && before(s.data.loggedAt));
      if (!history.length) continue;
      const beats = (list ?? []).filter((c) => !history.some((h) => h.data.weightLb >= c.data.weightLb && h.data.reps >= c.data.reps));
      const best = beats.sort((a, b) => oneRepMax(b.data.weightLb, b.data.reps) - oneRepMax(a.data.weightLb, a.data.reps))[0];
      if (best) records.push(`${this.exerciseName(exerciseId)}: ${best.data.reps} at ${best.data.weightLb} lb`);
    }

    const checkIns = this.store.all('shoulderCheckIns').filter((c) => inWeek(c.data.date)).map((c) => ({
      date: this.clock.dayKey(this.clock.instant(c.data.date)),
      pain: c.data.pain,
      note: c.data.note || undefined,
    }));
    const recovery = Array.from({ length: 7 }, (_, i) => this.bestRecovery(start.plus({ days: i }))).filter((r) => r != null);
    return {
      weekStart: week.weekStart,
      score: week.score,
      streak: week.streak,
      days: week.days,
      adaptations: this.adaptations(this.clock.dayKey(start), this.clock.dayKey(end.minus({ days: 1 }))),
      records,
      shoulderCheckIns: checkIns,
      recovery: recovery.length
        ? { days: recovery.length, average: Math.round(recovery.reduce((s, r) => s + r!.score, 0) / recovery.length), lowest: Math.min(...recovery.map((r) => r!.score)) }
        : null,
    };
  }

  exerciseList() {
    return this.exercises().map((e) => ({
      id: e.id,
      name: e.data.name,
      category: e.data.category,
      equipment: e.data.equipment || undefined,
      measure: e.data.measure,
      shoulderRisk: e.data.shoulderRisk,
      cautionNote: e.data.cautionNote || undefined,
      substitutes: (e.data.substitutionIds ?? []).map((id: string) => this.exerciseName(id)),
      pattern: e.data.pattern ?? undefined,
    }));
  }

  shoulderStatus() {
    const track = this.store.all('prehabTracks')[0];
    const stages = track ? this.sortBy(this.store.where('prehabStages', 'trackId', track.id), 'index') : [];
    const settings = this.store.all('settings')[0];
    const until = settings?.data.shoulderAutoUntil;
    return {
      prehabStage: track ? track.data.currentStageIndex + 1 : null,
      stageCount: stages.length,
      cleanSessionsInARow: track?.data.cleanSessionsInARow ?? 0,
      stages: stages.map((s) => ({
        stage: s.data.index + 1,
        name: s.data.name,
        current: track?.data.currentStageIndex === s.data.index,
        items: (s.data.items ?? []).map((i: Data) => `${this.exerciseName(i.exerciseId)} ${i.sets} × ${i.amount}`),
      })),
      autoSubstituteUntil: until && Date.parse(until) > Date.now() ? this.clock.instant(until).toISODate() : null,
      recentCheckIns: this.store
        .all('shoulderCheckIns')
        .sort((a, b) => Date.parse(b.data.date) - Date.parse(a.data.date))
        .slice(0, 10)
        .map((c) => ({ date: this.clock.dayKey(this.clock.instant(c.data.date)), pain: c.data.pain, note: c.data.note || undefined })),
      riskyExercises: this.exercises()
        .filter((e) => e.data.shoulderRisk !== 'none')
        .map((e) => ({ name: e.data.name, risk: e.data.shoulderRisk, substitutes: (e.data.substitutionIds ?? []).map((id: string) => this.exerciseName(id)) })),
      rules: 'Pain of 3 or more swaps risky moves for 7 days and steps prehab back a stage. Two clean prehab sessions in a row move it up.',
    };
  }

  // MARK: Plan writes

  private writeSession(weekId: string, spec: SessionSpec, order: number, existingId?: string): Rec {
    if (spec.dayOffset != null && (spec.dayOffset < 0 || spec.dayOffset > 6)) throw new UserError('dayOffset is 0 (Monday) to 6 (Sunday), or null.');
    // Resolve every exercise first so a bad name changes nothing.
    const resolved = spec.blocks.map((b) => (b.exercises ?? []).map((e) => this.exercise(e.exercise)));
    const id = existingId ?? newId();
    const session = this.put('plannedSessions', id, {
      weekId,
      dayOffset: spec.dayOffset,
      order: spec.dayOffset ?? 99 + order,
      name: spec.name,
      detail: spec.detail ?? '',
      kind: spec.kind,
      intensity: spec.intensity,
      priority: spec.priority ?? 2,
      estimatedMinutes: spec.estimatedMinutes,
      stressesShoulder: spec.stressesShoulder ?? false,
      stressesFingers: spec.stressesFingers ?? spec.kind === 'climb',
      place: spec.place ?? (spec.kind === 'climb' ? 'Climbing gym' : 'Commercial gym'),
      notes: spec.notes ?? '',
      deletedAt: null,
    });
    spec.blocks.forEach((b, bi) => {
      const blockId = newId();
      const h = b.hang;
      if (b.type === 'hangboard' && !h) throw new UserError('A hangboard block needs hang: {edgeMm, grip, hangSeconds, restSeconds, reps, sets}.');
      const c = b.type === 'circuit' ? b.circuit : null;
      if (b.type === 'circuit' && !c) throw new UserError('A circuit block needs circuit: {style, rounds, perRound, workSeconds?, restSeconds?, roundRestSeconds?}.');
      if (c && c.style !== 'rounds' && !c.workSeconds) throw new UserError('On-the-minute and timed circuits need workSeconds.');
      const w = b.type === 'swim' ? b.swim : null;
      if (b.type === 'swim' && !w) throw new UserError('A swim block needs swim: {role, distanceM, reps?, stroke?, restSeconds?, effort?, gear?, drill?}.');
      // Circuits share the hangboard timing fields: rounds in sets, per round in reps, work in hangSeconds.
      this.put('plannedBlocks', blockId, {
        sessionId: id, order: bi, type: b.type, notes: b.notes ?? '',
        targetGrade: b.targetGrade ?? null, targetMinutes: b.targetMinutes ?? null,
        edgeMm: h?.edgeMm ?? null, grip: h?.grip ?? null, loadLb: h?.loadLb ?? (h ? 0 : null),
        hangSeconds: h?.hangSeconds ?? c?.workSeconds ?? null, restSeconds: h?.restSeconds ?? c?.restSeconds ?? null,
        reps: h?.reps ?? c?.perRound ?? null, sets: h?.sets ?? c?.rounds ?? null,
        setRestSeconds: h ? (h.setRestSeconds ?? 180) : c ? (c.roundRestSeconds ?? 240) : null,
        circuit: c?.style ?? null,
        // Swim blocks keep repeats in reps, rest in restSeconds and a send-off in hangSeconds.
        ...(w
          ? {
              reps: w.reps ?? 1, restSeconds: w.restSeconds ?? 0, hangSeconds: w.sendOffSeconds ?? null,
              swimRole: w.role, swimStroke: w.stroke ?? (w.drill ? 'drill' : 'free'), swimDistanceM: w.distanceM,
              swimEffort: w.effort ?? 'easy', swimGear: w.gear ?? [], swimDrill: w.drill ?? null,
            }
          : { swimRole: null, swimStroke: null, swimDistanceM: null, swimEffort: null, swimGear: null, swimDrill: null }),
        deletedAt: null,
      });
      (b.exercises ?? []).forEach((e, ei) => {
        this.put('plannedExercises', newId(), {
          blockId, order: ei, exerciseId: resolved[bi][ei].id, sets: e.sets, repMin: e.repMin, repMax: Math.max(e.repMin, e.repMax ?? e.repMin),
          targetLoadLb: e.targetLoadLb ?? null, rpeTarget: e.rpeTarget ?? null, restSeconds: e.restSeconds ?? 90,
          progression: e.progression ?? 'doubleProgression', deletedAt: null,
        });
      });
    });
    return session;
  }

  private removeSessionContents(sessionId: string) {
    for (const b of this.blocks(sessionId)) {
      for (const pe of this.plannedExercises(b.id)) this.store.remove('plannedExercises', pe.id, 'mcp');
      this.store.remove('plannedBlocks', b.id, 'mcp');
    }
  }

  /**
   * When the active plan changes, the old plan's upcoming entries that have not happened
   * yet come off the calendar. Anything done, missed or in the past stays as history.
   */
  private retireOtherPlansEntries(activePlanId: string) {
    const today = this.clock.day().toMillis();
    let removed = 0;
    for (const s of this.store.all('scheduledSessions')) {
      if (s.data.status !== 'planned' || Date.parse(s.data.date) < today) continue;
      const session = this.store.get('plannedSessions', s.data.plannedSessionId);
      if (!session || session.data.kind === 'minimum') continue;
      const week = this.store.get('planWeeks', session.data.weekId);
      if (week && week.data.planId !== activePlanId) {
        this.store.remove('scheduledSessions', s.id, 'mcp', 'plan changed');
        removed++;
      }
    }
    return removed;
  }

  // MARK: Blocks (Phase 8)

  /** The phase of the week containing `day`. Mirrors ChalkKit `Periodization.position`; a template week's own phase or deload flag wins. */
  blockPosition(plan: Rec, day: DateTime) {
    const phases: string[] = Array.isArray(plan.data.phases) && plan.data.phases.length ? plan.data.phases : DEFAULT_PHASES;
    const first = this.clock.weekStart(this.clock.instant(plan.data.blockStart ?? plan.data.startDate));
    const offset = Math.floor(this.clock.weekStart(day).diff(first, 'days').days / 7);
    const index = offset <= 0 ? 0 : offset % phases.length;
    const cycleStart = this.clock.weekStart(day).minus({ weeks: offset <= 0 ? 0 : index });
    const template = this.templateWeek(day);
    let override = template && template.plan.id === plan.id ? (template.week.data.phase ?? (template.week.data.isDeload ? 'deload' : null)) : null;
    // B4: the phone turned this week into a deload after a run of red recovery (undoable there).
    const weekKey = stableId(`week|${this.clock.dayKey(this.clock.weekStart(day))}`);
    const forced = this.store.where('adaptationEvents', 'scheduledSessionId', weekKey)
      .some((e) => !e.deletedAt && e.data.kind === 'phase' && !e.data.undoneAt);
    if (forced) override = 'deload';
    return { phase: (override ?? phases[index]) as string, week: index, length: phases.length, phases, cycleStart, forcedDeload: forced };
  }

  blockSummary(plan: Rec) {
    const p = this.blockPosition(plan, this.clock.now());
    return {
      phases: p.phases,
      blockStart: this.clock.dayKey(this.clock.weekStart(this.clock.instant(plan.data.blockStart ?? plan.data.startDate))),
      thisWeek: { phase: p.phase, week: p.week + 1, of: p.length },
      cycleStarted: this.clock.dayKey(p.cycleStart),
      cycleEnds: this.clock.dayKey(p.cycleStart.plus({ weeks: p.length }).minus({ days: 1 })),
      focus: plan.data.focusNote ?? undefined,
    };
  }

  /** Sets the active plan's block: its phase pattern, the Monday it counts from, and its focus. */
  setBlock(input: { phases: (typeof PHASES)[number][]; blockStart?: string; focus?: string }) {
    return this.store.transaction(() => {
      const plan = this.activePlan();
      if (!plan) throw new UserError('There is no active plan.');
      if (!input.phases.length || input.phases.length > 12) throw new UserError('A block has 1 to 12 weeks.');
      const patch: Data = { phases: input.phases };
      if (input.blockStart) patch.blockStart = this.clock.iso(this.clock.weekStart(input.blockStart));
      if (input.focus !== undefined) patch.focusNote = input.focus;
      this.store.patch('plans', plan.id, patch, 'mcp', 'block set');
      return this.blockSummary(this.store.get('plans', plan.id)!);
    });
  }

  /** Everything Claude needs to judge a block and write the next one. */
  blockReview(weeks = 8) {
    const plan = this.activePlan();
    if (!plan) throw new UserError('There is no active plan.');
    const now = this.clock.now();
    const thisWeek = this.clock.weekStart(now);
    const position = this.blockPosition(plan, now);

    const live = this.liveLogIds();
    const patternOf = new Map(this.exercises().map((e) => [e.id, (e.data.pattern as string | undefined) ?? null]));
    const samples = this.store.all('setLogs')
      .filter((s) => live.has(s.data.workoutLogId) && !s.data.isWarmup)
      .map((s) => {
        const ago = Math.floor(thisWeek.diff(this.clock.weekStart(this.clock.instant(s.data.loggedAt)), 'days').days / 7);
        return { week: weeks - 1 - ago, pattern: patternOf.get(s.data.exerciseId) ?? '', reps: s.data.reps, weight: s.data.weightLb, rpe: s.data.rpe ?? null };
      })
      .filter((s) => s.pattern && s.week >= 0);
    const strength = strengthByPattern(samples, weeks).map((t) => ({
      pattern: t.pattern,
      weeklyBestEstimatedMaxLb: t.weekly,
      change4Weeks: t.change4,
      change8Weeks: t.change8,
      stalled: t.stalled,
    }));

    const weeksOfBlock = Array.from({ length: position.week + 1 }, (_, i) => {
      const start = position.cycleStart.plus({ weeks: i });
      const recovery = Array.from({ length: 7 }, (_, d) => this.bestRecovery(start.plus({ days: d }))).filter((r) => r != null);
      return {
        weekStart: this.clock.dayKey(start),
        phase: this.blockPosition(plan, start).phase,
        score: this.weekScoreFor(start),
        recoveryAverage: recovery.length ? Math.round(recovery.reduce((s, r) => s + r!.score, 0) / recovery.length) : null,
      };
    });

    const since = position.cycleStart.minus({ weeks: position.length }).toMillis();
    const steps = this.store.all('progressionSteps')
      .filter((p) => Date.parse(p.data.createdAt) >= since)
      .map((p) => ({ from: this.exerciseName(p.data.exerciseId), to: this.exerciseName(p.data.toExerciseId), kind: p.data.kind, status: p.data.status, reason: p.data.reason }));

    return {
      plan: plan.data.name,
      block: this.blockSummary(plan),
      weeks: weeksOfBlock,
      strengthByMovement: strength,
      stalledMovements: strength.filter((s) => s.stalled).map((s) => s.pattern),
      progressionSteps: steps,
      adaptations: this.adaptations(this.clock.dayKey(position.cycleStart), this.clock.dayKey(now)),
      notes: 'Estimated max counts reps in reserve from RPE. Movements need weighted sets in two weeks to show.',
    };
  }

  createPlan(input: { name: string; goal?: string; startDate: string; notes?: string; activate?: boolean; weeks: WeekSpec[] }) {
    return this.store.transaction(() => {
      const planId = newId();
      const start = this.clock.weekStart(input.startDate);
      const activate = input.activate ?? true;
      if (activate) for (const p of this.store.all('plans').filter((p) => p.data.isActive)) this.store.patch('plans', p.id, { isActive: false }, 'mcp');
      this.put('plans', planId, { name: input.name, goal: input.goal ?? '', startDate: this.clock.iso(start), isActive: activate, author: 'claude', notes: input.notes ?? '', deletedAt: null });
      for (const w of input.weeks) {
        const weekId = newId();
        this.put('planWeeks', weekId, { planId, index: w.index, focus: w.focus ?? '', isDeload: w.isDeload ?? false, deletedAt: null });
        w.sessions.forEach((s, i) => this.writeSession(weekId, s, i));
      }
      const retired = activate ? this.retireOtherPlansEntries(planId) : 0;
      return { planId, ...this.plan(planId), upcomingEntriesFromOldPlanRemoved: retired };
    });
  }

  updatePlan(planId: string, fields: { name?: string; goal?: string; startDate?: string; notes?: string; isActive?: boolean }) {
    return this.store.transaction(() => {
      const plan = this.store.get('plans', planId);
      if (!plan || plan.deletedAt) throw new UserError(`No plan ${planId}.`);
      const patch: Data = { ...fields };
      if (fields.startDate) patch.startDate = this.clock.iso(this.clock.weekStart(fields.startDate));
      if (fields.isActive) for (const p of this.store.all('plans').filter((p) => p.data.isActive && p.id !== planId)) this.store.patch('plans', p.id, { isActive: false }, 'mcp');
      this.store.patch('plans', planId, patch, 'mcp');
      if (fields.isActive) this.retireOtherPlansEntries(planId);
      return this.plan(planId);
    });
  }

  /** Replaces one template week's sessions (creating the week if it is new). */
  setWeek(planId: string, spec: WeekSpec) {
    return this.store.transaction(() => {
      if (!this.store.get('plans', planId)) throw new UserError(`No plan ${planId}.`);
      let week = this.weeks(planId).find((w) => w.data.index === spec.index);
      if (week) {
        this.store.patch('planWeeks', week.id, { focus: spec.focus ?? week.data.focus, isDeload: spec.isDeload ?? week.data.isDeload, phase: spec.phase ?? week.data.phase ?? null }, 'mcp');
        // Saved sessions and routines (no day) stay unless asked: they are the user's library.
        for (const s of this.sessions(week.id).filter((s) => s.data.kind !== 'minimum' && (spec.replaceSaved || s.data.dayOffset != null))) {
          this.removeSessionContents(s.id);
          this.store.remove('plannedSessions', s.id, 'mcp');
        }
      } else {
        week = this.put('planWeeks', newId(), { planId, index: spec.index, focus: spec.focus ?? '', isDeload: spec.isDeload ?? false, phase: spec.phase ?? null, deletedAt: null });
      }
      spec.sessions.forEach((s, i) => this.writeSession(week!.id, s, i));
      return this.plan(planId).weeks.find((w) => w.index === spec.index);
    });
  }

  /** Adds a session to a week, or replaces one (its blocks are rewritten). */
  upsertSession(weekId: string, spec: SessionSpec, sessionId?: string) {
    return this.store.transaction(() => {
      if (!this.store.get('planWeeks', weekId)) throw new UserError(`No plan week ${weekId}.`);
      if (sessionId) {
        if (!this.store.get('plannedSessions', sessionId)) throw new UserError(`No session ${sessionId}.`);
        this.removeSessionContents(sessionId);
      }
      const session = this.writeSession(weekId, spec, this.sessions(weekId).length, sessionId);
      return this.sessionTree(session);
    });
  }

  deleteSession(sessionId: string) {
    return this.store.transaction(() => {
      const session = this.store.get('plannedSessions', sessionId);
      if (!session || session.deletedAt) throw new UserError(`No session ${sessionId}.`);
      this.removeSessionContents(sessionId);
      this.store.remove('plannedSessions', sessionId, 'mcp');
      const today = this.clock.day().toMillis();
      let cleared = 0;
      for (const s of this.store.where('scheduledSessions', 'plannedSessionId', sessionId)) {
        if (s.data.status === 'planned' && Date.parse(s.data.date) >= today) {
          this.store.remove('scheduledSessions', s.id, 'mcp');
          cleared++;
        }
      }
      return { deleted: session.data.name, upcomingEntriesRemoved: cleared };
    });
  }

  upsertExercise(input: {
    id?: string; name: string; category: (typeof CATEGORIES)[number]; equipment?: string; muscleGroups?: string[];
    shoulderRisk?: (typeof RISKS)[number]; cautionNote?: string; substitutes?: string[]; measure?: 'reps' | 'seconds';
    defaultIncrement?: number; cue?: string; pattern?: (typeof PATTERNS)[number];
  }) {
    return this.store.transaction(() => {
      const existing = input.id ? this.store.get('exercises', input.id.toUpperCase()) : this.exercises().find((e) => String(e.data.name).toLowerCase() === input.name.toLowerCase());
      const subs = (input.substitutes ?? []).map((s) => this.exercise(s).id);
      const risk = input.shoulderRisk ?? existing?.data.shoulderRisk ?? 'none';
      if (risk !== 'none' && !subs.length && !(existing?.data.substitutionIds ?? []).length) {
        throw new UserError('A shoulder-risk exercise needs at least one substitute, so the app has something to swap to.');
      }
      const id = existing?.id ?? newId();
      this.put('exercises', id, {
        ...(existing?.data ?? {}),
        name: input.name,
        category: input.category,
        equipment: input.equipment ?? existing?.data.equipment ?? '',
        muscleGroups: input.muscleGroups ?? existing?.data.muscleGroups ?? [],
        shoulderRisk: risk,
        substitutionIds: input.substitutes ? subs : existing?.data.substitutionIds ?? [],
        cautionNote: input.cautionNote ?? existing?.data.cautionNote ?? '',
        measure: input.measure ?? existing?.data.measure ?? 'reps',
        defaultIncrement: input.defaultIncrement ?? existing?.data.defaultIncrement ?? 5,
        cue: input.cue ?? existing?.data.cue ?? '',
        pattern: input.pattern ?? existing?.data.pattern ?? null,
        deletedAt: null,
      });
      return this.exerciseList().find((e) => e.id === id);
    });
  }

  setPrehabStage(stage: number) {
    const track = this.store.all('prehabTracks')[0];
    if (!track) throw new UserError('There is no prehab track yet. Open the app once so it syncs.');
    const count = this.store.where('prehabStages', 'trackId', track.id).length;
    if (stage < 1 || stage > count) throw new UserError(`Stage is 1 to ${count}.`);
    this.store.patch('prehabTracks', track.id, { currentStageIndex: stage - 1, cleanSessionsInARow: 0 }, 'mcp');
    return this.shoulderStatus();
  }

  // MARK: Schedule writes

  private findPlannedSession(ref: { plannedSessionId?: string; sessionName?: string }, day?: DateTime): Rec {
    if (ref.plannedSessionId) {
      const s = this.store.get('plannedSessions', ref.plannedSessionId.toUpperCase());
      if (!s || s.deletedAt) throw new UserError(`No session ${ref.plannedSessionId}.`);
      return s;
    }
    const name = ref.sessionName?.trim().toLowerCase();
    if (!name) throw new UserError('Give plannedSessionId or sessionName.');
    const week = day ? this.templateWeek(day) : null;
    const pool = week ? this.sessions(week.week.id) : this.store.all('plannedSessions');
    const matches = pool.filter((s) => String(s.data.name).toLowerCase() === name || (s.data.kind === 'minimum' && name.includes('minimum')));
    if (matches.length !== 1) {
      throw new UserError(`"${ref.sessionName}" matches ${matches.length} sessions. Use plannedSessionId from get_week or get_plan.`);
    }
    return matches[0];
  }

  /**
   * Puts a clock time on a session on a day. Book the time in Planner first and pass its
   * event id. Creates the day's entry if the phone has not yet.
   */
  scheduleSession(input: { plannedSessionId?: string; sessionName?: string; date: string; start: string; end?: string; plannerEventId?: string }) {
    return this.store.transaction(() => {
      const day = this.clock.day(input.date);
      const session = this.findPlannedSession(input, day);
      const start = input.start.includes('T') ? this.clock.instant(input.start) : this.clock.at(day, input.start);
      const end = input.end
        ? (input.end.includes('T') ? this.clock.instant(input.end) : this.clock.at(day, input.end))
        : start.plus({ minutes: session.data.estimatedMinutes ?? 60 });
      if (end <= start) throw new UserError('The end is before the start.');
      const existing = this.scheduledOn(day).find((s) => s.data.plannedSessionId === session.id);
      const fields = { startAt: this.clock.iso(start), endAt: this.clock.iso(end), plannerEventId: input.plannerEventId ?? null };
      let rec: Rec;
      if (existing) {
        if (COUNTS.has(existing.data.status)) throw new UserError(`${session.data.name} on ${this.clock.label(day)} is already done.`);
        rec = this.store.patch('scheduledSessions', existing.id, fields, 'mcp');
      } else {
        const id = scheduledId(session.id, this.clock.dayKey(day));
        const prior = this.store.get('scheduledSessions', id);
        rec = this.put('scheduledSessions', id, {
          ...(prior?.data ?? {}), plannedSessionId: session.id, date: this.clock.iso(day), status: 'planned',
          origin: prior?.data.origin ?? 'claude', ...fields, deletedAt: null,
        });
      }
      return { scheduledSessionId: rec.id, session: session.data.name, date: this.clock.dayKey(day), start: start.toISO(), end: end.toISO(), plannerEventId: fields.plannerEventId };
    });
  }

  unscheduleSession(scheduledSessionId: string) {
    const s = this.store.get('scheduledSessions', scheduledSessionId.toUpperCase());
    if (!s || s.deletedAt) throw new UserError(`No scheduled session ${scheduledSessionId}.`);
    this.store.patch('scheduledSessions', s.id, { startAt: null, endAt: null, plannerEventId: null }, 'mcp');
    return { scheduledSessionId: s.id, cleared: true };
  }

  /** Moves a planned (not yet done) session to another day, optionally with a time. */
  moveSession(input: { scheduledSessionId: string; toDate: string; start?: string; end?: string; plannerEventId?: string }) {
    return this.store.transaction(() => {
      const s = this.store.get('scheduledSessions', input.scheduledSessionId.toUpperCase());
      if (!s || s.deletedAt) throw new UserError(`No scheduled session ${input.scheduledSessionId}.`);
      if (s.data.status !== 'planned') throw new UserError(`It is ${s.data.status}; only planned sessions move.`);
      const session = this.store.get('plannedSessions', s.data.plannedSessionId);
      const day = this.clock.day(input.toDate);
      const start = input.start ? (input.start.includes('T') ? this.clock.instant(input.start) : this.clock.at(day, input.start)) : null;
      const end = start ? (input.end ? (input.end.includes('T') ? this.clock.instant(input.end) : this.clock.at(day, input.end)) : start.plus({ minutes: session?.data.estimatedMinutes ?? 60 })) : null;
      this.store.patch('scheduledSessions', s.id, {
        date: this.clock.iso(day), origin: 'claude',
        startAt: start ? this.clock.iso(start) : null, endAt: end ? this.clock.iso(end) : null,
        plannerEventId: input.plannerEventId ?? (start ? s.data.plannerEventId : null),
      }, 'mcp');
      return { scheduledSessionId: s.id, session: session?.data.name, date: this.clock.dayKey(day), start: start?.toISO() ?? null };
    });
  }

  // MARK: Log writes

  logWorkout(input: {
    startedAt: string; minutes: number; name?: string; kind?: (typeof SESSION_KINDS)[number]; plannedSessionId?: string;
    sessionRPE?: number; notes?: string;
    sets?: { exercise: string; reps: number; weightLb: number; rpe?: number }[];
    climbs?: { discipline: (typeof DISCIPLINES)[number]; grade: string; attempts: number; sent: boolean }[];
    swims?: {
      stroke?: (typeof SWIM_STROKES)[number]; reps?: number; distanceM: number; seconds?: number; rpe?: number;
      continuous?: boolean; note?: string; drill?: (typeof SWIM_DRILLS)[number]; feel?: number;
    }[];
  }) {
    return this.store.transaction(() => {
      const start = this.clock.instant(input.startedAt);
      const planned = input.plannedSessionId ? this.findPlannedSession({ plannedSessionId: input.plannedSessionId }) : null;
      const kind = input.kind ?? planned?.data.kind ?? 'lift';
      const exercises = (input.sets ?? []).map((s) => this.exercise(s.exercise));
      const day = start.startOf('day');
      const entry = planned ? this.scheduledOn(day).find((s) => s.data.plannedSessionId === planned.id) : null;
      const id = newId();
      this.put('workoutLogs', id, {
        scheduledSessionId: entry?.id ?? null, plannedSessionId: planned?.id ?? null,
        name: input.name ?? planned?.data.name ?? ({ climb: 'Climbing', swim: 'Swim' } as Record<string, string>)[kind] ?? 'Lifting', kind,
        startedAt: this.clock.iso(start), endedAt: this.clock.iso(start.plus({ minutes: input.minutes })),
        sessionRPE: input.sessionRPE ?? null, notes: input.notes ?? '', isMinimum: kind === 'minimum', entryMode: 'quick', deletedAt: null,
      });
      (input.sets ?? []).forEach((s, i) => {
        this.put('setLogs', newId(), {
          workoutLogId: id, exerciseId: exercises[i].id, order: i, reps: s.reps, weightLb: s.weightLb, rpe: s.rpe ?? null,
          isWarmup: false, plannedExerciseId: null, substitutedForExerciseId: null, loggedAt: this.clock.iso(start.plus({ minutes: i * 2 })), deletedAt: null,
        });
      });
      (input.climbs ?? []).forEach((c, i) => {
        const system = c.discipline === 'topRope' || c.discipline === 'lead' ? 'yds' : 'v';
        const index = gradeIndex(c.grade, system);
        if (index == null) throw new UserError(`"${c.grade}" is not a ${system === 'v' ? 'V-scale' : 'YDS'} grade.`);
        this.put('climbLogs', newId(), {
          workoutLogId: id, order: i, discipline: c.discipline, gradeSystem: system, gradeLabel: c.grade, gradeIndex: index,
          attempts: c.attempts, sent: c.sent, sendStyle: !c.sent ? 'none' : c.attempts <= 1 ? 'flash' : 'redpoint',
          angle: null, name: '', loggedAt: this.clock.iso(start.plus({ minutes: i * 5 })), deletedAt: null,
        });
      });
      (input.swims ?? []).forEach((w, i) => {
        const reps = w.reps ?? 1;
        const stroke = w.drill ? 'drill' : w.stroke ?? 'free';
        if (w.drill && !SWIM_DRILLS.includes(w.drill)) throw new UserError(`Unknown drill ${w.drill}. Drills: ${SWIM_DRILLS.join(', ')}.`);
        if (w.feel != null && !w.drill) throw new UserError('feel is for drill sets: give drill too.');
        this.put('swimLogs', newId(), {
          workoutLogId: id, plannedBlockId: null, order: i, stroke, reps, distanceM: w.distanceM,
          drill: w.drill ?? null, feel: w.feel ?? null,
          seconds: w.seconds ?? null, restSeconds: null, rpe: w.rpe ?? null, strokesPer25: null,
          continuous: !w.drill && (w.continuous ?? reps <= 1), note: w.note ?? '', loggedAt: this.clock.iso(start.plus({ minutes: i * 5 })), deletedAt: null,
        });
      });
      if (entry && entry.data.status === 'planned') this.store.patch('scheduledSessions', entry.id, { status: kind === 'minimum' ? 'minimum' : 'done' }, 'mcp');
      return this.logSummary(this.store.get('workoutLogs', id)!);
    });
  }

  editLog(input: { workoutLogId: string; notes?: string; sessionRPE?: number | null; startedAt?: string; minutes?: number; delete?: boolean }) {
    return this.store.transaction(() => {
      const log = this.store.get('workoutLogs', input.workoutLogId.toUpperCase());
      if (!log || log.deletedAt) throw new UserError(`No workout ${input.workoutLogId}.`);
      if (input.delete) {
        for (const kind of ['setLogs', 'climbLogs', 'hangLogs'] as const) for (const r of this.store.where(kind, 'workoutLogId', log.id)) this.store.remove(kind, r.id, 'mcp');
        this.store.remove('workoutLogs', log.id, 'mcp');
        if (log.data.scheduledSessionId) {
          const s = this.store.get('scheduledSessions', log.data.scheduledSessionId);
          if (s && COUNTS.has(s.data.status)) this.store.patch('scheduledSessions', s.id, { status: 'planned' }, 'mcp');
        }
        return { deleted: log.data.name };
      }
      const start = input.startedAt ? this.clock.instant(input.startedAt) : this.clock.instant(log.data.startedAt);
      const minutes = input.minutes ?? (log.data.endedAt ? Math.round((Date.parse(log.data.endedAt) - Date.parse(log.data.startedAt)) / 60000) : null);
      this.store.patch('workoutLogs', log.id, {
        notes: input.notes ?? log.data.notes,
        sessionRPE: input.sessionRPE === undefined ? log.data.sessionRPE : input.sessionRPE,
        startedAt: this.clock.iso(start),
        endedAt: minutes != null ? this.clock.iso(start.plus({ minutes })) : log.data.endedAt,
      }, 'mcp');
      return this.logSummary(this.store.get('workoutLogs', log.id)!);
    });
  }

  updateSettings(fields: { weeklySessionTarget?: number; recoveryGreenMin?: number; recoveryRedMax?: number; shortSleepHours?: number; reminderLeadMinutes?: number }) {
    const current = this.store.all('settings')[0];
    if (!current) throw new UserError('No settings yet. Open the app once so it syncs.');
    if ((fields.recoveryGreenMin ?? current.data.recoveryGreenMin) <= (fields.recoveryRedMax ?? current.data.recoveryRedMax)) {
      throw new UserError('recoveryGreenMin must be above recoveryRedMax.');
    }
    const rec = this.store.patch('settings', current.id, fields, 'mcp');
    const { updatedAt, deletedAt, ...rest } = rec.data;
    return rest;
  }
}

export { ACTIVE_STATUSES };
