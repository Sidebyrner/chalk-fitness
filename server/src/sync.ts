import { z } from 'zod';
import { isEntity, type Data, type Entity, type Rec, type Store } from './store.js';

/**
 * The sync contract (ARCHITECTURE.md section 6).
 *
 * Pull: records changed since a revision, tombstones included, in revision order.
 * Push: an ordered list of upserts, each with a mutation id (replays are no-ops) and
 * the revision the device last saw. Conflicts are settled by who owns what:
 *
 * - Logs, adaptation events, recovery and settings belong to the phone: last write wins.
 * - The plan is shared with Claude: if the server has moved on since the device's base
 *   revision, the server copy wins and the device's version goes to the change log.
 * - Scheduled sessions are split by field: Claude owns the clock time and Planner link,
 *   the phone owns status and day. Both survive.
 * - Activities belong to the server's deduplication; the phone may only say whether one
 *   counts toward consistency. Activity sources from Health belong to the phone, except
 *   which activity they were grouped into.
 */

const LAST_WRITE_WINS = new Set<Entity>([
  'workoutLogs', 'setLogs', 'climbLogs', 'hangLogs', 'shoulderCheckIns', 'adaptationEvents', 'recoverySnapshots', 'settings',
  'workoutLogItems', 'progressionSteps', 'swimLogs',
]);
const CLAUDE_FIELDS = ['startAt', 'endAt', 'plannerEventId'];

export const MutationSchema = z.object({
  mutationId: z.string().min(8).max(200),
  entity: z.string(),
  id: z.string().min(1).max(64),
  baseRev: z.number().int().nonnegative().nullable().optional(),
  updatedAt: z.string(),
  data: z.record(z.string(), z.any()),
});
export type Mutation = z.infer<typeof MutationSchema>;

export interface WireRecord {
  entity: Entity;
  id: string;
  rev: number;
  updatedAt: string;
  deletedAt: string | null;
  data: Data;
}

export interface MutationResult {
  mutationId: string;
  status: 'applied' | 'merged' | 'conflict' | 'stale' | 'duplicate' | 'rejected';
  record?: WireRecord;
  error?: string;
}

export const wire = (r: Rec): WireRecord => ({ entity: r.entity, id: r.id, rev: r.rev, updatedAt: r.updatedAt, deletedAt: r.deletedAt, data: r.data });

const time = (s: string | undefined | null) => (s ? Date.parse(s) || 0 : 0);

export function applyMutation(store: Store, m: Mutation): MutationResult {
  if (!isEntity(m.entity)) return { mutationId: m.mutationId, status: 'rejected', error: `Unknown entity ${m.entity}.` };
  const entity = m.entity;
  const done = store.appliedRev(m.mutationId);
  if (done !== null) {
    const current = store.get(entity, m.id);
    return { mutationId: m.mutationId, status: 'duplicate', record: current ? wire(current) : undefined };
  }

  const current = store.get(entity, m.id);
  const base = m.baseRev ?? 0;
  const incoming: Data = { ...m.data, updatedAt: m.updatedAt };
  let status: MutationResult['status'] = 'applied';
  let written: Rec;

  if (!current && entity === 'activities') {
    return { mutationId: m.mutationId, status: 'rejected', error: 'Activities are made by the server from their sources.' };
  } else if (!current) {
    written = store.put(entity, m.id, incoming, { actor: 'app' });
  } else if (LAST_WRITE_WINS.has(entity)) {
    if (time(m.updatedAt) >= time(current.updatedAt)) {
      written = store.put(entity, m.id, incoming, { actor: 'app' });
    } else {
      status = 'stale';
      written = current;
    }
  } else if (entity === 'activities') {
    const merged: Data = { ...current.data, countsTowardConsistency: incoming.countsTowardConsistency ?? current.data.countsTowardConsistency, updatedAt: m.updatedAt };
    status = 'merged';
    written = store.put(entity, m.id, merged, { actor: 'app', note: 'phone set countsTowardConsistency' });
  } else if (entity === 'activitySources') {
    if (time(m.updatedAt) >= time(current.updatedAt)) {
      written = store.put(entity, m.id, { ...incoming, activityId: current.data.activityId ?? null }, { actor: 'app' });
    } else {
      status = 'stale';
      written = current;
    }
  } else if (entity === 'scheduledSessions') {
    const merged: Data = { ...current.data, ...incoming };
    if (current.rev > base) {
      // Someone else (Claude) wrote since the device last looked: their times stand.
      for (const f of CLAUDE_FIELDS) merged[f] = current.data[f] ?? null;
      status = 'merged';
    }
    written = store.put(entity, m.id, merged, { actor: 'app', note: status === 'merged' ? 'merged phone status with server times' : '' });
  } else if (current.rev > base) {
    status = 'conflict';
    store.db
      .prepare('INSERT INTO change_log (rev, entity, id, actor, at, note, losing) VALUES (?, ?, ?, ?, ?, ?, ?)')
      .run(current.rev, entity, m.id, 'app', new Date().toISOString(), 'conflict: server copy kept', JSON.stringify(incoming));
    written = current;
  } else {
    written = store.put(entity, m.id, incoming, { actor: 'app' });
  }

  store.markApplied(m.mutationId, written.rev);
  return { mutationId: m.mutationId, status, record: wire(written) };
}

export function push(store: Store, mutations: Mutation[]): MutationResult[] {
  return store.transaction(() => mutations.map((m) => applyMutation(store, m)));
}

export function pull(store: Store, since: number, limit = 500): { records: WireRecord[]; cursor: number; more: boolean } {
  const records = store.since(since, limit + 1);
  const more = records.length > limit;
  const page = records.slice(0, limit);
  return { records: page.map(wire), cursor: page.at(-1)?.rev ?? since, more };
}
