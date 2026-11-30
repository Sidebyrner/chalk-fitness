import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';
import { dedup } from '../dedup.js';
import type { Data, Store } from '../store.js';
import { stableId, type Clock } from '../time.js';
import { strava } from './strava.js';
import { NeedsReconnect, PROVIDERS, type DayRecovery, type Fetch, type Provider, type ProviderApi, type ProviderConfig, type SourceWorkout, type Tokens } from './types.js';
import { whoop } from './whoop.js';

export { isProvider, PROVIDERS, type Provider } from './types.js';

/**
 * Whoop and Strava on the server (ARCHITECTURE.md section 7). The client secrets and
 * the rotating refresh tokens live here only. Tokens are encrypted at rest with
 * INTEGRATION_KEY. Sign-in starts from the app, which asks /api for a one-time link;
 * the provider sends the browser back to the tailnet address, which never answers
 * through Funnel.
 */

export interface IntegrationsConfig {
  whoop?: ProviderConfig;
  strava?: ProviderConfig;
  /** 32 bytes, base64 or hex. Required to connect anything. */
  key?: string;
  /** The tailnet address the provider redirects to, e.g. https://chalk.tail1234.ts.net:8443 */
  baseUrl: string;
  fetch?: Fetch;
  now?: () => Date;
}

const APIS: Record<Provider, ProviderApi> = { whoop, strava };
const LABEL: Record<Provider, string> = { whoop: 'Whoop', strava: 'Strava' };
/** How far back the first import reaches, and how much each later one overlaps the last. */
const FIRST_DAYS = 60;
const OVERLAP_DAYS = 3;
const DAY = 86_400_000;

interface Row {
  provider: Provider;
  tokens: string;
  athlete: string | null;
  last_poll_at: string | null;
  last_success_at: string | null;
  last_error: string | null;
  connected_at: string;
}

export interface ImportResult {
  provider: Provider;
  workouts: number;
  recovery: number;
  error?: string;
}

function parseKey(key?: string): Buffer | null {
  if (!key) return null;
  const buf = /^[0-9a-f]{64}$/i.test(key) ? Buffer.from(key, 'hex') : Buffer.from(key, 'base64');
  if (buf.length !== 32) throw new Error('INTEGRATION_KEY must be 32 bytes, base64 or hex. Make one with: openssl rand -base64 32');
  return buf;
}

export class Integrations {
  private key: Buffer | null;
  private fetch: Fetch;
  private now: () => Date;
  private running: Promise<ImportResult[]> | null = null;

  constructor(
    private store: Store,
    private clock: Clock,
    private config: IntegrationsConfig,
  ) {
    this.key = parseKey(config.key);
    this.fetch = config.fetch ?? fetch;
    this.now = config.now ?? (() => new Date());
  }

  configured(provider: Provider): ProviderConfig | null {
    const c = this.config[provider];
    return c?.clientId && c.clientSecret && this.key ? c : null;
  }

  redirectUri(provider: Provider): string {
    return `${this.config.baseUrl.replace(/\/$/, '')}/integrations/${provider}/callback`;
  }

  // MARK: Tokens at rest

  private seal(tokens: Tokens): string {
    const iv = randomBytes(12);
    const cipher = createCipheriv('aes-256-gcm', this.key!, iv);
    const body = Buffer.concat([cipher.update(JSON.stringify(tokens), 'utf8'), cipher.final()]);
    return [iv, cipher.getAuthTag(), body].map((b) => b.toString('base64')).join('.');
  }

  private open(sealed: string): Tokens {
    const [iv, tag, body] = sealed.split('.').map((s) => Buffer.from(s, 'base64'));
    const decipher = createDecipheriv('aes-256-gcm', this.key!, iv);
    decipher.setAuthTag(tag);
    return JSON.parse(Buffer.concat([decipher.update(body), decipher.final()]).toString('utf8'));
  }

  private row(provider: Provider): Row | null {
    return (this.store.db.prepare('SELECT * FROM integrations WHERE provider = ?').get(provider) as Row | undefined) ?? null;
  }

  // MARK: Status and sign-in

  status() {
    return PROVIDERS.map((provider) => {
      const row = this.row(provider);
      return {
        provider,
        name: LABEL[provider],
        configured: !!this.configured(provider),
        connected: !!row,
        athlete: row?.athlete ?? null,
        connectedAt: row?.connected_at ?? null,
        lastPollAt: row?.last_poll_at ?? null,
        lastSuccessAt: row?.last_success_at ?? null,
        lastError: row?.last_error ?? null,
        redirectUri: this.redirectUri(provider),
      };
    });
  }

  /** A one-time sign-in link for the app to open. Good for 10 minutes. */
  link(provider: Provider): string {
    const config = this.configured(provider);
    if (!config) throw new Error(`${LABEL[provider]} is not set up on the server. Add its client id and secret and INTEGRATION_KEY to /etc/chalk.env.`);
    const state = randomBytes(24).toString('base64url');
    const now = this.now().getTime();
    this.store.db.prepare('DELETE FROM integration_links WHERE expires_at < ?').run(new Date(now).toISOString());
    this.store.db.prepare('INSERT INTO integration_links (state, provider, expires_at) VALUES (?, ?, ?)').run(state, provider, new Date(now + 600_000).toISOString());
    return APIS[provider].authorizeUrl(config, this.redirectUri(provider), state);
  }

