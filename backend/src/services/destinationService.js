const { pool } = require('../config/database');
const { ALLOWED_DESTINATION_SQL_IN } = require('../config/allowedDestinations');
const { AppError } = require('../utils/apiResponse');
const destinationInfoService = require('./destinationInfoService');

async function listStates() {
  const [rows] = await pool.query(`
    SELECT s.id, s.name, s.code, s.type, s.region,
           COUNT(d.id) AS destination_count
    FROM states s
    LEFT JOIN destinations d
      ON d.state_id = s.id
     AND d.is_active = TRUE
     AND d.deleted_at IS NULL
    GROUP BY s.id
    ORDER BY s.name ASC
  `);
  return rows;
}

async function listCategories() {
  const [rows] = await pool.query(`
    SELECT c.id, c.name, c.slug, c.icon_name,
           COUNT(d.id) AS destination_count
    FROM destination_categories c
    LEFT JOIN destinations d
      ON d.category_id = c.id
     AND d.is_active = TRUE
     AND d.deleted_at IS NULL
    GROUP BY c.id
    ORDER BY c.id ASC
  `);
  return rows;
}

function mapDestinationRow(r) {
  return {
    id: r.id,
    name: r.name,
    slug: r.slug,
    stateId: r.state_id,
    stateName: r.state_name,
    cityId: r.city_id,
    cityName: r.city_name,
    district: r.district,
    categoryId: r.category_id,
    categoryName: r.category_name,
    address: r.address,
    summary: r.summary,
    latitude: Number(r.latitude),
    longitude: Number(r.longitude),
    openingHours: r.opening_hours,
    ticketPriceAdult: Number(r.ticket_price_adult ?? 0),
    ticketPriceChild: Number(r.ticket_price_child ?? 0),
    visitMinutes: Number(r.visit_minutes ?? 90),
    rating: r.rating !== null ? Number(r.rating) : null,
    isIndoor: Boolean(r.is_indoor),
    isFeatured: Boolean(r.is_featured),
    isPopular: Boolean(r.is_popular),
    primaryPhotoUrl: r.primary_photo_url || null,
    distanceKm: r.distance_km !== undefined && r.distance_km !== null
      ? Number(Number(r.distance_km).toFixed(1))
      : null,
  };
}

async function listDestinations({
  q = '',
  stateId = null,
  state = '',
  city = '',
  district = '',
  categoryId = null,
  category = '',
  popular = null,
  featured = null,
  page = 1,
  limit = 20,
}) {
  const where = [
    'd.is_active = TRUE',
    'd.deleted_at IS NULL',
  ];
  const params = [];

  if (q && q.trim()) {
    const like = `%${q.trim()}%`;
    where.push('(d.name LIKE ? OR c.name LIKE ? OR s.name LIKE ? OR d.district LIKE ? OR cat.name LIKE ?)');
    params.push(like, like, like, like, like);
  }
  if (stateId) {
    where.push('d.state_id = ?');
    params.push(Number(stateId));
  }
  if (state && state.trim()) {
    where.push('(s.name LIKE ? OR s.code = ?)');
    params.push(`%${state.trim()}%`, state.trim().toUpperCase());
  }
  if (city && city.trim()) {
    where.push('c.name LIKE ?');
    params.push(`%${city.trim()}%`);
  }
  if (district && district.trim()) {
    where.push('d.district LIKE ?');
    params.push(`%${district.trim()}%`);
  }
  if (categoryId) {
    where.push('d.category_id = ?');
    params.push(Number(categoryId));
  }
  if (category && category.trim() && category.trim().toLowerCase() !== 'all') {
    where.push('cat.name LIKE ?');
    params.push(`%${category.trim()}%`);
  }
  if (popular === 'true' || popular === true) {
    where.push('d.is_popular = TRUE');
  }
  if (featured === 'true' || featured === true) {
    where.push('d.is_featured = TRUE');
  }

  const safePage = Math.max(1, Number(page) || 1);
  const safeLimit = Math.min(100, Math.max(1, Number(limit) || 50));
  const offset = (safePage - 1) * safeLimit;
  const whereClause = where.join(' AND ');

  const [countRows] = await pool.query(
    `SELECT COUNT(*) AS total
     FROM destinations d
     JOIN states s ON s.id = d.state_id
     JOIN cities c ON c.id = d.city_id
     JOIN destination_categories cat ON cat.id = d.category_id
     WHERE ${whereClause}`,
    params,
  );

  const [rows] = await pool.query(
    `SELECT d.*,
            s.name AS state_name, s.code AS state_code,
            c.name AS city_name,
            cat.name AS category_name,
            (SELECT di.image_url FROM destination_images di
             WHERE di.destination_id = d.id
             ORDER BY di.is_primary DESC, di.sort_order ASC, di.id ASC LIMIT 1) AS primary_photo_url
     FROM destinations d
     JOIN states s ON s.id = d.state_id
     JOIN cities c ON c.id = d.city_id
     JOIN destination_categories cat ON cat.id = d.category_id
     WHERE ${whereClause}
     ORDER BY d.is_featured DESC, d.is_popular DESC, d.rating DESC, d.name ASC
     LIMIT ? OFFSET ?`,
    [...params, safeLimit, offset],
  );

  return {
    items: rows.map(mapDestinationRow),
    pagination: {
      page: safePage,
      limit: safeLimit,
      total: Number(countRows[0].total),
      totalPages: Math.ceil(Number(countRows[0].total) / safeLimit),
    },
  };
}

