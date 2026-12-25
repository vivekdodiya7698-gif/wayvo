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

async function hydrateHotels(rows, { userId = null, deviceKey = null } = {}) {
  if (rows.length === 0) return [];
  const ids = rows.map((r) => r.id);

  const [imgRows] = await pool.query(
    `SELECT id, hotel_id, photo_url, caption, attribution, source, is_primary, sort_order
     FROM hotel_images WHERE hotel_id IN (?) ORDER BY is_primary DESC, sort_order ASC, id ASC`,
    [ids],
  );
  const [amenRows] = await pool.query(
    'SELECT hotel_id, amenity_name FROM hotel_amenities WHERE hotel_id IN (?) ORDER BY amenity_name ASC',
    [ids],
  );

  const favIds = new Set();
  if (userId || deviceKey) {
    const [favRows] = await pool.query(
      userId
        ? 'SELECT hotel_id FROM hotel_favourites WHERE user_id = ? AND hotel_id IN (?)'
        : 'SELECT hotel_id FROM hotel_favourites WHERE device_key = ? AND hotel_id IN (?)',
      [userId || deviceKey, ids],
    );
    for (const f of favRows) favIds.add(Number(f.hotel_id));
  }

  const imgsByHotel = new Map();
  for (const im of imgRows) {
    if (!imgsByHotel.has(im.hotel_id)) imgsByHotel.set(im.hotel_id, []);
    imgsByHotel.get(im.hotel_id).push({
      id: im.id,
      photoUrl: im.photo_url,
      caption: im.caption || '',
      attribution: im.attribution || '',
      source: im.source || 'curated',
      isPrimary: Boolean(im.is_primary),
      sortOrder: Number(im.sort_order),
    });
  }

  const amensByHotel = new Map();
  for (const a of amenRows) {
    if (!amensByHotel.has(a.hotel_id)) amensByHotel.set(a.hotel_id, []);
    amensByHotel.get(a.hotel_id).push(a.amenity_name);
  }

  return rows.map((h) => {
    const images = imgsByHotel.get(h.id) || [];
    return {
      id: h.id,
      destinationId: h.destination_id,
      destinationName: h.destination_name || null,
      cityId: h.city_id,
      name: h.name,
      category: h.category,
      address: h.address,
      description: h.description || '',
      latitude: Number(h.latitude),
      longitude: Number(h.longitude),
      indicativePricePerNightInr:
        h.indicative_price_per_night_inr != null
          ? Number(h.indicative_price_per_night_inr)
          : null,
      priceIsIndicative: Boolean(h.price_is_indicative),
      liveAvailabilitySupported: false,
      availabilityNote:
        'Indicative rate only. Verify live room availability & price on external website.',
      bookingUrl: h.booking_url || null,
      providerRating:
        h.provider_rating != null ? Number(h.provider_rating) : null,
      isActive: Boolean(h.is_active),
      images,
      primaryImageUrl: images[0]?.photoUrl || null,
      amenities: amensByHotel.get(h.id) || [],
      isFavourite: favIds.has(Number(h.id)),
      source: 'curated',
    };
  });
}

