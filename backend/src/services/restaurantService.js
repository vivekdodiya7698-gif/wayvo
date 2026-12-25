const axios = require('axios');
const env = require('../config/environment');
const { pool } = require('../config/database');
const { executeTrackedRequest, getProviderRuntimeConfig } = require('./apiUsageTrackingService');
const { sanitizeLocationName } = require('../utils/locationFormatter');

function haversineKm(lat1, lng1, lat2, lng2) {
  const toRad = (deg) => (deg * Math.PI) / 180;
  const r = 6371;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * r * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function parseWaypoints(raw) {
  if (!raw || typeof raw !== 'string') return [];
  return raw
    .split(';')
    .map((pair) => {
      const [latStr, lngStr] = pair.split(',');
      const lat = Number(latStr);
      const lng = Number(lngStr);
      return Number.isFinite(lat) && Number.isFinite(lng) ? { lat, lng } : null;
    })
    .filter(Boolean);
}

function minDistanceToWaypointsKm(lat, lng, waypoints) {
  if (!waypoints || waypoints.length === 0) return null;
  let min = Infinity;
  for (const wp of waypoints) {
    const d = haversineKm(lat, lng, wp.lat, wp.lng);
    if (d < min) min = d;
  }
  return Number.isFinite(min) ? Number(min.toFixed(1)) : null;
}

async function listCategories() {
  const [rows] = await pool.query(
    'SELECT id, name, slug FROM restaurant_categories ORDER BY name ASC',
  );
  return rows;
}

async function createCategory(name) {
  const clean = String(name || '').trim();
  const slug = clean
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');
  if (!clean || !slug) throw new Error('Category name is required');
  await pool.query(
    'INSERT IGNORE INTO restaurant_categories (name, slug) VALUES (?, ?)',
    [clean, slug],
  );
  const [rows] = await pool.query(
    'SELECT id, name, slug FROM restaurant_categories WHERE slug = ? LIMIT 1',
    [slug],
  );
  return rows[0];
}

async function hydrateRestaurants(rows, { userId = null, deviceKey = null } = {}) {
  if (rows.length === 0) return [];
  const ids = rows.map((r) => r.id);

  const [imgRows] = await pool.query(
    `SELECT id, restaurant_id, photo_url, caption, attribution, source, is_primary, sort_order
     FROM restaurant_images WHERE restaurant_id IN (?) ORDER BY is_primary DESC, sort_order ASC, id ASC`,
    [ids],
  );

  const favIds = new Set();
  if (userId || deviceKey) {
    const [favRows] = await pool.query(
      userId
        ? 'SELECT restaurant_id FROM restaurant_favourites WHERE user_id = ? AND restaurant_id IN (?)'
        : 'SELECT restaurant_id FROM restaurant_favourites WHERE device_key = ? AND restaurant_id IN (?)',
      [userId || deviceKey, ids],
    );
    for (const f of favRows) favIds.add(Number(f.restaurant_id));
  }

  const imgsByRest = new Map();
  for (const im of imgRows) {
    if (!imgsByRest.has(im.restaurant_id)) imgsByRest.set(im.restaurant_id, []);
    imgsByRest.get(im.restaurant_id).push({
      id: im.id,
      photoUrl: im.photo_url,
      caption: im.caption || '',
      attribution: im.attribution || '',
      source: im.source || 'curated',
      isPrimary: Boolean(im.is_primary),
      sortOrder: Number(im.sort_order),
    });
  }

  return rows.map((r) => {
    const images = imgsByRest.get(r.id) || [];
    if (images.length === 0 && r.photo_url) {
      images.push({
        id: null,
        photoUrl: r.photo_url,
        caption: r.name,
        attribution: 'Curated',
        source: r.source || 'curated',
        isPrimary: true,
        sortOrder: 1,
      });
    }
    const cuisines = String(r.cuisine_tags || '')
      .split(',')
      .map((c) => c.trim())
      .filter(Boolean);

    return {
      id: r.id,
      destinationId: r.destination_id || null,
      destinationName: r.destination_name || null,
      categoryId: r.category_id || null,
      categoryName: r.category_name || null,
      categorySlug: r.category_slug || null,
      name: r.name,
      address: r.address || '',
      latitude: Number(r.latitude),
      longitude: Number(r.longitude),
      foodType: r.food_type || (r.is_vegetarian ? 'veg' : 'multi'),
      cuisineTags: cuisines,
      avgPricePerPersonInr:
        r.avg_price_per_person_inr != null
          ? Number(r.avg_price_per_person_inr)
          : null,
      isVegetarian: Boolean(r.is_vegetarian),
      isFamilyFriendly: Boolean(r.is_family_friendly),
      isBudgetFriendly: Boolean(r.is_budget_friendly),
      openingHours: r.opening_hours_text || null,
      providerRating: r.rating != null ? Number(r.rating) : null,
      isActive: r.is_active === undefined ? true : Boolean(r.is_active),
      images,
      primaryImageUrl: images[0]?.photoUrl || null,
      isFavourite: favIds.has(Number(r.id)),
      source: r.source || 'curated',
    };
  });
}

async function listRestaurants(query = {}, authContext = {}) {
  const {
    destinationId,
    nearHotelId,
    lat,
    lon,
    lng,
    waypoints,
    radiusKm = 30,
    category,
    foodType,
    cuisine,
    maxBudget,
    q,
    includeDisabled = false,
  } = query;

  let targetLat = lat != null ? Number(lat) : null;
  let targetLng = (lon ?? lng) != null ? Number(lon ?? lng) : null;

  if (nearHotelId && (targetLat == null || targetLng == null)) {
    const [hRows] = await pool.query(
      'SELECT latitude, longitude FROM hotels WHERE id = ? LIMIT 1',
      [Number(nearHotelId)],
    );
    if (hRows.length > 0) {
      targetLat = Number(hRows[0].latitude);
      targetLng = Number(hRows[0].longitude);
    }
  }

  const routePoints = parseWaypoints(waypoints);
  if (
    targetLat != null &&
    targetLng != null &&
    Number.isFinite(targetLat) &&
    Number.isFinite(targetLng) &&
    routePoints.length === 0
  ) {
    routePoints.push({ lat: targetLat, lng: targetLng });
  }

  const conditions = [];
  const params = [];
  if (!includeDisabled) {
    conditions.push('r.is_active = 1');
  }
  if (destinationId) {
    conditions.push('r.destination_id = ?');
    params.push(Number(destinationId));
  }
  if (maxBudget != null && Number(maxBudget) > 0) {
    conditions.push(
      '(r.avg_price_per_person_inr IS NULL OR r.avg_price_per_person_inr <= ?)',
    );
    params.push(Number(maxBudget));
  }
  if (q && String(q).trim()) {
    const like = `%${String(q).trim()}%`;
    conditions.push('(r.name LIKE ? OR r.address LIKE ? OR r.cuisine_tags LIKE ?)');
    params.push(like, like, like);
  }

  const where = conditions.length ? `WHERE ${conditions.join(' AND ')}` : '';
  const [rows] = await pool.query(
    `SELECT r.*, d.name AS destination_name,
            rc.name AS category_name, rc.slug AS category_slug
     FROM restaurants r
     LEFT JOIN destinations d ON d.id = r.destination_id
     LEFT JOIN restaurant_categories rc ON rc.id = r.category_id
     ${where}
     ORDER BY r.id DESC`,
    params,
  );

  let hydrated = await hydrateRestaurants(rows, authContext);

  // Flexible dietary/cuisine filtering across all 10 filter types
  const filterTokens = [category, foodType, cuisine]
    .filter(Boolean)
    .map((x) => String(x).trim().toLowerCase())
    .filter((x) => x && x !== 'all');

  if (filterTokens.length > 0) {
    hydrated = hydrated.filter((item) => {
      return filterTokens.every((token) => {
        const norm = token.replace(/[_-]+/g, ' ');
        if (norm === 'pure vegetarian' || norm === 'pure veg') {
          return item.foodType === 'pure_veg' ||
              item.cuisineTags.some((c) => c.toLowerCase().includes('pure veg'));
        }
        if (norm === 'vegetarian' || norm === 'veg') {
          return item.isVegetarian ||
              item.foodType === 'pure_veg' ||
              item.foodType === 'veg' ||
              item.cuisineTags.some((c) => c.toLowerCase().includes('vegetarian'));
        }
        if (norm === 'non vegetarian' || norm === 'non veg') {
          return !item.isVegetarian ||
              item.foodType === 'non_veg' ||
              item.foodType === 'multi' ||
              item.cuisineTags.some((c) => c.toLowerCase().includes('non-veg'));
        }
        if (norm === 'budget friendly') {
          return item.isBudgetFriendly ||
              item.cuisineTags.some((c) => c.toLowerCase().includes('budget'));
        }
        if (norm === 'family restaurant') {
          return item.isFamilyFriendly ||
              item.cuisineTags.some((c) => c.toLowerCase().includes('family'));
        }
        return (
          (item.categorySlug && item.categorySlug.toLowerCase() === token) ||
          (item.categoryName && item.categoryName.toLowerCase().includes(norm)) ||
          item.cuisineTags.some((c) => c.toLowerCase().includes(norm))
        );
      });
    });
  }

  if (routePoints.length > 0) {
    const maxR = Number(radiusKm) || 30;
    hydrated = hydrated
      .map((r) => ({
        ...r,
        distanceKm: minDistanceToWaypointsKm(r.latitude, r.longitude, routePoints),
      }))
      .filter((r) => destinationId || (r.distanceKm != null && r.distanceKm <= maxR))
      .sort((a, b) => (a.distanceKm ?? 9999) - (b.distanceKm ?? 9999));
  }

  // OSM Overpass discovery fallback for global/unseeded corridors (no fake ratings/prices)
  if (
    !includeDisabled &&
    hydrated.length < 3 &&
    targetLat != null &&
    targetLng != null &&
    Number.isFinite(targetLat) &&
    Number.isFinite(targetLng)
  ) {
    try {
      const osmItems = await fetchOsmRestaurantsFallback(targetLat, targetLng, 8000);
      for (const item of osmItems) {
        if (!hydrated.some((c) => c.name.toLowerCase() === item.name.toLowerCase())) {
          hydrated.push(item);
        }
      }
    } catch (_) {}
  }

  return hydrated;
}

async function fetchOsmRestaurantsFallback(lat, lng, radiusMeters = 8000) {
  const cfg = await getProviderRuntimeConfig('overpass_poi', {
    defaultEndpoint: env.overpassBaseUrl,
  });
  if (!cfg.isActive) return [];

  const query = `[out:json][timeout:8];
    (
      node["amenity"~"restaurant|cafe|fast_food"](around:${radiusMeters},${lat},${lng});
    );
    out body 8;`;
  const res = await executeTrackedRequest({
    providerKey: 'overpass_poi',
    serviceName: 'OSM Overpass Restaurants',
    endpointCategory: 'restaurants_nearby',
    sourceModule: 'restaurant_service',
    httpMethod: 'POST',
    runner: () =>
      axios.post(cfg.endpointUrl, `data=${encodeURIComponent(query)}`, {
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'User-Agent': env.mapUserAgent,
        },
        timeout: 7000,
      }),
  });

  const elements = Array.isArray(res.data?.elements) ? res.data.elements : [];
  const results = [];
  for (const el of elements) {
    const tags = el.tags || {};
    if (!tags.name) continue;
    const elLat = Number(el.lat);
    const elLng = Number(el.lon);
    if (!Number.isFinite(elLat) || !Number.isFinite(elLng)) continue;

    const amenity = tags.amenity || 'restaurant';
    const rawCuisine = tags.cuisine
      ? String(tags.cuisine).split(';').map((c) => c.trim())
      : [];
    if (amenity === 'cafe') rawCuisine.push('Cafe');
    if (amenity === 'fast_food') rawCuisine.push('Fast Food');
    const vegOnly = tags['diet:vegetarian'] === 'only';
    if (vegOnly) rawCuisine.push('Pure Vegetarian');

    results.push({
      id: `osm_rest_${el.id}`,
      destinationId: null,
      destinationName: null,
      categoryId: null,
      categoryName: rawCuisine[0] || 'Restaurant',
      categorySlug: amenity,
      name: tags.name,
      address:
        sanitizeLocationName(
          [tags['addr:street'], tags['addr:city'], tags['addr:state']]
            .filter(Boolean)
            .join(', '),
          'OpenStreetMap location',
        ),
      latitude: elLat,
      longitude: elLng,
      foodType: vegOnly ? 'pure_veg' : 'multi',
      cuisineTags: rawCuisine.length ? rawCuisine : ['Restaurant'],
      avgPricePerPersonInr: null,
      isVegetarian: vegOnly || tags['diet:vegetarian'] === 'yes',
      isFamilyFriendly: true,
      isBudgetFriendly: amenity === 'fast_food',
      openingHours: tags.opening_hours || null,
      providerRating: null,
      isActive: true,
      images: [],
      primaryImageUrl: null,
      isFavourite: false,
      distanceKm: Number(haversineKm(lat, lng, elLat, elLng).toFixed(1)),
      source: 'osm_overpass',
    });
  }
  return results;
}