async function getDestinationById(id) {
  const [rows] = await pool.query(
    `SELECT d.*,
            s.name AS state_name, s.code AS state_code,
            c.name AS city_name,
            cat.name AS category_name,
            (SELECT di.image_url FROM destination_images di
             WHERE di.destination_id = d.id
             ORDER BY di.is_primary DESC, di.sort_order ASC, di.id ASC LIMIT 1) AS primary_photo_url
     FROM destinations d
     JOIN states s ON s.id = d.state_id
     JOIN cities c ON c.id = d.city_id
     JOIN destination_categories cat ON cat.id = d.category_id
     WHERE d.id = ? AND d.is_active = TRUE AND d.deleted_at IS NULL LIMIT 1`,
    [id],
  );

  if (rows.length === 0) {
    throw new AppError('Destination not found', 404);
  }

  const dest = mapDestinationRow(rows[0]);

  const [photos] = await pool.query(
    `SELECT id, destination_id, image_url AS photo_url, image_url, thumbnail_url,
            image_attribution AS attribution, image_source AS source,
            is_primary, sort_order
     FROM destination_images
     WHERE destination_id = ?
     ORDER BY is_primary DESC, sort_order ASC, id ASC`,
    [id],
  );

  const [historyRows] = await pool.query(
    'SELECT * FROM destination_history WHERE destination_id = ? LIMIT 1',
    [id],
  );

  const [specialInfo, schedule, nearby] = await Promise.all([
    destinationInfoService.getDestinationSpecialInfo(id),
    destinationInfoService.getDestinationScheduleBundle(id),
    getNearbyDestinations({
      lat: dest.latitude,
      lng: dest.longitude,
      radiusKm: 250,
      excludeId: dest.id,
      limit: 5,
    }),
  ]);

  return {
    ...dest,
    photos,
    history: historyRows[0] || null,
    specialInfo,
    schedule,
    nearby,
  };
}

async function getDestinationHistory(id) {
  const [rows] = await pool.query(
    `SELECT h.*, d.name AS destination_name
     FROM destination_history h
     JOIN destinations d ON d.id = h.destination_id
     WHERE h.destination_id = ? LIMIT 1`,
    [id],
  );
  if (rows.length === 0) {
    throw new AppError('Historical record not found for this destination', 404);
  }
  return rows[0];
}

async function getNearbyDestinations({
  lat,
  lng,
  radiusKm = 100,
  categoryId = null,
  excludeId = null,
  limit = 15,
}) {
  const latitude = Number(lat);
  const longitude = Number(lng);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    throw new AppError('Valid lat and lng query parameters are required', 400);
  }

  const where = [
    'd.is_active = TRUE',
    'd.deleted_at IS NULL',
  ];
  const params = [latitude, longitude, latitude];

  if (excludeId) {
    where.push('d.id != ?');
    params.push(Number(excludeId));
  }
  if (categoryId) {
    where.push('d.category_id = ?');
    params.push(Number(categoryId));
  }

  const safeLimit = Math.min(30, Math.max(1, Number(limit) || 15));
  const safeRadius = Math.max(1, Number(radiusKm) || 100);

  const [rows] = await pool.query(
    `SELECT d.*,
            s.name AS state_name, s.code AS state_code,
            c.name AS city_name,
            cat.name AS category_name,
            (SELECT di.image_url FROM destination_images di
             WHERE di.destination_id = d.id
             ORDER BY di.is_primary DESC, di.sort_order ASC, di.id ASC LIMIT 1) AS primary_photo_url,
            (6371 * ACOS(
              LEAST(1, COS(RADIANS(?)) * COS(RADIANS(d.latitude)) *
              COS(RADIANS(d.longitude) - RADIANS(?)) +
              SIN(RADIANS(?)) * SIN(RADIANS(d.latitude)))
            )) AS distance_km
     FROM destinations d
     JOIN states s ON s.id = d.state_id
     JOIN cities c ON c.id = d.city_id
     JOIN destination_categories cat ON cat.id = d.category_id
     WHERE ${where.join(' AND ')}
     HAVING distance_km <= ?
     ORDER BY distance_km ASC
     LIMIT ?`,
    [...params, safeRadius, safeLimit],
  );

  return rows.map(mapDestinationRow);
}

module.exports = {
  listStates,
  listCategories,
  listDestinations,
  getDestinationById,
  getDestinationHistory,
  getNearbyDestinations,
};
