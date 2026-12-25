const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const { io: ioClient } = require('socket.io-client');
const app = require('../src/app');
const { pool } = require('../src/config/database');
const { initTrackingSocket } = require('../src/sockets/trackingSocket');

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

test('Strict user-level data isolation: User A vs User B IDOR prevention, spoofed userId rejection, and WebSocket auth', async () => {
  const server = http.createServer(app);
  const io = initTrackingSocket(server);
  app.set('io', io);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const rootUrl = `http://127.0.0.1:${port}`;
  const baseUrl = `${rootUrl}/api`;

  const ts = Date.now();
  const emailA = `usera.${ts}@example.com`;
  const emailB = `userb.${ts}@example.com`;

  try {
    // 1. Register two distinct users: User A and User B
    const regA = await reqJson(baseUrl, '/auth/register', {
      method: 'POST',
      body: { name: 'User Alpha', email: emailA, password: 'Password123!' },
    });
    assert.equal(regA.status, 201);
    const userA = regA.json.data.user;
    const tokenA = regA.json.data.token;

    const regB = await reqJson(baseUrl, '/auth/register', {
      method: 'POST',
      body: { name: 'User Beta', email: emailB, password: 'Password123!' },
    });
    assert.equal(regB.status, 201);
    const userB = regB.json.data.user;
    const tokenB = regB.json.data.token;
    assert.notEqual(userA.id, userB.id);

    // 2. Unauthenticated callers must be blocked from private resources
    for (const privPath of [
      '/trips',
      '/trips/preferences',
      '/destinations/favourites',
      '/hotels/favourites',
      '/restaurants/favourites',
      '/support/tickets/mine',
    ]) {
      const unauthRes = await reqJson(baseUrl, privPath);
      assert.equal(unauthRes.status, 401, `Expected 401 for unauthenticated ${privPath}`);
    }

    // 3. User A creates private trip, expense, preference, saved destination, ticket & live GPS share
    const tripCreateA = await reqJson(baseUrl, '/trips', {
      method: 'POST',
      token: tokenA,
      body: {
        title: 'User A Private Coastal Trip',
        startName: 'Ahmedabad',
        startLat: 23.0225,
        startLng: 72.5714,
        stops: [{ destinationId: 3, name: 'Somnath Temple', latitude: 20.888, longitude: 70.4012 }],
      },
    });
    assert.equal(tripCreateA.status, 201);
    const tripAId = tripCreateA.json.data.id;
    assert.equal(Number(tripCreateA.json.data.userId), Number(userA.id));

    const expCreateA = await reqJson(baseUrl, `/trips/${tripAId}/expenses`, {
      method: 'POST',
      token: tokenA,
      body: { category: 'fuel', title: 'Highway Fuel', actualAmount: 2400 },
    });
    assert.equal(expCreateA.status, 201);

    await reqJson(baseUrl, '/destinations/1/favourite', {
      method: 'POST',
      token: tokenA,
    });

    const ticketA = await reqJson(baseUrl, '/support/tickets', {
      method: 'POST',
      token: tokenA,
      body: { subject: 'Private Issue A', message: 'User A private support message' },
    });
    assert.equal(ticketA.status, 201);
    const ticketAId = ticketA.json.data.ticketId;

    const shareA = await reqJson(baseUrl, '/tracking/start', {
      method: 'POST',
      token: tokenA,
      body: { tripId: tripAId, latitude: 23.02, longitude: 72.57 },
    });
    assert.equal(shareA.status, 201);
    const shareTokenA = shareA.json.data.shareToken;

    // 4. User B attempts IDOR reads/edits/deletes against ALL of User A's records -> 403 Forbidden
    const listB = await reqJson(baseUrl, '/trips', { token: tokenB });
    assert.equal(listB.status, 200);
    assert.equal(listB.json.data.some((t) => Number(t.id) === Number(tripAId)), false);

    assert.equal((await reqJson(baseUrl, `/trips/${tripAId}`, { token: tokenB })).status, 403);
    assert.equal(
      (await reqJson(baseUrl, `/trips/${tripAId}/status`, {
        method: 'PATCH',
        token: tokenB,
        body: { status: 'cancelled' },
      })).status,
      403,
    );
    assert.equal(
      (await reqJson(baseUrl, `/trips/${tripAId}`, { method: 'DELETE', token: tokenB })).status,
      403,
    );
    assert.equal((await reqJson(baseUrl, `/trips/${tripAId}/expenses`, { token: tokenB })).status, 403);
    assert.equal(
      (await reqJson(baseUrl, `/trips/${tripAId}/expenses`, {
        method: 'POST',
        token: tokenB,
        body: { category: 'food', title: 'Intruder', actualAmount: 100 },
      })).status,
      403,
    );
    assert.equal((await reqJson(baseUrl, `/trips/${tripAId}/summary`, { token: tokenB })).status, 403);

    const favDestB = await reqJson(baseUrl, '/destinations/favourites', { token: tokenB });
    assert.equal(favDestB.status, 200);
    assert.equal(favDestB.json.data.items.length, 0);

    assert.equal((await reqJson(baseUrl, `/support/tickets/${ticketAId}`, { token: tokenB })).status, 403);

    // User B cannot share User A's trip, inject GPS into User A's live share, or stop it
    assert.equal(
      (await reqJson(baseUrl, '/tracking/start', {
        method: 'POST',
        token: tokenB,
        body: { tripId: tripAId, latitude: 21.1, longitude: 72.8 },
      })).status,
      403,
    );
    assert.equal(
      (await reqJson(baseUrl, `/tracking/${shareTokenA}/location`, {
        method: 'POST',
        token: tokenB,
        body: { latitude: 19.0, longitude: 72.8 },
      })).status,
      403,
    );
    assert.equal(
      (await reqJson(baseUrl, `/tracking/${shareTokenA}/stop`, {
        method: 'POST',
        token: tokenB,
      })).status,
      403,
    );

    // 5. Spoofing userId in body cannot assign ownership to User A
    const spoofTripB = await reqJson(baseUrl, '/trips', {
      method: 'POST',
      token: tokenB,
      body: {
        userId: userA.id,
        title: 'User B Spoof Attempt',
        startName: 'Surat',
        startLat: 21.17,
        startLng: 72.83,
        stops: [{ destinationId: 15, name: 'Taj Mahal', latitude: 27.1751, longitude: 78.0421 }],
      },
    });
    assert.equal(spoofTripB.status, 201);
    assert.equal(Number(spoofTripB.json.data.userId), Number(userB.id));

    // Normal users blocked from Admin endpoints (403)
    assert.equal((await reqJson(baseUrl, '/admin/users', { token: tokenA })).status, 403);
    assert.equal((await reqJson(baseUrl, '/admin/trips', { token: tokenB })).status, 403);

    // 6. WebSocket unauthorized subscriptions & cross-user GPS mutations rejected
    const socketB = ioClient(rootUrl, {
      auth: { token: tokenB },
      transports: ['websocket'],
      forceNew: true,
    });
    await new Promise((resolve) => socketB.once('connect', resolve));

    const errEvents = [];
    socketB.on('tracking:error', (payload) => errEvents.push(payload));

    socketB.emit('user:subscribe', userA.id);
    socketB.emit('tracking:join', 'invalid_short_token');
    socketB.emit('tracking:update', {
      shareToken: shareTokenA,
      latitude: 10.0,
      longitude: 10.0,
    });
    socketB.emit('tracking:stop', shareTokenA);

    await new Promise((resolve) => setTimeout(resolve, 250));
    socketB.disconnect();

    assert.ok(errEvents.length >= 3, 'Expected Socket.IO rejections for unauthorized subscriptions/updates');
    assert.ok(errEvents.some((e) => e.code === 'UNAUTHORIZED'));
    assert.ok(errEvents.some((e) => e.code === 'FORBIDDEN'));
  } finally {
    await pool.query('DELETE FROM users WHERE email IN (?, ?)', [emailA, emailB]);
    io.close();
    await new Promise((resolve) => server.close(resolve));
  }
});
