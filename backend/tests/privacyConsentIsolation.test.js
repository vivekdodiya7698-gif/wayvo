const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const app = require('../src/app');
const { pool } = require('../src/config/database');

async function jsonReq(baseUrl, method, path, { token, body } = {}) {
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  const text = await res.text();
  let json = {};
  try {
    json = JSON.parse(text);
  } catch (_) {}
  return { status: res.status, json };
}

test('Privacy Consents: strict per-user isolation, intro sync, withdrawal stops live sharing, and spoofed userId ignored', async () => {
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}/api`;
  const tag = `${Date.now()}_${Math.floor(Math.random() * 10000)}`;

  try {
    // Unauthenticated access must fail 401
    assert.equal((await jsonReq(baseUrl, 'GET', '/privacy/consents')).status, 401);
    assert.equal((await jsonReq(baseUrl, 'PUT', '/privacy/consents', { body: { liveLocationSharingConsent: true } })).status, 401);

    // Register User A & User B
    const regA = await jsonReq(baseUrl, 'POST', '/auth/register', {
      body: { name: 'Privacy User A', email: `priva_${tag}@example.com`, password: 'Password123!' },
    });
    const regB = await jsonReq(baseUrl, 'POST', '/auth/register', {
      body: { name: 'Privacy User B', email: `privb_${tag}@example.com`, password: 'Password123!' },
    });
    assert.equal(regA.status, 201);
    assert.equal(regB.status, 201);
    assert.equal(regA.json.data.user.permissionsIntroCompleted, false);

    const tokenA = regA.json.data.token;
    const tokenB = regB.json.data.token;
    const userAId = regA.json.data.user.id;
    const userBId = regB.json.data.user.id;

    // User A completes intro & grants live sharing + background consent
    const introA = await jsonReq(baseUrl, 'POST', '/privacy/intro-complete', {
      token: tokenA,
      body: { skipped: false, userId: userBId }, // spoofed userId must be ignored
    });
    assert.equal(introA.status, 200);
    assert.equal(introA.json.data.preferences.userId, userAId);
    assert.equal(introA.json.data.preferences.permissionsIntroCompleted, true);

    const updateA = await jsonReq(baseUrl, 'PUT', '/privacy/consents', {
      token: tokenA,
      body: {
        userId: userBId, // spoofed userId ignored
        liveLocationSharingConsent: true,
        backgroundLocationConsent: true,
        voiceAssistantConsent: true,
        source: 'test_suite',
      },
    });
    assert.equal(updateA.status, 200);
    assert.equal(updateA.json.data.preferences.liveLocationSharingConsent, true);
    assert.ok(updateA.json.data.preferences.liveLocationConsentAt);
    assert.equal(updateA.json.data.consentHistory.length >= 2, true);

    // User B stays isolated (intro still false, sharing consent still false)
    const getB = await jsonReq(baseUrl, 'GET', '/privacy/consents', { token: tokenB });
    assert.equal(getB.status, 200);
    assert.equal(getB.json.data.preferences.userId, userBId);
    assert.equal(getB.json.data.preferences.permissionsIntroCompleted, false);
    assert.equal(getB.json.data.preferences.liveLocationSharingConsent, false);

    // User A starts live sharing
    const shareStart = await jsonReq(baseUrl, 'POST', '/tracking/start', {
      token: tokenA,
      body: { tripTitle: 'Privacy Share Trip', latitude: 23.0225, longitude: 72.5714 },
    });
    assert.equal(shareStart.status, 201);
    const shareToken = shareStart.json.data.shareToken;

    // User A withdraws live_location_sharing consent -> active session stops immediately & restart is blocked 403
    const withdrawA = await jsonReq(baseUrl, 'POST', '/privacy/withdraw', {
      token: tokenA,
      body: { consentType: 'live_location_sharing', source: 'settings' },
    });
    assert.equal(withdrawA.status, 200);
    assert.equal(withdrawA.json.data.preferences.liveLocationSharingConsent, false);

    const viewAfterWithdraw = await jsonReq(baseUrl, 'GET', `/tracking/${shareToken}`);
    assert.equal(viewAfterWithdraw.status, 200);
    assert.equal(viewAfterWithdraw.json.data.isActive, false);

    const restartBlocked = await jsonReq(baseUrl, 'POST', '/tracking/start', {
      token: tokenA,
      body: { tripTitle: 'Should Be Blocked', latitude: 23.0225, longitude: 72.5714 },
    });
    assert.equal(restartBlocked.status, 403);

    // Subsequent login for User A reflects intro completed
    const loginA = await jsonReq(baseUrl, 'POST', '/auth/login', {
      body: { email: `priva_${tag}@example.com`, password: 'Password123!' },
    });
    assert.equal(loginA.status, 200);
    assert.equal(loginA.json.data.user.permissionsIntroCompleted, true);
  } finally {
    await pool.query('DELETE FROM users WHERE email IN (?, ?)', [
      `priva_${tag}@example.com`,
      `privb_${tag}@example.com`,
    ]);
    await new Promise((resolve) => server.close(resolve));
  }
});
