const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const jwt = require('jsonwebtoken');
const app = require('../src/app');
const env = require('../src/config/environment');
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

test('WAYVO Trip Expenses Management: categories, CRUD, split settlement, receipt validation, completion persistence & user isolation', async () => {
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}/api`;

  const ts = Date.now();
  let userAId = null;
  let userBId = null;
  let tripId = null;

  try {
    // 1. Public expense categories should return all 12 built-in categories
    const catRes = await reqJson(baseUrl, '/expense-categories');
    assert.equal(catRes.status, 200);
    assert.ok(catRes.json.data.length >= 12);
    const keys = catRes.json.data.map((c) => c.key);
    for (const expectedKey of [
      'petrol',
      'diesel',
      'cng',
      'ev_charging',
      'food_drinks',
      'hotel',
      'toll',
      'parking',
      'vehicle_maintenance',
      'shopping',
      'tickets',
      'other',
    ]) {
      assert.ok(keys.includes(expectedKey), `Missing category ${expectedKey}`);
    }

    // 2. Register User A & User B
    const regA = await reqJson(baseUrl, '/auth/register', {
      method: 'POST',
      body: { name: 'Riya Patel', email: `riya.exp.${ts}@example.com`, password: 'Password123!' },
    });
    assert.equal(regA.status, 201);
    userAId = regA.json.data.user.id;
    const tokenA = regA.json.data.token;

    const regB = await reqJson(baseUrl, '/auth/register', {
      method: 'POST',
      body: { name: 'Karan Shah', email: `karan.exp.${ts}@example.com`, password: 'Password123!' },
    });
    assert.equal(regB.status, 201);
    userBId = regB.json.data.user.id;
    const tokenB = regB.json.data.token;

    // 3. Create an active trip for User A
    const tripRes = await reqJson(baseUrl, '/trips', {
      method: 'POST',
      token: tokenA,
      body: {
        title: 'Ahmedabad to Somnath Road Trip',
        startName: 'Ahmedabad',
        startLat: 23.0225,
        startLng: 72.5714,
        status: 'active',
        plannedDistanceKm: 410,
        estimatedDurationMin: 440,
        travellersCount: 2,
        stops: [{ destinationId: 3, name: 'Somnath Temple', latitude: 20.888, longitude: 70.4012 }],
      },
    });
    assert.equal(tripRes.status, 201);
    tripId = tripRes.json.data.id;

    // 4. Receipt upload validates image binary signature & rejects spoofed text
    const badReceipt = await reqJson(baseUrl, `/trips/${tripId}/expenses/receipt`, {
      method: 'POST',
      token: tokenA,
      body: {
        dataBase64: `data:image/png;base64,${Buffer.from('NOT_A_PNG_FILE').toString('base64')}`,
      },
    });
    assert.equal(badReceipt.status, 400);

    // Minimal valid 1x1 PNG
    const validPngB64 =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
    const okReceipt = await reqJson(baseUrl, `/trips/${tripId}/expenses/receipt`, {
      method: 'POST',
      token: tokenA,
      body: {
        dataBase64: `data:image/png;base64,${validPngB64}`,
      },
    });
    assert.equal(okReceipt.status, 201);
    assert.ok(okReceipt.json.data.url.startsWith('/uploads/receipts/'));

    // 5. Add multi-category & shared expenses
    const eFuel = await reqJson(baseUrl, `/trips/${tripId}/expenses`, {
      method: 'POST',
      token: tokenA,
      body: {
        category: 'petrol',
        title: 'IOCL Pump Tank Full',
        amount: 2500,
        paymentMethod: 'UPI',
        paidBy: 'Riya',
        isShared: true,
        splitType: 'equal',
        splits: [
          { participant: 'Riya', amountOwed: 1250 },
          { participant: 'Meet', amountOwed: 1250 },
        ],
        locationName: 'Rajkot Highway',
        locationLat: 22.3039,
        locationLng: 70.8022,
        receiptUrl: okReceipt.json.data.url,
      },
    });
    assert.equal(eFuel.status, 201);
    const fuelExpId = eFuel.json.data.id;

    const eFood = await reqJson(baseUrl, `/trips/${tripId}/expenses`, {
      method: 'POST',
      token: tokenA,
      body: {
        category: 'food_drinks',
        title: 'Kathiyawadi Lunch',
        amount: 1500,
        paymentMethod: 'Cash',
        paidBy: 'Meet',
        isShared: true,
        splitType: 'custom',
        splits: [
          { participant: 'Riya', amountOwed: 750 },
          { participant: 'Meet', amountOwed: 750 },
        ],
      },
    });
    assert.equal(eFood.status, 201);

    const eHotel = await reqJson(baseUrl, `/trips/${tripId}/expenses`, {
      method: 'POST',
      token: tokenA,
      body: { category: 'hotel', title: 'Somnath Stay', amount: 3000, paymentMethod: 'Card' },
    });
    assert.equal(eHotel.status, 201);

    const eToll = await reqJson(baseUrl, `/trips/${tripId}/expenses`, {
      method: 'POST',
      token: tokenA,
      body: { category: 'toll', title: 'NH51 Toll', amount: 500, paymentMethod: 'FASTag' },
    });
    assert.equal(eToll.status, 201);

    const eTicket = await reqJson(baseUrl, `/trips/${tripId}/expenses`, {
      method: 'POST',
      token: tokenA,
      body: { category: 'tickets', title: 'Light Show', amount: 1000, paymentMethod: 'UPI' },
    });
    assert.equal(eTicket.status, 201);
    const ticketExpId = eTicket.json.data.id;

    // 6. Verify automatic totals, category groups & shared settlement math
    const listRes = await reqJson(baseUrl, `/trips/${tripId}/expenses`, { token: tokenA });
    assert.equal(listRes.status, 200);
    const summary = listRes.json.data.summary;
    assert.equal(summary.totalExpenses, 8500);
    assert.equal(summary.fuelTotal, 2500);
    assert.equal(summary.foodTotal, 1500);
    assert.equal(summary.hotelTotal, 3000);
    assert.equal(summary.tollParkingTotal, 500);
    assert.equal(summary.otherTotal, 1000);
    assert.equal(summary.settlement.hasSharedExpenses, true);
    assert.equal(summary.settlement.transfers.length, 1);
    assert.equal(summary.settlement.transfers[0].from, 'Meet');
    assert.equal(summary.settlement.transfers[0].to, 'Riya');
    assert.equal(summary.settlement.transfers[0].amount, 500);

    // 7. Complete trip -> User can still view & edit expenses in completed history
    const completeRes = await reqJson(baseUrl, `/trips/${tripId}/status`, {
      method: 'PATCH',
      token: tokenA,
      body: { status: 'completed' },
    });
    assert.equal(completeRes.status, 200);

    const editPostComplete = await reqJson(baseUrl, `/trips/${tripId}/expenses/${fuelExpId}`, {
      method: 'PUT',
      token: tokenA,
      body: { amount: 2800, title: 'IOCL Pump Tank Full (Updated)' },
    });
    assert.equal(editPostComplete.status, 200);
    assert.equal(editPostComplete.json.data.summary.fuelTotal, 2800);
    assert.equal(editPostComplete.json.data.summary.totalExpenses, 8800);

    // 8. User B strictly blocked from User A's trip expenses, edit, delete & receipt upload
    assert.equal((await reqJson(baseUrl, `/trips/${tripId}/expenses`, { token: tokenB })).status, 403);
    assert.equal(
      (await reqJson(baseUrl, `/trips/${tripId}/expenses/${fuelExpId}`, {
        method: 'PUT',
        token: tokenB,
        body: { amount: 1 },
      })).status,
      403,
    );
    assert.equal(
      (await reqJson(baseUrl, `/trips/${tripId}/expenses/${ticketExpId}`, {
        method: 'DELETE',
        token: tokenB,
      })).status,
      403,
    );
    assert.equal(
      (await reqJson(baseUrl, `/trips/${tripId}/expenses/receipt`, {
        method: 'POST',
        token: tokenB,
        body: { dataBase64: `data:image/png;base64,${validPngB64}` },
      })).status,
      403,
    );

    // 9. Delete one expense -> total recalculates cleanly
    const delRes = await reqJson(baseUrl, `/trips/${tripId}/expenses/${ticketExpId}`, {
      method: 'DELETE',
      token: tokenA,
    });
    assert.equal(delRes.status, 200);
    assert.equal(delRes.json.data.summary.otherTotal, 0);
    assert.equal(delRes.json.data.summary.totalExpenses, 7800);

    // 10. Admin can create/disable custom category
    const [admins] = await pool.query(
      "SELECT id, email, admin_role FROM admins WHERE admin_role = 'super_admin' AND is_active = 1 LIMIT 1",
    );
    if (admins.length > 0) {
      const adminToken = jwt.sign(
        { userId: admins[0].id, accountType: 'admin', role: 'admin', adminRole: admins[0].admin_role },
        env.jwtSecret,
        { expiresIn: '1h' },
      );
      const customKey = `ferry_${ts}`.slice(0, 32);
      const adminCreate = await reqJson(baseUrl, '/admin/expense-categories', {
        method: 'POST',
        token: adminToken,
        body: { key: customKey, label: 'Okha Ferry', summaryGroup: 'other' },
      });
      assert.equal(adminCreate.status, 201);
      assert.ok(adminCreate.json.data.some((c) => c.key === customKey));
      await pool.query('DELETE FROM expense_categories WHERE category_key = ?', [customKey]);
    }
  } finally {
    if (tripId) await pool.query('DELETE FROM trips WHERE id = ?', [tripId]);
    if (userAId || userBId) {
      await pool.query('DELETE FROM users WHERE id IN (?, ?)', [userAId || 0, userBId || 0]);
    }
    await new Promise((resolve) => server.close(resolve));
  }
});
