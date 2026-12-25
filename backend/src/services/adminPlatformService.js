const fs = require('fs');
const path = require('path');
const axios = require('axios');
const bcrypt = require('bcryptjs');
const env = require('../config/environment');
const { pool, pingDatabase, withTransaction } = require('../config/database');
const {
  ALLOWED_DESTINATION_SQL_IN,
  isAllowedDestinationId,
} = require('../config/allowedDestinations');
const { AppError } = require('../utils/apiResponse');
const { sanitizeLocationName, sanitizeTripTitle } = require('../utils/locationFormatter');
const { encryptSecret, decryptSecret, maskSecret } = require('../utils/cryptoVault');
const { resolveEffectivePermissions, ALL_PERMISSION_KEYS } = require('../utils/adminPermissions');
const { resolveProviderApiKey } = require('./apiUsageTrackingService');

async function recordAdminAudit(
  adminUserId,
  action,
  entityType,
  entityId = null,
  details = null,
) {
  try {
    let adminRole = details?.actorRole || null;
    if (!adminRole && adminUserId) {
      const [a] = await pool.query('SELECT admin_role FROM admins WHERE id = ? LIMIT 1', [
        Number(adminUserId),
      ]);
      adminRole = a[0]?.admin_role || null;
    }
    await pool.query(
      `INSERT INTO admin_audit_logs (admin_id, admin_role, action, entity_type, entity_id, details_json)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [
        adminUserId ? Number(adminUserId) : null,
        adminRole,
        String(action).slice(0, 100),
        String(entityType).slice(0, 80),
        entityId ? Number(entityId) : null,
        details ? JSON.stringify(details) : null,
      ],
    );
  } catch (_) {}
}

// =========================================================================
// 1. DASHBOARD OVERVIEW (Real MySQL counts & time-series)
// =========================================================================
async function getDashboardOverview() {
  const [
    [userStats],
    [tripStats],
    [destStats],
    [hotelStats],
    [restStats],
    [favStats],
    recentTrips,
    recentUsers,
    popularDests,
    regSeries,
    tripSeries,
  ] = await Promise.all([
    pool.query(
      `SELECT COUNT(*) AS totalUsers,
              SUM(CASE WHEN is_active = 1 AND is_blocked = 0 AND deleted_at IS NULL THEN 1 ELSE 0 END) AS activeUsers
       FROM users WHERE role = 'user' AND deleted_at IS NULL`,
    ),
    pool.query('SELECT COUNT(*) AS totalTrips FROM trips'),
    pool.query('SELECT COUNT(*) AS totalDestinations FROM destinations WHERE deleted_at IS NULL'),
    pool.query('SELECT COUNT(*) AS totalHotels FROM hotels WHERE is_active = 1'),
    pool.query('SELECT COUNT(*) AS totalRestaurants FROM restaurants WHERE is_active = 1'),
    pool.query(
      `SELECT (SELECT COUNT(*) FROM hotel_favourites) +
              (SELECT COUNT(*) FROM restaurant_favourites) AS savedPlaces`,
    ),
    pool.query(
      `SELECT id, title, start_name, status, planned_distance_km, estimated_duration_min, created_at
       FROM trips ORDER BY created_at DESC LIMIT 6`,
    ),
    pool.query(
      `SELECT id, name, email, is_active, is_blocked, created_at
       FROM users WHERE role = 'user' AND deleted_at IS NULL
       ORDER BY created_at DESC LIMIT 6`,
    ),
    pool.query(
      `SELECT d.id, d.name, c.name AS city, s.name AS state, COUNT(ts.id) AS trip_hits
       FROM destinations d
       JOIN cities c ON c.id = d.city_id
       JOIN states s ON s.id = d.state_id
       LEFT JOIN trip_stops ts ON ts.destination_id = d.id
       WHERE d.deleted_at IS NULL
       GROUP BY d.id, d.name, c.name, s.name
       ORDER BY trip_hits DESC, d.is_popular DESC
       LIMIT 6`,
    ),
    pool.query(
      `SELECT DATE_FORMAT(created_at, '%Y-%m-%d') AS day, COUNT(*) AS count
       FROM users WHERE role = 'user' AND created_at >= DATE_SUB(CURDATE(), INTERVAL 14 DAY)
       GROUP BY day ORDER BY day ASC`,
    ),
    pool.query(
      `SELECT DATE_FORMAT(created_at, '%Y-%m-%d') AS day, COUNT(*) AS count
       FROM trips WHERE created_at >= DATE_SUB(CURDATE(), INTERVAL 14 DAY)
       GROUP BY day ORDER BY day ASC`,
    ),
  ]);

  return {
    stats: {
      totalUsers: Number(userStats[0]?.totalUsers || 0),
      activeUsers: Number(userStats[0]?.activeUsers || 0),
      totalTrips: Number(tripStats[0]?.totalTrips || 0),
      totalDestinations: Number(destStats[0]?.totalDestinations || 0),
      totalHotels: Number(hotelStats[0]?.totalHotels || 0),
      totalRestaurants: Number(restStats[0]?.totalRestaurants || 0),
      savedPlaces: Number(favStats[0]?.savedPlaces || 0),
    },
    recentTrips: recentTrips[0].map((t) => {
      const cleanStart = sanitizeLocationName(t.start_name, 'Current Location');
      return {
        ...t,
        start_name: cleanStart,
        title: sanitizeTripTitle(t.title, cleanStart),
      };
    }),
    recentUsers: recentUsers[0],
    popularDestinations: popularDests[0],
    charts: {
      registrationsDaily: regSeries[0],
      tripsDaily: tripSeries[0],
    },
  };
}

// =========================================================================
// 2. USERS MANAGEMENT (Privacy-preserving)
// =========================================================================
async function listUsers({ q = '', page = 1, limit = 25 }) {
  const safeLimit = Math.min(100, Math.max(1, Number(limit) || 25));
  const offset = (Math.max(1, Number(page) || 1) - 1) * safeLimit;
  const search = String(q || '').trim();
  const where = ["u.role = 'user'", 'u.deleted_at IS NULL'];
  const params = [];
  if (search) {
    where.push('(u.name LIKE ? OR u.email LIKE ? OR u.mobile_number LIKE ?)');
    params.push(`%${search}%`, `%${search}%`, `%${search}%`);
  }
  const whereSql = where.join(' AND ');
  const [rows] = await pool.query(
    `SELECT u.id, u.name, u.email, u.mobile_number, u.is_blocked, u.is_active, u.created_at,
            (SELECT COUNT(*) FROM trips t WHERE t.user_id = u.id) AS trip_count
     FROM users u
     WHERE ${whereSql}
     ORDER BY u.created_at DESC
     LIMIT ? OFFSET ?`,
    [...params, safeLimit, offset],
  );
  const [[countRow]] = await pool.query(
    `SELECT COUNT(*) AS total FROM users u WHERE ${whereSql}`,
    params,
  );
  return { items: rows, total: Number(countRow.total || 0), page: Number(page) || 1 };
}

async function updateUserStatus(adminId, userId, { isBlocked, isActive }) {
  const [existing] = await pool.query(
    "SELECT id FROM users WHERE id = ? AND role = 'user' LIMIT 1",
    [Number(userId)],
  );
  if (existing.length === 0) throw new AppError('User not found', 404);

  await pool.query(
    `UPDATE users
     SET is_blocked = COALESCE(?, is_blocked),
         is_active = COALESCE(?, is_active),
         deactivated_at = CASE WHEN ? = 0 THEN NOW() WHEN ? = 1 THEN NULL ELSE deactivated_at END
     WHERE id = ?`,
    [
      typeof isBlocked === 'boolean' ? (isBlocked ? 1 : 0) : null,
      typeof isActive === 'boolean' ? (isActive ? 1 : 0) : null,
      typeof isActive === 'boolean' ? (isActive ? 1 : 0) : null,
      typeof isActive === 'boolean' ? (isActive ? 1 : 0) : null,
      Number(userId),
    ],
  );
  await recordAdminAudit(adminId, 'update_user_status', 'user', userId, {
    isBlocked,
    isActive,
  });
  return { updated: true, userId: Number(userId) };
}

// =========================================================================
// 3. DESTINATIONS CRUD + CSV IMPORT / EXPORT
// =========================================================================
async function listAdminDestinations({ q = '', categoryId = null, stateId = null }) {
  const where = ['d.deleted_at IS NULL'];
  const params = [];
  if (q) {
    where.push('(d.name LIKE ? OR c.name LIKE ? OR s.name LIKE ?)');
    params.push(`%${q}%`, `%${q}%`, `%${q}%`);
  }
  if (categoryId) {
    where.push('d.category_id = ?');
    params.push(Number(categoryId));
  }
  if (stateId) {
    where.push('d.state_id = ?');
    params.push(Number(stateId));
  }
  const [rows] = await pool.query(
    `SELECT d.id, d.name, d.slug, d.state_id, d.city_id, d.category_id, d.district,
            d.address, d.summary, d.latitude, d.longitude, d.opening_hours, d.visit_minutes,
            d.ticket_price_adult, d.ticket_price_child,
            d.is_indoor, d.is_featured, d.is_popular, d.is_active,
            s.name AS state_name, c.name AS city_name, cat.name AS category_name,
            (SELECT di.image_url FROM destination_images di
             WHERE di.destination_id = d.id ORDER BY di.is_primary DESC, di.id ASC LIMIT 1) AS primary_image_url
     FROM destinations d
     JOIN states s ON s.id = d.state_id
     JOIN cities c ON c.id = d.city_id
     JOIN destination_categories cat ON cat.id = d.category_id
     WHERE ${where.join(' AND ')}
     ORDER BY d.id DESC`,
    params,
  );
  return rows;
}

async function getDestinationTaxonomies() {
  const [states] = await pool.query('SELECT id, name, code FROM states ORDER BY name ASC');
  const [cities] = await pool.query('SELECT id, state_id, name, district, latitude, longitude FROM cities ORDER BY name ASC');
  const [categories] = await pool.query('SELECT id, name, slug FROM destination_categories ORDER BY name ASC');
  return { states, cities, categories };
}

function makeSlug(text) {
  return String(text || 'place')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '')
    .slice(0, 120) + '-' + Date.now().toString(36).slice(-4);
}

async function createDestination(adminId, body = {}) {
  const name = String(body.name || '').trim();
  const stateId = Number(body.stateId || body.state_id || 7);
  const cityId = Number(body.cityId || body.city_id || 4);
  const categoryId = Number(body.categoryId || body.category_id || 14);
  const lat = Number(body.latitude);
  const lng = Number(body.longitude);
  if (!name) throw new AppError('Destination name is required.', 400);
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
    throw new AppError('Valid latitude and longitude are required.', 400);
  }
  const [dup] = await pool.query(
    'SELECT id FROM destinations WHERE LOWER(name) = LOWER(?) AND deleted_at IS NULL LIMIT 1',
    [name],
  );
  if (dup.length > 0) {
    throw new AppError('A destination with this name already exists.', 409);
  }
  const slug = makeSlug(name);
  const isActive = body.isActive === undefined ? 1 : (body.isActive ? 1 : 0);
  const isFeatured = body.isFeatured ? 1 : 0;
  const isPopular = body.isPopular ? 1 : 0;
  const isIndoor = body.isIndoor ? 1 : 0;

  const [ins] = await pool.query(
    `INSERT INTO destinations
      (state_id, city_id, category_id, name, slug, district, address, summary,
       latitude, longitude, opening_hours, ticket_price_adult, ticket_price_child,
       visit_minutes, rating, is_indoor, is_featured, is_popular, is_active)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      stateId,
      cityId,
      categoryId,
      name,
      slug,
      String(body.district || '').trim() || 'Devbhumi Dwarka',
      String(body.address || '').trim() || name,
      String(body.summary || '').trim() || null,
      lat,
      lng,
      body.openingHours || null,
      body.ticketPriceAdult != null ? Number(body.ticketPriceAdult) : 0,
      body.ticketPriceChild != null ? Number(body.ticketPriceChild) : 0,
      body.visitMinutes != null ? Number(body.visitMinutes) : 90,
      body.rating != null ? Number(body.rating) : 4.5,
      isIndoor,
      isFeatured,
      isPopular,
      isActive,
    ],
  );
  await recordAdminAudit(adminId, 'create_destination', 'destination', ins.insertId, { name });
  return { created: true, id: ins.insertId, name, slug, isActive: Boolean(isActive) };
}

