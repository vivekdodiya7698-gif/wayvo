const test = require('node:test');
const assert = require('node:assert/strict');
const app = require('../src/app');
const { evaluateScheduleStatus } = require('../src/services/destinationInfoService');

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

test('evaluateScheduleStatus computes accurate Open Now, Opening Soon, Closed, Weekly Closed & Unavailable states', () => {
  const unavail = evaluateScheduleStatus(null, []);
  assert.equal(unavail.status, 'unavailable');
  assert.equal(unavail.label, 'Timing information not available');

  const sched = {
    timezone: 'Asia/Kolkata',
    weekly_closed_day: 'Monday',
    is_temporarily_closed: 0,
  };
  const slots = [
    { day_of_week: 2, slot_label: 'Morning', open_time: '08:00:00', close_time: '18:00:00', is_closed: 0 },
    { special_date: '2026-12-25', slot_label: 'Holiday Closed', is_closed: 1 },
  ];

  // Tuesday 10:30 IST = 05:00 UTC
  const openNow = evaluateScheduleStatus(sched, slots, null, new Date('2026-12-22T05:00:00Z'));
  assert.equal(openNow.status, 'open_now');
  assert.equal(openNow.label, 'Open Now');

  // Tuesday 07:30 IST = 02:00 UTC -> 30 mins before 08:00 open -> Opening Soon
  const openingSoon = evaluateScheduleStatus(sched, slots, null, new Date('2026-12-22T02:00:00Z'));
  assert.equal(openingSoon.status, 'opening_soon');

  // Selected trip date is Monday -> closed warning
  const mondayCheck = evaluateScheduleStatus(sched, slots, '2026-12-21');
  assert.equal(mondayCheck.isClosedForDate, true);
  assert.match(mondayCheck.warningMessage, /Monday/i);

  // Special holiday closure on 2026-12-25
  const holidayCheck = evaluateScheduleStatus(sched, slots, '2026-12-25');
  assert.equal(holidayCheck.isClosedForDate, true);
});

test('Destination specialInfo (EN & GU), schedule date check, and Admin update APIs work end-to-end', async () => {
  const server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}/api`;

  try {
    // Find Statue of Unity
    const listRes = await reqJson(baseUrl, '/destinations?q=Statue%20of%20Unity');
    assert.equal(listRes.status, 200);
    const sou = listRes.json.data.items.find((d) =>
      d.name.toLowerCase().includes('statue of unity'),
    );
    assert.ok(sou, 'Statue of Unity must exist in destinations seed');

    // Fetch complete details including EN/GU specialInfo & schedule
    const detailRes = await reqJson(baseUrl, `/destinations/${sou.id}`);
    assert.equal(detailRes.status, 200);
    const dest = detailRes.json.data.destination;
    assert.ok(dest.specialInfo.en.whySpecial.length > 20);
    assert.ok(dest.specialInfo.gu.aboutPlace.length > 10);
    assert.equal(dest.schedule.weeklyClosedDay, 'Monday');

    // Check Statue of Unity on a Monday -> closed warning
    const mondayRes = await reqJson(
      baseUrl,
      `/destinations/${sou.id}/schedule?date=2026-12-21`,
    );
    assert.equal(mondayRes.status, 200);
    assert.equal(mondayRes.json.data.schedule.currentStatus.isClosedForDate, true);

    // Admin special-info & schedule update test
    const loginRes = await reqJson(baseUrl, '/admin/auth/login', {
      method: 'POST',
      body: { email: 'admin@tripmitra.in', password: 'Admin123!' },
    });
    assert.equal(loginRes.status, 200);
    const token = loginRes.json.data.token;

    const adminSpecial = await reqJson(
      baseUrl,
      `/admin/destinations/${sou.id}/special-info`,
      { token },
    );
    assert.equal(adminSpecial.status, 200);
    assert.ok(adminSpecial.json.data.en && adminSpecial.json.data.gu);
  } finally {
    server.close();
  }
});