async function createRestaurant(payload) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const cuisines = Array.isArray(payload.cuisineTags)
      ? payload.cuisineTags.join(', ')
      : String(payload.cuisineTags || '');
    const foodType = payload.foodType || 'multi';
    const isVeg = foodType === 'pure_veg' || foodType === 'veg' || payload.isVegetarian ? 1 : 0;

    const [res] = await conn.query(
      `INSERT INTO restaurants
        (destination_id, category_id, city_id, name, address, latitude, longitude,
         rating, is_vegetarian, food_type, cuisine_tags, avg_price_per_person_inr,
         is_budget_friendly, is_family_friendly, photo_url, opening_hours_text, is_active, source)
       VALUES (?, ?, ?, ?, ?, ?, ?, NULL, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'curated')`,
      [
        payload.destinationId || null,
        payload.categoryId || null,
        payload.cityId || null,
        payload.name,
        payload.address || '',
        Number(payload.latitude),
        Number(payload.longitude),
        isVeg,
        foodType,
        cuisines,
        payload.avgPricePerPersonInr != null
          ? Number(payload.avgPricePerPersonInr)
          : null,
        payload.isBudgetFriendly ? 1 : 0,
        payload.isFamilyFriendly === false ? 0 : 1,
        payload.primaryImageUrl || null,
        payload.openingHours || null,
        payload.isActive === false ? 0 : 1,
      ],
    );
    const restId = res.insertId;

    const imgs = Array.isArray(payload.images)
      ? payload.images
      : (payload.primaryImageUrl ? [{ photoUrl: payload.primaryImageUrl, isPrimary: true }] : []);
    for (let i = 0; i < imgs.length; i += 1) {
      const img = imgs[i];
      if (!img?.photoUrl) continue;
      await conn.query(
        `INSERT INTO restaurant_images (restaurant_id, photo_url, caption, attribution, source, is_primary, sort_order)
         VALUES (?, ?, ?, ?, 'admin_upload', ?, ?)`,
        [restId, img.photoUrl, img.caption || payload.name, img.attribution || 'Admin Upload', i === 0 ? 1 : 0, i + 1],
      );
    }

    await conn.commit();
    const [rows] = await pool.query(
      `SELECT r.*, d.name AS destination_name, rc.name AS category_name, rc.slug AS category_slug
       FROM restaurants r
       LEFT JOIN destinations d ON d.id = r.destination_id
       LEFT JOIN restaurant_categories rc ON rc.id = r.category_id
       WHERE r.id = ?`,
      [restId],
    );
    const hydrated = await hydrateRestaurants(rows);
    return hydrated[0];
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

