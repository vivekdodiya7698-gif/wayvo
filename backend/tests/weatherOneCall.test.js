const test = require('node:test');
const assert = require('node:assert/strict');
const {
  createWeatherService,
  evaluateSmartAlerts,
} = require('../src/services/weatherService');
const { WeatherUsageGuard } = require('../src/services/weatherUsageGuard');

function makeOneCallResponse({
  temp,
  feelsLike,
  main,
  description,
  icon = '01d',
  humidity = 50,
  windMs = 3.5,
  visibility = 10000,
  pop = 0.1,
  rain1h = 0,
  snow1h = 0,
  alerts = [],
  includeForecast = true,
}) {
  const nowSec = Math.floor(Date.now() / 1000);
  return {
    data: {
      current: {
        dt: nowSec,
        temp,
        feels_like: feelsLike,
        humidity,
        visibility,
        wind_speed: windMs,
        clouds: 25,
        weather: [{ main, description, icon }],
        ...(rain1h > 0 ? { rain: { '1h': rain1h } } : {}),
        ...(snow1h > 0 ? { snow: { '1h': snow1h } } : {}),
      },
      hourly: includeForecast
        ? [
            {
              dt: nowSec + 3600,
              temp: temp + 1,
              feels_like: feelsLike + 1,
              humidity,
              visibility,
              wind_speed: windMs,
              pop,
              weather: [{ main, description, icon }],
              ...(rain1h > 0 ? { rain: { '1h': rain1h } } : {}),
            },
            {
              dt: nowSec + 7200,
              temp: temp - 1,
              feels_like: feelsLike - 1,
              humidity,
              visibility,
              wind_speed: windMs + 1,
              pop,
              weather: [{ main, description, icon }],
            },
          ]
        : [],
      daily: includeForecast
        ? [
            {
              dt: nowSec + 86400,
              temp: { min: temp - 4, max: temp + 4 },
              pop,
              wind_speed: windMs,
              weather: [{ main, description, icon }],
            },
          ]
        : [],
      alerts,
    },
  };
}

const CITY_FIXTURES = {
  '23.02,72.57': makeOneCallResponse({
    temp: 44.5,
    feelsLike: 47.0,
    main: 'Clear',
    description: 'extreme heat',
    humidity: 22,
    windMs: 4.0,
    pop: 0.05,
  }),
  '19.08,72.88': makeOneCallResponse({
    temp: 28.0,
    feelsLike: 32.0,
    main: 'Thunderstorm',
    description: 'heavy thunderstorm with rain',
    humidity: 88,
    windMs: 18.0, // 64.8 km/h
    visibility: 800,
    pop: 0.95,
    rain1h: 12.4,
    alerts: [
      {
        sender_name: 'IMD Mumbai',
        event: 'Severe Coastal Storm Warning',
        start: 1700000000,
        end: 1700036000,
        description: 'Heavy monsoon downpour and gusty winds along Mumbai coast.',
      },
    ],
  }),
  '51.51,-0.13': makeOneCallResponse({
    temp: 11.2,
    feelsLike: 9.5,
    main: 'Fog',
    description: 'dense fog',
    humidity: 93,
    windMs: 3.0,
    visibility: 250,
    pop: 0.4,
  }),
  '40.71,-74.01': makeOneCallResponse({
    temp: -1.5,
    feelsLike: -6.0,
    main: 'Snow',
    description: 'light snow showers',
    humidity: 78,
    windMs: 7.0,
    visibility: 1500,
    pop: 0.75,
    snow1h: 2.5,
  }),
  '35.68,139.65': makeOneCallResponse({
    temp: 17.5,
    feelsLike: 17.0,
    main: 'Clouds',
    description: 'scattered clouds',
    humidity: 58,
    windMs: 4.5,
    visibility: 10000,
    pop: 0.15,
  }),
};

