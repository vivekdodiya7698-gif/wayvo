const axios = require('axios');
const env = require('../config/environment');
const { pool } = require('../config/database');
const { WeatherUsageGuard } = require('./weatherUsageGuard');
const {
  trackExternalCall,
  getActiveCredentialForProvider,
  getProviderRuntimeConfig,
} = require('./apiUsageTrackingService');

const CURRENT_CACHE_TTL_MS = 20 * 60 * 1000; // 20 minutes
const FORECAST_CACHE_TTL_MS = 60 * 60 * 1000; // 60 minutes

const DEFAULT_WEATHER_THRESHOLDS = {
  rainProbabilityWarning: 60,
  rainProbabilityInfo: 35,
  heavyRainMmSevere: 7.5,
  rainMmWarning: 2.5,
  windWarningKmh: 40,
  windSevereKmh: 60,
  windInfoKmh: 28,
  extremeHeatWarningC: 40,
  extremeHeatSevereC: 44,
  extremeHeatInfoC: 36,
  lowVisibilityWarningMeters: 1000,
  lowVisibilitySevereMeters: 300,
  lowVisibilityInfoMeters: 2500,
  snowWarningMm: 0.2,
  snowSevereMm: 2.0,
};

function mergeThresholds(custom = {}) {
  return {
    ...DEFAULT_WEATHER_THRESHOLDS,
    ...(custom && typeof custom === 'object' ? custom : {}),
  };
}

function validateCoordinates(lat, lon) {
  const numLat = Number(lat);
  const numLon = Number(lon);
  if (
    !Number.isFinite(numLat) ||
    !Number.isFinite(numLon) ||
    numLat < -90 ||
    numLat > 90 ||
    numLon < -180 ||
    numLon > 180
  ) {
    return null;
  }
  return { lat: numLat, lon: numLon };
}

function roundCoordKey(lat, lon) {
  return `${Number(lat).toFixed(2)},${Number(lon).toFixed(2)}`;
}

function deriveTemperatureStatus(tempC) {
  if (tempC >= 38) return 'Extreme Heat';
  if (tempC >= 32) return 'Hot';
  if (tempC >= 20) return 'Pleasant';
  if (tempC >= 12) return 'Cool';
  return 'Cold';
}

function formatUtcTimestamp(unixSec) {
  if (!unixSec) return null;
  return new Date(Number(unixSec) * 1000).toISOString().replace('T', ' ').slice(0, 16);
}

