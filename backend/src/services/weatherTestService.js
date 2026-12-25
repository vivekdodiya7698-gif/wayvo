const crypto = require('crypto');
const { evaluateSmartAlerts, DEFAULT_WEATHER_THRESHOLDS } = require('./weatherService');
const adminSvc = require('./adminPlatformService');
const { hasAdminPermission } = require('../utils/adminPermissions');

const WEATHER_CONDITIONS = [
  'Sunny',
  'Partly Cloudy',
  'Cloudy',
  'Rain',
  'Heavy Rain',
  'Thunderstorm',
  'Storm',
  'Fog',
  'Snow',
];

const ALERT_TYPES = [
  { key: 'auto', label: 'Auto (Evaluate from configured thresholds)' },
  { key: 'heavy_rain', label: 'Heavy Rain Alert' },
  { key: 'thunderstorm', label: 'Thunderstorm Alert' },
  { key: 'extreme_heat', label: 'Extreme Heat Alert' },
  { key: 'cold_weather', label: 'Cold Weather Alert' },
  { key: 'strong_wind', label: 'Strong Wind Alert' },
  { key: 'low_visibility', label: 'Fog / Low Visibility Alert' },
  { key: 'flood_risk', label: 'Flood Risk Alert' },
];

const WEATHER_PRESETS = [
  {
    key: 'normal_sunny',
    label: 'Normal Sunny Day',
    summary: '28°C · Clear sky',
    temperatureC: 28,
    condition: 'Sunny',
    rainProbability: 5,
    humidity: 42,
    windSpeedKmh: 12,
    visibilityKm: 10,
    alertSeverity: 'auto',
    alertType: 'auto',
  },
  {
    key: 'cold_weather',
    label: 'Cold Weather',
    summary: '15°C · Cool breeze',
    temperatureC: 15,
    condition: 'Partly Cloudy',
    rainProbability: 15,
    humidity: 55,
    windSpeedKmh: 18,
    visibilityKm: 8,
    alertSeverity: 'auto',
    alertType: 'cold_weather',
  },
  {
    key: 'extreme_heat',
    label: 'Extreme Heat',
    summary: '46°C · High heat warning',
    temperatureC: 46,
    condition: 'Sunny',
    rainProbability: 0,
    humidity: 18,
    windSpeedKmh: 22,
    visibilityKm: 9,
    alertSeverity: 'severe',
    alertType: 'extreme_heat',
  },
  {
    key: 'heavy_rain',
    label: 'Heavy Rain',
    summary: '90% rain probability',
    temperatureC: 24,
    condition: 'Heavy Rain',
    rainProbability: 90,
    humidity: 92,
    windSpeedKmh: 36,
    visibilityKm: 2.5,
    alertSeverity: 'warning',
    alertType: 'heavy_rain',
  },
  {
    key: 'thunderstorm',
    label: 'Thunderstorm',
    summary: 'Severe lightning & rain',
    temperatureC: 23,
    condition: 'Thunderstorm',
    rainProbability: 95,
    humidity: 95,
    windSpeedKmh: 62,
    visibilityKm: 1.2,
    alertSeverity: 'severe',
    alertType: 'thunderstorm',
  },
  {
    key: 'strong_wind',
    label: 'Strong Wind',
    summary: '68 km/h gusts',
    temperatureC: 29,
    condition: 'Storm',
    rainProbability: 40,
    humidity: 60,
    windSpeedKmh: 68,
    visibilityKm: 6,
    alertSeverity: 'severe',
    alertType: 'strong_wind',
  },
  {
    key: 'dense_fog',
    label: 'Dense Fog',
    summary: '0.8 km visibility',
    temperatureC: 16,
    condition: 'Fog',
    rainProbability: 10,
    humidity: 94,
    windSpeedKmh: 6,
    visibilityKm: 0.8,
    alertSeverity: 'warning',
    alertType: 'low_visibility',
  },
  {
    key: 'low_visibility',
    label: 'Low Visibility',
    summary: '0.5 km visibility',
    temperatureC: 17,
    condition: 'Fog',
    rainProbability: 20,
    humidity: 96,
    windSpeedKmh: 8,
    visibilityKm: 0.5,
    alertSeverity: 'severe',
    alertType: 'low_visibility',
  },
];

