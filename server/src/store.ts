import { DatabaseSync } from 'node:sqlite';

/**
 * Every record the app keeps, under the same names the app's JSON export uses.
 * Stored generically: one row per record with its fields as JSON, and a global
 * revision number that increases with every write. Sync pulls by revision.
 */
export const ENTITIES = [
  'settings',
  'exercises',
  'plans',
  'planWeeks',
  'plannedSessions',
  'plannedBlocks',
  'plannedExercises',
  'prehabTracks',
  'prehabStages',
  'scheduledSessions',
  'adaptationEvents',
  'workoutLogs',
  'setLogs',
  'climbLogs',
  'hangLogs',
  'shoulderCheckIns',
  'recoverySnapshots',
  'activities',
  'activitySources',
  'workoutLogItems',
  'progressionSteps',
  'swimLogs',
] as const;

export type Entity = (typeof ENTITIES)[number];
export type Actor = 'app' | 'mcp' | 'server' | 'import';
export type Data = Record<string, any>;

export interface Rec {
  entity: Entity;
  id: string;
  rev: number;
  updatedAt: string;
  deletedAt: string | null;
  data: Data;
}

export const isEntity = (s: string): s is Entity => (ENTITIES as readonly string[]).includes(s);

const SCHEMA = `
CREATE TABLE IF NOT EXISTS records (
  entity TEXT NOT NULL,
  id TEXT NOT NULL,
  rev INTEGER NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  actor TEXT NOT NULL,
  data TEXT NOT NULL,
  PRIMARY KEY (entity, id)
);
CREATE INDEX IF NOT EXISTS records_rev ON records(rev);
CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS change_log (
  rev INTEGER NOT NULL,
  entity TEXT NOT NULL,
  id TEXT NOT NULL,
  actor TEXT NOT NULL,
  at TEXT NOT NULL,
  note TEXT NOT NULL DEFAULT '',
  losing TEXT
);
CREATE TABLE IF NOT EXISTS applied_mutations (
  mutation_id TEXT PRIMARY KEY,
  rev INTEGER NOT NULL,
  at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS integrations (
  provider TEXT PRIMARY KEY,
  tokens TEXT NOT NULL,
  athlete TEXT,
  last_poll_at TEXT,
  last_success_at TEXT,
  last_error TEXT,
  connected_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS integration_links (
  state TEXT PRIMARY KEY,
  provider TEXT NOT NULL,
  expires_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS tokens (
  id TEXT PRIMARY KEY,
  hash TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  kind TEXT NOT NULL,
  scope TEXT NOT NULL,
  expires_at TEXT,
  oauth_client TEXT,
  created_at TEXT NOT NULL
);
`;

interface Row {
  entity: string;
  id: string;
  rev: number;
  updated_at: string;
  deleted_at: string | null;
  data: string;
}

export class Store {
  readonly db: DatabaseSync;

  constructor(path: string) {
    this.db = new DatabaseSync(path);
    this.db.exec('PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 5000;');
    this.db.exec(SCHEMA);
  }

  private toRec(r: Row): Rec {
    return { entity: r.entity as Entity, id: r.id, rev: r.rev, updatedAt: r.updated_at, deletedAt: r.deleted_at, data: JSON.parse(r.data) };
  }

  get(entity: Entity, id: string): Rec | null {
    const row = this.db.prepare('SELECT * FROM records WHERE entity = ? AND id = ?').get(entity, id) as Row | undefined;
    return row ? this.toRec(row) : null;
  }

  /** Live records of one kind. */
  all(entity: Entity, opts: { includeDeleted?: boolean } = {}): Rec[] {
    const sql = opts.includeDeleted
      ? 'SELECT * FROM records WHERE entity = ? ORDER BY rev'
      : 'SELECT * FROM records WHERE entity = ? AND deleted_at IS NULL ORDER BY rev';
    return (this.db.prepare(sql).all(entity) as unknown as Row[]).map((r) => this.toRec(r));
  }

  /** Live records of one kind whose JSON field equals a value. */
  where(entity: Entity, field: string, value: string | number | boolean): Rec[] {
    const v = typeof value === 'boolean' ? (value ? 1 : 0) : value;
    const rows = this.db
      .prepare(`SELECT * FROM records WHERE entity = ? AND deleted_at IS NULL AND json_extract(data, ?) = ? ORDER BY rev`)
      .all(entity, `$.${field}`, v) as unknown as Row[];
    return rows.map((r) => this.toRec(r));
  }