async function updateRestaurant(id, payload) {
  const cuisines =
    payload.cuisineTags !== undefined
      ? Array.isArray(payload.cuisineTags)
        ? payload.cuisineTags.join(', ')
        : String(payload.cuisineTags)
      : null;

  await pool.query(
    `UPDATE restaurants
     SET destination_id = COALESCE(?, destination_id),
         category_id = COALESCE(?, category_id),
         name = COALESCE(?, name),
         address = COALESCE(?, address),
         latitude = COALESCE(?, latitude),
         longitude = COALESCE(?, longitude),
         food_type = COALESCE(?, food_type),
         cuisine_tags = COALESCE(?, cuisine_tags),
         avg_price_per_person_inr = ?,
         is_budget_friendly = COALESCE(?, is_budget_friendly),
         is_family_friendly = COALESCE(?, is_family_friendly),
         opening_hours_text = ?,
         photo_url = COALESCE(?, photo_url),
         is_active = COALESCE(?, is_active)
     WHERE id = ?`,
    [
      payload.destinationId !== undefined ? payload.destinationId || null : null,
      payload.categoryId !== undefined ? payload.categoryId || null : null,
      payload.name || null,
      payload.address !== undefined ? payload.address : null,
      payload.latitude != null ? Number(payload.latitude) : null,
      payload.longitude != null ? Number(payload.longitude) : null,
      payload.foodType || null,
      cuisines,
      payload.avgPricePerPersonInr != null ? Number(payload.avgPricePerPersonInr) : null,
      payload.isBudgetFriendly !== undefined ? (payload.isBudgetFriendly ? 1 : 0) : null,
      payload.isFamilyFriendly !== undefined ? (payload.isFamilyFriendly ? 1 : 0) : null,
      payload.openingHours || null,
      payload.primaryImageUrl || null,
      payload.isActive !== undefined ? (payload.isActive ? 1 : 0) : null,
      id,
    ],
  );
  const [rows] = await pool.query(
    `SELECT r.*, d.name AS destination_name, rc.name AS category_name, rc.slug AS category_slug
     FROM restaurants r
     LEFT JOIN destinations d ON d.id = r.destination_id
     LEFT JOIN restaurant_categories rc ON rc.id = r.category_id
     WHERE r.id = ?`,
    [id],
  );
  const hydrated = await hydrateRestaurants(rows);
  return hydrated[0] || null;
}