async function updateDestination(adminId, destId, body = {}) {
  const id = Number(destId);
  const [existing] = await pool.query(
    'SELECT id FROM destinations WHERE id = ? AND deleted_at IS NULL LIMIT 1',
    [id],
  );
  if (existing.length === 0) throw new AppError('Destination not found', 404);

  await pool.query(
    `UPDATE destinations
     SET name = COALESCE(?, name),
         state_id = COALESCE(?, state_id),
         city_id = COALESCE(?, city_id),
         category_id = COALESCE(?, category_id),
         district = COALESCE(?, district),
         address = COALESCE(?, address),
         summary = COALESCE(?, summary),
         latitude = COALESCE(?, latitude),
         longitude = COALESCE(?, longitude),
         opening_hours = COALESCE(?, opening_hours),
         ticket_price_adult = COALESCE(?, ticket_price_adult),
         ticket_price_child = COALESCE(?, ticket_price_child),
         visit_minutes = COALESCE(?, visit_minutes),
         is_indoor = COALESCE(?, is_indoor),
         is_featured = COALESCE(?, is_featured),
         is_popular = COALESCE(?, is_popular),
         is_active = COALESCE(?, is_active)
     WHERE id = ?`,
    [
      body.name?.trim() || null,
      body.stateId ? Number(body.stateId) : null,
      body.cityId ? Number(body.cityId) : null,
      body.categoryId ? Number(body.categoryId) : null,
      body.district?.trim() || null,
      body.address?.trim() || null,
      body.summary?.trim() || null,
      body.latitude != null ? Number(body.latitude) : null,
      body.longitude != null ? Number(body.longitude) : null,
      body.openingHours || null,
      body.ticketPriceAdult != null && body.ticketPriceAdult !== '' ? Number(body.ticketPriceAdult) : null,
      body.ticketPriceChild != null && body.ticketPriceChild !== '' ? Number(body.ticketPriceChild) : null,
      body.visitMinutes != null && body.visitMinutes !== '' ? Number(body.visitMinutes) : null,
      typeof body.isIndoor === 'boolean' ? (body.isIndoor ? 1 : 0) : null,
      typeof body.isFeatured === 'boolean' ? (body.isFeatured ? 1 : 0) : null,
      typeof body.isPopular === 'boolean' ? (body.isPopular ? 1 : 0) : null,
      typeof body.isActive === 'boolean' ? (body.isActive ? 1 : 0) : null,
      id,
    ],
  );
  await recordAdminAudit(adminId, 'update_destination', 'destination', id, { name: body.name });
  return { updated: true, id };
}