function iconForCondition(condition) {
  const c = String(condition || '').toLowerCase();
  if (c.includes('thunder') || c.includes('storm')) return '11d';
  if (c.includes('heavy rain')) return '09d';
  if (c.includes('rain')) return '10d';
  if (c.includes('snow')) return '13d';
  if (c.includes('fog')) return '50d';
  if (c.includes('partly')) return '02d';
  if (c.includes('cloud')) return '03d';
  return '01d';
}

function temperatureStatusFor(tempC) {
  if (tempC >= 50) return 'Extreme Heat';
  if (tempC >= 40) return 'Hot';
  if (tempC >= 20) return 'Normal';
  return 'Cold';
}

function buildSimulatedAlerts(config, placeName = 'Test Location', thresholds = {}) {
  const label = placeName || 'Test Location';
  const visibilityMeters = Math.round(Number(config.visibilityKm ?? 10) * 1000);
  const rainMm =
    config.condition === 'Heavy Rain' || config.condition === 'Thunderstorm'
      ? Math.max(8, Number((config.rainProbability / 10).toFixed(1)))
      : (config.condition === 'Rain' ? 3.5 : 0);
  const snowMm = config.condition === 'Snow' ? 2.5 : 0;

  const baseSnapshot = {
    available: true,
    temperatureC: config.temperatureC,
    condition: config.condition,
    description: `${config.condition} (TEST SIMULATION)`,
    rainProbability: config.rainProbability,
    rainMm,
    snowMm,
    humidity: config.humidity,
    windSpeedKmh: config.windSpeedKmh,
    visibilityMeters,
    govAlerts: [],
  };

  const alerts = evaluateSmartAlerts(baseSnapshot, label, thresholds).map((a) => ({
    ...a,
    id: `test:${a.id}`,
    title: a.title.startsWith('TEST') ? a.title : `TEST: ${a.title}`,
    message: `${a.message} [Simulated test data — not a real emergency.]`,
    isTestAlert: true,
    severity:
      config.alertSeverity && config.alertSeverity !== 'auto'
        ? config.alertSeverity
        : a.severity,
  }));

  // Ensure explicitly selected alert types (e.g. cold_weather, flood_risk) emit a TEST alert.
  const severity =
    config.alertSeverity && config.alertSeverity !== 'auto'
      ? config.alertSeverity
      : 'warning';

  const explicitMap = {
    heavy_rain: {
      title: 'TEST: Heavy Rain Alert',
      message: `Simulated heavy rain (${config.rainProbability}% rain chance) near ${label}.`,
      recommendation: 'Test alert only — verify banner, icon, and audio/vibration behavior.',
    },
    thunderstorm: {
      title: 'TEST: Thunderstorm Alert',
      message: `Simulated thunderstorm activity near ${label}.`,
      recommendation: 'Test alert only — verify severe alert modal and reroute options.',
    },
    extreme_heat: {
      title: 'TEST: Extreme Heat Alert',
      message: `Simulated extreme heat (${config.temperatureC}°C) near ${label}.`,
      recommendation: 'Test alert only — verify temperature color rules and warnings.',
    },
    cold_weather: {
      title: 'TEST: Cold Weather Alert',
      message: `Simulated cold conditions (${config.temperatureC}°C) near ${label}.`,
      recommendation: 'Test alert only — verify cold-weather blue badge styling.',
    },
    strong_wind: {
      title: 'TEST: Strong Wind Alert',
      message: `Simulated strong winds (${config.windSpeedKmh} km/h) near ${label}.`,
      recommendation: 'Test alert only — verify wind warning display.',
    },
    low_visibility: {
      title: 'TEST: Fog / Low Visibility Alert',
      message: `Simulated low visibility (${config.visibilityKm} km) near ${label}.`,
      recommendation: 'Test alert only — verify low-visibility warning UI.',
    },
    flood_risk: {
      title: 'TEST: Flood Risk Alert',
      message: `Simulated flood risk conditions (${config.rainProbability}% rain, ${config.condition}) near ${label}.`,
      recommendation: 'Test alert only — no real emergency alert was sent to users.',
    },
  };

  if (config.alertType && config.alertType !== 'auto' && explicitMap[config.alertType]) {
    const alreadyExists = alerts.some((a) => a.type === config.alertType);
    if (!alreadyExists) {
      const def = explicitMap[config.alertType];
      alerts.unshift({
        id: `test:explicit:${config.alertType}:${label}`,
        type: config.alertType,
        severity,
        title: def.title,
        message: `${def.message} [Simulated — not real live weather.]`,
        recommendation: def.recommendation,
        placeName: label,
        isTestAlert: true,
      });
    }
  }

  return alerts;
}

