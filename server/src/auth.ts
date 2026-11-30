import { createHash, createHmac, randomBytes, randomUUID, timingSafeEqual } from 'node:crypto';
import type { NextFunction, Request, Response } from 'express';
import type { Store } from './store.js';

/**
 * Who may call what (ARCHITECTURE.md section 9):
 * - the app sends DEVICE_TOKEN to /api;
 * - Claude Code and other agents send MCP_TOKEN (full) or MCP_READ_TOKEN to /mcp;
 * - claude.ai connectors get their own tokens through OAuth, approved with APP_PASSWORD.
 * Tokens issued here are stored hashed. Every caller is rate limited.
 */

export interface AuthConfig {
  deviceToken?: string;
  mcpToken?: string;
  mcpReadToken?: string;
  appPassword?: string;
  /** Public address of the server as Claude reaches it (the Funnel address). */
  publicUrl: string;
  /** No tokens configured at all: allow everything. Only for local development. */
  open: boolean;
}

export type Scope = 'full' | 'read';

const RATE_LIMIT = 300;

export function safeEqual(a: string, b: string): boolean {
  const ha = createHmac('sha256', 'cmp').update(a).digest();
  const hb = createHmac('sha256', 'cmp').update(b).digest();
  return timingSafeEqual(ha, hb);
}

const hash = (token: string) => createHash('sha256').update(token).digest('hex');
export const randomToken = () => randomBytes(32).toString('base64url');

export interface IssuedToken {
  id: string;
  name: string;
  kind: 'mcp' | 'refresh';
  scope: Scope;
  expiresAt: string | null;
  oauthClient: string | null;
}

export class Auth {
  private windows = new Map<string, { count: number; resetAt: number }>();
  private attempts = new Map<string, { count: number; resetAt: number }>();

  constructor(
    readonly config: AuthConfig,
    private store: Store,
  ) {}

  allow(key: string, limit = RATE_LIMIT): boolean {
    const now = Date.now();
    const w = this.windows.get(key);
    if (!w || w.resetAt < now) {
      this.windows.set(key, { count: 1, resetAt: now + 60_000 });
      return true;
    }
    w.count++;
    return w.count <= limit;
  }

  createToken(t: Omit<IssuedToken, 'id'>): { token: string; record: IssuedToken } {
    const token = randomToken();
    const record = { id: randomUUID(), ...t };
    this.store.db
      .prepare('INSERT INTO tokens (id, hash, name, kind, scope, expires_at, oauth_client, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
      .run(record.id, hash(token), t.name, t.kind, t.scope, t.expiresAt, t.oauthClient, new Date().toISOString());
    return { token, record };
  }

  checkToken(token: string, kind: IssuedToken['kind']): IssuedToken | null {
    const row = this.store.db.prepare('SELECT * FROM tokens WHERE hash = ? AND kind = ?').get(hash(token), kind) as
      | { id: string; name: string; kind: IssuedToken['kind']; scope: Scope; expires_at: string | null; oauth_client: string | null }
      | undefined;
    if (!row || (row.expires_at && Date.parse(row.expires_at) < Date.now())) return null;
    return { id: row.id, name: row.name, kind: row.kind, scope: row.scope, expiresAt: row.expires_at, oauthClient: row.oauth_client };
  }

  revokeToken(id: string): void {
    this.store.db.prepare('DELETE FROM tokens WHERE id = ?').run(id);
  }

  /** The consent password, throttled per address: 10 wrong tries locks it for 15 minutes. */
  checkPassword(req: Request, password: string): 'ok' | 'wrong' | 'throttled' {
    const key = req.ip ?? 'unknown';
    const now = Date.now();
    const entry = this.attempts.get(key);
    if (entry && entry.resetAt > now && entry.count >= 10) return 'throttled';
    if (!this.config.appPassword || !safeEqual(password, this.config.appPassword)) {
      this.attempts.set(key, entry && entry.resetAt > now ? { ...entry, count: entry.count + 1 } : { count: 1, resetAt: now + 15 * 60_000 });
      return 'wrong';
    }
    this.attempts.delete(key);
    return 'ok';
  }

  private bearer(req: Request): string {
    const h = req.headers.authorization ?? '';
    return h.startsWith('Bearer ') ? h.slice(7).trim() : '';
  }

  requireDevice = (req: Request, res: Response, next: NextFunction): void => {
    const given = this.bearer(req);
    const ok = this.config.open || (!!given && !!this.config.deviceToken && safeEqual(given, this.config.deviceToken));
    if (!ok) return void res.status(401).json({ error: 'Missing or wrong device token. Check the token in Chalk\'s Settings.' });
    if (!this.allow('device')) return void res.status(429).json({ error: 'Too many requests. Wait a minute.' });
    next();
  };

  requireMcp = (req: Request, res: Response, next: NextFunction): void => {
    const given = this.bearer(req);
    let scope: Scope | null = null;
    let key = '';
    if (given && this.config.mcpToken && safeEqual(given, this.config.mcpToken)) {
      scope = 'full';
      key = 'mcp:env';
    } else if (given && this.config.mcpReadToken && safeEqual(given, this.config.mcpReadToken)) {
      scope = 'read';
      key = 'mcp:env-read';
    } else if (given) {
      const token = this.checkToken(given, 'mcp');
      if (token) {
        scope = token.scope;
        key = `mcp:${token.id}`;
      }
    } else if (this.config.open) {
      scope = 'full';
      key = 'mcp:dev';
    }
    if (!scope) {
      return void res
        .status(401)
        .set('WWW-Authenticate', `Bearer realm="chalk", resource_metadata="${this.config.publicUrl}/.well-known/oauth-protected-resource"`)
        .json({ jsonrpc: '2.0', error: { code: -32001, message: 'Missing or invalid bearer token.' }, id: null });
    }
    if (!this.allow(key)) {
      return void res.status(429).json({ jsonrpc: '2.0', error: { code: -32002, message: 'Too many requests. Wait a minute.' }, id: null });
    }
    res.locals.scope = scope;
    next();
  };
}