async function deleteDestinationWithCheck(adminId, destId) {
  const id = Number(destId);
  if (isAllowedDestinationId(id)) {
    throw new AppError(
      'Approved destinations cannot be deleted. Edit their details or unpublish if needed.',
      403,
    );
  }
  const [[stopRefs]] = await pool.query(
    'SELECT COUNT(*) AS cnt FROM trip_stops WHERE destination_id = ?',
    [id],
  );
  const [[hotelRefs]] = await pool.query(
    'SELECT COUNT(*) AS cnt FROM hotels WHERE destination_id = ?',
    [id],
  );
  if (stopRefs.cnt > 0 || hotelRefs.cnt > 0) {
    // Dependency-safe soft archive instead of hard cascade loss
    await pool.query(
      'UPDATE destinations SET is_active = 0, deleted_at = NOW() WHERE id = ?',
      [id],
    );
    await recordAdminAudit(adminId, 'archive_destination', 'destination', id, {
      reason: 'referenced_by_trips_or_hotels',
    });
    return {
      deleted: true,
      archived: true,
      message: 'Destination archived softly to preserve historical trips & hotels.',
    };
  }
  await pool.query('DELETE FROM destinations WHERE id = ?', [id]);
  await recordAdminAudit(adminId, 'delete_destination', 'destination', id);
  return { deleted: true, archived: false };
}

async function exportDestinationsCsv() {
  const rows = await listAdminDestinations({});
  const header = 'id,name,state,city,category,latitude,longitude,is_active,is_featured\n';
  const lines = rows.map((r) =>
    [
      r.id,
      `"${String(r.name).replace(/"/g, '""')}"`,
      `"${String(r.state_name).replace(/"/g, '""')}"`,
      `"${String(r.city_name).replace(/"/g, '""')}"`,
      `"${String(r.category_name).replace(/"/g, '""')}"`,
      r.latitude,
      r.longitude,
      r.is_active ? 1 : 0,
      r.is_featured ? 1 : 0,
    ].join(','),
  );
  return header + lines.join('\n');
}

async function importDestinationsCsv(adminId, csvText) {
  throw new AppError(
    'CSV destination import is disabled. Edit the approved destinations individually instead.',
    403,
  );
}

// =========================================================================
// 4. TRIPS OVERVIEW (Privacy-safe: excludes live shared GPS coordinates)
// =========================================================================
async function listAdminTrips({ status = '', q = '' }) {
  const where = ['1=1'];
  const params = [];
  if (status) {
    where.push('t.status = ?');
    params.push(status);
  }
  if (q) {
    where.push('(t.title LIKE ? OR t.start_name LIKE ?)');
    params.push(`%${q}%`, `%${q}%`);
  }
  const [rows] = await pool.query(
    `SELECT t.id, t.user_id, u.name AS user_name, t.title, t.start_name, t.status,
            t.planned_distance_km, t.estimated_duration_min, t.start_date, t.return_date, t.created_at,
            (SELECT GROUP_CONCAT(COALESCE(d.name, ts.custom_name) ORDER BY ts.seq SEPARATOR ' → ')
             FROM trip_stops ts LEFT JOIN destinations d ON d.id = ts.destination_id
             WHERE ts.trip_id = t.id) AS stops_summary
     FROM trips t
     LEFT JOIN users u ON u.id = t.user_id
     WHERE ${where.join(' AND ')}
     ORDER BY t.created_at DESC
     LIMIT 100`,
    params,
  );
  return rows.map((t) => {
    const cleanStart = sanitizeLocationName(t.start_name, 'Current Location');
    return {
      ...t,
      start_name: cleanStart,
      title: sanitizeTripTitle(t.title, cleanStart),
    };
  });
}