async function toggleRestaurantStatus(id, isActive) {
  await pool.query('UPDATE restaurants SET is_active = ? WHERE id = ?', [
    isActive ? 1 : 0,
    id,
  ]);
  const [rows] = await pool.query('SELECT * FROM restaurants WHERE id = ?', [id]);
  const hydrated = await hydrateRestaurants(rows);
  return hydrated[0] || null;
}

async function deleteRestaurant(id) {
  const [res] = await pool.query('DELETE FROM restaurants WHERE id = ?', [id]);
  return res.affectedRows > 0;
}

async function addRestaurantImage(restId, { photoUrl, caption, attribution, isPrimary = false }) {
  if (isPrimary) {
    await pool.query('UPDATE restaurant_images SET is_primary = 0 WHERE restaurant_id = ?', [
      restId,
    ]);
    await pool.query('UPDATE restaurants SET photo_url = ? WHERE id = ?', [photoUrl, restId]);
  }
  const [res] = await pool.query(
    `INSERT INTO restaurant_images (restaurant_id, photo_url, caption, attribution, source, is_primary)
     VALUES (?, ?, ?, ?, 'admin_upload', ?)`,
    [restId, photoUrl, caption || '', attribution || 'Admin Upload', isPrimary ? 1 : 0],
  );
  return { id: res.insertId, restaurantId: Number(restId), photoUrl, caption, isPrimary };
}