function buildSimulatedPayload(session, { placeName = 'Test Location', thresholds = {} } = {}) {
  const c = session.config;
  const visibilityMeters = Math.round(Number(c.visibilityKm ?? 10) * 1000);
  const rainMm =
    c.condition === 'Heavy Rain' || c.condition === 'Thunderstorm'
      ? Math.max(8, Number((c.rainProbability / 10).toFixed(1)))
      : (c.condition === 'Rain' ? 3.5 : 0);
  const snowMm = c.condition === 'Snow' ? 2.5 : 0;
  const nowIso = new Date().toISOString();
  const alerts = buildSimulatedAlerts(c, placeName, thresholds);
  const icon = iconForCondition(c.condition);

  return {
    available: true,
    isLive: false,
    isCached: false,
    isTestMode: true,
    staleCacheFallback: false,
    dailyLimitReached: false,
    source: 'test_weather_simulation',
    testSessionId: session.id,
    testActivatedBy: session.activatedByName,
    testActivatedAt: session.activatedAt,
    testExpiresAt: session.expiresAt,
    testAlertType: c.alertType,
    testAlertSeverity: c.alertSeverity,
    temperatureC: c.temperatureC,
    feelsLikeC: c.temperatureC,
    condition: c.condition,
    description: `${c.condition} (TEST MODE)`,
    icon,
    humidity: c.humidity,
    windSpeedKmh: c.windSpeedKmh,
    cloudCoverage: c.condition === 'Sunny' ? 5 : (c.condition === 'Partly Cloudy' ? 40 : 85),
    rainProbability: c.rainProbability,
    rainMm,
    snowMm,
    visibilityMeters,
    temperatureStatus: temperatureStatusFor(c.temperatureC),
    forecast: Array.from({ length: 6 }, (_, i) => ({
      time: new Date(Date.now() + i * 3600 * 1000).toISOString().replace('T', ' ').slice(0, 16),
      timestampMs: Date.now() + i * 3600 * 1000,
      temperatureC: c.temperatureC,
      feelsLikeC: c.temperatureC,
      condition: c.condition,
      description: `${c.condition} (TEST MODE)`,
      icon,
      humidity: c.humidity,
      windSpeedKmh: c.windSpeedKmh,
      rainProbability: c.rainProbability,
      rainMm,
      snowMm,
      visibilityMeters,
    })),
    dailyForecast: [
      {
        date: nowIso.slice(0, 10),
        tempMinC: c.temperatureC - 3,
        tempMaxC: c.temperatureC + 2,
        rainProbabilityMax: c.rainProbability,
        windSpeedMaxKmh: c.windSpeedKmh,
        condition: c.condition,
        description: `${c.condition} (TEST MODE)`,
        icon,
      },
    ],
    govAlerts: [],
    alerts,
    forecastAvailable: true,
    govAlertsAvailable: false,
    cacheNote: 'TEST WEATHER MODE — Simulated data for testing only',
    fetchedAt: nowIso,
    httpStatus: 200,
  };
}

function clampNumber(val, min, max, fallback) {
  const n = Number(val);
  if (!Number.isFinite(n)) return fallback;
  return Math.min(max, Math.max(min, n));
}