// =========================================================================
// 5. API PROVIDERS, ENCRYPTED CREDENTIALS, USAGE, LOGS, COSTS, ALERTS, HEALTH
// =========================================================================
async function listApiProviders() {
  const [rows] = await pool.query(
    `SELECT ap.*,
            (SELECT ac.masked_key FROM api_credentials ac
             WHERE ac.provider_id = ap.id AND ac.is_active = 1
             ORDER BY ac.updated_at DESC LIMIT 1) AS masked_key,
            COALESCE((SELECT SUM(d.total_calls) FROM api_usage_daily d WHERE d.provider_key = ap.provider_key AND d.usage_date = CURDATE()), 0) AS calls_today,
            COALESCE((SELECT SUM(m.total_calls) FROM api_usage_monthly m WHERE m.provider_key = ap.provider_key AND m.usage_month = DATE_FORMAT(CURDATE(), '%Y-%m')), 0) AS calls_month
     FROM api_providers ap
     ORDER BY ap.id ASC`,
  );
  return Promise.all(
    rows.map(async (r) => {
      const envKey = r.requires_key ? await resolveProviderApiKey(r.provider_key) : '';
      const hasCredential = Boolean(r.masked_key) || Boolean(envKey);
      const callsToday = Number(r.calls_today || 0);
      const callsMonth = Number(r.calls_month || 0);
      const dailyRemaining =
        r.daily_limit != null ? Math.max(0, Number(r.daily_limit) - callsToday) : null;
      const monthlyRemaining =
        r.monthly_limit != null ? Math.max(0, Number(r.monthly_limit) - callsMonth) : null;
      const configStatus = !r.is_active
        ? 'disabled'
        : r.requires_key && !hasCredential
          ? 'unconfigured'
          : r.last_error
            ? 'degraded'
            : 'active';
      return {
        ...r,
        has_credential: hasCredential,
        daily_remaining: dailyRemaining,
        monthly_remaining: monthlyRemaining,
        config_status: configStatus,
      };
    }),
  );
}

async function upsertApiProvider(adminId, idOrNull, body = {}) {
  const providerKey = String(body.providerKey || body.provider_key || '').trim().toLowerCase().replace(/[^a-z0-9_]/g, '_');
  if (!body.providerName && !idOrNull) {
    throw new AppError('providerName and providerKey are required', 400);
  }
  if (idOrNull) {
    await pool.query(
      `UPDATE api_providers
       SET provider_name = COALESCE(?, provider_name),
           endpoint_url = COALESCE(?, endpoint_url),
           environment = COALESCE(?, environment),
           is_active = COALESCE(?, is_active),
           daily_limit = ?,
           monthly_limit = ?,
           cache_ttl_seconds = COALESCE(?, cache_ttl_seconds),
           pricing_unit = COALESCE(?, pricing_unit),
           cost_per_unit_usd = ?,
           last_config_updated_at = NOW()
       WHERE id = ?`,
      [
        body.providerName || null,
        body.endpointUrl != null ? String(body.endpointUrl).trim() : null,
        body.environment || null,
        typeof body.isActive === 'boolean' ? (body.isActive ? 1 : 0) : null,
        body.dailyLimit != null && body.dailyLimit !== '' ? Number(body.dailyLimit) : null,
        body.monthlyLimit != null && body.monthlyLimit !== '' ? Number(body.monthlyLimit) : null,
        body.cacheTtlSeconds != null && body.cacheTtlSeconds !== ''
          ? Math.max(0, Number(body.cacheTtlSeconds))
          : null,
        body.pricingUnit || null,
        body.costPerUnitUsd != null && body.costPerUnitUsd !== '' ? Number(body.costPerUnitUsd) : null,
        Number(idOrNull),
      ],
    );
    await recordAdminAudit(adminId, 'update_api_provider', 'api_provider', idOrNull, {
      pricingUnit: body.pricingUnit,
      isActive: body.isActive,
      cacheTtlSeconds: body.cacheTtlSeconds,
    });
    return { updated: true, id: Number(idOrNull) };
  }

  const [ins] = await pool.query(
    `INSERT INTO api_providers
      (provider_key, provider_name, service_type, endpoint_url, environment, is_active,
       requires_key, daily_limit, monthly_limit, cache_ttl_seconds, pricing_unit, cost_per_unit_usd, last_config_updated_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW())`,
    [
      providerKey || `custom_${Date.now()}`,
      String(body.providerName).trim(),
      body.serviceType || 'other',
      String(body.endpointUrl || '').trim(),
      body.environment || 'development',
      body.isActive === false ? 0 : 1,
      body.requiresKey ? 1 : 0,
      body.dailyLimit ? Number(body.dailyLimit) : null,
      body.monthlyLimit ? Number(body.monthlyLimit) : null,
      body.cacheTtlSeconds != null ? Math.max(0, Number(body.cacheTtlSeconds)) : 900,
      body.pricingUnit || 'free',
      body.costPerUnitUsd != null && body.costPerUnitUsd !== '' ? Number(body.costPerUnitUsd) : null,
    ],
  );
  await recordAdminAudit(adminId, 'create_api_provider', 'api_provider', ins.insertId, { providerKey });
  return { id: ins.insertId, providerKey };
}

async function saveApiCredential(adminId, { providerId, apiKey, label = 'Primary Key' }) {
  const pid = Number(providerId);
  const [providers] = await pool.query('SELECT id, provider_key FROM api_providers WHERE id = ? LIMIT 1', [pid]);
  if (providers.length === 0) throw new AppError('API Provider not found', 404);
  if (!apiKey || String(apiKey).trim().length < 4) {
    throw new AppError('Valid API key is required', 400);
  }
  const cleanKey = String(apiKey).trim();
  const encrypted = encryptSecret(cleanKey);
  const masked = maskSecret(cleanKey);

  await pool.query('UPDATE api_credentials SET is_active = 0 WHERE provider_id = ?', [pid]);
  await pool.query(
    `INSERT INTO api_credentials (provider_id, credential_label, encrypted_key, masked_key, is_active, updated_by_admin_id)
     VALUES (?, ?, ?, ?, 1, ?)`,
    [pid, String(label).trim(), encrypted, masked, Number(adminId)],
  );
  await pool.query('UPDATE api_providers SET last_config_updated_at = NOW(), last_error = NULL WHERE id = ?', [pid]);
  await recordAdminAudit(adminId, 'rotate_api_credential', 'api_provider', pid, { masked });
  return { saved: true, maskedKey: masked };
}