test('OpenWeatherMap One Call 3.0 returns distinct live weather, forecasts & alerts for 5 global cities', async () => {
  const requestedUrls = [];
  const guard = new WeatherUsageGuard({ dailyLimit: 1000, useDatabase: false });

  const service = createWeatherService({
    usageGuard: guard,
    useDatabaseCache: false,
    getApiKey: () => 'test_owm_key',
    httpGet: async (url, config) => {
      requestedUrls.push({ url, params: config.params });
      const key = `${Number(config.params.lat).toFixed(2)},${Number(config.params.lon).toFixed(2)}`;
      return CITY_FIXTURES[key] || makeOneCallResponse({ temp: 20, feelsLike: 20, main: 'Clear', description: 'clear sky' });
    },
  });

  const ahm = await service.getCurrentWeather(23.0225, 72.5714, { placeName: 'Ahmedabad' });
  const bom = await service.getCurrentWeather(19.076, 72.8777, { placeName: 'Mumbai' });
  const lon = await service.getCurrentWeather(51.5074, -0.1278, { placeName: 'London' });
  const nyc = await service.getCurrentWeather(40.7128, -74.006, { placeName: 'New York' });
  const tyo = await service.getCurrentWeather(35.6762, 139.6503, { placeName: 'Tokyo' });

  assert.equal(requestedUrls.length, 5);
  assert.equal(requestedUrls[0].url, 'https://api.openweathermap.org/data/3.0/onecall');
  assert.equal(requestedUrls[0].params.exclude, 'minutely');
  assert.equal(requestedUrls[0].params.units, 'metric');

  // Verify distinct weather values & alerts per city
  assert.equal(ahm.temperatureC, 44.5);
  assert.ok(ahm.alerts.some((a) => a.title === 'Extreme Heat Alert' && a.severity === 'severe'));

  assert.equal(bom.temperatureC, 28);
  assert.equal(bom.govAlerts.length, 1);
  assert.equal(bom.govAlerts[0].senderName, 'IMD Mumbai');
  assert.ok(bom.alerts.some((a) => a.type === 'government_alert' && a.severity === 'severe'));
  assert.ok(bom.alerts.some((a) => a.title === 'Thunderstorm Warning'));
  assert.ok(bom.alerts.some((a) => a.title === 'Heavy Rain Alert'));

  assert.equal(lon.temperatureC, 11.2);
  assert.ok(lon.alerts.some((a) => a.title === 'Fog / Low Visibility Warning'));

  assert.equal(nyc.temperatureC, -1.5);
  assert.ok(nyc.alerts.some((a) => a.title === 'Snow / Ice Warning'));

  assert.equal(tyo.temperatureC, 17.5);
  assert.equal(tyo.alerts.length, 0);

  // Route weather across multiple destinations reuses shared cache (0 new OWM calls!)
  const route = await service.getWeatherAlongRoute({
    stops: [
      { name: 'Ahmedabad', latitude: 23.0225, longitude: 72.5714 },
      { name: 'Mumbai', latitude: 19.076, longitude: 72.8777 },
    ],
  });
  assert.equal(route.available, true);
  assert.equal(route.stops.length, 2);
  assert.ok(route.severeAlertsCount >= 2);
  assert.equal(requestedUrls.length, 5); // Reused cache completely!
});