function evaluateSmartAlerts(snapshot, placeName = 'Selected location', customThresholds = {}) {
  if (!snapshot || snapshot.available === false) {
    return [];
  }

  const t = mergeThresholds(customThresholds);
  const alerts = [];
  const label = placeName || 'Selected location';
  const condition = String(snapshot.condition || '').toLowerCase();
  const description = String(snapshot.description || '').toLowerCase();
  const rainMm = Number(snapshot.rainMm ?? 0);
  const snowMm = Number(snapshot.snowMm ?? 0);
  const rainProb = Number(snapshot.rainProbability ?? 0);
  const windKmh = Number(snapshot.windSpeedKmh ?? 0);
  const tempC = Number(snapshot.temperatureC ?? 25);
  const visMeters =
    snapshot.visibilityMeters != null ? Number(snapshot.visibilityMeters) : 10000;

  // 1. Official government weather alerts from OpenWeatherMap One Call 3.0
  const officialList = Array.isArray(snapshot.govAlerts)
    ? snapshot.govAlerts
    : (Array.isArray(snapshot.officialAlerts) ? snapshot.officialAlerts : []);
  for (const gov of officialList) {
    alerts.push({
      id: `gov:${label}:${gov.event || 'alert'}`,
      type: 'government_alert',
      severity: 'severe',
      title: gov.event || 'Government Weather Alert',
      message: gov.description || `Official alert issued for ${label}.`,
      recommendation: gov.senderName
        ? `Issued by ${gov.senderName}. Follow official advisories and delay non-essential travel.`
        : 'Follow local government weather advisories before proceeding.',
      placeName: label,
      isGovernmentAlert: true,
    });
  }

  // 2. Thunderstorm warning
  if (condition.includes('thunder') || description.includes('thunder')) {
    alerts.push({
      id: `thunder:${label}`,
      type: 'thunderstorm',
      severity: 'severe',
      title: 'Thunderstorm Warning',
      message: `Thunderstorm activity forecast near ${label}.`,
      recommendation: 'Seek indoor shelter and avoid open highways or exposed viewpoints.',
      placeName: label,
    });
  }

  // 3. Heavy rain / Rain alert
  if (
    rainMm >= t.heavyRainMmSevere ||
    description.includes('heavy') ||
    description.includes('extreme rain')
  ) {
    alerts.push({
      id: `rain:severe:${label}`,
      type: 'heavy_rain',
      severity: 'severe',
      title: 'Heavy Rain Alert',
      message: `Heavy rainfall (${rainMm > 0 ? `${rainMm.toFixed(1)} mm/h` : `${rainProb}% chance`}) expected near ${label}.`,
      recommendation: 'Drive slowly with headlights on, watch for waterlogging, and consider delaying travel.',
      placeName: label,
    });
  } else if (rainProb >= t.rainProbabilityWarning || rainMm >= t.rainMmWarning) {
    alerts.push({
      id: `rain:warning:${label}`,
      type: 'heavy_rain',
      severity: 'warning',
      title: 'Heavy Rain Alert',
      message: `High rainfall probability (${rainProb}%) expected near ${label}.`,
      recommendation: 'Allow extra stopping distance and keep indoor alternatives ready.',
      placeName: label,
    });
  } else if (rainProb >= t.rainProbabilityInfo) {
    alerts.push({
      id: `rain:info:${label}`,
      type: 'rain_chance',
      severity: 'info',
      title: 'Rain Possibility',
      message: `Moderate chance of showers (${rainProb}%) near ${label}.`,
      recommendation: 'Carry rain protection and monitor upcoming hourly updates.',
      placeName: label,
    });
  }

  // 4. Strong wind warning
  if (windKmh >= t.windSevereKmh) {
    alerts.push({
      id: `wind:severe:${label}`,
      type: 'strong_wind',
      severity: 'severe',
      title: 'Strong Wind Warning',
      message: `Severe winds (${windKmh.toFixed(0)} km/h) reported near ${label}.`,
      recommendation: 'Avoid exposed bridges, coastal overlooks, and high-speed driving.',
      placeName: label,
    });
  } else if (windKmh >= t.windWarningKmh) {
    alerts.push({
      id: `wind:warning:${label}`,
      type: 'strong_wind',
      severity: 'warning',
      title: 'Strong Wind Warning',
      message: `Strong winds (${windKmh.toFixed(0)} km/h) forecast near ${label}.`,
      recommendation: 'Keep both hands on steering and watch for sudden crosswinds.',
      placeName: label,
    });
  } else if (windKmh >= t.windInfoKmh) {
    alerts.push({
      id: `wind:info:${label}`,
      type: 'breezy',
      severity: 'info',
      title: 'Breezy Conditions',
      message: `Wind gusts around ${windKmh.toFixed(0)} km/h near ${label}.`,
      recommendation: 'Expect mild crosswinds on open stretches.',
      placeName: label,
    });
  }

  // 5. Extreme heat alert
  if (tempC >= t.extremeHeatSevereC) {
    alerts.push({
      id: `heat:severe:${label}`,
      type: 'extreme_heat',
      severity: 'severe',
      title: 'Extreme Heat Alert',
      message: `Extreme heat (${tempC.toFixed(1)}°C) near ${label}.`,
      recommendation: 'Avoid peak sun exposure, hydrate frequently, and choose air-conditioned stops.',
      placeName: label,
    });
  } else if (tempC >= t.extremeHeatWarningC) {
    alerts.push({
      id: `heat:warning:${label}`,
      type: 'extreme_heat',
      severity: 'warning',
      title: 'Extreme Heat Alert',
      message: `High heat (${tempC.toFixed(1)}°C) forecast near ${label}.`,
      recommendation: 'Carry drinking water and schedule outdoor sightseeing outside midday.',
      placeName: label,
    });
  }

  // 6. Fog / Low visibility warning
  if (
    visMeters <= t.lowVisibilitySevereMeters ||
    condition.includes('fog') ||
    description.includes('dense fog')
  ) {
    const isSevere = visMeters <= t.lowVisibilitySevereMeters;
    alerts.push({
      id: `vis:${isSevere ? 'severe' : 'warning'}:${label}`,
      type: 'low_visibility',
      severity: isSevere ? 'severe' : 'warning',
      title: 'Fog / Low Visibility Warning',
      message: `Dense fog or reduced visibility (${(visMeters / 1000).toFixed(1)} km) near ${label}.`,
      recommendation: 'Use fog lights, maintain extra following distance, and avoid overtaking.',
      placeName: label,
    });
  } else if (visMeters <= t.lowVisibilityWarningMeters) {
    alerts.push({
      id: `vis:warning:${label}`,
      type: 'low_visibility',
      severity: 'warning',
      title: 'Fog / Low Visibility Warning',
      message: `Visibility reduced to ${(visMeters / 1000).toFixed(1)} km near ${label}.`,
      recommendation: 'Turn on low-beam headlights and drive at a safe reduced speed.',
      placeName: label,
    });
  }

  // 7. Snow / Ice warning
  if (
    snowMm >= t.snowSevereMm ||
    snowMm >= t.snowWarningMm ||
    condition.includes('snow') ||
    description.includes('snow') ||
    (tempC <= 0 && (rainProb >= 50 || rainMm > 0))
  ) {
    const isSevere = snowMm >= t.snowSevereMm;
    alerts.push({
      id: `snow:${isSevere ? 'severe' : 'warning'}:${label}`,
      type: 'snow_ice',
      severity: isSevere ? 'severe' : 'warning',
      title: 'Snow / Ice Warning',
      message: `Snowfall or icy road conditions (${tempC.toFixed(1)}°C) near ${label}.`,
      recommendation: 'Watch for black ice, check local road closures, and carry winter traction gear.',
      placeName: label,
    });
  }

  return alerts;
}