async function listHotels(query = {}, authContext = {}) {
  const {
    destinationId,
    lat,
    lon,
    lng,
    waypoints,
    radiusKm = 45,
    maxBudget,
    category,
    amenities,
    q,
    includeDisabled = false,
  } = query;

  const targetLat = lat != null ? Number(lat) : null;
  const targetLng = (lon ?? lng) != null ? Number(lon ?? lng) : null;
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
    conditions.push('h.is_active = 1');
  }
  if (destinationId) {
    conditions.push('h.destination_id = ?');
    params.push(Number(destinationId));
  }
  if (category && category !== 'all') {
    conditions.push('h.category = ?');
    params.push(String(category).toLowerCase());
  }
  if (maxBudget != null && Number(maxBudget) > 0) {
    conditions.push(
      '(h.indicative_price_per_night_inr IS NULL OR h.indicative_price_per_night_inr <= ?)',
    );
    params.push(Number(maxBudget));
  }
  if (q && String(q).trim()) {
    const like = `%${String(q).trim()}%`;
    conditions.push('(h.name LIKE ? OR h.address LIKE ? OR h.description LIKE ?)');
    params.push(like, like, like);
  }

  const where = conditions.length ? `WHERE ${conditions.join(' AND ')}` : '';
  const [rows] = await pool.query(
    `SELECT h.*, d.name AS destination_name
     FROM hotels h
     LEFT JOIN destinations d ON d.id = h.destination_id
     ${where}
     ORDER BY h.id DESC`,
    params,
  );

  let hydrated = await hydrateHotels(rows, authContext);

  // Filter amenities if requested
  if (amenities && String(amenities).trim()) {
    const required = String(amenities)
      .split(',')
      .map((s) => s.trim().toLowerCase())
      .filter(Boolean);
    hydrated = hydrated.filter((h) =>
      required.every((reqAm) =>
        h.amenities.some((am) => am.toLowerCase().includes(reqAm)),
      ),
    );
  }

  // Distance filtering when coordinate or route waypoints specified
  if (routePoints.length > 0) {
    const maxR = Number(radiusKm) || 45;
    hydrated = hydrated
      .map((h) => ({
        ...h,
        distanceKm: minDistanceToWaypointsKm(h.latitude, h.longitude, routePoints),
      }))
      .filter((h) => destinationId || (h.distanceKm != null && h.distanceKm <= maxR))
      .sort((a, b) => (a.distanceKm ?? 9999) - (b.distanceKm ?? 9999));
  }

  // OSM Overpass discovery fallback if user searched an unseeded world/remote area
  if (
    !includeDisabled &&
    hydrated.length < 2 &&
    targetLat != null &&
    targetLng != null &&
    Number.isFinite(targetLat) &&
    Number.isFinite(targetLng)
  ) {
    try {
      const osmHotels = await fetchOsmHotelsFallback(targetLat, targetLng, 12000);
      for (const oh of osmHotels) {
        if (!hydrated.some((c) => c.name.toLowerCase() === oh.name.toLowerCase())) {
          hydrated.push(oh);
        }
      }
    } catch (_) {
      // Overpass fallback is strictly best-effort.
    }
  }

  return hydrated;
}

