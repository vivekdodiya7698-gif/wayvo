const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const app = require('../src/app');
const { pool } = require('../src/config/database');

async function requestJson(baseUrl, method, path, { body = null, token = null } = {}) {
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  const json = await res.json();
  return { status: res.status, json };
}

test('Smart Trip Planner, Hotels, Restaurants, Favourites & Admin CRUD APIs', async () => {
  const server = http.createServer(app);
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}/api`;

  try {
    // 1. Login as seeded admin
    const loginRes = await requestJson(baseUrl, 'POST', '/auth/login', {
      body: { email: 'admin@tripmitra.in', password: 'Admin123!' },
    });
    assert.equal(loginRes.status, 200);
    const adminToken = loginRes.json.data.token;
    assert.ok(adminToken);

    // 2. Smart Day-Wise Itinerary WITHOUT hotels/restaurants (optional toggle OFF)
    const planOff = await requestJson(baseUrl, 'POST', '/trips/plan-itinerary', {
      body: {
        startName: 'Ahmedabad',
        startLat: 23.0225,
        startLng: 72.5714,
        startDate: '2026-12-21',
        returnDate: '2026-12-24',
        travellersCount: 3,
        roomsCount: 2,
        travelMode: 'car',
        isMultiDay: true,
        hotelRequired: false,
        restaurantsRequired: false,
        stops: [
          { destinationId: 1, name: 'Statue of Unity', latitude: 21.838, longitude: 73.7191 },
          { destinationId: 3, name: 'Somnath Temple', latitude: 20.888, longitude: 70.4012 },
          { destinationId: 15, name: 'Taj Mahal', latitude: 27.1751, longitude: 78.0421 },
        ],
      },
    });
    assert.equal(planOff.status, 200);
    assert.ok(planOff.json.data.totalDays >= 1);
    assert.equal(planOff.json.data.days[0].title, 'Day 1: Ahmedabad → Statue of Unity');
    assert.equal(planOff.json.data.days[0].suggestedHotels.length, 0);
    assert.equal(planOff.json.data.days[0].suggestedRestaurants.length, 0);

    // 3. Smart Day-Wise Itinerary WITH optional Hotels & Restaurants ON
    const planOn = await requestJson(baseUrl, 'POST', '/trips/plan-itinerary', {
      body: {
        startName: 'Ahmedabad',
        startLat: 23.0225,
        startLng: 72.5714,
        startDate: '2026-12-21',
        returnDate: '2026-12-24',
        travellersCount: 2,
        roomsCount: 1,
        travelMode: 'car',
        isMultiDay: true,
        hotelRequired: true,
        restaurantsRequired: true,
        hotelBudgetPerNightInr: 6000,
        foodBudgetPerPersonInr: 500,
        preferredHotelCategory: 'all',
        preferredFoodType: 'pure-vegetarian',
        stops: [
          { destinationId: 1, name: 'Statue of Unity', latitude: 21.838, longitude: 73.7191 },
          { destinationId: 3, name: 'Somnath Temple', latitude: 20.888, longitude: 70.4012 },
        ],
      },
    });
    assert.equal(planOn.status, 200);
    assert.ok(planOn.json.data.days[0].suggestedHotels.length >= 1);
    const firstHotel = planOn.json.data.days[0].suggestedHotels[0];
    assert.equal(firstHotel.priceIsIndicative, true);
    assert.equal(firstHotel.liveAvailabilitySupported, false);
    assert.equal(firstHotel.providerRating, null); // Never fake rating

    // 4. Restaurant category filters + favourites
    const catRes = await requestJson(baseUrl, 'GET', '/restaurants/categories');
    assert.equal(catRes.status, 200);
    assert.ok(catRes.json.data.length >= 10);

    const gujRest = await requestJson(baseUrl, 'GET', '/restaurants?category=gujarati');
    assert.equal(gujRest.status, 200);
    assert.ok(gujRest.json.data.length >= 1);
    const rid = gujRest.json.data[0].id;
    await requestJson(baseUrl, 'POST', `/restaurants/${rid}/favourite`, { token: adminToken });
    const favRests = await requestJson(baseUrl, 'GET', '/restaurants/favourites', { token: adminToken });
    assert.ok(favRests.json.data.some((r) => r.id === rid));
    await requestJson(baseUrl, 'DELETE', `/restaurants/${rid}/favourite`, { token: adminToken });

    // 5. Admin Hotel CRUD + toggle + delete cleanup
    const createdHotel = await requestJson(baseUrl, 'POST', '/hotels', {
      token: adminToken,
      body: {
        name: 'Test Heritage Stay',
        category: 'budget',
        address: 'Station Road, Vadodara',
        latitude: 22.31,
        longitude: 73.18,
        indicativePricePerNightInr: 1400,
        amenities: ['Wi-Fi', 'Parking'],
      },
    });
    assert.equal(createdHotel.status, 201);
    const hid = createdHotel.json.data.id;

    const toggled = await requestJson(baseUrl, 'PATCH', `/hotels/${hid}/toggle`, {
      token: adminToken,
      body: { isActive: false },
    });
    assert.equal(toggled.status, 200);
    assert.equal(toggled.json.data.isActive, false);

    const delHotel = await requestJson(baseUrl, 'DELETE', `/hotels/${hid}`, { token: adminToken });
    assert.equal(delHotel.status, 200);

    // 6. Admin Restaurant CRUD cleanup
    const createdRest = await requestJson(baseUrl, 'POST', '/restaurants', {
      token: adminToken,
      body: {
        name: 'Test Saffron Thali',
        address: 'Ring Road, Surat',
        latitude: 21.18,
        longitude: 72.83,
        foodType: 'pure_veg',
        cuisineTags: ['Gujarati', 'Pure Vegetarian'],
        avgPricePerPersonInr: 250,
      },
    });
    assert.equal(createdRest.status, 201);
    const delRest = await requestJson(baseUrl, 'DELETE', `/restaurants/${createdRest.json.data.id}`, {
      token: adminToken,
    });
    assert.equal(delRest.status, 200);

    // 7. Save & load preferences
    const savedPref = await requestJson(baseUrl, 'PUT', '/trips/preferences', {
      token: adminToken,
      body: {
        travelMode: 'bike',
        travellersCount: 2,
        hotelRequired: true,
        restaurantsRequired: true,
        hotelBudgetPerNightInr: 3000,
        foodBudgetPerPersonInr: 350,
      },
    });
    assert.equal(savedPref.status, 200);
    assert.equal(savedPref.json.data.travelMode, 'bike');
    assert.equal(savedPref.json.data.hotelRequired, true);
  } finally {
    await new Promise((resolve) => server.close(resolve));
    await pool.end();
  }
});