async function testApiProviderConnection(adminId, providerId) {
  const pid = Number(providerId);
  const [rows] = await pool.query('SELECT * FROM api_providers WHERE id = ? LIMIT 1', [pid]);
  if (rows.length === 0) throw new AppError('API Provider not found', 404);
  const provider = rows[0];

  const activeKey = await resolveProviderApiKey(provider.provider_key);

  if (provider.requires_key && !activeKey) {
    await pool.query(
      'INSERT INTO api_health_checks (provider_id, status, response_time_ms, message, checked_by_admin_id) VALUES (?, "unconfigured", 0, "Missing API credential", ?)',
      [pid, Number(adminId)],
    );
    return {
      status: 'unconfigured',
      responseTimeMs: 0,
      message: 'API credential is missing. Configure it in Admin Vault or backend .env first.',
    };
  }

  let testUrl = provider.endpoint_url;
  let method = 'GET';
  let bodyData = null;
  const headers = { 'User-Agent': env.mapUserAgent };

  if (provider.provider_key === 'openweathermap') {
    testUrl = `${provider.endpoint_url}?lat=23.02&lon=72.57&units=metric&appid=${encodeURIComponent(activeKey)}`;
  } else if (provider.provider_key === 'osrm_routing') {
    testUrl = 'https://router.project-osrm.org/route/v1/driving/72.5714,23.0225;72.8311,21.1702?overview=false';
  } else if (provider.provider_key === 'nominatim_geocoding') {
    testUrl = `${provider.endpoint_url.replace(/\/$/, '')}/search?q=Ahmedabad&format=jsonv2&limit=1`;
  } else if (provider.provider_key === 'overpass_poi') {
    method = 'POST';
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    bodyData = 'data=%5Bout%3Ajson%5D%5Btimeout%3A5%5D%3Bnode(around%3A500%2C21.838%2C73.7191)%5B%22amenity%22%3D%22fuel%22%5D%3Bout%201%3B';
  } else if (provider.provider_key === 'osm_tiles') {
    testUrl = 'https://tile.openstreetmap.org/5/22/13.png';
  } else if (provider.provider_key === 'wikimedia_images') {
    testUrl = 'https://en.wikipedia.org/api/rest_v1/page/summary/Taj_Mahal';
  } else if (provider.provider_key === 'gemini_ai') {
    testUrl = `${provider.endpoint_url.replace(/\/$/, '')}/models?key=${encodeURIComponent(activeKey)}`;
  } else if (provider.provider_key === 'open_charge_map') {
    testUrl = `${provider.endpoint_url.replace(/\/$/, '')}?output=json&countrycode=IN&maxresults=1`;
    headers['X-API-Key'] = activeKey;
  } else if (provider.provider_key === 'google_maps_platform') {
    testUrl = `${provider.endpoint_url.replace(/\/$/, '')}/geocode/json?address=Statue+of+Unity,India&key=${encodeURIComponent(activeKey)}`;
  } else if (provider.provider_key === 'fuel_price_api') {
    if (!testUrl) {
      return {
        status: 'unconfigured',
        responseTimeMs: 0,
        message: 'Endpoint URL is required for custom Fuel Price API. Configure Endpoint URL above.',
      };
    }
    headers.Authorization = `Bearer ${activeKey}`;
  } else if (provider.provider_key === 'fcm_push') {
    return {
      status: 'healthy',
      responseTimeMs: 1,
      message: 'FCM credential configured (push tokens delivered via firebase_messaging).',
    };
  }

  if (!testUrl) {
    return {
      status: 'unconfigured',
      responseTimeMs: 0,
      message: 'Endpoint URL is empty.',
    };
  }

  const started = Date.now();
  try {
    const res =
      method === 'POST'
        ? await axios.post(testUrl, bodyData, { headers, timeout: 8000 })
        : await axios.get(testUrl, { headers, timeout: 8000 });
    const elapsed = Date.now() - started;
    const status = elapsed > 4000 ? 'degraded' : 'healthy';
    const message = `HTTP ${res.status} OK (${elapsed} ms)`;
    await pool.query(
      'UPDATE api_providers SET last_success_at = NOW(), last_error = NULL WHERE id = ?',
      [pid],
    );
    await pool.query(
      'INSERT INTO api_health_checks (provider_id, status, response_time_ms, message, checked_by_admin_id) VALUES (?, ?, ?, ?, ?)',
      [pid, status, elapsed, message, Number(adminId)],
    );
    return { status, responseTimeMs: elapsed, message };
  } catch (err) {
    const elapsed = Date.now() - started;
    const msg = err?.response?.status
      ? `HTTP ${err.response.status}: ${err.message}`
      : err.message;
    await pool.query('UPDATE api_providers SET last_error = ? WHERE id = ?', [
      msg.slice(0, 480),
      pid,
    ]);
    await pool.query(
      'INSERT INTO api_health_checks (provider_id, status, response_time_ms, message, checked_by_admin_id) VALUES (?, "down", ?, ?, ?)',
      [pid, elapsed, msg.slice(0, 290), Number(adminId)],
    );
    return { status: 'down', responseTimeMs: elapsed, message: msg };
  }
}