async function fetchOsmHotelsFallback(lat, lng, radiusMeters = 10000) {
  const cfg = await getProviderRuntimeConfig('overpass_poi', {
    defaultEndpoint: env.overpassBaseUrl,
  });
  if (!cfg.isActive) return [];

  const query = `[out:json][timeout:8];
    (
      node["tourism"~"hotel|guest_house|resort|hostel"](around:${radiusMeters},${lat},${lng});
      way["tourism"~"hotel|guest_house|resort|hostel"](around:${radiusMeters},${lat},${lng});
    );
    out center 8;`;
  const res = await executeTrackedRequest({
    providerKey: 'overpass_poi',
    serviceName: 'OSM Overpass Hotels',
    endpointCategory: 'hotels_nearby',
    sourceModule: 'hotel_service',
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
    const elLat = Number(el.lat ?? el.center?.lat);
    const elLng = Number(el.lon ?? el.center?.lon);
    if (!Number.isFinite(elLat) || !Number.isFinite(elLng)) continue;

    const tourismType = tags.tourism || 'hotel';
    const category =
      tourismType === 'resort'
        ? 'resort'
        : tourismType === 'guest_house'
          ? 'guest_house'
          : 'standard';
    const amenities = [];
    if (tags.internet_access) amenities.push('Wi-Fi');
    if (tags.parking) amenities.push('Parking');
    if (tags.air_conditioning === 'yes') amenities.push('AC');

    results.push({
      id: `osm_hotel_${el.id}`,
      destinationId: null,
      destinationName: null,
      cityId: null,
      name: tags.name,
      category,
      address:
        sanitizeLocationName(
          [tags['addr:street'], tags['addr:city'], tags['addr:state']]
            .filter(Boolean)
            .join(', '),
          'OpenStreetMap location',
        ),
      description: 'OpenStreetMap accommodation listing. Verify rates & rooms before travel.',
      latitude: elLat,
      longitude: elLng,
      indicativePricePerNightInr: null,
      priceIsIndicative: true,
      liveAvailabilitySupported: false,
      availabilityNote: 'Live room rates & availability unavailable from OpenStreetMap.',
      bookingUrl: tags.website || `https://www.openstreetmap.org/?mlat=${elLat}&mlon=${elLng}`,
      providerRating: null,
      isActive: true,
      images: [],
      primaryImageUrl: null,
      amenities,
      isFavourite: false,
      distanceKm: Number(haversineKm(lat, lng, elLat, elLng).toFixed(1)),
      source: 'osm_overpass',
    });
  }
  return results;
}

async function createHotel(payload) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [res] = await conn.query(
      `INSERT INTO hotels
        (destination_id, city_id, name, category, address, description,
         latitude, longitude, indicative_price_per_night_inr,
         price_is_indicative, booking_url, is_active)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, ?)`,
      [
        payload.destinationId || null,
        payload.cityId || null,
        payload.name,
        payload.category || 'standard',
        payload.address,
        payload.description || '',
        Number(payload.latitude),
        Number(payload.longitude),
        payload.indicativePricePerNightInr != null
          ? Number(payload.indicativePricePerNightInr)
          : null,
        payload.bookingUrl || null,
        payload.isActive === false ? 0 : 1,
      ],
    );
    const hotelId = res.insertId;

    if (Array.isArray(payload.amenities)) {
      for (const am of payload.amenities) {
        const clean = String(am || '').trim();
        if (!clean) continue;
        await conn.query(
          'INSERT IGNORE INTO hotel_amenities (hotel_id, amenity_name) VALUES (?, ?)',
          [hotelId, clean],
        );
      }
    }

    const imageList = Array.isArray(payload.images)
      ? payload.images
      : (payload.primaryImageUrl ? [{ photoUrl: payload.primaryImageUrl, isPrimary: true }] : []);
    for (let i = 0; i < imageList.length; i += 1) {
      const img = imageList[i];
      if (!img?.photoUrl) continue;
      await conn.query(
        `INSERT INTO hotel_images (hotel_id, photo_url, caption, attribution, source, is_primary, sort_order)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
        [
          hotelId,
          img.photoUrl,
          img.caption || payload.name,
          img.attribution || 'Admin Upload',
          img.source || 'admin_upload',
          img.isPrimary || i === 0 ? 1 : 0,
          i + 1,
        ],
      );
    }

    await conn.commit();
    const [rows] = await pool.query(
      'SELECT h.*, d.name AS destination_name FROM hotels h LEFT JOIN destinations d ON d.id = h.destination_id WHERE h.id = ?',
      [hotelId],
    );
    const hydrated = await hydrateHotels(rows);
    return hydrated[0];
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

async function updateHotel(id, payload) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    await conn.query(
      `UPDATE hotels
       SET destination_id = COALESCE(?, destination_id),
           name = COALESCE(?, name),
           category = COALESCE(?, category),
           address = COALESCE(?, address),
           description = COALESCE(?, description),
           latitude = COALESCE(?, latitude),
           longitude = COALESCE(?, longitude),
           indicative_price_per_night_inr = ?,
           booking_url = ?,
           is_active = COALESCE(?, is_active)
       WHERE id = ?`,
      [
        payload.destinationId !== undefined ? payload.destinationId || null : null,
        payload.name || null,
        payload.category || null,
        payload.address || null,
        payload.description !== undefined ? payload.description : null,
        payload.latitude != null ? Number(payload.latitude) : null,
        payload.longitude != null ? Number(payload.longitude) : null,
        payload.indicativePricePerNightInr != null
          ? Number(payload.indicativePricePerNightInr)
          : null,
        payload.bookingUrl || null,
        payload.isActive !== undefined ? (payload.isActive ? 1 : 0) : null,
        id,
      ],
    );

    if (Array.isArray(payload.amenities)) {
      await conn.query('DELETE FROM hotel_amenities WHERE hotel_id = ?', [id]);
      for (const am of payload.amenities) {
        const clean = String(am || '').trim();
        if (clean) {
          await conn.query(
            'INSERT IGNORE INTO hotel_amenities (hotel_id, amenity_name) VALUES (?, ?)',
            [id, clean],
          );
        }
      }
    }

    await conn.commit();
    const [rows] = await pool.query(
      'SELECT h.*, d.name AS destination_name FROM hotels h LEFT JOIN destinations d ON d.id = h.destination_id WHERE h.id = ?',
      [id],
    );
    const hydrated = await hydrateHotels(rows);
    return hydrated[0] || null;
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

async function toggleHotelStatus(id, isActive) {
  await pool.query('UPDATE hotels SET is_active = ? WHERE id = ?', [isActive ? 1 : 0, id]);
  const [rows] = await pool.query('SELECT * FROM hotels WHERE id = ?', [id]);
  const hydrated = await hydrateHotels(rows);
  return hydrated[0] || null;
}

async function deleteHotel(id) {
  const [res] = await pool.query('DELETE FROM hotels WHERE id = ?', [id]);
  return res.affectedRows > 0;
}

async function addHotelImage(hotelId, { photoUrl, caption, attribution, isPrimary = false }) {
  if (isPrimary) {
    await pool.query('UPDATE hotel_images SET is_primary = 0 WHERE hotel_id = ?', [hotelId]);
  }
  const [res] = await pool.query(
    `INSERT INTO hotel_images (hotel_id, photo_url, caption, attribution, source, is_primary)
     VALUES (?, ?, ?, ?, 'admin_upload', ?)`,
    [hotelId, photoUrl, caption || '', attribution || 'Admin Upload', isPrimary ? 1 : 0],
  );
  return { id: res.insertId, hotelId: Number(hotelId), photoUrl, caption, isPrimary };
}

async function deleteHotelImage(hotelId, imageId) {
  const [res] = await pool.query(
    'DELETE FROM hotel_images WHERE id = ? AND hotel_id = ?',
    [imageId, hotelId],
  );
  return res.affectedRows > 0;
}

async function listFavourites({ userId = null, deviceKey = null }) {
  if (!userId && !deviceKey) return [];
  const [rows] = await pool.query(
    userId
      ? `SELECT h.*, d.name AS destination_name FROM hotels h
         INNER JOIN hotel_favourites hf ON hf.hotel_id = h.id
         LEFT JOIN destinations d ON d.id = h.destination_id
         WHERE hf.user_id = ? ORDER BY hf.created_at DESC`
      : `SELECT h.*, d.name AS destination_name FROM hotels h
         INNER JOIN hotel_favourites hf ON hf.hotel_id = h.id
         LEFT JOIN destinations d ON d.id = h.destination_id
         WHERE hf.device_key = ? ORDER BY hf.created_at DESC`,
    [userId || deviceKey],
  );
  return hydrateHotels(rows, { userId, deviceKey });
}

async function setFavourite(hotelId, { userId = null, deviceKey = null }, isFavourite = true) {
  const idNum = Number(hotelId);
  if (!Number.isInteger(idNum) || idNum <= 0) return false;
  if (!userId && !deviceKey) return false;

  if (isFavourite) {
    await pool.query(
      'INSERT IGNORE INTO hotel_favourites (user_id, device_key, hotel_id) VALUES (?, ?, ?)',
      [userId || null, userId ? null : deviceKey, idNum],
    );
  } else {
    await pool.query(
      userId
        ? 'DELETE FROM hotel_favourites WHERE user_id = ? AND hotel_id = ?'
        : 'DELETE FROM hotel_favourites WHERE device_key = ? AND hotel_id = ?',
      [userId || deviceKey, idNum],
    );
  }
  return true;
}

module.exports = {
  listHotels,
  createHotel,
  updateHotel,
  toggleHotelStatus,
  deleteHotel,
  addHotelImage,
  deleteHotelImage,
  listFavourites,
  setFavourite,
};