function parseOneCallPayload(data) {
  if (!data || !data.current) {
    throw new Error('Malformed OpenWeather One Call payload: missing current weather.');
  }
  const cur = data.current;
  const hourlyRaw = Array.isArray(data.hourly) ? data.hourly : [];
  const dailyRaw = Array.isArray(data.daily) ? data.daily : [];
  const alertsRaw = Array.isArray(data.alerts) ? data.alerts : [];

  const forecast = hourlyRaw.slice(0, 48).map((item) => ({
    time: formatUtcTimestamp(item.dt) || '',
    timestampMs: item.dt ? Number(item.dt) * 1000 : Date.now(),
    temperatureC: Number(item.temp ?? 0),
    feelsLikeC: Number(item.feels_like ?? item.temp ?? 0),
    condition: item.weather?.[0]?.main || 'Clear',
    description: item.weather?.[0]?.description || '',
    icon: item.weather?.[0]?.icon || '01d',
    humidity: Number(item.humidity ?? 0),
    windSpeedKmh: Number(((item.wind_speed || 0) * 3.6).toFixed(1)),
    rainProbability: Math.round((item.pop || 0) * 100),
    rainMm: Number(item.rain?.['1h'] ?? 0),
    snowMm: Number(item.snow?.['1h'] ?? 0),
    visibilityMeters: item.visibility != null ? Number(item.visibility) : 10000,
  }));

  const dailyForecast = dailyRaw.slice(0, 8).map((d) => ({
    date: d.dt ? new Date(Number(d.dt) * 1000).toISOString().slice(0, 10) : '',
    tempMinC: Number(d.temp?.min ?? 0),
    tempMaxC: Number(d.temp?.max ?? 0),
    rainProbabilityMax: Math.round((d.pop || 0) * 100),
    windSpeedMaxKmh: Number(((d.wind_speed || 0) * 3.6).toFixed(1)),
    condition: d.weather?.[0]?.main || 'Clear',
    description: d.weather?.[0]?.description || d.summary || '',
    icon: d.weather?.[0]?.icon || '01d',
  }));

  const govAlerts = alertsRaw.map((a) => ({
    senderName: a.sender_name || 'Meteorological Authority',
    event: a.event || 'Official Weather Alert',
    start: a.start ? new Date(Number(a.start) * 1000).toISOString() : null,
    end: a.end ? new Date(Number(a.end) * 1000).toISOString() : null,
    description: a.description || '',
    tags: Array.isArray(a.tags) ? a.tags : [],
  }));

  const tempC = Number(cur.temp ?? 0);
  const currentPop = forecast[0]?.rainProbability ?? dailyForecast[0]?.rainProbabilityMax ?? 0;

  return {
    available: true,
    isLive: true,
    isCached: false,
    staleCacheFallback: false,
    dailyLimitReached: false,
    source: 'openweathermap_onecall_3.0',
    temperatureC: tempC,
    feelsLikeC: Number(cur.feels_like ?? tempC),
    condition: cur.weather?.[0]?.main || 'Clear',
    description: cur.weather?.[0]?.description || 'clear sky',
    icon: cur.weather?.[0]?.icon || '01d',
    humidity: Number(cur.humidity ?? 0),
    windSpeedKmh: Number(((cur.wind_speed || 0) * 3.6).toFixed(1)),
    cloudCoverage: Number(cur.clouds ?? 0),
    rainProbability: currentPop,
    rainMm: Number(cur.rain?.['1h'] ?? forecast[0]?.rainMm ?? 0),
    snowMm: Number(cur.snow?.['1h'] ?? forecast[0]?.snowMm ?? 0),
    visibilityMeters: cur.visibility != null ? Number(cur.visibility) : 10000,
    temperatureStatus: deriveTemperatureStatus(tempC),
    forecast,
    dailyForecast,
    govAlerts,
    forecastAvailable: forecast.length > 0 || dailyForecast.length > 0,
    govAlertsAvailable: govAlerts.length > 0,
    fetchedAt: new Date().toISOString(),
  };
}

