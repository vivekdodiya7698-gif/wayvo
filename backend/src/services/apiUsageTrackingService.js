const crypto = require('crypto');
const env = require('../config/environment');
const { pool } = require('../config/database');
const { decryptSecret } = require('../utils/cryptoVault');
const { AppError } = require('../utils/apiResponse');

function utcDateStr(date = new Date()) {
  return date.toISOString().slice(0, 10);
}

function utcMonthStr(date = new Date()) {
  return date.toISOString().slice(0, 7);
}

function computeCostUsd(provider, billableUnits = 1) {
  if (!provider) return null;
  if (provider.pricing_unit === 'free') return 0;
  if (provider.cost_per_unit_usd == null) return null;
  const rate = Number(provider.cost_per_unit_usd);
  if (!Number.isFinite(rate)) return null;
  const units = Number(billableUnits) || 1;
  if (provider.pricing_unit === 'per_1000_calls') {
    return Number(((rate / 1000) * units).toFixed(6));
  }
  return Number((rate * units).toFixed(6));
}

async function getProviderRecord(providerKey) {
  try {
    const [rows] = await pool.query(
      'SELECT * FROM api_providers WHERE provider_key = ? LIMIT 1',
      [providerKey],
    );
    return rows[0] || null;
  } catch (_) {
    return null;
  }
}

async function getActiveCredentialForProvider(providerKey) {
  try {
    const [rows] = await pool.query(
      `SELECT ac.encrypted_key
       FROM api_credentials ac
       JOIN api_providers ap ON ap.id = ac.provider_id
       WHERE ap.provider_key = ? AND ac.is_active = 1
       ORDER BY ac.updated_at DESC, ac.id DESC
       LIMIT 1`,
      [providerKey],
    );
    if (rows.length === 0) return null;
    return decryptSecret(rows[0].encrypted_key);
  } catch (_) {
    return null;
  }
}

async function resolveProviderApiKey(providerKey) {
  const vaultKey = await getActiveCredentialForProvider(providerKey);
  if (vaultKey && String(vaultKey).trim()) {
    return String(vaultKey).trim();
  }
  switch (providerKey) {
    case 'openweathermap':
      return String(env.openWeatherKey || '').trim();
    case 'gemini_ai':
      return String(env.geminiApiKey || '').trim();
    case 'open_charge_map':
      return String(env.evChargingApiKey || '').trim();
    case 'fuel_price_api':
      return String(env.fuelPriceApiKey || '').trim();
    case 'google_maps_platform':
      return String(
        env.googleMapsApiKey ||
          env.googleRoutesApiKey ||
          env.googlePlacesApiKey ||
          env.googleGeocodingApiKey ||
          '',
      ).trim();
    case 'fcm_push':
      return String(env.fcmServerKey || '').trim();
    default:
      return '';
  }
}

async function getProviderRuntimeConfig(
  providerKey,
  { defaultTtlMs = 900000, defaultEndpoint = '' } = {},
) {
  const record = await getProviderRecord(providerKey);
  const apiKey = await resolveProviderApiKey(providerKey);
  const isActive = record ? Boolean(record.is_active) : true;
  const endpointUrl =
    (record?.endpoint_url && String(record.endpoint_url).trim()) || defaultEndpoint;
  const cacheTtlMs =
    record?.cache_ttl_seconds != null
      ? Math.max(0, Number(record.cache_ttl_seconds) * 1000)
      : defaultTtlMs;
  return {
    record,
    isActive,
    endpointUrl,
    cacheTtlMs,
    dailyLimit: record?.daily_limit != null ? Number(record.daily_limit) : null,
    monthlyLimit: record?.monthly_limit != null ? Number(record.monthly_limit) : null,
    requiresKey: record ? Boolean(record.requires_key) : false,
    apiKey,
  };
}

async function evaluateThresholdAlerts(provider, dateStr) {
  if (!provider || !provider.daily_limit) return;
  try {
    const [rows] = await pool.query(
      'SELECT total_calls FROM api_usage_daily WHERE usage_date = ? AND provider_key = ? LIMIT 1',
      [dateStr, provider.provider_key],
    );
    const totalCalls = Number(rows[0]?.total_calls || 0);
    const pct = Math.floor((totalCalls / Number(provider.daily_limit)) * 100);
    const milestones = [
      { pct: 100, type: 'threshold_100', severity: 'critical' },
      { pct: 90, type: 'threshold_90', severity: 'critical' },
      { pct: 75, type: 'threshold_75', severity: 'warning' },
      { pct: 50, type: 'threshold_50', severity: 'info' },
    ];
    for (const m of milestones) {
      if (pct >= m.pct) {
        const [existing] = await pool.query(
          `SELECT id FROM api_alerts
           WHERE provider_key = ? AND alert_type = ? AND DATE(created_at) = ?
           LIMIT 1`,
          [provider.provider_key, m.type, dateStr],
        );
        if (existing.length === 0) {
          await pool.query(
            `INSERT INTO api_alerts (provider_id, provider_key, alert_type, severity, threshold_pct, message)
             VALUES (?, ?, ?, ?, ?, ?)`,
            [
              provider.id,
              provider.provider_key,
              m.type,
              m.severity,
              m.pct,
              `${provider.provider_name} reached ${pct}% (${totalCalls}/${provider.daily_limit}) of configured daily usage limit.`,
            ],
          );
        }
        break;
      }
    }
  } catch (_) {}
}

/**
 * Records a centralized external API request OR cache hit.
 * Cache hits do NOT increment billable external call counters (`total_calls`),
 * guaranteeing accurate billing/usage attribution and zero double-counting.
 */