async function getApiUsageAnalytics({ range = '30d', fromDate = null, toDate = null }) {
  let dateClause = 'l.created_at >= DATE_SUB(NOW(), INTERVAL 30 DAY)';
  const params = [];
  if (fromDate && toDate) {
    dateClause = 'DATE(l.created_at) BETWEEN ? AND ?';
    params.push(fromDate, toDate);
  } else if (range === 'today') {
    dateClause = 'DATE(l.created_at) = CURDATE()';
  } else if (range === 'yesterday') {
    dateClause = 'DATE(l.created_at) = DATE_SUB(CURDATE(), INTERVAL 1 DAY)';
  } else if (range === '7d') {
    dateClause = 'l.created_at >= DATE_SUB(NOW(), INTERVAL 7 DAY)';
  } else if (range === 'this_month') {
    dateClause = "DATE_FORMAT(l.created_at, '%Y-%m') = DATE_FORMAT(CURDATE(), '%Y-%m')";
  } else if (range === 'last_month') {
    dateClause = "DATE_FORMAT(l.created_at, '%Y-%m') = DATE_FORMAT(DATE_SUB(CURDATE(), INTERVAL 1 MONTH), '%Y-%m')";
  }

  const [providerTable] = await pool.query(
    `SELECT ap.id, ap.provider_key, ap.provider_name, ap.service_type, ap.pricing_unit, ap.cost_per_unit_usd,
            ap.daily_limit, ap.monthly_limit, ap.is_active, ap.last_success_at,
            COALESCE(SUM(CASE WHEN l.is_cache_hit = 0 THEN 1 ELSE 0 END), 0) AS total_calls,
            COALESCE(SUM(CASE WHEN l.is_cache_hit = 0 AND l.success = 1 THEN 1 ELSE 0 END), 0) AS success_calls,
            COALESCE(SUM(CASE WHEN l.is_cache_hit = 0 AND l.success = 0 THEN 1 ELSE 0 END), 0) AS failed_calls,
            COALESCE(SUM(CASE WHEN l.is_cache_hit = 1 THEN 1 ELSE 0 END), 0) AS cache_hits,
            COALESCE(ROUND(AVG(NULLIF(l.response_time_ms, 0))), 0) AS avg_latency_ms,
            COALESCE(SUM(l.estimated_cost_usd), 0) AS estimated_cost_usd,
            COALESCE((SELECT SUM(d.total_calls) FROM api_usage_daily d WHERE d.provider_key = ap.provider_key AND d.usage_date = CURDATE()), 0) AS calls_today
     FROM api_providers ap
     LEFT JOIN api_usage_logs l ON l.provider_key = ap.provider_key AND ${dateClause}
     GROUP BY ap.id, ap.provider_key, ap.provider_name, ap.service_type, ap.pricing_unit, ap.cost_per_unit_usd, ap.daily_limit, ap.monthly_limit, ap.is_active, ap.last_success_at
     ORDER BY total_calls DESC, ap.id ASC`,
    params,
  );

  const summary = providerTable.reduce(
    (acc, row) => {
      acc.totalCalls += Number(row.total_calls || 0);
      acc.successCalls += Number(row.success_calls || 0);
      acc.failedCalls += Number(row.failed_calls || 0);
      acc.cacheHits += Number(row.cache_hits || 0);
      acc.estimatedCostUsd += Number(row.estimated_cost_usd || 0);
      return acc;
    },
    { totalCalls: 0, successCalls: 0, failedCalls: 0, cacheHits: 0, estimatedCostUsd: 0 },
  );

  const [dailySeries] = await pool.query(
    `SELECT DATE_FORMAT(l.created_at, '%Y-%m-%d') AS day,
            SUM(CASE WHEN l.is_cache_hit = 0 THEN 1 ELSE 0 END) AS external_calls,
            SUM(CASE WHEN l.is_cache_hit = 1 THEN 1 ELSE 0 END) AS cache_hits,
            SUM(CASE WHEN l.is_cache_hit = 0 AND l.success = 0 THEN 1 ELSE 0 END) AS failed_calls,
            COALESCE(SUM(l.estimated_cost_usd), 0) AS cost_usd
     FROM api_usage_logs l
     WHERE ${dateClause}
     GROUP BY day
     ORDER BY day ASC`,
    params,
  );

  const [moduleSeries] = await pool.query(
    `SELECT l.source_module,
            SUM(CASE WHEN l.is_cache_hit = 0 THEN 1 ELSE 0 END) AS calls,
            SUM(CASE WHEN l.is_cache_hit = 1 THEN 1 ELSE 0 END) AS cache_hits
     FROM api_usage_logs l
     WHERE ${dateClause}
     GROUP BY l.source_module
     ORDER BY calls DESC`,
    params,
  );

  return { summary, providerTable, dailySeries, moduleSeries };
}

async function listApiLogs({ providerKey = '', moduleName = '', successFilter = '', limit = 100 }) {
  const where = ['1=1'];
  const params = [];
  if (providerKey) {
    where.push('provider_key = ?');
    params.push(providerKey);
  }
  if (moduleName) {
    where.push('source_module = ?');
    params.push(moduleName);
  }
  if (successFilter === 'true' || successFilter === 'false') {
    where.push('success = ?');
    params.push(successFilter === 'true' ? 1 : 0);
  }
  const [rows] = await pool.query(
    `SELECT id, request_id, provider_key, service_name, endpoint_category, http_method,
            source_module, response_time_ms, http_status, success, error_category,
            retry_count, billable_units, estimated_cost_usd, is_cache_hit, created_at
     FROM api_usage_logs
     WHERE ${where.join(' AND ')}
     ORDER BY id DESC
     LIMIT ?`,
    [...params, Math.min(300, Math.max(10, Number(limit) || 100))],
  );
  return rows;
}

async function exportApiLogsCsv(query) {
  const logs = await listApiLogs({ ...query, limit: 300 });
  const header = 'request_id,provider_key,module,method,http_status,success,cache_hit,response_ms,error_category,estimated_cost_usd,created_at\n';
  const lines = logs.map((l) =>
    [
      l.request_id,
      l.provider_key,
      l.source_module,
      l.http_method,
      l.http_status || '',
      l.success ? 'true' : 'false',
      l.is_cache_hit ? 'true' : 'false',
      l.response_time_ms,
      l.error_category || '',
      l.estimated_cost_usd ?? '',
      new Date(l.created_at).toISOString(),
    ].join(','),
  );
  return header + lines.join('\n');
}

async function listApiAlerts() {
  const [rows] = await pool.query(
    'SELECT * FROM api_alerts ORDER BY is_acknowledged ASC, created_at DESC LIMIT 100',
  );
  return rows;
}

async function acknowledgeApiAlert(adminId, alertId) {
  await pool.query(
    'UPDATE api_alerts SET is_acknowledged = 1, acknowledged_by = ?, acknowledged_at = NOW() WHERE id = ?',
    [Number(adminId), Number(alertId)],
  );
  return { acknowledged: true };
}

// =========================================================================
// 6. SETTINGS (General, Weather, Maps), FEATURE FLAGS, CMS, NOTIFS, SUPPORT
// =========================================================================
async function getSettingsByCategory(category = null) {
  const [rows] = category
    ? await pool.query('SELECT * FROM app_settings WHERE category = ? ORDER BY setting_key ASC', [category])
    : await pool.query('SELECT * FROM app_settings ORDER BY category ASC, setting_key ASC');
  return rows;
}

async function updateSettingsBulk(adminId, entries = [], category = 'general') {
  for (const item of entries) {
    if (!item.settingKey) continue;
    await pool.query(
      `INSERT INTO app_settings (setting_key, setting_value, category, is_public, updated_by_admin_id)
       VALUES (?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value), updated_by_admin_id = VALUES(updated_by_admin_id)`,
      [
        String(item.settingKey),
        String(item.settingValue ?? ''),
        item.category || category,
        item.isPublic === false ? 0 : 1,
        Number(adminId),
      ],
    );
  }
  await recordAdminAudit(adminId, 'update_settings', 'app_settings', null, { category });
  return getSettingsByCategory(category === 'all' ? null : category);
}

async function listFeatureFlags() {
  const [rows] = await pool.query('SELECT * FROM app_feature_flags ORDER BY id ASC');
  return rows;
}

async function toggleFeatureFlag(adminId, flagKey, isEnabled, io = null) {
  await pool.query(
    'UPDATE app_feature_flags SET is_enabled = ?, updated_by_admin_id = ? WHERE flag_key = ?',
    [isEnabled ? 1 : 0, Number(adminId), String(flagKey)],
  );
  await recordAdminAudit(adminId, 'toggle_feature_flag', 'feature_flag', null, {
    flagKey,
    isEnabled: Boolean(isEnabled),
  });
  if (io) {
    io.emit('app:config_updated', { type: 'feature_flag', flagKey, isEnabled: Boolean(isEnabled) });
  }
  return listFeatureFlags();
}

