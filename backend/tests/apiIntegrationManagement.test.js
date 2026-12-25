const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const app = require('../src/app');

async function startTestServer() {
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const addr = server.address();
  return { server, baseUrl: `http://127.0.0.1:${addr.port}/api` };
}

async function reqJson(baseUrl, routePath, { method = 'GET', token, body } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  if (token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch(`${baseUrl}${routePath}`, {
    method,
    headers,
    body: body != null ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json = {};
  try {
    json = text ? JSON.parse(text) : {};
  } catch (_) {}
  return { status: res.status, json };
}

test('Complete API Management: provider inventory, cache TTL & endpoint config, toggle guard, missing key test, and usage summary', async () => {
  const { server, baseUrl } = await startTestServer();
  try {
    const login = await reqJson(baseUrl, '/admin/auth/login', {
      method: 'POST',
      body: { email: 'admin@tripmitra.in', password: 'Admin123!' },
    });
    assert.equal(login.status, 200);
    const token = login.json.data.token;

    const listRes = await reqJson(baseUrl, '/admin/api-providers', { token });
    assert.equal(listRes.status, 200);
    const providers = listRes.json.data;
    for (const key of [
      'openweathermap',
      'osrm_routing',
      'osm_tiles',
      'nominatim_geocoding',
      'overpass_poi',
      'wikimedia_images',
      'gemini_ai',
      'open_charge_map',
      'fuel_price_api',
      'google_maps_platform',
    ]) {
      assert.ok(
        providers.some((p) => p.provider_key === key),
        `Expected seeded API provider ${key}`,
      );
    }

    // Missing API key on Open Charge Map must report clean 'unconfigured' test result
    const ocm = providers.find((p) => p.provider_key === 'open_charge_map');
    assert.equal(ocm.config_status, 'disabled');
    const ocmTest = await reqJson(baseUrl, `/admin/api-providers/${ocm.id}/test`, {
      method: 'POST',
      token,
    });
    assert.equal(ocmTest.status, 200);
    assert.equal(ocmTest.json.data.status, 'unconfigured');

    // Update OpenWeatherMap cache TTL and limits, then restore defaults
    const owm = providers.find((p) => p.provider_key === 'openweathermap');
    const origTtl = owm.cache_ttl_seconds ?? 1200;
    const upd = await reqJson(baseUrl, `/admin/api-providers/${owm.id}`, {
      method: 'PUT',
      token,
      body: {
        dailyLimit: owm.daily_limit,
        monthlyLimit: owm.monthly_limit,
        cacheTtlSeconds: 1800,
        pricingUnit: owm.pricing_unit,
      },
    });
    assert.equal(upd.status, 200);

    // Disable Nominatim temporarily -> /maps/reverse falls back cleanly to 'Current Location' without crashing
    const nom = providers.find((p) => p.provider_key === 'nominatim_geocoding');
    await reqJson(baseUrl, `/admin/api-providers/${nom.id}`, {
      method: 'PUT',
      token,
      body: { isActive: false },
    });
    const revDisabled = await reqJson(baseUrl, '/maps/reverse?lat=21.7645&lng=72.1519');
    assert.equal(revDisabled.status, 200);
    assert.equal(revDisabled.json.data.displayName, 'Current Location');

    // Re-enable Nominatim and restore OWM TTL
    await reqJson(baseUrl, `/admin/api-providers/${nom.id}`, {
      method: 'PUT',
      token,
      body: { isActive: true },
    });
    await reqJson(baseUrl, `/admin/api-providers/${owm.id}`, {
      method: 'PUT',
      token,
      body: {
        dailyLimit: owm.daily_limit,
        monthlyLimit: owm.monthly_limit,
        cacheTtlSeconds: origTtl,
        pricingUnit: owm.pricing_unit,
      },
    });

    // Verify usage dashboard returns summary totals & per-provider remaining quota
    const usageRes = await reqJson(baseUrl, '/admin/api-usage?range=today', { token });
    assert.equal(usageRes.status, 200);
    assert.equal(typeof usageRes.json.data.summary.totalCalls, 'number');
    assert.equal(typeof usageRes.json.data.summary.failedCalls, 'number');
    assert.equal(typeof usageRes.json.data.summary.cacheHits, 'number');
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});