async function deleteRestaurantImage(restId, imageId) {
  const [res] = await pool.query(
    'DELETE FROM restaurant_images WHERE id = ? AND restaurant_id = ?',
    [imageId, restId],
  );
  return res.affectedRows > 0;
}

async function listFavourites({ userId = null, deviceKey = null }) {
  if (!userId && !deviceKey) return [];
  const [rows] = await pool.query(
    userId
      ? `SELECT r.*, d.name AS destination_name, rc.name AS category_name, rc.slug AS category_slug
         FROM restaurants r
         INNER JOIN restaurant_favourites rf ON rf.restaurant_id = r.id
         LEFT JOIN destinations d ON d.id = r.destination_id
         LEFT JOIN restaurant_categories rc ON rc.id = r.category_id
         WHERE rf.user_id = ? ORDER BY rf.created_at DESC`
      : `SELECT r.*, d.name AS destination_name, rc.name AS category_name, rc.slug AS category_slug
         FROM restaurants r
         INNER JOIN restaurant_favourites rf ON rf.restaurant_id = r.id
         LEFT JOIN destinations d ON d.id = r.destination_id
         LEFT JOIN restaurant_categories rc ON rc.id = r.category_id
         WHERE rf.device_key = ? ORDER BY rf.created_at DESC`,
    [userId || deviceKey],
  );
  return hydrateRestaurants(rows, { userId, deviceKey });
}

async function setFavourite(restId, { userId = null, deviceKey = null }, isFavourite = true) {
  const idNum = Number(restId);
  if (!Number.isInteger(idNum) || idNum <= 0) return false;
  if (!userId && !deviceKey) return false;

  if (isFavourite) {
    await pool.query(
      'INSERT IGNORE INTO restaurant_favourites (user_id, device_key, restaurant_id) VALUES (?, ?, ?)',
      [userId || null, userId ? null : deviceKey, idNum],
    );
  } else {
    await pool.query(
      userId
        ? 'DELETE FROM restaurant_favourites WHERE user_id = ? AND restaurant_id = ?'
        : 'DELETE FROM restaurant_favourites WHERE device_key = ? AND restaurant_id = ?',
      [userId || deviceKey, idNum],
    );
  }
  return true;
}

module.exports = {
  listCategories,
  createCategory,
  listRestaurants,
  createRestaurant,
  updateRestaurant,
  toggleRestaurantStatus,
  deleteRestaurant,
  addRestaurantImage,
  deleteRestaurantImage,
  listFavourites,
  setFavourite,
};