async function getCmsData() {
  const [banners] = await pool.query('SELECT * FROM app_banners ORDER BY sort_order ASC, id DESC');
  const [pages] = await pool.query('SELECT * FROM app_content ORDER BY content_type ASC, id ASC');
  return { banners, pages };
}

async function upsertBanner(adminId, idOrNull, body = {}) {
  if (!body.title) throw new AppError('Banner title is required', 400);
  if (idOrNull) {
    await pool.query(
      `UPDATE app_banners SET title = ?, subtitle = ?, image_url = ?, action_type = ?, action_target = ?, sort_order = ?, is_published = ? WHERE id = ?`,
      [
        body.title,
        body.subtitle || null,
        body.imageUrl || null,
        body.actionType || 'none',
        body.actionTarget || null,
        Number(body.sortOrder || 1),
        body.isPublished === false ? 0 : 1,
        Number(idOrNull),
      ],
    );
    await recordAdminAudit(adminId, 'update_banner', 'app_banner', idOrNull);
    return { updated: true };
  }
  const [ins] = await pool.query(
    `INSERT INTO app_banners (title, subtitle, image_url, action_type, action_target, sort_order, is_published)
     VALUES (?, ?, ?, ?, ?, ?, ?)`,
    [
      body.title,
      body.subtitle || null,
      body.imageUrl || null,
      body.actionType || 'none',
      body.actionTarget || null,
      Number(body.sortOrder || 1),
      body.isPublished === false ? 0 : 1,
    ],
  );
  await recordAdminAudit(adminId, 'create_banner', 'app_banner', ins.insertId);
  return { id: ins.insertId };
}

async function deleteBanner(adminId, id) {
  await pool.query('DELETE FROM app_banners WHERE id = ?', [Number(id)]);
  await recordAdminAudit(adminId, 'delete_banner', 'app_banner', id);
  return { deleted: true };
}

async function upsertContentPage(adminId, body = {}) {
  if (!body.contentKey || !body.title || !body.body) {
    throw new AppError('contentKey, title, and body are required', 400);
  }
  await pool.query(
    `INSERT INTO app_content (content_key, content_type, title, body, is_published, updated_by_admin_id)
     VALUES (?, ?, ?, ?, ?, ?)
     ON DUPLICATE KEY UPDATE
       content_type = VALUES(content_type),
       title = VALUES(title),
       body = VALUES(body),
       is_published = VALUES(is_published),
       updated_by_admin_id = VALUES(updated_by_admin_id)`,
    [
      String(body.contentKey).trim().toLowerCase(),
      body.contentType || 'page',
      body.title,
      body.body,
      body.isPublished === false ? 0 : 1,
      Number(adminId),
    ],
  );
  await recordAdminAudit(adminId, 'upsert_cms_content', 'app_content', null, {
    contentKey: body.contentKey,
  });
  return { saved: true };
}

async function listAppNotifications() {
  const [rows] = await pool.query('SELECT * FROM app_notifications ORDER BY created_at DESC LIMIT 60');
  return rows;
}

