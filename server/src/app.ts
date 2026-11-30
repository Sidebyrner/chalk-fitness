import express, { type Express } from 'express';
import { z } from 'zod';
import { Auth, type AuthConfig } from './auth.js';
import { backupDatabase, lastBackupAt, type BackupConfig } from './backup.js';
import { mcpHandler } from './mcp.js';
import { oauthRouter } from './oauth.js';
import { Ops } from './ops.js';
import { Store } from './store.js';
import { MutationSchema, pull, push } from './sync.js';
import { Clock } from './time.js';

export interface AppConfig {
  dbPath: string;
  timeZone: string;
  auth: AuthConfig;
  backup?: BackupConfig;
  now?: () => Date;
}

/**
 * Tailscale Funnel marks requests from the public internet. Only the agent endpoint and its
 * sign-in are public; the sync API and everything else answer 404 there.
 */
const funnelGuard: express.RequestHandler = (req, res, next) => {
  if (!req.headers['tailscale-funnel-request']) return next();
  const p = req.path;
  if (p === '/mcp' || p.startsWith('/.well-known/oauth') || p.startsWith('/oauth/') || p === '/healthz') return next();
  res.status(404).send('Not found');
};

const securityHeaders: express.RequestHandler = (req, res, next) => {
  res.set({
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'same-origin',
    'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self' https: http://localhost:* http://127.0.0.1:*; frame-ancestors 'none'",
  });
  if (req.secure) res.set('Strict-Transport-Security', 'max-age=31536000');
  next();
};

export function createApp(config: AppConfig): { app: Express; store: Store; ops: Ops } {
  const store = new Store(config.dbPath);
  const ops = new Ops(store, new Clock(config.timeZone, config.now));
  const auth = new Auth(config.auth, store);
  const publicUrl = config.auth.publicUrl.replace(/\/$/, '');

  const app = express();
  app.set('trust proxy', 1);
  app.disable('x-powered-by');
  app.use(funnelGuard);
  app.use(securityHeaders);
  app.use(express.json({ limit: '10mb' }));

  app.get('/healthz', (_req, res) => void res.json({ ok: true }));
  app.use(oauthRouter(auth, store, publicUrl));
  app.all('/mcp', auth.requireMcp, mcpHandler(ops));

  // Sync (tailnet only)
  const api = express.Router();
  api.use(auth.requireDevice);

  api.get('/sync', (req, res) => {
    const since = Number(req.query.since ?? 0);
    const limit = Math.min(2000, Math.max(1, Number(req.query.limit ?? 500)));
    if (!Number.isFinite(since) || since < 0) return void res.status(400).json({ error: 'since must be a revision number.' });
    res.json({ ...pull(store, since, limit), serverTime: new Date().toISOString(), timeZone: config.timeZone });
  });

  api.post('/sync', (req, res) => {
    const parsed = z.object({ mutations: z.array(MutationSchema).max(5000) }).safeParse(req.body);
    if (!parsed.success) return void res.status(400).json({ error: 'Expected { mutations: [...] }.', issues: parsed.error.issues.slice(0, 5) });
    res.json({ results: push(store, parsed.data.mutations), latestRev: store.latestRev });
  });

  api.get('/status', (_req, res) => {
    res.json({
      latestRev: store.latestRev,
      timeZone: config.timeZone,
      lastBackupAt: config.backup ? lastBackupAt(config.backup.dir)?.toISOString() ?? null : null,
    });
  });

  api.post('/backup', (_req, res) => {
    if (!config.backup) return void res.status(400).json({ error: 'BACKUP_DIR is not set.' });
    const result = backupDatabase(store, config.backup);
    res.json({ file: result.file, deleted: result.deleted });
  });

  app.use('/api', api);
  app.use((_req, res) => void res.status(404).json({ error: 'Not found' }));
  return { app, store, ops };
}