function parseWeather25Payload(currentData, forecastData = null) {
  if (!currentData || !currentData.main) {
    throw new Error('Malformed OpenWeather 2.5 payload: missing main weather data.');
  }
  const listRaw = Array.isArray(forecastData?.list) ? forecastData.list : [];

  const forecast = listRaw.slice(0, 40).map((item) => ({
    time: formatUtcTimestamp(item.dt) || '',
    timestampMs: item.dt ? Number(item.dt) * 1000 : Date.now(),
    temperatureC: Number(item.main?.temp ?? 0),
    feelsLikeC: Number(item.main?.feels_like ?? item.main?.temp ?? 0),
    condition: item.weather?.[0]?.main || 'Clear',
    description: item.weather?.[0]?.description || '',
    icon: item.weather?.[0]?.icon || '01d',
    humidity: Number(item.main?.humidity ?? 0),
    windSpeedKmh: Number(((item.wind?.speed || 0) * 3.6).toFixed(1)),
    rainProbability: Math.round((item.pop || 0) * 100),
    rainMm: Number(((item.rain?.['3h'] ?? 0) / 3).toFixed(2)),
    snowMm: Number(((item.snow?.['3h'] ?? 0) / 3).toFixed(2)),
    visibilityMeters: item.visibility != null ? Number(item.visibility) : 10000,
  }));

  // Group 3-hour forecast entries into daily summaries.
  const dayBuckets = new Map();
  for (const step of forecast) {
    const dateKey = step.time ? step.time.slice(0, 10) : '';
    if (!dateKey) continue;
    const existing = dayBuckets.get(dateKey);
    if (!existing) {
      dayBuckets.set(dateKey, {
        date: dateKey,
        tempMinC: step.temperatureC,
        tempMaxC: step.temperatureC,
        rainProbabilityMax: step.rainProbability,
        windSpeedMaxKmh: step.windSpeedKmh,
        condition: step.condition,
        description: step.description,
        icon: step.icon,
      });
    } else {
      existing.tempMinC = Math.min(existing.tempMinC, step.temperatureC);
      existing.tempMaxC = Math.max(existing.tempMaxC, step.temperatureC);
      existing.rainProbabilityMax = Math.max(existing.rainProbabilityMax, step.rainProbability);
      existing.windSpeedMaxKmh = Math.max(existing.windSpeedMaxKmh, step.windSpeedKmh);
      if (step.time.endsWith('12:00')) {
        existing.condition = step.condition;
        existing.description = step.description;
        existing.icon = step.icon;
      }
    }
  }
  const dailyForecast = Array.from(dayBuckets.values()).slice(0, 6);

  const tempC = Number(currentData.main?.temp ?? 0);
  const currentPop = forecast[0]?.rainProbability ?? 0;

  return {
    available: true,
    isLive: true,
    isCached: false,
    staleCacheFallback: false,
    dailyLimitReached: false,
    source: 'openweathermap_2.5',
    temperatureC: tempC,
    feelsLikeC: Number(currentData.main?.feels_like ?? tempC),
    condition: currentData.weather?.[0]?.main || 'Clear',
    description: currentData.weather?.[0]?.description || 'clear sky',
    icon: currentData.weather?.[0]?.icon || '01d',
    humidity: Number(currentData.main?.humidity ?? 0),
    windSpeedKmh: Number(((currentData.wind?.speed || 0) * 3.6).toFixed(1)),
    cloudCoverage: Number(currentData.clouds?.all ?? 0),
    rainProbability: currentPop,
    rainMm: Number(currentData.rain?.['1h'] ?? forecast[0]?.rainMm ?? 0),
    snowMm: Number(currentData.snow?.['1h'] ?? forecast[0]?.snowMm ?? 0),
    visibilityMeters: currentData.visibility != null ? Number(currentData.visibility) : 10000,
    temperatureStatus: deriveTemperatureStatus(tempC),
    forecast,
    dailyForecast,
    govAlerts: [],
    forecastAvailable: forecast.length > 0 || dailyForecast.length > 0,
    govAlertsAvailable: false,
    fetchedAt: new Date().toISOString(),
  };
}