async function createAppNotification(adminId, body = {}, io = null) {
  if (!body.title || !body.body) throw new AppError('Notification title and body required', 400);
  const status = body.scheduledAt ? 'scheduled' : 'sent';
  const [ins] = await pool.query(
    `INSERT INTO app_notifications (title, body, type, target_group, scheduled_at, sent_at, status, created_by_admin_id)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      body.title,
      body.body,
      body.type || 'announcement',
      body.targetGroup || 'all_users',
      body.scheduledAt || null,
      status === 'sent' ? new Date() : null,
      status,
      Number(adminId),
    ],
  );
  if (status === 'sent') {
    // Also fan out into user notifications table for eligible users
    await pool.query(
      `INSERT INTO notifications (user_id, type, title, body)
       SELECT id, ?, ?, ? FROM users WHERE role = 'user' AND alerts_enabled = 1 AND deleted_at IS NULL`,
      [body.type || 'announcement', body.title.slice(0, 160), body.body.slice(0, 500)],
    );
    if (io) {
      io.emit('app:announcement', { id: ins.insertId, title: body.title, body: body.body });
    }
  }
  await recordAdminAudit(adminId, 'send_notification', 'app_notification', ins.insertId, { status });
  return { id: ins.insertId, status };
}

async function listSupportTickets() {
  const [rows] = await pool.query(
    `SELECT t.*,
            (SELECT m.message FROM support_ticket_messages m WHERE m.ticket_id = t.id ORDER BY m.id DESC LIMIT 1) AS latest_message
     FROM support_tickets t
     ORDER BY FIELD(t.status, 'open','in_progress','resolved','closed'), t.updated_at DESC
     LIMIT 100`,
  );
  return rows;
}

async function updateSupportTicket(adminId, ticketId, { status, replyMessage, internalNotes, isInternalNote }) {
  const id = Number(ticketId);
  const [rows] = await pool.query('SELECT id FROM support_tickets WHERE id = ? LIMIT 1', [id]);
  if (rows.length === 0) throw new AppError('Ticket not found', 404);

  if (status || internalNotes !== undefined) {
    await pool.query(
      'UPDATE support_tickets SET status = COALESCE(?, status), internal_notes = COALESCE(?, internal_notes) WHERE id = ?',
      [status || null, internalNotes !== undefined ? internalNotes : null, id],
    );
  }
  if (replyMessage) {
    await pool.query(
      `INSERT INTO support_ticket_messages (ticket_id, sender_type, sender_id, message, is_internal_note)
       VALUES (?, 'admin', ?, ?, ?)`,
      [id, Number(adminId), String(replyMessage), isInternalNote ? 1 : 0],
    );
  }
  await recordAdminAudit(adminId, 'update_support_ticket', 'support_ticket', id, { status });
  return { updated: true };
}

async function listAuditLogs() {
  const [rows] = await pool.query(
    `SELECT l.id, l.admin_id AS admin_user_id, a.name AS admin_name,
            COALESCE(l.admin_role, a.admin_role) AS admin_role,
            l.session_id, l.device_info, l.ip_address,
            l.action, l.entity_type, l.entity_id, l.details_json, l.created_at
     FROM admin_audit_logs l
     LEFT JOIN admins a ON a.id = l.admin_id
     ORDER BY l.created_at DESC
     LIMIT 150`,
  );
  return rows;
}

async function getSystemHealth() {
  const dbOk = await pingDatabase().catch(() => false);
  const uploadDir = path.resolve(__dirname, '../../uploads');
  const storageWritable = fs.existsSync(uploadDir) || (() => {
    try {
      fs.mkdirSync(uploadDir, { recursive: true });
      return true;
    } catch (_) {
      return false;
    }
  })();
  const [providers] = await pool.query(
    'SELECT provider_key, provider_name, is_active, last_success_at, last_error FROM api_providers ORDER BY id ASC',
  );
  const [recentHealth] = await pool.query(
    `SELECT ah.provider_id, ap.provider_key, ah.status, ah.response_time_ms, ah.message, ah.checked_at
     FROM api_health_checks ah
     JOIN api_providers ap ON ap.id = ah.provider_id
     ORDER BY ah.checked_at DESC LIMIT 20`,
  );
  return {
    backendStatus: 'healthy',
    uptimeSeconds: Math.round(process.uptime()),
    database: dbOk ? 'connected' : 'disconnected',
    storageStatus: storageWritable ? 'writable' : 'unavailable',
    cronStatus: 'active (usage aggregation + alert checks)',
    providers,
    recentHealthChecks: recentHealth,
    checkedAt: new Date().toISOString(),
  };
}

async function listAdmins() {
  const [rows] = await pool.query(
    `SELECT a.id, a.name, a.email, a.username, a.mobile_number, a.admin_role, a.permissions_json,
            a.is_active, a.is_blocked, a.last_login_at, a.created_at,
            (SELECT COUNT(*) FROM admin_refresh_tokens rt
             WHERE rt.admin_id = a.id AND rt.revoked_at IS NULL AND rt.expires_at > NOW()) AS active_sessions
     FROM admins a
     WHERE a.deleted_at IS NULL
     ORDER BY a.id ASC`,
  );
  return rows.map((r) => ({
    ...r,
    permissions: resolveEffectivePermissions(r.admin_role, r.permissions_json),
  }));
}

async function createOrUpdateAdmin(actorAdminId, body = {}) {
  if (!body.email || !body.name || !body.adminRole) {
    throw new AppError('name, email, and adminRole are required', 400);
  }
  const allowedRoles = ['super_admin', 'content_admin', 'support_admin', 'api_admin'];
  if (!allowedRoles.includes(body.adminRole)) {
    throw new AppError(`Invalid adminRole. Must be one of: ${allowedRoles.join(', ')}`, 400);
  }

  let permissionsJson = null;
  if (Array.isArray(body.permissions)) {
    const safePerms = body.permissions
      .map(String)
      .filter((k) => ALL_PERMISSION_KEYS.includes(k));
    permissionsJson = JSON.stringify(safePerms);
  }

  const normalized = String(body.email).trim().toLowerCase();
  const cleanUsername = body.username
    ? String(body.username).trim().toLowerCase().replace(/[^a-z0-9._-]/g, '')
    : null;

  const [existing] = await pool.query('SELECT id FROM admins WHERE email = ? LIMIT 1', [normalized]);
  if (existing.length > 0) {
    let nextHash = null;
    if (body.password && body.password.length >= 6) {
      nextHash = await bcrypt.hash(body.password, 10);
    }
    await pool.query(
      `UPDATE admins
       SET name = ?,
           username = COALESCE(?, username),
           admin_role = ?,
           permissions_json = COALESCE(?, permissions_json),
           is_active = ?,
           password_hash = COALESCE(?, password_hash),
           deleted_at = NULL
       WHERE id = ?`,
      [
        body.name.trim(),
        cleanUsername,
        body.adminRole,
        permissionsJson,
        body.isActive === false ? 0 : 1,
        nextHash,
        existing[0].id,
      ],
    );
    await recordAdminAudit(actorAdminId, 'update_admin_permissions', 'admin', existing[0].id, {
      adminRole: body.adminRole,
      permissions: body.permissions || null,
      isActive: body.isActive !== false,
    });
    return { id: existing[0].id, updated: true };
  }
  if (!body.password || body.password.length < 6) {
    throw new AppError('Password (min 6 chars) is required for new admin account', 400);
  }
  const hash = await bcrypt.hash(body.password, 10);
  const [ins] = await pool.query(
    `INSERT INTO admins (name, email, username, password_hash, admin_role, permissions_json, is_active)
     VALUES (?, ?, ?, ?, ?, ?, 1)`,
    [body.name.trim(), normalized, cleanUsername, hash, body.adminRole, permissionsJson],
  );
  await recordAdminAudit(actorAdminId, 'create_admin', 'admin', ins.insertId, {
    adminRole: body.adminRole,
    permissions: body.permissions || null,
  });
  return { id: ins.insertId, created: true };
}

async function listAdminSessions(targetAdminId) {
  const [rows] = await pool.query(
    `SELECT id, admin_id, session_id, device_info, ip_address, expires_at, revoked_at, created_at
     FROM admin_refresh_tokens
     WHERE admin_id = ?
     ORDER BY created_at DESC LIMIT 20`,
    [Number(targetAdminId)],
  );
  return rows;
}

async function revokeAdminSessions(actorAdminId, targetAdminId) {
  const [res] = await pool.query(
    'UPDATE admin_refresh_tokens SET revoked_at = NOW() WHERE admin_id = ? AND revoked_at IS NULL',
    [Number(targetAdminId)],
  );
  await recordAdminAudit(actorAdminId, 'revoke_admin_sessions', 'admin', targetAdminId, {
    revokedCount: res.affectedRows,
  });
  return { revoked: true, revokedCount: res.affectedRows };
}

module.exports = {
  getDashboardOverview,
  listUsers,
  updateUserStatus,
  listAdminDestinations,
  getDestinationTaxonomies,
  createDestination,
  updateDestination,
  deleteDestinationWithCheck,
  exportDestinationsCsv,
  importDestinationsCsv,
  listAdminTrips,
  listApiProviders,
  upsertApiProvider,
  saveApiCredential,
  testApiProviderConnection,
  getApiUsageAnalytics,
  listApiLogs,
  exportApiLogsCsv,
  listApiAlerts,
  acknowledgeApiAlert,
  getSettingsByCategory,
  updateSettingsBulk,
  listFeatureFlags,
  toggleFeatureFlag,
  getCmsData,
  upsertBanner,
  deleteBanner,
  upsertContentPage,
  listAppNotifications,
  createAppNotification,
  listSupportTickets,
  updateSupportTicket,
  listAuditLogs,
  getSystemHealth,
  listAdmins,
  createOrUpdateAdmin,
  listAdminSessions,
  revokeAdminSessions,
  recordAdminAudit,
};
