import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StreamableHTTPServerTransport } from '@modelcontextprotocol/sdk/server/streamableHttp.js';
import type { Request, Response } from 'express';
import { z } from 'zod';
import {
  BLOCK_TYPES, CATEGORIES, CIRCUIT_STYLES, DISCIPLINES, GRIPS, INTENSITIES, PATTERNS, PHASES, PROGRESSIONS, RISKS, SESSION_KINDS,
  SWIM_DRILLS, SWIM_EFFORTS, SWIM_GEAR, SWIM_ROLES, SWIM_STROKES, type Ops,
} from './ops.js';
import { UserError } from './time.js';

const INSTRUCTIONS = `Chalk holds one person's training: climbing (about twice a week) and lifting at a commercial gym, five days a week around irregular work shifts. Goals for the next 3 to 6 months: consistency first, then climbing progression, then strength and physique.

How it works:
- The plan is a set of template weeks that repeat in order from the plan's start date. Each session has blocks (main lift, accessory, shoulder accessory, limit boulders, volume, routes, hangboard, campus, warm-up, cool-down), and lifting blocks list exercises with sets, rep range, RPE target and a progression rule.
- The phone adapts the plan to recovery and missed sessions (eases a session, swaps it with an easier one, moves or drops missed ones). These are overlays, listed as adaptations with their rule and reason. They are the phone's call; do not try to redo them, and do not rewrite the plan to undo them.
- There is a 12 minute minimum workout (shoulder prehab and mobility) that always counts.
- Swimming is programmed: a 26 week path to 1500 m without stopping and a faster 100 m, in five phases with exit tests. The pool is at the commercial gym, so swims are swim blocks at the end of lifting sessions, or a swim-only session (kind swim). After pull or push days the swim is easy technique with no pull buoy or paddles; CSS and speed sets go after leg days; climbing days have no pool. A 400 m short swim always counts. Read get_swim_summary before changing a swim, and move phases only on a passed exit test.

The shoulder needs care. Keep heavy overhead pressing, dips, wide-grip and behind-the-neck work out of plans unless an exercise has a safer substitute; every lifting day should carry shoulder accessories (face pulls, external rotation, scapular work); the prehab track progresses on its own. Check get_shoulder_status before planning pressing.

Scheduling: times live in the person's Planner. To schedule, find free time and book the block in Planner first, then call schedule_session here with the same start, end and the Planner event id. The phone reminds from these times. Dates are YYYY-MM-DD in the athlete's time zone; times are HH:MM (24 hour) or ISO 8601.

Before planning, read get_week, get_consistency and get_recovery. Write plainly in any text you add: second person, no exclamation marks, no hype.`;

/** Personal details (job, injury history) stay out of the repo: set ATHLETE_NOTES on the server. */
function instructions(): string {
  const notes = process.env.ATHLETE_NOTES?.trim();
  return notes ? `${INSTRUCTIONS}\n\nAbout the athlete: ${notes}` : INSTRUCTIONS;
}

function ok(data: unknown) {
  return { content: [{ type: 'text' as const, text: JSON.stringify(data, null, 2) }] };
}

function tool<A>(fn: (args: A) => unknown) {
  return async (args: A) => {
    try {
      return ok(await fn(args));
    } catch (err) {
      const message = err instanceof UserError ? err.message : `Something went wrong: ${(err as Error).message}`;
      return { isError: true, content: [{ type: 'text' as const, text: message }] };
    }
  };
}

const date = z.string().describe('YYYY-MM-DD in the athlete\'s time zone');
const time = z.string().describe('HH:MM (24 hour) on that day, or a full ISO 8601 timestamp');

const exerciseSpec = z.object({
  exercise: z.string().describe('Exercise name (as in list_exercises) or id'),
  sets: z.number().int().min(1).max(10),
  repMin: z.number().int().min(1).max(300).describe('Reps, or seconds for timed exercises'),
  repMax: z.number().int().min(1).max(300).optional(),
  targetLoadLb: z.number().nullable().optional().describe('Starting load; leave out to let progression set it'),
  rpeTarget: z.number().min(5).max(10).nullable().optional(),
  restSeconds: z.number().int().min(0).max(600).optional(),
  progression: z.enum(PROGRESSIONS).optional(),
});

