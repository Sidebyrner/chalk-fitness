import { createApp } from './app.js';
import { backupIfDue } from './backup.js';

/**
 * Configuration, from the environment (/etc/chalk.env on the server):
 *   TIME_ZONE        IANA zone of the athlete, e.g. America/New_York (required)
 *   PUBLIC_URL       Funnel address Claude reaches, e.g. https://chalk.tail1234.ts.net
 *   DEVICE_TOKEN     The app's bearer token for /api
 *   MCP_TOKEN        Full-access bearer token for /mcp (Claude Code)
 *   MCP_READ_TOKEN   Optional read-only bearer token for /mcp
 *   APP_PASSWORD     Approves claude.ai connectors on the OAuth page
 *   DATABASE_PATH    SQLite file (default ./chalk.db)
 *   BACKUP_DIR       Nightly copies go here; BACKUP_KEEP how many (default 14)
 *   HOST, PORT       Default 127.0.0.1:8787; Tailscale serve proxies to it
 */
const env = process.env;
const timeZone = env.TIME_ZONE;
if (!timeZone) {
  console.error('TIME_ZONE is required, e.g. TIME_ZONE=America/New_York');
  process.exit(1);
}

const open = !env.DEVICE_TOKEN && !env.MCP_TOKEN && !env.APP_PASSWORD;
if (open && env.NODE_ENV === 'production') {
  console.error('Refusing to start in production with no tokens set. Set DEVICE_TOKEN, MCP_TOKEN and APP_PASSWORD.');
  process.exit(1);
}

const port = Number(env.PORT ?? 8787);
const host = env.HOST ?? '127.0.0.1';
const backup = env.BACKUP_DIR ? { dir: env.BACKUP_DIR, keep: Number(env.BACKUP_KEEP ?? 14) } : undefined;

const { app, store } = createApp({
  dbPath: env.DATABASE_PATH ?? './chalk.db',
  timeZone,
  backup,
  auth: {
    deviceToken: env.DEVICE_TOKEN,
    mcpToken: env.MCP_TOKEN,
    mcpReadToken: env.MCP_READ_TOKEN,
    appPassword: env.APP_PASSWORD,
    publicUrl: env.PUBLIC_URL ?? `http://localhost:${port}`,
    open,
  },
});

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

app.listen(port, host, () => {
  console.log(`chalk-server on http://${host}:${port}${open ? ' (open: no tokens set, development only)' : ''}`);
});