function classifyAxiosWeatherError(err) {
  const status = err?.response?.status;
  if (status === 401 || status === 403) {
    return {
      reasonCode: 'invalid_api_key',
      message:
        'OpenWeatherMap API key is invalid or One Call 3.0 subscription is inactive.',
    };
  }
  if (status === 429) {
    return {
      reasonCode: 'quota_exceeded',
      message: 'OpenWeatherMap upstream quota exceeded. Try again later.',
    };
  }
  if (err?.code === 'ECONNABORTED' || String(err?.message || '').toLowerCase().includes('timeout')) {
    return {
      reasonCode: 'timeout',
      message: 'OpenWeatherMap request timed out.',
    };
  }
  if (status >= 400) {
    return {
      reasonCode: 'provider_error',
      message: `Weather provider returned status ${status}.`,
    };
  }
  return {
    reasonCode: 'network_error',
    message: 'Unable to reach weather service (network unavailable).',
  };
}

function matchForecastForEta(weatherPayload, etaIso) {
  if (!weatherPayload || weatherPayload.available === false) {
    return { snapshot: weatherPayload, matched: false, forecastTimestamp: null };
  }
  if (!etaIso || !Array.isArray(weatherPayload.forecast) || weatherPayload.forecast.length === 0) {
    return {
      snapshot: weatherPayload,
      matched: false,
      forecastTimestamp: weatherPayload.fetchedAt,
    };
  }

  const targetMs = Date.parse(etaIso);
  if (Number.isNaN(targetMs)) {
    return {
      snapshot: weatherPayload,
      matched: false,
      forecastTimestamp: weatherPayload.fetchedAt,
    };
  }

  if (targetMs - Date.now() <= 45 * 60 * 1000) {
    return {
      snapshot: weatherPayload,
      matched: false,
      forecastTimestamp: weatherPayload.fetchedAt,
    };
  }

  let best = weatherPayload.forecast[0];
  let bestDiff = Math.abs((best.timestampMs || Date.parse(best.time)) - targetMs);
  for (const step of weatherPayload.forecast) {
    const stepMs = step.timestampMs || Date.parse(step.time);
    if (Number.isNaN(stepMs)) continue;
    const diff = Math.abs(stepMs - targetMs);
    if (diff < bestDiff) {
      best = step;
      bestDiff = diff;
    }
  }

  return {
    snapshot: {
      ...weatherPayload,
      temperatureC: best.temperatureC,
      feelsLikeC: best.feelsLikeC,
      condition: best.condition,
      description: best.description,
      icon: best.icon,
      humidity: best.humidity,
      windSpeedKmh: best.windSpeedKmh,
      rainProbability: best.rainProbability,
      rainMm: best.rainMm,
      snowMm: best.snowMm,
      visibilityMeters: best.visibilityMeters,
      temperatureStatus: deriveTemperatureStatus(best.temperatureC),
    },
    matched: true,
    forecastTimestamp: best.time,
  };
}