function createWeatherTestService({ nowFn = () => Date.now(), recordAudit = adminSvc.recordAdminAudit } = {}) {
  /** Active test sessions isolated by token (never touches production live cache or weather_records). */
  let activeSession = null;
  const auditTrail = [];

  function pushLocalLog(entry) {
    auditTrail.unshift({
      id: `${Date.now()}_${Math.floor(Math.random() * 1000)}`,
      timestamp: new Date(nowFn()).toISOString(),
      ...entry,
    });
    if (auditTrail.length > 50) auditTrail.length = 50;
  }

  function cleanupIfExpired() {
    if (!activeSession) return null;
    if (nowFn() >= activeSession.expiresAtMs) {
      const expired = activeSession;
      activeSession = null;
      pushLocalLog({
        action: 'auto_expired',
        actorName: 'System',
        actorId: null,
        summary: `Test weather session ${expired.id} auto-expired`,
      });
      Promise.resolve(
        recordAudit(expired.activatedById, 'weather_test_auto_expired', 'weather_testing', expired.id, {
          activatedAt: expired.activatedAt,
          expiredAt: new Date(nowFn()).toISOString(),
        }),
      ).catch(() => {});
      return null;
    }
    return activeSession;
  }

  function normalizeConfig(input = {}) {
    const condition = WEATHER_CONDITIONS.includes(input.condition)
      ? input.condition
      : 'Sunny';
    const alertSeverity = ['auto', 'info', 'warning', 'severe'].includes(input.alertSeverity)
      ? input.alertSeverity
      : 'auto';
    const validAlertKeys = ALERT_TYPES.map((t) => t.key);
    const alertType = validAlertKeys.includes(input.alertType) ? input.alertType : 'auto';
    const targetUserId =
      input.targetUserId != null && String(input.targetUserId).trim() !== ''
        ? Number(input.targetUserId)
        : null;

    return {
      temperatureC: clampNumber(input.temperatureC, -30, 65, 28),
      condition,
      rainProbability: Math.round(clampNumber(input.rainProbability, 0, 100, 0)),
      humidity: Math.round(clampNumber(input.humidity, 0, 100, 50)),
      windSpeedKmh: clampNumber(input.windSpeedKmh, 0, 250, 12),
      visibilityKm: clampNumber(input.visibilityKm, 0.1, 30, 10),
      alertSeverity,
      alertType,
      targetUserId: Number.isInteger(targetUserId) && targetUserId > 0 ? targetUserId : null,
      expiryMinutes: Math.round(clampNumber(input.expiryMinutes, 5, 240, 30)),
    };
  }

  async function applyTestWeather(actor, input = {}) {
    const config = normalizeConfig(input);
    const nowMs = nowFn();
    const id = `wt_${nowMs}`;
    const testToken = crypto.randomBytes(12).toString('hex');
    const expiresAtMs = nowMs + config.expiryMinutes * 60 * 1000;

    activeSession = {
      id,
      testToken,
      config,
      activatedById: actor?.userId || actor?.id || null,
      activatedByName: actor?.name || actor?.email || 'Admin',
      activatedByRole: actor?.adminRole || 'admin',
      activatedAt: new Date(nowMs).toISOString(),
      expiresAt: new Date(expiresAtMs).toISOString(),
      expiresAtMs,
    };

    const preview = buildSimulatedPayload(activeSession, { placeName: 'Test Location' });
    pushLocalLog({
      action: 'activated',
      actorName: activeSession.activatedByName,
      actorId: activeSession.activatedById,
      summary: `${config.condition}, ${config.temperatureC}°C, ${config.rainProbability}% rain (expires in ${config.expiryMinutes}m)${config.targetUserId ? ` · User #${config.targetUserId}` : ' · Test token/admin only'}`,
    });

    await Promise.resolve(
      recordAudit(activeSession.activatedById, 'weather_test_activated', 'weather_testing', id, {
        config,
        expiresAt: activeSession.expiresAt,
      }),
    ).catch(() => {});

    return {
      active: true,
      session: {
        id: activeSession.id,
        testToken: activeSession.testToken,
        config: activeSession.config,
        activatedById: activeSession.activatedById,
        activatedByName: activeSession.activatedByName,
        activatedByRole: activeSession.activatedByRole,
        activatedAt: activeSession.activatedAt,
        expiresAt: activeSession.expiresAt,
      },
      preview,
    };
  }

  async function triggerTestAlert(actor, input = {}) {
    const severity = ['info', 'warning', 'severe'].includes(input.severity)
      ? input.severity
      : 'warning';
    const alertType = ALERT_TYPES.some((t) => t.key === input.alertType && t.key !== 'auto')
      ? input.alertType
      : 'heavy_rain';
    const labelObj = ALERT_TYPES.find((t) => t.key === alertType);
    const customMsg = input.message ? String(input.message).trim().slice(0, 220) : '';
    const alert = {
      id: `test_alert_${nowFn()}`,
      type: alertType,
      severity,
      title: `TEST: ${labelObj?.label || 'Weather Alert'}`,
      message:
        customMsg ||
        `Sample ${severity.toUpperCase()} ${labelObj?.label || 'weather alert'} triggered by ${actor?.name || 'Admin'}. [TEST ONLY — not a real emergency.]`,
      recommendation:
        'Verify in-app banner, weather colors, sound/vibration (if permitted). No production users received this alert.',
      placeName: input.placeName || 'Test Simulation',
      isTestAlert: true,
      triggeredBy: actor?.name || actor?.email || 'Admin',
      triggeredAt: new Date(nowFn()).toISOString(),
    };

    pushLocalLog({
      action: 'test_alert',
      actorName: actor?.name || actor?.email || 'Admin',
      actorId: actor?.userId || actor?.id || null,
      summary: `${alert.title} (${severity})`,
    });

    await Promise.resolve(
      recordAudit(actor?.userId || actor?.id || null, 'weather_test_alert_triggered', 'weather_testing', alert.id, {
        alertType,
        severity,
      }),
    ).catch(() => {});

    return alert;
  }

  async function resetToLiveWeather(actor) {
    const prev = activeSession;
    activeSession = null;

    pushLocalLog({
      action: 'reset',
      actorName: actor?.name || actor?.email || 'Admin',
      actorId: actor?.userId || actor?.id || null,
      summary: prev ? `Reset session ${prev.id} back to live weather` : 'Reset to live weather (was already live)',
    });

    await Promise.resolve(
      recordAudit(actor?.userId || actor?.id || null, 'weather_test_reset', 'weather_testing', prev?.id || 'none', {
        resetAt: new Date(nowFn()).toISOString(),
      }),
    ).catch(() => {});

    return {
      active: false,
      message: 'Test weather disabled. Live weather data restored.',
    };
  }

  function getAdminStatus() {
    const session = cleanupIfExpired();
    return {
      active: Boolean(session),
      session: session
        ? {
            id: session.id,
            testToken: session.testToken,
            config: session.config,
            activatedById: session.activatedById,
            activatedByName: session.activatedByName,
            activatedByRole: session.activatedByRole,
            activatedAt: session.activatedAt,
            expiresAt: session.expiresAt,
          }
        : null,
      preview: session ? buildSimulatedPayload(session, { placeName: 'Test Location' }) : null,
      conditions: WEATHER_CONDITIONS,
      alertTypes: ALERT_TYPES,
      presets: WEATHER_PRESETS,
      defaultThresholds: DEFAULT_WEATHER_THRESHOLDS,
      disclaimer:
        'Configured thresholds are for app testing and advisory warnings only — not official meteorological safety standards.',
      logs: auditTrail,
    };
  }

  /**
   * Returns a simulated weather override ONLY for authorized test callers:
   *  1) Caller presents the exact matching `X-Weather-Test-Token` header, OR
   *  2) Caller is the specific `targetUserId` targeted by the admin, OR
   *  3) Caller is an authorized admin (`super_admin` or has `weather`/`api_providers` permission).
   * Normal users are NEVER affected by another user's or admin's test session.
   */
  function getOverrideForRequest(req, { placeName = 'Test Location', thresholds = {} } = {}) {
    const session = cleanupIfExpired();
    if (!session) return null;

    const tokenHeader = String(
      req?.headers?.['x-weather-test-token'] || req?.query?.testToken || '',
    ).trim();
    const user = req?.user || null;
    const reqUserId = user?.userId || user?.id || null;

    const matchesToken = tokenHeader && tokenHeader === session.testToken;
    const matchesTargetUser =
      session.config.targetUserId != null &&
      reqUserId != null &&
      Number(reqUserId) === Number(session.config.targetUserId);
    const isAuthorizedAdmin =
      session.config.targetUserId == null &&
      user?.role === 'admin' &&
      (hasAdminPermission(user, 'weather') || hasAdminPermission(user, 'api_providers'));

    if (!matchesToken && !matchesTargetUser && !isAuthorizedAdmin) {
      return null;
    }

    return buildSimulatedPayload(session, { placeName, thresholds });
  }

  function getStatusForRequest(req, placeName = 'Current Location') {
    const override = getOverrideForRequest(req, { placeName });
    if (!override) {
      return { active: false, isTestMode: false, weather: null };
    }
    return { active: true, isTestMode: true, weather: override };
  }

  return {
    applyTestWeather,
    triggerTestAlert,
    resetToLiveWeather,
    getAdminStatus,
    getOverrideForRequest,
    getStatusForRequest,
    WEATHER_CONDITIONS,
    ALERT_TYPES,
    WEATHER_PRESETS,
  };
}

const defaultInstance = createWeatherTestService();

module.exports = {
  ...defaultInstance,
  createWeatherTestService,
};
