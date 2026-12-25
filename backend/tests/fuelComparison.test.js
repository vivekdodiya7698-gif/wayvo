const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const app = require('../src/app');

async function jsonReq(baseUrl, method, path, body) {
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers: { 'Content-Type': 'application/json' },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  const text = await res.text();
  let json = {};
  try {
    json = JSON.parse(text);
  } catch (_) {}
  return { status: res.status, json };
}

test('Fuel API: returns all 4 regional fuel/EV prices with source, location, timestamp, and honest route station handling', async () => {
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}/api`;

  try {
    // 1. Gujarat corridor rates (Statue of Unity -> Somnath)
    const guj = await jsonReq(baseUrl, 'GET', '/fuel/prices?lat=21.838&lng=73.7191');
    assert.equal(guj.status, 200);
    assert.equal(guj.json.data.prices.length, 4);
    assert.deepEqual(
      guj.json.data.prices.map((p) => p.fuelType),
      ['petrol', 'diesel', 'cng', 'ev'],
    );
    assert.ok(guj.json.data.location.includes('Gujarat'));
    assert.ok(guj.json.data.source.length > 0);
    assert.ok(guj.json.data.updatedAt);

    // 2. Uttar Pradesh corridor rates (Agra / Taj Mahal)
    const up = await jsonReq(baseUrl, 'GET', '/fuel/prices?lat=27.1751&lng=78.0421');
    assert.equal(up.status, 200);
    assert.equal(up.json.data.prices.length, 4);
    assert.ok(up.json.data.location.includes('Uttar Pradesh'));

    // 3. Invalid empty route points rejected 400
    const badRoute = await jsonReq(baseUrl, 'POST', '/fuel/route-overview', { points: [] });
    assert.equal(badRoute.status, 400);

    // 4. Valid route overview always includes 4 fuel rates + stations payload cleanly
    const routeRes = await jsonReq(baseUrl, 'POST', '/fuel/route-overview', {
      points: [
        { lat: 23.0225, lng: 72.5714 },
        { lat: 21.838, lng: 73.7191 },
      ],
      bufferKm: 5,
      limit: 10,
    });
    assert.equal(routeRes.status, 200);
    assert.equal(routeRes.json.data.prices.length, 4);
    assert.ok(Array.isArray(routeRes.json.data.stations));
    for (const st of routeRes.json.data.stations) {
      if (!st.hasVerifiedStationPrice) {
        assert.equal(st.verifiedPrices, null);
      }
    }
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});