function createWeatherService({
  httpGet = axios.get,
  usageGuard = new WeatherUsageGuard(),
  getApiKey = () => env.openWeatherKey,
  getOneCallUrl = () => env.openWeatherOneCallUrl,
  useDatabaseCache = true,
  nowFn = () => Date.now(),
} = {}) {
  /** Shared cache keyed by rounded coordinates `${lat.toFixed(2)},${lon.toFixed(2)}` */
  const sharedCache = new Map();
  /** In-flight dedup map so simultaneous requests for same coords spend only 1 API call */
  const inFlightRequests = new Map();
  /** Avoids repeated failing One Call 3.0 401/403 calls when only a free 2.5 key is active. */
  let oneCallSkipUntilMs = 0;
  let lastApiKeyFingerprint = '';

  function unavailableResponse({
    reasonCode,
    message,
    dailyLimitReached = false,
    usage = null,
  }) {
    return {
      available: false,
      isLive: false,
      isCached: false,
      staleCacheFallback: false,
      dailyLimitReached,
      reasonCode,
      source: 'unavailable',
      error: message,
      alerts: [],
      govAlerts: [],
      forecast: [],
      dailyForecast: [],
      usage,
      fetchedAt: new Date(nowFn()).toISOString(),
    };
  }

  async function persistRecordBestEffort(lat, lon, destinationId, payload) {
    if (!useDatabaseCache) return;
    try {
      await pool.query(
        `INSERT INTO weather_records
          (destination_id, latitude, longitude, temperature_c, feels_like_c,
           weather_condition, weather_description, weather_icon, humidity,
           wind_speed_kmh, cloud_coverage, rain_probability, visibility_meters,
           rain_mm, snow_mm, provider, forecast_json, fetched_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW())`,
        [
          destinationId,
          lat,
          lon,
          payload.temperatureC,
          payload.feelsLikeC,
          payload.condition,
          payload.description,
          payload.icon,
          payload.humidity,
          payload.windSpeedKmh,
          payload.cloudCoverage,
          payload.rainProbability,
          payload.visibilityMeters,
          payload.rainMm,
          payload.snowMm,
          payload.source,
          JSON.stringify({
            forecast: payload.forecast.slice(0, 24),
            dailyForecast: payload.dailyForecast,
            govAlerts: payload.govAlerts,
          }),
        ],
      );
    } catch (_) {
      // Non-fatal: cache audit write must not break live responses.
    }
  }

  async function fetchWeatherByMode(
    lat,
    lon,
    {
      mode = 'current', // 'current' (20m TTL) | 'forecast' (60m TTL)
      destinationId = null,
      placeName = null,
      thresholds = {},
    } = {},
  ) {
    const valid = validateCoordinates(lat, lon);
    if (!valid) {
      return {
        ...unavailableResponse({
          reasonCode: 'invalid_coordinates',
          message: 'Valid latitude (-90..90) and longitude (-180..180) are required.',
        }),
        httpStatus: 400,
      };
    }

    const coordKey = roundCoordKey(valid.lat, valid.lon);
    let runtimeCfg = null;
    if (useDatabaseCache) {
      runtimeCfg = await getProviderRuntimeConfig('openweathermap', {
        defaultTtlMs: CURRENT_CACHE_TTL_MS,
        defaultEndpoint: getOneCallUrl(),
      });
    }
    const configuredCurrentTtlMs =
      runtimeCfg && runtimeCfg.cacheTtlMs > 0
        ? runtimeCfg.cacheTtlMs
        : CURRENT_CACHE_TTL_MS;
    const ttlMs =
      mode === 'forecast'
        ? Math.max(FORECAST_CACHE_TTL_MS, configuredCurrentTtlMs)
        : configuredCurrentTtlMs;
    const cached = sharedCache.get(coordKey);
    const nowMs = nowFn();

    if (cached && nowMs - cached.cachedAtMs < ttlMs) {
      if (useDatabaseCache) {
        trackExternalCall({
          providerKey: 'openweathermap',
          serviceName: 'OpenWeatherMap One Call 3.0',
          endpointCategory: mode,
          sourceModule: 'weather_service',
          isCacheHit: true,
        });
      }
      const usage = await usageGuard.getUsageStatus();
      const payload = {
        ...cached.payload,
        isLive: false,
        isCached: true,
        staleCacheFallback: false,
        dailyLimitReached: usage.limitReached,
        usage,
      };
      return {
        ...payload,
        alerts: evaluateSmartAlerts(payload, placeName || 'Location', thresholds),
        httpStatus: 200,
      };
    }

    if (runtimeCfg && !runtimeCfg.isActive) {
      if (cached) {
        const payload = {
          ...cached.payload,
          isLive: false,
          isCached: true,
          staleCacheFallback: true,
          cacheNote: 'Weather API disabled by administrator — showing cached data.',
        };
        return {
          ...payload,
          alerts: evaluateSmartAlerts(payload, placeName || 'Location', thresholds),
          httpStatus: 200,
        };
      }
      return {
        ...unavailableResponse({
          reasonCode: 'provider_disabled',
          message: 'OpenWeatherMap provider is disabled by administrator.',
        }),
        httpStatus: 200,
      };
    }

    let apiKey = String(getApiKey() || '').trim();
    if (!apiKey && useDatabaseCache) {
      apiKey = String((await getActiveCredentialForProvider('openweathermap')) || '').trim();
    }
    if (!apiKey) {
      if (cached) {
        const payload = {
          ...cached.payload,
          isLive: false,
          isCached: true,
          staleCacheFallback: true,
          cacheNote: 'API key missing — showing last cached weather.',
        };
        return {
          ...payload,
          alerts: evaluateSmartAlerts(payload, placeName || 'Location', thresholds),
          httpStatus: 200,
        };
      }
      return {
        ...unavailableResponse({
          reasonCode: 'api_key_missing',
          message: 'OpenWeatherMap API key is not configured on backend (.env OPENWEATHER_API_KEY).',
        }),
        httpStatus: 200,
      };
    }

    // Deduplicate concurrent requests for the same rounded coordinate
    if (inFlightRequests.has(coordKey)) {
      const sharedResult = await inFlightRequests.get(coordKey);
      if (sharedResult.available === false) return sharedResult;
      return {
        ...sharedResult,
        alerts: evaluateSmartAlerts(sharedResult, placeName || 'Location', thresholds),
      };
    }

    const work = (async () => {
      // Concurrency-safe daily limit check BEFORE calling OpenWeatherMap!
      const quota = await usageGuard.tryConsumeQuota();
      if (!quota.allowed) {
        if (cached) {
          const payload = {
            ...cached.payload,
            isLive: false,
            isCached: true,
            staleCacheFallback: true,
            dailyLimitReached: true,
            cacheNote: 'Daily API limit reached — showing last cached weather data.',
            usage: quota,
          };
          return {
            ...payload,
            alerts: evaluateSmartAlerts(payload, placeName || 'Location', thresholds),
            httpStatus: 200,
          };
        }
        return {
          ...unavailableResponse({
            reasonCode: 'daily_limit_reached',
            message: 'Weather data temporarily unavailable. Daily API limit reached.',
            dailyLimitReached: true,
            usage: quota,
          }),
          httpStatus: 429,
        };
      }

      const startedAt = nowFn();
      const keyFingerprint = `${apiKey.slice(0, 4)}:${apiKey.slice(-4)}`;
      if (keyFingerprint !== lastApiKeyFingerprint) {
        lastApiKeyFingerprint = keyFingerprint;
        oneCallSkipUntilMs = 0;
      }

      const fetchViaFree25 = async () => {
        const params = {
          lat: valid.lat,
          lon: valid.lon,
          units: 'metric',
          appid: apiKey,
        };
        const [curRes, fcRes] = await Promise.all([
          httpGet('https://api.openweathermap.org/data/2.5/weather', {
            params,
            timeout: env.openWeatherTimeoutMs,
          }),
          httpGet('https://api.openweathermap.org/data/2.5/forecast', {
            params,
            timeout: env.openWeatherTimeoutMs,
          }).catch(() => null),
        ]);
        const parsed = parseWeather25Payload(curRes.data, fcRes?.data || null);
        if (useDatabaseCache) {
          trackExternalCall({
            providerKey: 'openweathermap',
            serviceName: 'OpenWeatherMap 2.5 Fallback',
            endpointCategory: mode,
            sourceModule: 'weather_service',
            responseTimeMs: nowFn() - startedAt,
            httpStatus: curRes?.status || 200,
            success: true,
            isCacheHit: false,
          });
        }
        sharedCache.set(coordKey, {
          cachedAtMs: nowFn(),
          payload: parsed,
        });
        await persistRecordBestEffort(valid.lat, valid.lon, destinationId, parsed);
        const full = { ...parsed, usage: quota, httpStatus: 200 };
        return {
          ...full,
          alerts: evaluateSmartAlerts(full, placeName || 'Location', thresholds),
        };
      };

      try {
        if (nowFn() < oneCallSkipUntilMs) {
          return await fetchViaFree25();
        }
        const res = await httpGet(getOneCallUrl(), {
          params: {
            lat: valid.lat,
            lon: valid.lon,
            units: 'metric',
            exclude: 'minutely',
            appid: apiKey,
          },
          timeout: env.openWeatherTimeoutMs,
        });

        const parsed = parseOneCallPayload(res.data);
        if (useDatabaseCache) {
          trackExternalCall({
            providerKey: 'openweathermap',
            serviceName: 'OpenWeatherMap One Call 3.0',
            endpointCategory: mode,
            sourceModule: 'weather_service',
            responseTimeMs: nowFn() - startedAt,
            httpStatus: res?.status || 200,
            success: true,
            isCacheHit: false,
          });
        }
        sharedCache.set(coordKey, {
          cachedAtMs: nowFn(),
          payload: parsed,
        });
        await persistRecordBestEffort(valid.lat, valid.lon, destinationId, parsed);

        const full = {
          ...parsed,
          usage: quota,
          httpStatus: 200,
        };
        return {
          ...full,
          alerts: evaluateSmartAlerts(full, placeName || 'Location', thresholds),
        };
      } catch (err) {
        const status = err?.response?.status;
        if (status === 401 || status === 403) {
          try {
            const fallback25 = await fetchViaFree25();
            // Cache One Call 3.0 unavailability for 6h so future calls go straight to 2.5.
            oneCallSkipUntilMs = nowFn() + 6 * 60 * 60 * 1000;
            return fallback25;
          } catch (fallbackErr) {
            err = fallbackErr;
          }
        }
        const classified = classifyAxiosWeatherError(err);
        if (useDatabaseCache) {
          trackExternalCall({
            providerKey: 'openweathermap',
            serviceName: 'OpenWeatherMap One Call 3.0',
            endpointCategory: mode,
            sourceModule: 'weather_service',
            responseTimeMs: nowFn() - startedAt,
            httpStatus: err?.response?.status || 502,
            success: false,
            errorCategory: classified.reasonCode,
            isCacheHit: false,
          });
        }
        if (cached) {
          const payload = {
            ...cached.payload,
            isLive: false,
            isCached: true,
            staleCacheFallback: true,
            cacheNote: `${classified.message} Showing last cached weather.`,
            usage: quota,
          };
          return {
            ...payload,
            alerts: evaluateSmartAlerts(payload, placeName || 'Location', thresholds),
            httpStatus: 200,
          };
        }
        return {
          ...unavailableResponse({
            reasonCode: classified.reasonCode,
            message: classified.message,
            dailyLimitReached: classified.reasonCode === 'quota_exceeded',
            usage: quota,
          }),
          httpStatus: 200,
        };
      } finally {
        inFlightRequests.delete(coordKey);
      }
    })();

    inFlightRequests.set(coordKey, work);
    return work;
  }

  async function getCurrentWeather(lat, lon, opts = {}) {
    return fetchWeatherByMode(lat, lon, { ...opts, mode: 'current' });
  }

  async function getForecastWeather(lat, lon, opts = {}) {
    return fetchWeatherByMode(lat, lon, { ...opts, mode: 'forecast' });
  }

  async function getWeatherAlongRoute({ stops = [], thresholds = {} }) {
    if (!Array.isArray(stops) || stops.length === 0) {
      return {
        available: false,
        updatedAt: new Date(nowFn()).toISOString(),
        stops: [],
        alerts: [],
        severeAlertsCount: 0,
      };
    }

    const stopResults = await Promise.all(
      stops.map(async (stop) => {
        const name = String(stop.name || 'Route Stop');
        const lat = Number(stop.latitude);
        const lon = Number(stop.longitude ?? stop.lng);
        const raw = await fetchWeatherByMode(lat, lon, {
          mode: 'forecast',
          destinationId: stop.destinationId || null,
          placeName: name,
          thresholds,
        });
        const matched = matchForecastForEta(raw, stop.etaIso);
        const activeSnapshot = matched.snapshot || raw;
        const stopAlerts = evaluateSmartAlerts(activeSnapshot, name, thresholds);

        return {
          name,
          latitude: lat,
          longitude: lon,
          etaIso: stop.etaIso || null,
          forecastMatchedForEta: matched.matched,
          forecastTimestamp: matched.forecastTimestamp,
          weather: {
            ...activeSnapshot,
            alerts: stopAlerts,
          },
          alerts: stopAlerts,
        };
      }),
    );

    const allAlerts = stopResults.flatMap((s) => s.alerts || []);
    const severeAlertsCount = allAlerts.filter((a) => a.severity === 'severe').length;
    const anyAvailable = stopResults.some((s) => s.weather?.available === true);
    const dailyLimitReached = stopResults.some(
      (s) => s.weather?.dailyLimitReached === true,
    );
    const usage = await usageGuard.getUsageStatus();

    return {
      available: anyAvailable,
      dailyLimitReached,
      usage,
      updatedAt: new Date(nowFn()).toISOString(),
      stops: stopResults,
      alerts: allAlerts,
      severeAlertsCount,
    };
  }

  async function getWeatherByDestinationId(destinationId) {
    const [rows] = await pool.query(
      'SELECT id, name, latitude, longitude FROM destinations WHERE id = ? LIMIT 1',
      [destinationId],
    );
    if (rows.length === 0) {
      const err = new Error('Destination not found');
      err.statusCode = 404;
      throw err;
    }
    const dest = rows[0];
    return getCurrentWeather(dest.latitude, dest.longitude, {
      destinationId: dest.id,
      placeName: dest.name,
    });
  }

  async function getUsageStatus() {
    return usageGuard.getUsageStatus();
  }

  return {
    getCurrentWeather,
    getForecastWeather,
    getWeatherByCoordinates: getCurrentWeather,
    getWeatherByDestinationId,
    getWeatherAlongRoute,
    getUsageStatus,
    sharedCache,
    usageGuard,
  };
}

const defaultInstance = createWeatherService();

module.exports = {
  ...defaultInstance,
  createWeatherService,
  evaluateSmartAlerts,
  validateCoordinates,
  DEFAULT_WEATHER_THRESHOLDS,
  CURRENT_CACHE_TTL_MS,
  FORECAST_CACHE_TTL_MS,
};