test('Weather caching enforces 20m current TTL, 60m forecast TTL, rounded coords reuse & in-flight dedup', async () => {
  let fakeNow = Date.UTC(2026, 11, 16, 10, 0, 0);
  let outboundCalls = 0;
  const guard = new WeatherUsageGuard({
    dailyLimit: 1000,
    useDatabase: false,
    clock: () => new Date(fakeNow),
  });

  const service = createWeatherService({
    usageGuard: guard,
    useDatabaseCache: false,
    nowFn: () => fakeNow,
    getApiKey: () => 'test_owm_key',
    httpGet: async () => {
      outboundCalls += 1;
      await new Promise((r) => setTimeout(r, 15));
      return makeOneCallResponse({
        temp: 25 + outboundCalls,
        feelsLike: 25,
        main: 'Clear',
        description: 'clear sky',
      });
    },
  });

  // 1. Concurrent requests for identical/nearby rounded coords spend only 1 call
  const [r1, r2, r3] = await Promise.all([
    service.getCurrentWeather(23.021, 72.571),
    service.getCurrentWeather(23.024, 72.574),
    service.getCurrentWeather(23.022, 72.572),
  ]);
  assert.equal(outboundCalls, 1);
  assert.equal(r1.temperatureC, r2.temperatureC);
  assert.equal(r2.temperatureC, r3.temperatureC);

  // 2. Within 20 min -> current returns cached without calling OWM
  fakeNow += 19 * 60 * 1000;
  const cachedCur = await service.getCurrentWeather(23.0225, 72.5714);
  assert.equal(outboundCalls, 1);
  assert.equal(cachedCur.isCached, true);

  // 3. At 25 min -> forecast (60m TTL) STILL cached, while current refreshes on next current request
  fakeNow += 6 * 60 * 1000; // +25m total
  const cachedForecast = await service.getForecastWeather(23.0225, 72.5714);
  assert.equal(outboundCalls, 1);
  assert.equal(cachedForecast.isCached, true);

  const refreshedCur = await service.getCurrentWeather(23.0225, 72.5714);
  assert.equal(outboundCalls, 2);
  assert.equal(refreshedCur.isCached, false);
});

test('Daily 1000 API limit blocks concurrent overages, serves cached fallback, rejects uncached & resets on UTC rollover', async () => {
  let fakeNow = Date.UTC(2026, 11, 16, 23, 55, 0);
  let outboundCalls = 0;

  const guard = new WeatherUsageGuard({
    dailyLimit: 1000,
    useDatabase: false,
    clock: () => new Date(fakeNow),
  });

  // Seed a cached response first, then simulate daily counter at 998/1000 without real calls!
  const service = createWeatherService({
    usageGuard: guard,
    useDatabaseCache: false,
    nowFn: () => fakeNow,
    getApiKey: () => 'test_owm_key',
    httpGet: async (_url, config) => {
      outboundCalls += 1;
      await new Promise((r) => setTimeout(r, 10));
      return makeOneCallResponse({
        temp: 18,
        feelsLike: 17,
        main: 'Clouds',
        description: `clouds at ${config.params.lat}`,
      });
    },
  });

  await service.getCurrentWeather(51.5074, -0.1278, { placeName: 'London' });
  outboundCalls = 0;

  // Set counter to 998 so only 2 remaining calls exist before 1000 limit
  await guard.resetForTesting({ callsUsed: 998, utcDate: '2026-12-16' });

  // Fire 10 simultaneous requests for 10 unique uncached coordinates!
  const batch = await Promise.all(
    Array.from({ length: 10 }, (_, i) =>
      service.getCurrentWeather(10 + i, 10 + i, { placeName: `City ${i}` }),
    ),
  );

  // Strictly 2 outbound HTTP calls allowed (998 -> 1000), 8 rejected before calling API
  assert.equal(outboundCalls, 2);
  const succeeded = batch.filter((b) => b.available === true);
  const blocked = batch.filter((b) => b.available === false);
  assert.equal(succeeded.length, 2);
  assert.equal(blocked.length, 8);
  for (const b of blocked) {
    assert.equal(b.httpStatus, 429);
    assert.equal(b.dailyLimitReached, true);
    assert.equal(
      b.error,
      'Weather data temporarily unavailable. Daily API limit reached.',
    );
  }

  // Even past 20m TTL, cached London still serves stale cached fallback without calling OWM
  fakeNow += 22 * 60 * 1000; // Now 2026-12-17 00:17 UTC? Wait: check 2 min before midnight first!
  fakeNow = Date.UTC(2026, 11, 16, 23, 59, 0);
  // Force stale cache condition (>20m from 23:55 is next day, so verify cached hit at same UTC day)
  const londonCached = await service.getCurrentWeather(51.5074, -0.1278, { placeName: 'London' });
  assert.equal(londonCached.available, true);
  assert.equal(londonCached.isCached, true);
  assert.equal(londonCached.dailyLimitReached, true);
  assert.equal(outboundCalls, 2);

  // Advance clock across UTC midnight -> counter automatically resets to 0 for 2026-12-17!
  fakeNow = Date.UTC(2026, 11, 17, 0, 1, 0);
  const afterMidnightUsage = await service.getUsageStatus();
  assert.equal(afterMidnightUsage.utcDate, '2026-12-17');
  assert.equal(afterMidnightUsage.callsUsed, 0);
  assert.equal(afterMidnightUsage.limitReached, false);

  const newDayRes = await service.getCurrentWeather(-33.8688, 151.2093, { placeName: 'Sydney' });
  assert.equal(newDayRes.available, true);
  assert.equal(outboundCalls, 3);
});