const blockSpec = z.object({
  type: z.enum(BLOCK_TYPES),
  notes: z.string().max(500).optional(),
  targetGrade: z.string().nullable().optional().describe('Climbing blocks: V-scale for bouldering, YDS for routes'),
  targetMinutes: z.number().int().nullable().optional(),
  hang: z
    .object({
      edgeMm: z.number().int().min(4).max(50),
      grip: z.enum(GRIPS),
      loadLb: z.number().optional().describe('Added load, negative for assisted'),
      hangSeconds: z.number().int().min(1).max(60),
      restSeconds: z.number().int().min(0).max(300),
      reps: z.number().int().min(1).max(20),
      sets: z.number().int().min(1).max(10),
      setRestSeconds: z.number().int().optional(),
    })
    .nullable()
    .optional()
    .describe('Required for hangboard blocks'),
  circuit: z
    .object({
      style: z.enum(CIRCUIT_STYLES).describe('rounds: self-paced problems then rest (4x4s, linked circuits); everyInterval: start a problem every workSeconds (on-the-minute); timed: fixed work and rest (ARC, route intervals)'),
      rounds: z.number().int().min(1).max(12),
      perRound: z.number().int().min(1).max(30).describe('Problems per round, or work intervals per round when timed'),
      workSeconds: z.number().int().min(10).max(3600).optional().describe('Interval length (everyInterval) or climbing time (timed)'),
      restSeconds: z.number().int().min(0).max(900).optional().describe('Rest between timed intervals'),
      roundRestSeconds: z.number().int().min(0).max(1200).optional().describe('Rest between rounds, default 240'),
    })
    .nullable()
    .optional()
    .describe('Required for circuit blocks. openClimb blocks need nothing: climb and log as you go'),
  swim: z
    .object({
      role: z.enum(SWIM_ROLES).describe('warmup, drill, main, kick, cooldown, or test (a timed 400, 200 or 100)'),
      stroke: z.enum(SWIM_STROKES).optional().describe('free (default), back, breast, kick, pull (with the pull buoy), drill, choice'),
      reps: z.number().int().min(1).max(40).optional().describe('Repeats, default 1'),
      distanceM: z.number().int().min(25).max(3000).describe('Metres per repeat, in 25 m lengths'),
      restSeconds: z.number().int().min(0).max(300).optional().describe('Rest after each repeat; the pool has no pace clock, so prefer rest to send-offs'),
      sendOffSeconds: z.number().int().min(20).max(600).optional(),
      effort: z.enum(SWIM_EFFORTS).optional().describe('easy (3/10), steady (5/10), css (7/10, CSS pace), fast (9/10), test (for time)'),
      gear: z.array(z.enum(SWIM_GEAR)).optional().describe('Paddles only from phase 4; the phone takes them off otherwise (rule W7)'),
      drill: z.enum(SWIM_DRILLS).optional().describe('A drill card for drill sets'),
    })
    .nullable()
    .optional()
    .describe('Required for swim blocks: one swim set per block, in order. Put swim blocks at the end of a lifting session ("after: pool"), or in a swim-only session (kind swim). See docs/SWIMMING.md for the phases'),
  exercises: z.array(exerciseSpec).optional(),
});

const sessionSpec = z.object({
  dayOffset: z.number().int().min(0).max(6).nullable().describe('0 Monday to 6 Sunday'),
  name: z.string().min(1).max(60),
  detail: z.string().max(80).optional().describe('Short line under the name, e.g. "with shoulder work"'),
  kind: z.enum(SESSION_KINDS),
  intensity: z.enum(INTENSITIES),
  priority: z.number().int().min(1).max(3).optional().describe('1 highest; protects it when the week gets cut'),
  estimatedMinutes: z.number().int().min(5).max(240),
  stressesShoulder: z.boolean().optional(),
  stressesFingers: z.boolean().optional(),
  place: z.string().optional(),
  notes: z.string().max(500).optional(),
  blocks: z.array(blockSpec).min(1),
});

