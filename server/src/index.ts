import { createApp } from './app.js';
import { backupIfDue } from './backup.js';
import { dedup } from './dedup.js';

/**
 * Configuration, from the environment (/etc/chalk.env on the server):
 *   TIME_ZONE        IANA zone of the athlete, e.g. America/New_York (required)
 *   PUBLIC_URL       Funnel address Claude reaches, e.g. https://chalk.tail1234.ts.net
 *   DEVICE_TOKEN     The app's bearer token for /api
 *   MCP_TOKEN        Full-access bearer token for /mcp (Claude Code)
 *   MCP_READ_TOKEN   Optional read-only bearer token for /mcp
 *   APP_PASSWORD     Approves claude.ai connectors on the OAuth page
 *   ATHLETE_NOTES    Optional personal details added to Claude's instructions (job, injuries)
 *   DATABASE_PATH    SQLite file (default ./chalk.db)
 *   BACKUP_DIR       Nightly copies go here; BACKUP_KEEP how many (default 14)
 *   HOST, PORT       Default 127.0.0.1:8787; Tailscale serve proxies to it
 *   TAILNET_URL      Tailnet address Whoop and Strava send the browser back to,
 *                    e.g. https://chalk.tail1234.ts.net:8443
 *   INTEGRATION_KEY  32 bytes (openssl rand -base64 32); encrypts provider tokens
 *   WHOOP_CLIENT_ID, WHOOP_CLIENT_SECRET, STRAVA_CLIENT_ID, STRAVA_CLIENT_SECRET
 *   POLL_MINUTES     How often to import (default 30)
 */
const env = process.env;
const timeZone = env.TIME_ZONE;
if (!timeZone) {
  console.error('TIME_ZONE is required, e.g. TIME_ZONE=America/New_York');
  process.exit(1);
}

const open = !env.DEVICE_TOKEN && !env.MCP_TOKEN && !env.APP_PASSWORD;
if (env.NODE_ENV === 'production') {
  // Each one guards something public: without APP_PASSWORD, anyone could approve a connector.
  const missing = ['DEVICE_TOKEN', 'MCP_TOKEN', 'APP_PASSWORD'].filter((k) => !env[k]);
  if (missing.length) {
    console.error(`Refusing to start in production without ${missing.join(', ')}.`);
    process.exit(1);
  }
}

const port = Number(env.PORT ?? 8787);
const host = env.HOST ?? '127.0.0.1';
const backup = env.BACKUP_DIR ? { dir: env.BACKUP_DIR, keep: Number(env.BACKUP_KEEP ?? 14) } : undefined;

const provider = (id?: string, secret?: string) => (id && secret ? { clientId: id, clientSecret: secret } : undefined);

const { app, store, integrations } = createApp({
  dbPath: env.DATABASE_PATH ?? './chalk.db',
  timeZone,
  backup,
  integrations: {
    baseUrl: env.TAILNET_URL ?? `http://localhost:${port}`,
    key: env.INTEGRATION_KEY,
    whoop: provider(env.WHOOP_CLIENT_ID, env.WHOOP_CLIENT_SECRET),
    strava: provider(env.STRAVA_CLIENT_ID, env.STRAVA_CLIENT_SECRET),
  },
  auth: {
    deviceToken: env.DEVICE_TOKEN,
    mcpToken: env.MCP_TOKEN,
    mcpReadToken: env.MCP_READ_TOKEN,
    appPassword: env.APP_PASSWORD,
    publicUrl: env.PUBLIC_URL ?? `http://localhost:${port}`,
    open,
  },
});

// Grouping rules can change between versions; apply them to what is already stored.
const regrouped = dedup(store);
if (regrouped.created || regrouped.updated || regrouped.removed) console.log('dedup on start', regrouped);

if (backup) {
  const tick = () => {
    try {
      const result = backupIfDue(store, backup);
      if (result) console.log(`backup: ${result.file}${result.deleted.length ? `, removed ${result.deleted.length} old` : ''}`);
    } catch (err) {
      console.error('backup failed:', err);
    }
  };
  tick();
  setInterval(tick, 3600_000).unref();
}

const pollEvery = Math.max(5, Number(env.POLL_MINUTES ?? 30)) * 60_000;
const poll = () =>
  integrations
    .pollAll()
    .then((results) => {
      for (const r of results) console.log(`import ${r.provider}: ${r.workouts} workouts, ${r.recovery} recovery${r.error ? `, error: ${r.error}` : ''}`);
    })
    .catch((err) => console.error('import failed:', err));
setTimeout(poll, 10_000).unref();
setInterval(poll, pollEvery).unref();

app.listen(port, host, () => {
  console.log(`chalk-server on http://${host}:${port}${open ? ' (open: no tokens set, development only)' : ''}`);
});