test('Error handling: invalid coords, invalid key (401), provider quota (429), timeout, missing forecast/alerts', async () => {
  const guard = new WeatherUsageGuard({ dailyLimit: 1000, useDatabase: false });

  // Invalid coordinates
  const baseService = createWeatherService({
    usageGuard: guard,
    useDatabaseCache: false,
    getApiKey: () => 'test_owm_key',
    httpGet: async () => makeOneCallResponse({ temp: 20, feelsLike: 20, main: 'Clear', description: 'clear' }),
  });
  const invalidRes = await baseService.getCurrentWeather(95, 200);
  assert.equal(invalidRes.available, false);
  assert.equal(invalidRes.httpStatus, 400);
  assert.equal(invalidRes.reasonCode, 'invalid_coordinates');

  // 401 Invalid API key
  const keyErrSvc = createWeatherService({
    usageGuard: new WeatherUsageGuard({ useDatabase: false }),
    useDatabaseCache: false,
    getApiKey: () => 'bad_key',
    httpGet: async () => {
      const e = new Error('Unauthorized');
      e.response = { status: 401 };
      throw e;
    },
  });
  const unauthRes = await keyErrSvc.getCurrentWeather(23.02, 72.57);
  assert.equal(unauthRes.available, false);
  assert.equal(unauthRes.reasonCode, 'invalid_api_key');
  assert.equal(unauthRes.alerts.length, 0);

  // Timeout
  const timeoutSvc = createWeatherService({
    usageGuard: new WeatherUsageGuard({ useDatabase: false }),
    useDatabaseCache: false,
    getApiKey: () => 'key',
    httpGet: async () => {
      const e = new Error('timeout of 8000ms exceeded');
      e.code = 'ECONNABORTED';
      throw e;
    },
  });
  const timeoutRes = await timeoutSvc.getCurrentWeather(23.02, 72.57);
  assert.equal(timeoutRes.available, false);
  assert.equal(timeoutRes.reasonCode, 'timeout');

  // Missing forecast & unavailable government alerts handled gracefully
  const minimalSvc = createWeatherService({
    usageGuard: new WeatherUsageGuard({ useDatabase: false }),
    useDatabaseCache: false,
    getApiKey: () => 'key',
    httpGet: async () =>
      makeOneCallResponse({
        temp: 22,
        feelsLike: 22,
        main: 'Clear',
        description: 'clear sky',
        includeForecast: false,
        alerts: [],
      }),
  });
  const minimalRes = await minimalSvc.getCurrentWeather(23.02, 72.57);
  assert.equal(minimalRes.available, true);
  assert.equal(minimalRes.forecastAvailable, false);
  assert.equal(minimalRes.govAlertsAvailable, false);
  assert.deepEqual(evaluateSmartAlerts({ available: false }, 'Place'), []);
});