const weekSpec = z.object({
  index: z.number().int().min(0).max(12).describe('0 is the first week of the cycle'),
  focus: z.string().max(120).optional(),
  isDeload: z.boolean().optional(),
  phase: z.enum(PHASES).optional().describe('Overrides the block pattern for this template week'),
  replaceSaved: z.boolean().optional().describe('Also remove sessions with no day (saved sessions and routines). Off by default'),
  sessions: z.array(sessionSpec),
});

export function buildMcpServer(ops: Ops, opts: { readOnly: boolean }): McpServer {
  const server = new McpServer({ name: 'chalk', version: '0.1.0' }, { instructions: instructions() });
  const read = { readOnlyHint: true };
  const write = { readOnlyHint: false };
  const register: typeof server.registerTool = (name, config, cb) => {
    if (opts.readOnly && !config.annotations?.readOnlyHint) return undefined as never;
    return server.registerTool(name, config, cb);
  };

  // Reads

  register('get_today', {
    title: 'Today',
    description: 'A day\'s sessions with their full content, times, status and any adjustments the phone made, plus recovery and workouts logged. Defaults to today.',
    inputSchema: { date: date.optional() },
    annotations: read,
  }, tool(({ date }) => ops.today(date)));

  register('get_week', {
    title: 'Week',
    description: 'A week, Monday to Sunday: each day\'s sessions (with scheduledSessionId, plannedSessionId, time, status) and workouts, plus the consistency score and streak. Defaults to this week.',
    inputSchema: { weekOf: date.optional().describe('Any day in the week') },
    annotations: read,
  }, tool(({ weekOf }) => ops.week(weekOf)));

  register('get_plan', {
    title: 'Plan',
    description: 'The active plan (or one by id) with every template week, session, block and exercise, and the minimum workout.',
    inputSchema: { planId: z.string().optional() },
    annotations: read,
  }, tool(({ planId }) => ops.plan(planId)));

  register('list_logs', {
    title: 'Workouts',
    description: 'Logged workouts, newest first, with sets, climbs, hangs and swims. Defaults to the last four weeks.',
    inputSchema: { from: date.optional(), to: date.optional(), limit: z.number().int().min(1).max(200).optional() },
    annotations: read,
  }, tool(({ from, to, limit }) => ops.logs(from, to, limit)));

  register('get_exercise_history', {
    title: 'Exercise history',
    description: 'Recent sessions of one exercise with every working set and the best estimated one-rep max.',
    inputSchema: { exercise: z.string(), limit: z.number().int().min(1).max(50).optional() },
    annotations: read,
  }, tool(({ exercise, limit }) => ops.exerciseHistory(exercise, limit)));

  register('get_prs', {
    title: 'Records',
    description: 'Best lifting sets by estimated one-rep max, hardest sends and flashes, heaviest full hangboard sets.',
    inputSchema: {},
    annotations: read,
  }, tool(() => ops.prs()));

  register('get_climbing_summary', {
    title: 'Climbing by week',
    description: 'Climbs, sends, flashes, hardest grades and hangboard sets per week.',
    inputSchema: { weeks: z.number().int().min(1).max(52).optional() },
    annotations: read,
  }, tool(({ weeks }) => ops.climbingSummary(weeks)));

  register('get_swim_summary', {
    title: 'Swimming by week',
    description: 'Metres and swims per week, the longest swim without stopping, the best pace per 100 m, CSS tests (a 400 and a 200 on the same day) and 100 m tests. Use it to decide when the swimmer passes a phase\'s exit test (docs/SWIMMING.md section 7).',
    inputSchema: { weeks: z.number().int().min(1).max(52).optional() },
    annotations: read,
  }, tool(({ weeks }) => ops.swimSummary(weeks)));

  register('get_recovery', {
    title: 'Recovery',
    description: 'Daily recovery: score, band, source (whoop, typed in, or estimated from Health), sleep, HRV, resting HR.',
    inputSchema: { days: z.number().int().min(1).max(90).optional() },
    annotations: read,
  }, tool(({ days }) => ops.recovery(days)));

  register('list_activities', {
    title: 'Other activities',
    description: 'Workouts imported from Whoop, Strava and Apple Health (runs, rides, snowboarding and so on), merged so each is listed once, with sources. Heart rate: avgHR and maxHR in bpm, and hrZoneMinutes as minutes in Whoop zones 0 to 5 (by share of max heart rate) when Whoop recorded it. These are not programmed; they count toward consistency unless switched off. Defaults to the last four weeks.',
    inputSchema: { from: date.optional(), to: date.optional() },
    annotations: read,
  }, tool(({ from, to }) => ops.activities(from, to)));

  register('get_consistency', {
    title: 'Consistency',
    description: 'Per week: planned sessions, target after adjustments, done, imported activities that count (one per day per sport), adherence, minutes (logged plus imported), days trained; and the current streak. Imported activities never fill a planned session.',
    inputSchema: { weeks: z.number().int().min(1).max(52).optional() },
    annotations: read,
  }, tool(({ weeks }) => ops.consistency(weeks)));

  register('get_weekly_review', {
    title: 'Weekly review',
    description: 'One week in full: score, each day planned and done, every adjustment with its reason, records set, shoulder check-ins and recovery.',
    inputSchema: { weekOf: date.optional() },
    annotations: read,
  }, tool(({ weekOf }) => ops.weeklyReview(weekOf)));

  register('get_block_review', {
    title: 'Block review',
    description: 'The training block so far: phases and where this week sits, each week\'s score and recovery, strength by movement type (weekly best estimated max, change over 4 and 8 weeks, stalled flags), harder-version suggestions and what was chosen, and every adjustment. Read this before writing the next block.',
    inputSchema: { weeks: z.number().int().min(4).max(26).optional().describe('Weeks of strength history, default 8') },
    annotations: read,
  }, tool(({ weeks }) => ops.blockReview(weeks)));

  register('list_adaptations', {
    title: 'Adjustments',
    description: 'Changes the phone made to the plan (eased, swapped, moved, merged, dropped), with rule and reason. Defaults to this week.',
    inputSchema: { from: date.optional(), to: date.optional() },
    annotations: read,
  }, tool(({ from, to }) => ops.adaptations(from, to)));

  register('list_exercises', {
    title: 'Exercises',
    description: 'The exercise library with shoulder risk, caution notes and substitutes.',
    inputSchema: {},
    annotations: read,
  }, tool(() => ops.exerciseList()));

  register('get_shoulder_status', {
    title: 'Shoulder',
    description: 'Prehab stage and its exercises, whether risky moves are being swapped automatically, recent pain check-ins and the risky exercises.',
    inputSchema: {},
    annotations: read,
  }, tool(() => ops.shoulderStatus()));

  // Writes

  register('create_plan', {
    title: 'Create a plan',
    description: 'Writes a new plan: template weeks that repeat from startDate (moved back to its Monday). Activates it unless activate is false. Every exercise must exist; add new ones with upsert_exercise first.',
    inputSchema: {
      name: z.string().min(1).max(60),
      goal: z.string().max(200).optional(),
      startDate: date,
      notes: z.string().max(1000).optional(),
      activate: z.boolean().optional(),
      weeks: z.array(weekSpec).min(1).max(12),
    },
    annotations: write,
  }, tool((args) => ops.createPlan(args)));

  register('update_plan', {
    title: 'Update a plan',
    description: 'Renames, re-dates, annotates or activates a plan.',
    inputSchema: {
      planId: z.string(),
      name: z.string().optional(),
      goal: z.string().optional(),
      startDate: date.optional(),
      notes: z.string().optional(),
      isActive: z.boolean().optional(),
    },
    annotations: write,
  }, tool(({ planId, ...fields }) => ops.updatePlan(planId, fields)));

  register('set_block', {
    title: 'Set the training block',
    description: 'Sets the active plan\'s block: one phase per week, repeating (build: as written, weight climbs; intensify: main lifts a half RPE harder; deload: half the sets, easier, same weight; maintain: in season, one fewer leg accessory set). blockStart is the Monday it counts from. The phone applies phases as an overlay and never rewrites sessions.',
    inputSchema: {
      phases: z.array(z.enum(PHASES)).min(1).max(12),
      blockStart: date.optional(),
      focus: z.string().max(160).optional().describe('What this block is for, in a line'),
    },
    annotations: write,
  }, tool((args) => ops.setBlock(args)));

  register('set_week', {
    title: 'Set a template week',
    description: 'Replaces the sessions on days in one template week of a plan (creating the week if needed). The minimum workout and saved sessions with no day (the routine library) are kept unless replaceSaved is true.',
    inputSchema: { planId: z.string(), week: weekSpec },
    annotations: write,
  }, tool(({ planId, week }) => ops.setWeek(planId, week)));

  register('upsert_session', {
    title: 'Add or replace a session',
    description: 'Adds a session to a template week, or replaces one by id (its blocks are rewritten).',
    inputSchema: { weekId: z.string(), sessionId: z.string().optional(), session: sessionSpec },
    annotations: write,
  }, tool(({ weekId, sessionId, session }) => ops.upsertSession(weekId, session, sessionId)));

  register('delete_session', {
    title: 'Delete a session',
    description: 'Removes a session from its template week, and its upcoming unscheduled-or-planned entries.',
    inputSchema: { plannedSessionId: z.string() },
    annotations: write,
  }, tool(({ plannedSessionId }) => ops.deleteSession(plannedSessionId)));

  register('schedule_session', {
    title: 'Schedule a session',
    description: 'Sets the time of a session on a day, after booking it in Planner. Name the session by plannedSessionId (from get_week) or sessionName. End defaults to start plus the session\'s length.',
    inputSchema: {
      plannedSessionId: z.string().optional(),
      sessionName: z.string().optional(),
      date,
      start: time,
      end: time.optional(),
      plannerEventId: z.string().optional().describe('The Planner event id of the booked block'),
    },
    annotations: write,
  }, tool((args) => ops.scheduleSession(args)));

  register('unschedule_session', {
    title: 'Clear a session\'s time',
    description: 'Removes the time (and Planner link) from a scheduled session. The session stays on its day.',
    inputSchema: { scheduledSessionId: z.string() },
    annotations: write,
  }, tool(({ scheduledSessionId }) => ops.unscheduleSession(scheduledSessionId)));

  register('move_session', {
    title: 'Move a session',
    description: 'Moves a planned session to another day, with a new time if given. Move the Planner block too.',
    inputSchema: { scheduledSessionId: z.string(), toDate: date, start: time.optional(), end: time.optional(), plannerEventId: z.string().optional() },
    annotations: write,
  }, tool((args) => ops.moveSession(args)));

  register('upsert_exercise', {
    title: 'Add or update an exercise',
    description: 'Adds an exercise to the library or updates one (matched by id or name). Shoulder-risk exercises need at least one substitute.',
    inputSchema: {
      id: z.string().optional(),
      name: z.string().min(1).max(60),
      category: z.enum(CATEGORIES),
      equipment: z.string().optional(),
      muscleGroups: z.array(z.string()).optional(),
      shoulderRisk: z.enum(RISKS).optional(),
      cautionNote: z.string().max(200).optional(),
      substitutes: z.array(z.string()).optional().describe('Names of safer exercises, best first'),
      measure: z.enum(['reps', 'seconds']).optional(),
      defaultIncrement: z.number().min(0).max(50).optional().describe('Load step in lb; 0 for bodyweight'),
      cue: z.string().max(300).optional(),
      pattern: z.enum(PATTERNS).optional().describe('Movement pattern; picks the animated figure in the app. Omit to let the app infer it from the name.'),
    },
    annotations: write,
  }, tool((args) => ops.upsertExercise(args)));

  register('set_prehab_stage', {
    title: 'Set the prehab stage',
    description: 'Moves the shoulder prehab track to a stage (1-based). Normally it progresses on its own.',
    inputSchema: { stage: z.number().int().min(1) },
    annotations: write,
  }, tool(({ stage }) => ops.setPrehabStage(stage)));

  register('log_workout', {
    title: 'Log a workout',
    description: 'Records a workout done without the app. Links to the day\'s scheduled session when plannedSessionId is given.',
    inputSchema: {
      startedAt: time.describe('ISO 8601 timestamp'),
      minutes: z.number().int().min(1).max(600),
      name: z.string().optional(),
      kind: z.enum(SESSION_KINDS).optional(),
      plannedSessionId: z.string().optional(),
      sessionRPE: z.number().int().min(1).max(10).optional(),
      notes: z.string().max(1000).optional(),
      sets: z.array(z.object({ exercise: z.string(), reps: z.number().int().min(0), weightLb: z.number(), rpe: z.number().optional() })).optional(),
      climbs: z.array(z.object({ discipline: z.enum(DISCIPLINES), grade: z.string(), attempts: z.number().int().min(1), sent: z.boolean() })).optional(),
      swims: z.array(z.object({
        stroke: z.enum(SWIM_STROKES).optional(),
        reps: z.number().int().min(1).max(40).optional(),
        distanceM: z.number().int().min(25).max(5000).describe('Metres per repeat'),
        seconds: z.number().int().min(1).optional().describe('Time for the whole set'),
        rpe: z.number().min(1).max(10).optional(),
        continuous: z.boolean().optional().describe('Swum without stopping; defaults to true for a single repeat'),
        note: z.string().max(200).optional(),
        drill: z.enum(SWIM_DRILLS).optional().describe('The drill card id, for a drill set (stroke drill is implied)'),
        feel: z.number().int().min(1).max(5).optional().describe('How the drill felt: 1 fell apart, 2 shaky, 3 getting there, 4 smooth, 5 clicked'),
      })).optional().describe('Swim sets, for a swim after a lift (kind lift) or a swim-only workout (kind swim)'),
    },
    annotations: write,
  }, tool((args) => ops.logWorkout(args)));

  register('edit_log', {
    title: 'Edit a workout',
    description: 'Changes a logged workout\'s notes, session RPE, start or length, or deletes it.',
    inputSchema: {
      workoutLogId: z.string(),
      notes: z.string().optional(),
      sessionRPE: z.number().int().min(1).max(10).nullable().optional(),
      startedAt: time.optional(),
      minutes: z.number().int().min(1).optional(),
      delete: z.boolean().optional(),
    },
    annotations: write,
  }, tool((args) => ops.editLog(args)));

  register('set_activity_counts', {
    title: 'Count an activity or not',
    description: 'Say whether an imported activity counts toward consistency, e.g. leave out a walk the watch picked up.',
    inputSchema: { activityId: z.string(), counts: z.boolean() },
    annotations: write,
  }, tool(({ activityId, counts }) => ops.setActivityCounts(activityId, counts)));

  register('update_settings', {
    title: 'Update settings',
    description: 'Weekly session target, recovery band thresholds, the short-sleep threshold and reminder lead time.',
    inputSchema: {
      weeklySessionTarget: z.number().int().min(1).max(14).optional(),
      recoveryGreenMin: z.number().int().min(1).max(100).optional(),
      recoveryRedMax: z.number().int().min(0).max(99).optional(),
      shortSleepHours: z.number().min(0).max(12).optional(),
      reminderLeadMinutes: z.number().int().min(5).max(240).optional(),
    },
    annotations: write,
  }, tool((args) => ops.updateSettings(args)));

  // Prompts

  server.registerPrompt('plan_next_week', {
    title: 'Plan next week',
    description: 'Review this week, then schedule next week\'s sessions around shifts and book them.',
  }, () => ({
    messages: [{
      role: 'user',
      content: {
        type: 'text',
        text: `Plan my training for next week.
1. Read get_weekly_review for this week, get_recovery for 14 days and get_shoulder_status.
2. Read get_week for next week to see the sessions the plan has for it.
3. Using Planner, find my shifts next week and free time for each session (lifting about an hour, climbing 90 to 100 minutes). Keep 48 hours between hard climbing days and avoid shoulder-heavy days back to back.
4. Show me the proposed times and wait for my yes.
5. Then book each in Planner and call schedule_session with the same times and the Planner event id.
If this week went badly (adherence under 60% or a run of low recovery), suggest a lighter week instead and say why, but don't change the plan unless I agree.`,
      },
    }],
  }));

  server.registerPrompt('weekly_review', {
    title: 'Weekly review',
    description: 'A short, honest read of the week with one suggestion.',
  }, () => ({
    messages: [{
      role: 'user',
      content: {
        type: 'text',
        text: `Review my training week. Read get_weekly_review, get_consistency for 8 weeks and get_prs. Tell me in under 150 words: what got done against the plan, what the phone changed and why, any records, how the shoulder is doing, and one specific thing to try next week. Plain language, no hype, no guilt about missed sessions.`,
      },
    }],
  }));

  server.registerPrompt('review_block', {
    title: 'Review the block',
    description: 'Read how the training block went and write the next one.',
  }, () => ({
    messages: [{
      role: 'user',
      content: {
        type: 'text',
        text: `Review my training block. Read get_block_review, get_plan and get_shoulder_status. In under 200 words: what moved (strength by movement, with numbers), what stalled and a likely reason, how recovery and adherence held up by phase, and which harder versions I took. Then propose the next block: its phases, its focus in one line, and any routine changes (sessions with no day are my routine library). Keep the shoulder rules: no behind-the-neck, dips, wide-grip or heavy overhead barbell work. Mobility stays in every week during snowboard season. Ask before writing; once I agree, write it with set_block and upsert_session.`,
      },
    }],
  }));

  server.registerPrompt('reschedule_week', {
    title: 'Reschedule the rest of the week',
    description: 'My shifts changed: move what is left of this week.',
  }, () => ({
    messages: [{
      role: 'user',
      content: {
        type: 'text',
        text: `My shifts changed. Read get_week for this week and my Planner calendar for the rest of it. For each session still planned, find a new time that fits around work, keeping 48 hours between hard climbing days and no shoulder-heavy days back to back. Show me the plan first. Once I agree, move the Planner blocks and call move_session or schedule_session for each. If something no longer fits, say which session I should drop and suggest the 12 minute version for that day.`,
      },
    }],
  }));

  return server;
}

export function mcpHandler(ops: Ops) {
  return async (req: Request, res: Response) => {
    if (req.method !== 'POST') {
      res.status(405).set('Allow', 'POST').json({ jsonrpc: '2.0', error: { code: -32000, message: 'Method not allowed.' }, id: null });
      return;
    }
    const server = buildMcpServer(ops, { readOnly: res.locals.scope === 'read' });
    const transport = new StreamableHTTPServerTransport({ sessionIdGenerator: undefined });
    res.on('close', () => {
      void transport.close();
      void server.close();
    });
    try {
      await server.connect(transport);
      await transport.handleRequest(req, res, req.body);
    } catch (err) {
      console.error('MCP request failed:', err);
      if (!res.headersSent) res.status(500).json({ jsonrpc: '2.0', error: { code: -32603, message: 'Internal server error' }, id: null });
    }
  };
}
