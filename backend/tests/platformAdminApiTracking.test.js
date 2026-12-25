const test = require('node:test');
const assert = require('node:assert/strict');
const app = require('../src/app');
const { pool } = require('../src/config/database');
const { encryptSecret, decryptSecret, maskSecret } = require('../src/utils/cryptoVault');
const { trackExternalCall } = require('../src/services/apiUsageTrackingService');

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
  let json;
  try {
    json = JSON.parse(text);
  } catch {
    json = { raw: text };
  }
  return { status: res.status, json };
}

test('AES-256-GCM cryptoVault encrypts, decrypts, and masks credentials safely', () => {
  const sample = 'sk_test_tripmitra_super_secret_987654321';
  const encrypted = encryptSecret(sample, 'unit_test_secret_material');
  assert.ok(!encrypted.includes(sample), 'Ciphertext must never expose plaintext');
  const decrypted = decryptSecret(encrypted, 'unit_test_secret_material');
  assert.equal(decrypted, sample);
  assert.equal(maskSecret(sample), 'sk_t********4321');
});

test('Platform Admin RBAC, API Usage Tracking (0-count cache hits), Credentials Vault, Flags sync & AI Assistant', async () => {
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}/api`;

  try {
    // 1. Admin login + refresh token rotation
    const loginRes = await reqJson(baseUrl, '/admin/auth/login', {
      method: 'POST',
      body: { email: 'admin@tripmitra.in', password: 'Admin123!' },
    });
    assert.equal(loginRes.status, 200);
    const adminToken = loginRes.json.data.token;
    const refreshToken = loginRes.json.data.refreshToken;
    assert.ok(adminToken && refreshToken);

    const refreshed = await reqJson(baseUrl, '/auth/refresh', {
      method: 'POST',
      body: { refreshToken },
    });
    assert.equal(refreshed.status, 200);
    assert.ok(refreshed.json.data.token && refreshed.json.data.refreshToken);
    const activeAdminToken = refreshed.json.data.token;

    // 2. Dashboard, System Health, and API Providers
    const dash = await reqJson(baseUrl, '/admin/dashboard', { token: activeAdminToken });
    assert.equal(dash.status, 200);
    assert.equal(dash.json.data.stats.totalDestinations, 5);

    const health = await reqJson(baseUrl, '/admin/system-health', { token: activeAdminToken });
    assert.equal(health.status, 200);
    assert.equal(health.json.data.database, 'connected');

    const providers = await reqJson(baseUrl, '/admin/api-providers', { token: activeAdminToken });
    assert.equal(providers.status, 200);
    const owm = providers.json.data.find((p) => p.provider_key === 'openweathermap');
    assert.ok(owm);

    // 3. Track 1 real call + 1 cache hit, verify cache hit is excluded from external billable calls
    const beforeUsage = await reqJson(baseUrl, '/admin/api-usage?range=today', {
      token: activeAdminToken,
    });
    const beforeRow = beforeUsage.json.data.providerTable.find(
      (r) => r.provider_key === 'osrm_routing',
    );
    const beforeTotal = Number(beforeRow?.total_calls || 0);
    const beforeCache = Number(beforeRow?.cache_hits || 0);

    await trackExternalCall({
      providerKey: 'osrm_routing',
      serviceName: 'OSRM Road Routing',
      endpointCategory: 'route_test',
      sourceModule: 'integration_test',
      responseTimeMs: 42,
      httpStatus: 200,
      success: true,
      isCacheHit: false,
    });
    await trackExternalCall({
      providerKey: 'osrm_routing',
      serviceName: 'OSRM Road Routing',
      endpointCategory: 'route_test',
      sourceModule: 'integration_test',
      responseTimeMs: 1,
      httpStatus: 200,
      success: true,
      isCacheHit: true,
    });

    const afterUsage = await reqJson(baseUrl, '/admin/api-usage?range=today', {
      token: activeAdminToken,
    });
    const afterRow = afterUsage.json.data.providerTable.find(
      (r) => r.provider_key === 'osrm_routing',
    );
    assert.equal(Number(afterRow.total_calls), beforeTotal + 1);
    assert.equal(Number(afterRow.cache_hits), beforeCache + 1);

    // 4. Encrypted credential save never echoes raw secret back
    const credRes = await reqJson(baseUrl, '/admin/api-credentials', {
      method: 'POST',
      token: activeAdminToken,
      body: { providerId: owm.id, apiKey: 'test_owm_secret_key_9988', label: 'Test Key' },
    });
    assert.equal(credRes.status, 200);
    assert.equal(credRes.json.data.maskedKey, 'test********9988');
    // Clean up dummy test credential so live OWM uses .env cleanly
    await pool.query("DELETE FROM api_credentials WHERE credential_label = 'Test Key'");

    // 5. Feature flag toggle syncs to /api/app/bootstrap
    const disableRes = await reqJson(baseUrl, '/admin/features/ai_assistant', {
      method: 'PUT',
      token: activeAdminToken,
      body: { isEnabled: false },
    });
    assert.equal(disableRes.status, 200);

    const bootDisabled = await reqJson(baseUrl, '/app/bootstrap');
    assert.equal(bootDisabled.status, 200);
    assert.equal(bootDisabled.json.data.featureFlags.ai_assistant, false);

    // Re-enable ai_assistant & verify /api/ai/plan works cleanly
    await reqJson(baseUrl, '/admin/features/ai_assistant', {
      method: 'PUT',
      token: activeAdminToken,
      body: { isEnabled: true },
    });

    const aiRes = await reqJson(baseUrl, '/ai/plan', {
      method: 'POST',
      body: {
        fromName: 'Ahmedabad',
        toName: 'Mumbai',
        stops: ['Statue of Unity', 'Surat'],
        days: 3,
      },
    });
    assert.equal(aiRes.status, 200);
    assert.equal(aiRes.json.data.dayWisePlan.length, 3);

    // 6. RBAC: support_admin cannot access Super Admin API Management endpoints
    const supportEmail = `support.test.${Date.now()}@tripmitra.in`;
    await reqJson(baseUrl, '/admin/admins', {
      method: 'POST',
      token: activeAdminToken,
      body: {
        name: 'Test Support Admin',
        email: supportEmail,
        password: 'Support123!',
        adminRole: 'support_admin',
      },
    });
    const supLogin = await reqJson(baseUrl, '/admin/auth/login', {
      method: 'POST',
      body: { email: supportEmail, password: 'Support123!' },
    });
    assert.equal(supLogin.status, 200);
    const forbidden = await reqJson(baseUrl, '/admin/api-providers', {
      token: supLogin.json.data.token,
    });
    assert.equal(forbidden.status, 403);
    await pool.query('DELETE FROM admins WHERE email = ?', [supportEmail]);
  } finally {
    server.close();
  }
});
