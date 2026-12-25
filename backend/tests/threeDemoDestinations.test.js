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

test('Approved 5-Destination Catalog: DB, Search, Admin Create/Import/Delete Blocking, and Trip Planning', async () => {
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}/api`;
  const tag = `${Date.now()}_${Math.floor(Math.random() * 10000)}`;

  try {
    // 1. Public catalog contains ONLY the 5 approved destinations
    const destRes = await jsonReq(baseUrl, 'GET', '/destinations?limit=50');
    assert.equal(destRes.status, 200);
    const items = destRes.json.data.items;
    assert.equal(items.length, 5);
    assert.deepEqual(
      items.map((d) => Number(d.id)).sort((a, b) => a - b),
      [1, 3, 4, 5, 15],
    );

    // 2. Geocoding/Search never returns unauthorized places (e.g., Manali/Goa/Jaipur)
    const searchBad = await jsonReq(baseUrl, 'GET', '/maps/geocode?q=Manali');
    assert.equal(searchBad.status, 200);
    assert.equal(searchBad.json.data.items.length, 0);

    const searchTaj = await jsonReq(baseUrl, 'GET', '/maps/geocode?q=Taj');
    assert.equal(searchTaj.status, 200);
    assert.equal(searchTaj.json.data.items.length, 1);
    assert.equal(searchTaj.json.data.items[0].name, 'Taj Mahal');

    // 3. Direct MySQL count check
    const [[dbCnt]] = await pool.query(
      'SELECT COUNT(*) AS cnt FROM destinations WHERE deleted_at IS NULL',
    );
    assert.equal(Number(dbCnt.cnt), 5);

    // 4. Admin sees ONLY 5 destinations, can edit them, CANNOT create/import/delete destinations
    const adminLogin = await jsonReq(baseUrl, 'POST', '/admin/auth/login', {
      body: { email: 'admin@tripmitra.in', password: 'Admin123!' },
    });
    assert.equal(adminLogin.status, 200);
    const adminToken = adminLogin.json.data.token;

    const adminList = await jsonReq(baseUrl, 'GET', '/admin/destinations', {
      token: adminToken,
    });
    assert.equal(adminList.status, 200);
    assert.equal(adminList.json.data.length, 5);

    const createBlocked = await jsonReq(baseUrl, 'POST', '/admin/destinations', {
      token: adminToken,
      body: {
        name: 'Unauthorized Place',
        stateId: 7,
        cityId: 1,
        categoryId: 1,
        latitude: 23.0,
        longitude: 72.5,
      },
    });
    assert.equal(createBlocked.status, 403);

    const importBlocked = await jsonReq(baseUrl, 'POST', '/admin/destinations/import-csv', {
      token: adminToken,
      body: { csvText: 'name,state,city,category,latitude,longitude\nDemo,Gujarat,Ekta Nagar,Museums,23,72' },
    });
    assert.equal(importBlocked.status, 403);

    const deleteBlocked = await jsonReq(baseUrl, 'DELETE', '/admin/destinations/1', {
      token: adminToken,
    });
    assert.equal(deleteBlocked.status, 403);

    const editAllowed = await jsonReq(baseUrl, 'PUT', '/admin/destinations/15', {
      token: adminToken,
      body: { openingHours: '06:00 AM - 06:30 PM (Closed Fri)' },
    });
    assert.equal(editAllowed.status, 200);

    // 5. User registration + Trip Planning: allows 1, 2, or 3 permitted destinations & rejects unauthorized stops
    const regUser = await jsonReq(baseUrl, 'POST', '/auth/register', {
      body: {
        name: 'ThreeDest Tester',
        email: `threedest_${tag}@example.com`,
        password: 'Password123!',
      },
    });
    assert.equal(regUser.status, 201);
    const userToken = regUser.json.data.token;

    // 1 permitted destination allowed
    const trip1 = await jsonReq(baseUrl, 'POST', '/trips', {
      token: userToken,
      body: {
        title: 'Solo Taj Visit',
        startName: 'Agra Station',
        startLat: 27.15,
        startLng: 77.99,
        stops: [{ destinationId: 15, name: 'Taj Mahal', latitude: 27.1751, longitude: 78.0421 }],
      },
    });
    assert.equal(trip1.status, 201);

    // Unauthorized destination rejected (403)
    const tripBad = await jsonReq(baseUrl, 'POST', '/trips', {
      token: userToken,
      body: {
        title: 'Bad Stop Trip',
        startName: 'Ahmedabad',
        startLat: 23.0225,
        startLng: 72.5714,
        stops: [{ name: 'Goa Beach', latitude: 15.5, longitude: 73.7 }],
      },
    });
    assert.equal(tripBad.status, 403);
  } finally {
    await pool.query('DELETE FROM users WHERE email = ?', [`threedest_${tag}@example.com`]);
    await new Promise((resolve) => server.close(resolve));
  }
});