  /** The provider's redirect. Returns a sentence for the page the browser lands on. */
  async callback(provider: Provider, query: { code?: string; state?: string; error?: string; scope?: string }): Promise<{ ok: boolean; message: string }> {
    const link = query.state
      ? (this.store.db.prepare('SELECT * FROM integration_links WHERE state = ? AND provider = ?').get(query.state, provider) as { expires_at: string } | undefined)
      : undefined;
    if (query.state) this.store.db.prepare('DELETE FROM integration_links WHERE state = ?').run(query.state);
    if (!link || Date.parse(link.expires_at) < this.now().getTime()) {
      return { ok: false, message: `This sign-in link has expired or was already used. Start again from Chalk's settings.` };
    }
    if (query.error || !query.code) return { ok: false, message: `${LABEL[provider]} did not connect (${query.error ?? 'no code'}). Nothing was changed.` };
    if (provider === 'strava' && query.scope && !query.scope.includes('activity:read')) {
      return { ok: false, message: 'Strava connected without permission to read activities. Start again and leave "View data about your activities" ticked.' };
    }
    const config = this.configured(provider)!;
    const { tokens, athlete } = await APIS[provider].exchange(config, query.code, this.redirectUri(provider), this.fetch);
    this.store.db
      .prepare(`INSERT INTO integrations (provider, tokens, athlete, connected_at) VALUES (?, ?, ?, ?)
                ON CONFLICT(provider) DO UPDATE SET tokens = excluded.tokens, athlete = excluded.athlete, last_error = NULL, connected_at = excluded.connected_at`)
      .run(provider, this.seal(tokens), athlete, this.now().toISOString());
    return { ok: true, message: `${LABEL[provider]} is connected. Chalk imports the last ${FIRST_DAYS} days now and checks every 30 minutes. You can close this page.` };
  }

  disconnect(provider: Provider): void {
    this.store.db.prepare('DELETE FROM integrations WHERE provider = ?').run(provider);
  }

  // MARK: Import

  private async token(provider: Provider, row: Row): Promise<string> {
    let tokens = this.open(row.tokens);
    if (tokens.expiresAt - this.now().getTime() < 10 * 60_000) {
      tokens = await APIS[provider].refresh(this.configured(provider)!, tokens, this.fetch);
      this.store.db.prepare('UPDATE integrations SET tokens = ? WHERE provider = ?').run(this.seal(tokens), provider);
    }
    return tokens.accessToken;
  }

  /** Imports from every connected provider, then deduplicates. One run at a time. */
  pollAll(): Promise<ImportResult[]> {
    if (!this.running) {
      this.running = (async () => {
        const results: ImportResult[] = [];
        for (const p of PROVIDERS) if (this.row(p) && this.configured(p)) results.push(await this.poll(p));
        if (results.length) dedup(this.store);
        return results;
      })().finally(() => (this.running = null));
    }
    return this.running;
  }

  async poll(provider: Provider): Promise<ImportResult> {
    const row = this.row(provider)!;
    const now = this.now();
    const since = row.last_success_at ? new Date(Date.parse(row.last_success_at) - OVERLAP_DAYS * DAY) : new Date(now.getTime() - FIRST_DAYS * DAY);
    this.store.db.prepare('UPDATE integrations SET last_poll_at = ? WHERE provider = ?').run(now.toISOString(), provider);
    try {
      const token = await this.token(provider, row);
      const data = await APIS[provider].fetchSince(token, since, now, this.clock, this.fetch);
      const counts = this.store.transaction(() => ({
        workouts: data.workouts.filter((w) => this.writeWorkout(provider, w)).length,
        recovery: data.recovery.filter((r) => this.writeRecovery(r)).length,
      }));
      this.store.db.prepare('UPDATE integrations SET last_success_at = ?, last_error = NULL WHERE provider = ?').run(now.toISOString(), provider);
      return { provider, ...counts };
    } catch (err) {
      const message = err instanceof NeedsReconnect ? `${LABEL[provider]} needs to be connected again.` : (err as Error).message;
      this.store.db.prepare('UPDATE integrations SET last_error = ? WHERE provider = ?').run(message, provider);
      return { provider, workouts: 0, recovery: 0, error: message };
    }
  }

  /** Writes only when something changed, so a quiet poll leaves no revisions behind. */
  private upsert(entity: 'activitySources' | 'recoverySnapshots', id: string, data: Data): boolean {
    const current = this.store.get(entity, id);
    const keep = entity === 'activitySources' ? { activityId: current?.data.activityId ?? null } : {};
    const next: Data = { ...data, ...keep };
    if (current && !current.deletedAt && Object.keys(next).every((k) => JSON.stringify(current.data[k] ?? null) === JSON.stringify(next[k] ?? null))) return false;
    this.store.put(entity, id, { ...next, updatedAt: this.now().toISOString() }, { actor: 'import' });
    return true;
  }

  private writeWorkout(provider: Provider, w: SourceWorkout): boolean {
    return this.upsert('activitySources', stableId(`source|${provider}|${w.externalId}`), {
      source: provider,
      healthSourceBundleId: null,
      ...w,
      name: w.name ?? null,
      maxHR: w.maxHR ?? null,
      hrZoneSeconds: w.hrZoneSeconds ?? null,
    });
  }

  private writeRecovery(r: DayRecovery): boolean {
    const settings = this.store.all('settings')[0]?.data ?? {};
    const green = Number(settings.recoveryGreenMin ?? 67), red = Number(settings.recoveryRedMax ?? 33);
    const band = r.score >= green ? 'green' : r.score <= red ? 'red' : 'yellow';
    const { day, ...fields } = r;
    return this.upsert('recoverySnapshots', stableId(`recovery|whoop|${day}`), {
      date: this.clock.iso(this.clock.day(day)),
      source: 'whoop',
      band,
      ...fields,
    });
  }
}
