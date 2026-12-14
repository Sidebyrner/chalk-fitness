import type { AddressInfo } from 'node:net';
import type { Server } from 'node:http';
import { afterEach, describe, expect, test } from 'vitest';
import { createApp } from '../src/app.js';
import { phoneSeed } from './fixture.js';

const servers: Server[] = [];
afterEach(() => servers.splice(0).forEach((s) => s.close()));

async function start(open = false, authOverride?: Record<string, unknown>) {
  const { app } = createApp({
    dbPath: ':memory:',
    timeZone: 'America/New_York',
    now: () => new Date('2026-11-24T15:00:00Z'),
    auth: authOverride ? (authOverride as any) : open
      ? { publicUrl: 'https://chalk.example.ts.net', open: true }
      : { deviceToken: 'dev-token', mcpToken: 'mcp-token', mcpReadToken: 'read-token', appPassword: 'pw', publicUrl: 'https://chalk.example.ts.net', open: false },
  });
  const server = app.listen(0);
  servers.push(server);
  await new Promise((r) => server.once('listening', r));
  return `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
}

/** One JSON-RPC call to /mcp; answers may come back as JSON or as one SSE event. */
async function rpc(base: string, token: string | null, method: string, params: unknown = {}) {
  const res = await fetch(`${base}/mcp`, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      accept: 'application/json, text/event-stream',
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }),
  });
  const text = await res.text();
  if (!res.ok) return { status: res.status, body: text };
  const json = res.headers.get('content-type')?.includes('text/event-stream')
    ? JSON.parse(text.split('\n').find((l) => l.startsWith('data: '))!.slice(6))
    : JSON.parse(text);
  return { status: res.status, body: json };
}

const initialize = { protocolVersion: '2025-06-18', capabilities: {}, clientInfo: { name: 'test', version: '1' } };

async function seed(base: string) {
  const res = await fetch(`${base}/api/sync`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', authorization: 'Bearer dev-token' },
    body: JSON.stringify({ mutations: phoneSeed().mutations }),
  });
  expect(res.status).toBe(200);
}

describe('http', () => {
  test('the sync API needs the device token', async () => {
    const base = await start();
    expect((await fetch(`${base}/api/sync?since=0`)).status).toBe(401);
    expect((await fetch(`${base}/api/sync?since=0`, { headers: { authorization: 'Bearer mcp-token' } })).status).toBe(401);
    const ok = await fetch(`${base}/api/sync?since=0`, { headers: { authorization: 'Bearer dev-token' } });
    expect(ok.status).toBe(200);
    expect(((await ok.json()) as any).timeZone).toBe('America/New_York');
  });

  test('over Funnel only /mcp, OAuth and health answer', async () => {
    const base = await start();
    const funnel = { 'tailscale-funnel-request': '1', authorization: 'Bearer dev-token' };
    expect((await fetch(`${base}/api/sync?since=0`, { headers: funnel })).status).toBe(404);
    expect((await fetch(`${base}/healthz`, { headers: funnel })).status).toBe(200);
    expect((await fetch(`${base}/integrations/strava/callback?code=x&state=y`, { headers: funnel })).status).toBe(404);
    expect((await fetch(`${base}/api/integrations`)).status).toBe(401);
    const status = await fetch(`${base}/api/integrations`, { headers: { authorization: 'Bearer dev-token' } });
    expect(((await status.json()) as any).integrations.map((i: any) => i.provider)).toEqual(['whoop', 'strava']);
    const callback = await fetch(`${base}/integrations/strava/callback?code=x&state=y`);
    expect(callback.status).toBe(400);
    expect(await callback.text()).toContain('expired or was already used');
    expect((await fetch(`${base}/.well-known/oauth-protected-resource`, { headers: funnel })).status).toBe(200);
    expect((await rpc(base, null, 'initialize', initialize)).status).toBe(401);
  });

  test('a read-only token sees only read tools', async () => {
    const base = await start();
    const full = await rpc(base, 'mcp-token', 'tools/list');
    const read = await rpc(base, 'read-token', 'tools/list');
    const names = (r: { body: any }) => r.body.result.tools.map((t: { name: string }) => t.name);
    expect(names(full)).toContain('schedule_session');
    expect(names(read)).toContain('get_today');
    expect(names(read)).not.toContain('schedule_session');
    expect(names(read)).toContain('get_block_review');
    expect(names(read)).not.toContain('set_block');
    expect(names(read)).toContain('get_swim_summary');
    expect(names(full).length).toBe(31);
  });

  test('Claude plans a time end to end and the phone pulls it', async () => {
    const base = await start();
    await seed(base);
    const before = await (await fetch(`${base}/api/sync?since=0&limit=2000`, { headers: { authorization: 'Bearer dev-token' } })).json() as any;

    const call = (name: string, args: unknown) => rpc(base, 'mcp-token', 'tools/call', { name, arguments: args });
    const today = await call('get_today', {});
    const todayBody = JSON.parse(today.body.result.content[0].text);
    expect(todayBody.sessions[0].name).toBe('Limit climbing');

    const booked = await call('schedule_session', { sessionName: 'Limit climbing', date: '2026-11-24', start: '18:30', plannerEventId: 'evt-9' });
    expect(booked.body.result.isError).toBeUndefined();

    const bad = await call('schedule_session', { sessionName: 'Nope', date: '2026-11-24', start: '18:30' });
    expect(bad.body.result.isError).toBe(true);
    expect(bad.body.result.content[0].text).toMatch(/matches 0 sessions/);

    const after = await (await fetch(`${base}/api/sync?since=${before.cursor}`, { headers: { authorization: 'Bearer dev-token' } })).json() as any;
    const entry = after.records.find((r: { entity: string }) => r.entity === 'scheduledSessions');
    expect(entry.data.startAt).toBe('2026-11-24T23:30:00Z');
    expect(entry.data.plannerEventId).toBe('evt-9');
  });

  test('prompts are listed', async () => {
    const base = await start();
    const prompts = await rpc(base, 'mcp-token', 'prompts/list');
    expect(prompts.body.result.prompts.map((p: { name: string }) => p.name).sort()).toEqual(['plan_next_week', 'reschedule_week', 'review_block', 'weekly_review']);
  });

  test('OAuth: register, approve with the password, exchange, call /mcp', async () => {
    const base = await start();
    const reg = await (await fetch(`${base}/oauth/register`, {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ client_name: 'Claude', redirect_uris: ['https://claude.ai/api/mcp/auth_callback'] }),
    })).json() as any;
    const { createHash, randomBytes } = await import('node:crypto');
    const verifier = randomBytes(32).toString('base64url');
    const challenge = createHash('sha256').update(verifier).digest('base64url');
    const params = { response_type: 'code', client_id: reg.client_id, redirect_uri: 'https://claude.ai/api/mcp/auth_callback', code_challenge: challenge, code_challenge_method: 'S256', state: 'xyz' };

    const wrong = await fetch(`${base}/oauth/authorize`, { method: 'POST', body: new URLSearchParams({ ...params, decision: 'allow', access: 'full', password: 'nope' }), redirect: 'manual' });
    expect(wrong.status).toBe(401);
    const approved = await fetch(`${base}/oauth/authorize`, { method: 'POST', body: new URLSearchParams({ ...params, decision: 'allow', access: 'read', password: 'pw' }), redirect: 'manual' });
    expect(approved.status).toBe(302);
    const code = new URL(approved.headers.get('location')!).searchParams.get('code')!;

    const token = await (await fetch(`${base}/oauth/token`, {
      method: 'POST',
      body: new URLSearchParams({ grant_type: 'authorization_code', code, client_id: reg.client_id, redirect_uri: params.redirect_uri, code_verifier: verifier }),
    })).json() as any;
    expect(token.scope).toBe('chalk.read');
    const tools = await rpc(base, token.access_token, 'tools/list');
    expect(tools.status).toBe(200);
    expect(tools.body.result.tools.every((t: { annotations?: { readOnlyHint?: boolean } }) => t.annotations?.readOnlyHint)).toBe(true);
  });

  test('OAuth: with tokens set but no APP_PASSWORD, nobody can approve a connector', async () => {
    const base = await start(false, { deviceToken: 'dev-token', mcpToken: 'mcp-token', publicUrl: 'https://chalk.example.ts.net', open: false });
    const reg = await (await fetch(`${base}/oauth/register`, {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ client_name: 'Someone', redirect_uris: ['https://evil.example/cb'] }),
    })).json() as any;
    const params = { response_type: 'code', client_id: reg.client_id, redirect_uri: 'https://evil.example/cb', code_challenge: 'x'.repeat(43), code_challenge_method: 'S256' };
    const res = await fetch(`${base}/oauth/authorize`, { method: 'POST', body: new URLSearchParams({ ...params, decision: 'allow', access: 'full' }), redirect: 'manual' });
    expect(res.status).toBe(403);
    expect(res.headers.get('location')).toBeNull();
  });

  test('ATHLETE_NOTES is added to the MCP instructions', async () => {
    process.env.ATHLETE_NOTES = 'Works evening shifts.';
    try {
      const base = await start();
      const init = await rpc(base, 'mcp-token', 'initialize', initialize);
      expect(init.body.result.instructions).toContain('About the athlete: Works evening shifts.');
    } finally {
      delete process.env.ATHLETE_NOTES;
    }
    const base = await start();
    const init = await rpc(base, 'mcp-token', 'initialize', initialize);
    expect(init.body.result.instructions).not.toContain('About the athlete');
  });
});
