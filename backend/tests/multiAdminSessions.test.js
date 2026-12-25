const test = require('node:test');
const assert = require('node:assert/strict');
const app = require('../src/app');
const { pool } = require('../src/config/database');

async function reqJson(baseUrl, path, { method = 'GET', token = '', body = null } = {}) {
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    ...(body != null ? { body: JSON.stringify(body) } : {}),
  });
  const text = await res.text();
  return { status: res.status, json: JSON.parse(text) };
}

test('Multi-admin isolated sessions on same device, API Admin explicit permission gating, session revocation & audit logs', async () => {
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}/api`;

  const uniqueApiEmail = `api.test.${Date.now()}@tripmitra.in`;
  const uniqueApiUser = `apiuser_${Date.now()}`;

  try {
    // 1. Login Super Admin using username + verify password check
    const superLogin = await reqJson(baseUrl, '/admin/auth/login', {
      method: 'POST',
      body: { username: 'superadmin', password: 'Admin123!' },
    });
    assert.equal(superLogin.status, 200);
    const superToken = superLogin.json.data.token;
    assert.ok(superLogin.json.data.sessionId);

    const verifyOk = await reqJson(baseUrl, '/admin/auth/verify-password', {
      method: 'POST',
      token: superToken,
      body: { password: 'Admin123!' },
    });
    assert.equal(verifyOk.status, 200);

    const verifyBad = await reqJson(baseUrl, '/admin/auth/verify-password', {
      method: 'POST',
      token: superToken,
      body: { password: 'WrongPassword!' },
    });
    assert.equal(verifyBad.status, 401);

    // 2. Super Admin creates an `api_admin` WITHOUT explicit `api_usage` or `api_providers` permission
    const createApiAdmin = await reqJson(baseUrl, '/admin/admins', {
      method: 'POST',
      token: superToken,
      body: {
        name: 'Scoped API Admin',
        email: uniqueApiEmail,
        username: uniqueApiUser,
        password: 'ApiPassword123!',
        adminRole: 'api_admin',
        permissions: ['dashboard'],
      },
    });
    assert.equal(createApiAdmin.status, 201);
    const apiAdminId = createApiAdmin.json.data.id;

    // Login concurrently as second admin on same device using username
    const apiLogin = await reqJson(baseUrl, '/admin/auth/login', {
      method: 'POST',
      body: { username: uniqueApiUser, password: 'ApiPassword123!' },
    });
    assert.equal(apiLogin.status, 200);
    const apiToken1 = apiLogin.json.data.token;
    assert.notEqual(apiLogin.json.data.sessionId, superLogin.json.data.sessionId);

    // 3. API Admin WITHOUT explicit `api_usage` permission -> blocked (403)
    const deniedUsage = await reqJson(baseUrl, '/admin/api-usage', { token: apiToken1 });
    assert.equal(deniedUsage.status, 403);

    // Dashboard still allowed
    const allowedDash = await reqJson(baseUrl, '/admin/dashboard', { token: apiToken1 });
    assert.equal(allowedDash.status, 200);

    // Content Admin endpoint blocked
    const deniedDest = await reqJson(baseUrl, '/admin/destinations', { token: apiToken1 });
    assert.equal(deniedDest.status, 403);

    // 4. Super Admin explicitly grants ONLY `api_usage` and `api_logs`
    const grantRes = await reqJson(baseUrl, '/admin/admins', {
      method: 'POST',
      token: superToken,
      body: {
        name: 'Scoped API Admin',
        email: uniqueApiEmail,
        username: uniqueApiUser,
        adminRole: 'api_admin',
        permissions: ['dashboard', 'api_usage', 'api_logs'],
      },
    });
    assert.equal(grantRes.status, 201);

    const grantedUsage = await reqJson(baseUrl, '/admin/api-usage', { token: apiToken1 });
    assert.equal(grantedUsage.status, 200);
    // Still denied api-providers because not explicitly granted!
    const stillDeniedProviders = await reqJson(baseUrl, '/admin/api-providers', { token: apiToken1 });
    assert.equal(stillDeniedProviders.status, 403);

    // 5. Super Admin revokes API Admin's sessions -> active JWT `apiToken1` is IMMEDIATELY invalidated (401)!
    const revokeRes = await reqJson(baseUrl, `/admin/admins/${apiAdminId}/revoke-sessions`, {
      method: 'POST',
      token: superToken,
    });
    assert.equal(revokeRes.status, 200);
    assert.ok(revokeRes.json.data.revokedCount >= 1);

    const blockedAfterRevoke = await reqJson(baseUrl, '/admin/dashboard', { token: apiToken1 });
    assert.equal(blockedAfterRevoke.status, 401);

    // Super Admin's own isolated session stays 100% intact!
    const superAudit = await reqJson(baseUrl, '/admin/audit-logs', { token: superToken });
    assert.equal(superAudit.status, 200);
    assert.ok(superAudit.json.data.some((l) => l.action === 'admin_login'));
    assert.ok(superAudit.json.data.some((l) => l.action === 'revoke_admin_sessions'));

    // Super Admin logout records `admin_logout`
    const logoutRes = await reqJson(baseUrl, '/admin/auth/logout', {
      method: 'POST',
      token: superToken,
    });
    assert.equal(logoutRes.status, 200);
    const blockedAfterLogout = await reqJson(baseUrl, '/admin/dashboard', { token: superToken });
    assert.equal(blockedAfterLogout.status, 401);
  } finally {
    await pool.query('DELETE FROM admins WHERE email = ?', [uniqueApiEmail]);
    server.close();
  }
});