  since(rev: number, limit: number): Rec[] {
    return (this.db.prepare('SELECT * FROM records WHERE rev > ? ORDER BY rev LIMIT ?').all(rev, limit) as unknown as Row[]).map((r) => this.toRec(r));
  }

  get latestRev(): number {
    return Number(this.getMeta('rev') ?? 0);
  }

  /** Writes a record with the next revision. `data` is the full field set. */
  put(entity: Entity, id: string, data: Data, opts: { actor: Actor; updatedAt?: string; note?: string; losing?: Data }): Rec {
    const rev = this.latestRev + 1;
    this.setMeta('rev', String(rev));
    const updatedAt = opts.updatedAt ?? (typeof data.updatedAt === 'string' ? data.updatedAt : new Date().toISOString());
    const deletedAt = typeof data.deletedAt === 'string' ? data.deletedAt : null;
    const clean = { ...data };
    delete clean.id;
    delete clean.rev;
    clean.updatedAt = updatedAt;
    clean.deletedAt = deletedAt;
    this.db
      .prepare(
        `INSERT INTO records (entity, id, rev, updated_at, deleted_at, actor, data) VALUES (?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(entity, id) DO UPDATE SET rev = excluded.rev, updated_at = excluded.updated_at,
           deleted_at = excluded.deleted_at, actor = excluded.actor, data = excluded.data`,
      )
      .run(entity, id, rev, updatedAt, deletedAt, opts.actor, JSON.stringify(clean));
    this.db
      .prepare('INSERT INTO change_log (rev, entity, id, actor, at, note, losing) VALUES (?, ?, ?, ?, ?, ?, ?)')
      .run(rev, entity, id, opts.actor, new Date().toISOString(), opts.note ?? '', opts.losing ? JSON.stringify(opts.losing) : null);
    return this.get(entity, id)!;
  }

  /** Changes some fields of an existing record. */
  patch(entity: Entity, id: string, fields: Data, actor: Actor, note?: string): Rec {
    const current = this.get(entity, id);
    if (!current) throw new Error(`No ${entity} record ${id}.`);
    return this.put(entity, id, { ...current.data, ...fields, updatedAt: new Date().toISOString() }, { actor, note });
  }

  /** Soft delete: the record stays as a tombstone so devices learn it is gone. */
  remove(entity: Entity, id: string, actor: Actor, note?: string): Rec | null {
    const current = this.get(entity, id);
    if (!current || current.deletedAt) return current;
    const now = new Date().toISOString();
    return this.put(entity, id, { ...current.data, deletedAt: now, updatedAt: now }, { actor, note });
  }

  lastActor(entity: Entity, id: string): Actor | null {
    const row = this.db.prepare('SELECT actor FROM records WHERE entity = ? AND id = ?').get(entity, id) as { actor: Actor } | undefined;
    return row?.actor ?? null;
  }

  // Mutation replay protection

  appliedRev(mutationId: string): number | null {
    const row = this.db.prepare('SELECT rev FROM applied_mutations WHERE mutation_id = ?').get(mutationId) as { rev: number } | undefined;
    return row?.rev ?? null;
  }

  markApplied(mutationId: string, rev: number): void {
    this.db.prepare('INSERT OR IGNORE INTO applied_mutations (mutation_id, rev, at) VALUES (?, ?, ?)').run(mutationId, rev, new Date().toISOString());
  }

  // Meta

  getMeta(key: string): string | null {
    const row = this.db.prepare('SELECT value FROM meta WHERE key = ?').get(key) as { value: string } | undefined;
    return row?.value ?? null;
  }

  setMeta(key: string, value: string): void {
    this.db.prepare('INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value').run(key, value);
  }

  getValue<T>(key: string): T | null {
    const raw = this.getMeta(`json:${key}`);
    return raw ? (JSON.parse(raw) as T) : null;
  }

  setValue(key: string, value: unknown): void {
    this.setMeta(`json:${key}`, JSON.stringify(value));
  }

  transaction<T>(fn: () => T): T {
    this.db.exec('BEGIN IMMEDIATE');
    try {
      const result = fn();
      this.db.exec('COMMIT');
      return result;
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }
  }
}