async function trackExternalCall({
  providerKey,
  serviceName,
  endpointCategory,
  httpMethod = 'GET',
  sourceModule = 'backend',
  userId = null,
  responseTimeMs = 0,
  httpStatus = 200,
  success = true,
  errorCategory = null,
  retryCount = 0,
  billableUnits = 1,
  isCacheHit = false,
}) {
  const requestId = crypto.randomUUID();
  const dateStr = utcDateStr();
  const monthStr = utcMonthStr();
  const safeLatency = Math.max(0, Math.round(Number(responseTimeMs) || 0));

  try {
    const provider = await getProviderRecord(providerKey);
    const estCost = isCacheHit ? 0 : computeCostUsd(provider, billableUnits);

    await pool.query(
      `INSERT INTO api_usage_logs
       (request_id, provider_id, provider_key, service_name, endpoint_category, http_method,
        source_module, user_id, response_time_ms, http_status, success, error_category,
        retry_count, billable_units, estimated_cost_usd, is_cache_hit)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        requestId,
        provider?.id || null,
        providerKey,
        serviceName || provider?.provider_name || providerKey,
        endpointCategory || 'request',
        String(httpMethod).toUpperCase(),
        sourceModule,
        userId ? Number(userId) : null,
        safeLatency,
        httpStatus ? Number(httpStatus) : null,
        success ? 1 : 0,
        errorCategory ? String(errorCategory).slice(0, 80) : null,
        Number(retryCount) || 0,
        isCacheHit ? 0 : Number(billableUnits) || 1,
        estCost,
        isCacheHit ? 1 : 0,
      ],
    );

    const extCallInc = isCacheHit ? 0 : 1;
    const successInc = !isCacheHit && success ? 1 : 0;
    const failedInc = !isCacheHit && !success ? 1 : 0;
    const cacheInc = isCacheHit ? 1 : 0;
    const costInc = estCost || 0;

    await pool.query(
      `INSERT INTO api_usage_daily
       (usage_date, provider_key, total_calls, success_calls, failed_calls, cache_hits, total_response_ms, estimated_cost_usd)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE
         total_calls = total_calls + VALUES(total_calls),
         success_calls = success_calls + VALUES(success_calls),
         failed_calls = failed_calls + VALUES(failed_calls),
         cache_hits = cache_hits + VALUES(cache_hits),
         total_response_ms = total_response_ms + VALUES(total_response_ms),
         estimated_cost_usd = estimated_cost_usd + VALUES(estimated_cost_usd)`,
      [dateStr, providerKey, extCallInc, successInc, failedInc, cacheInc, safeLatency, costInc],
    );

    await pool.query(
      `INSERT INTO api_usage_monthly
       (usage_month, provider_key, total_calls, success_calls, failed_calls, cache_hits, estimated_cost_usd)
       VALUES (?, ?, ?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE
         total_calls = total_calls + VALUES(total_calls),
         success_calls = success_calls + VALUES(success_calls),
         failed_calls = failed_calls + VALUES(failed_calls),
         cache_hits = cache_hits + VALUES(cache_hits),
         estimated_cost_usd = estimated_cost_usd + VALUES(estimated_cost_usd)`,
      [monthStr, providerKey, extCallInc, successInc, failedInc, cacheInc, costInc],
    );

    if (provider && !isCacheHit) {
      if (success) {
        await pool.query('UPDATE api_providers SET last_success_at = NOW() WHERE id = ?', [
          provider.id,
        ]);
        await evaluateThresholdAlerts(provider, dateStr);
      } else {
        await pool.query('UPDATE api_providers SET last_error = ? WHERE id = ?', [
          String(errorCategory || `HTTP ${httpStatus}`).slice(0, 480),
          provider.id,
        ]);
      }
    }
    return { requestId, tracked: true, isCacheHit, estimatedCostUsd: estCost };
  } catch (_) {
    return { requestId, tracked: false, isCacheHit };
  }
}

/**
 * Helper wrapping any external Axios/provider call with latency measurement,
 * error categorization, optional 1 retry telemetry, and tracking persistence.
 */
async function executeTrackedRequest({
  providerKey,
  serviceName,
  endpointCategory,
  sourceModule,
  userId = null,
  httpMethod = 'GET',
  runner,
}) {
  const provider = await getProviderRecord(providerKey);
  if (provider && !provider.is_active) {
    throw new AppError(
      `${provider.provider_name || providerKey} is currently disabled by administrator`,
      503,
    );
  }
  const started = Date.now();
  try {
    const result = await runner();
    await trackExternalCall({
      providerKey,
      serviceName,
      endpointCategory,
      httpMethod,
      sourceModule,
      userId,
      responseTimeMs: Date.now() - started,
      httpStatus: result?.status || 200,
      success: true,
      isCacheHit: false,
    });
    return result;
  } catch (err) {
    const status = err?.response?.status || (err?.code === 'ECONNABORTED' ? 504 : 502);
    const errorCategory =
      status === 401 || status === 403
        ? 'auth_error'
        : status === 429
          ? 'rate_limit'
          : err?.code === 'ECONNABORTED'
            ? 'timeout'
            : 'upstream_error';
    await trackExternalCall({
      providerKey,
      serviceName,
      endpointCategory,
      httpMethod,
      sourceModule,
      userId,
      responseTimeMs: Date.now() - started,
      httpStatus: status,
      success: false,
      errorCategory,
      isCacheHit: false,
    });
    throw err;
  }
}

module.exports = {
  trackExternalCall,
  executeTrackedRequest,
  getProviderRecord,
  getActiveCredentialForProvider,
  resolveProviderApiKey,
  getProviderRuntimeConfig,
  computeCostUsd,
};
