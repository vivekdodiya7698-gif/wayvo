const axios = require('axios');
const env = require('../config/environment');
const { pool } = require('../config/database');
const { ALLOWED_DESTINATION_SQL_IN } = require('../config/allowedDestinations');
const { AppError } = require('../utils/apiResponse');
const { formatReverseAddress, sanitizeLocationName } = require('../utils/locationFormatter');
const {
  trackExternalCall,
  executeTrackedRequest,
  getProviderRuntimeConfig,
} = require('./apiUsageTrackingService');

const CACHE_TTL_MS = 15 * 60 * 1000; // 15 minutes
const cache = new Map();

function getCached(key) {
  const entry = cache.get(key);
  if (!entry) return null;
  if (Date.now() > entry.expiresAt) {
    cache.delete(key);
    return null;
  }
  return entry.value;
}

function setCached(key, value, ttlMs = CACHE_TTL_MS) {
  if (cache.size > 400) {
    const oldestKey = cache.keys().next().value;
    if (oldestKey) cache.delete(oldestKey);
  }
  cache.set(key, { value, expiresAt: Date.now() + ttlMs });
}

function haversineKm(lat1, lng1, lat2, lng2) {
  const r = 6371;
  const toRad = (deg) => (deg * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * r * Math.asin(Math.sqrt(a));
}

function getMapConfig() {
  return {
    mapProvider: env.mapProvider,
    routingProvider: env.routingProvider,
    geocodingProvider: env.geocodingProvider,
    poiProvider: env.poiProvider,
    tileUrlTemplate: env.osmTileUrl,
    attribution: '© OpenStreetMap contributors',
    osrmBaseUrl: env.osrmBaseUrl,
  };
}

function parseCoordinatePairs(coordStr) {
  if (!coordStr || typeof coordStr !== 'string') {
    throw new AppError('coordinates query parameter is required (lng,lat;lng,lat)', 400);
  }
  const pairs = coordStr
    .split(';')
    .map((p) => p.trim())
    .filter(Boolean)
    .map((pair) => {
      const [lngStr, latStr] = pair.split(',');
      const lng = Number(lngStr);
      const lat = Number(latStr);
      if (!Number.isFinite(lat) || !Number.isFinite(lng) || lat < -90 || lat > 90 || lng < -180 || lng > 180) {
        throw new AppError(`Invalid coordinate pair: ${pair}`, 400);
      }
      return { lat, lng };
    });

  if (pairs.length < 2) {
    throw new AppError('At least 2 coordinate pairs are required for routing', 400);
  }
  return pairs;
}

async function calculateRoute({ coordinates, alternatives = true, steps = true }) {
  const pairs = parseCoordinatePairs(coordinates);
  const formatted = pairs.map((p) => `${p.lng},${p.lat}`).join(';');
  const altFlag = alternatives === 'false' || alternatives === false ? 'false' : 'true';
  const stepsFlag = steps === 'false' || steps === false ? 'false' : 'true';
  const cacheKey = `route:${formatted}:${altFlag}:${stepsFlag}`;
  const cached = getCached(cacheKey);
  if (cached) {
    trackExternalCall({
      providerKey: 'osrm_routing',
      serviceName: 'OSRM Road Routing',
      endpointCategory: 'route',
      sourceModule: 'map_service',
      isCacheHit: true,
    });
    return cached;
  }

  const url = `${env.osrmBaseUrl}/route/v1/driving/${formatted}`;
  const res = await executeTrackedRequest({
    providerKey: 'osrm_routing',
    serviceName: 'OSRM Road Routing',
    endpointCategory: 'route',
    sourceModule: 'map_service',
    runner: () =>
      axios.get(url, {
        params: {
          overview: 'full',
          geometries: 'geojson',
          steps: stepsFlag,
          alternatives: altFlag,
        },
        headers: { 'User-Agent': env.mapUserAgent },
        timeout: 12000,
      }),
  });

  if (res.data?.code !== 'Ok' || !Array.isArray(res.data?.routes) || res.data.routes.length === 0) {
    throw new AppError(res.data?.message || 'OSRM route calculation failed', 502);
  }

  const routes = res.data.routes.map((route, idx) => ({
    index: idx,
    distanceMeters: Number(route.distance || 0),
    distanceKm: Number(((route.distance || 0) / 1000).toFixed(2)),
    durationSeconds: Number(route.duration || 0),
    durationMinutes: Math.max(1, Math.round((route.duration || 0) / 60)),
    geometry: route.geometry,
    legs: (route.legs || []).map((leg) => ({
      distanceMeters: Number(leg.distance || 0),
      distanceKm: Number(((leg.distance || 0) / 1000).toFixed(2)),
      durationSeconds: Number(leg.duration || 0),
      durationMinutes: Math.max(1, Math.round((leg.duration || 0) / 60)),
      summary: leg.summary || '',
      steps: (leg.steps || []).map((s) => ({
        name: s.name || '',
        distanceMeters: Number(s.distance || 0),
        durationSeconds: Number(s.duration || 0),
        instruction: s.maneuver?.type
          ? `${s.maneuver.type}${s.maneuver.modifier ? ` ${s.maneuver.modifier}` : ''}${s.name ? ` onto ${s.name}` : ''}`
          : s.name || 'Continue',
      })),
    })),
  }));

  const payload = {
    provider: env.routingProvider,
    primary: routes[0],
    alternatives: routes.slice(1),
    routes,
  };
  setCached(cacheKey, payload, 5 * 60 * 1000);
  return payload;
}

async function optimizeTrip({ coordinates, roundtrip = false, source = 'first', destination = 'last' }) {
  const pairs = parseCoordinatePairs(coordinates);
  const formatted = pairs.map((p) => `${p.lng},${p.lat}`).join(';');
  const cacheKey = `trip:${formatted}:${roundtrip}:${source}:${destination}`;
  const cached = getCached(cacheKey);
  if (cached) {
    trackExternalCall({
      providerKey: 'osrm_routing',
      serviceName: 'OSRM Road Routing',
      endpointCategory: 'optimize_trip',
      sourceModule: 'map_service',
      isCacheHit: true,
    });
    return cached;
  }

  const url = `${env.osrmBaseUrl}/trip/v1/driving/${formatted}`;
  const res = await executeTrackedRequest({
    providerKey: 'osrm_routing',
    serviceName: 'OSRM Road Routing',
    endpointCategory: 'optimize_trip',
    sourceModule: 'map_service',
    runner: () =>
      axios.get(url, {
        params: {
          overview: 'full',
          geometries: 'geojson',
          steps: 'true',
          roundtrip: roundtrip ? 'true' : 'false',
          source,
          destination,
        },
        headers: { 'User-Agent': env.mapUserAgent },
        timeout: 12000,
      }),
  });

  if (res.data?.code !== 'Ok' || !Array.isArray(res.data?.trips) || res.data.trips.length === 0) {
    throw new AppError(res.data?.message || 'OSRM trip optimization failed', 502);
  }

  const trip = res.data.trips[0];
  const waypoints = (res.data.waypoints || []).map((wp) => ({
    inputIndex: wp.waypoint_index,
    tripsIndex: wp.trips_index,
    name: wp.name || '',
    location: wp.location, // [lng, lat]
  }));

  const payload = {
    provider: env.routingProvider,
    distanceMeters: Number(trip.distance || 0),
    distanceKm: Number(((trip.distance || 0) / 1000).toFixed(2)),
    durationSeconds: Number(trip.duration || 0),
    durationMinutes: Math.max(1, Math.round((trip.duration || 0) / 60)),
    geometry: trip.geometry,
    legs: (trip.legs || []).map((leg) => ({
      distanceMeters: Number(leg.distance || 0),
      distanceKm: Number(((leg.distance || 0) / 1000).toFixed(2)),
      durationSeconds: Number(leg.duration || 0),
      durationMinutes: Math.max(1, Math.round((leg.duration || 0) / 60)),
      summary: leg.summary || '',
    })),
    waypoints,
  };
  setCached(cacheKey, payload, 5 * 60 * 1000);
  return payload;
}

async function geocodePlace({ q, limit = 6 }) {
  const query = (q || '').trim();
  if (query.length < 2) {
    throw new AppError('Search query q must be at least 2 characters', 400);
  }
  const safeLimit = Math.min(100, Math.max(1, Number(limit) || 50));
  const cacheKey = `geocode:${query.toLowerCase()}:${safeLimit}`;
  const cached = getCached(cacheKey);
  if (cached) return cached;

  const results = [];

  // Check strictly permitted curated MySQL destinations only (3 allowed locations).
  try {
    const like = `%${query}%`;
    const [rows] = await pool.query(
      `SELECT d.id, d.name, d.address, d.district, d.latitude, d.longitude,
              c.name AS city_name, s.name AS state_name, cat.name AS category_name
       FROM destinations d
       JOIN cities c ON c.id = d.city_id
       JOIN states s ON s.id = d.state_id
       JOIN destination_categories cat ON cat.id = d.category_id
       WHERE d.is_active = TRUE AND d.deleted_at IS NULL
         AND (d.name LIKE ? OR c.name LIKE ? OR s.name LIKE ? OR d.district LIKE ?)
       LIMIT ?`,
      [like, like, like, like, safeLimit],
    );
    for (const r of rows) {
      results.push({
        id: `db_${r.id}`,
        destinationId: String(r.id),
        name: r.name,
        displayName: `${r.name}, ${r.city_name}, ${r.state_name}`,
        city: r.city_name,
        state: r.state_name,
        district: r.district,
        category: r.category_name,
        latitude: Number(r.latitude),
        longitude: Number(r.longitude),
        source: 'mysql_curated',
      });
    }
  } catch (_) {}

  const payload = {
    provider: env.geocodingProvider,
    items: results.slice(0, safeLimit),
  };
  setCached(cacheKey, payload);
  return payload;
}

async function reverseGeocode({ lat, lng }) {
  const latitude = Number(lat);
  const longitude = Number(lng);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    throw new AppError('Valid lat and lng are required', 400);
  }
  const cacheKey = `rev2:${latitude.toFixed(3)},${longitude.toFixed(3)}`;
  const cached = getCached(cacheKey);
  if (cached) {
    trackExternalCall({
      providerKey: 'nominatim_geocoding',
      serviceName: 'Nominatim Geocoding',
      endpointCategory: 'reverse_geocode',
      sourceModule: 'map_service',
      isCacheHit: true,
    });
    return cached;
  }

  const cfg = await getProviderRuntimeConfig('nominatim_geocoding', {
    defaultTtlMs: CACHE_TTL_MS,
    defaultEndpoint: env.nominatimBaseUrl,
  });

  if (!cfg.isActive) {
    return {
      provider: env.geocodingProvider,
      latitude,
      longitude,
      displayName: 'Current Location',
      city: '',
      state: '',
      district: '',
      attribution: '© OpenStreetMap contributors',
      providerStatus: 'disabled',
    };
  }

  try {
    const res = await executeTrackedRequest({
      providerKey: 'nominatim_geocoding',
      serviceName: 'Nominatim Geocoding',
      endpointCategory: 'reverse_geocode',
      sourceModule: 'map_service',
      runner: () =>
        axios.get(`${cfg.endpointUrl.replace(/\/$/, '')}/reverse`, {
          params: {
            lat: latitude,
            lon: longitude,
            format: 'jsonv2',
            addressdetails: 1,
          },
          headers: { 'User-Agent': env.mapUserAgent },
          timeout: 8000,
        }),
    });

    const addr = res.data?.address || {};
    const city = sanitizeLocationName(
      addr.city || addr.town || addr.village || addr.suburb || '',
      '',
    );
    const state = sanitizeLocationName(addr.state || '', '');
    const payload = {
      provider: env.geocodingProvider,
      latitude,
      longitude,
      displayName: formatReverseAddress(addr, res.data?.display_name, 'Current Location'),
      city,
      state,
      district: sanitizeLocationName(addr.state_district || addr.county || '', ''),
      attribution: '© OpenStreetMap contributors',
    };
    setCached(cacheKey, payload, cfg.cacheTtlMs || CACHE_TTL_MS);
    return payload;
  } catch (_) {
    return {
      provider: env.geocodingProvider,
      latitude,
      longitude,
      displayName: 'Current Location',
      city: '',
      state: '',
      district: '',
      attribution: '© OpenStreetMap contributors',
      providerStatus: 'unavailable',
    };
  }
}

function overpassFilterForCategory(category) {
  const key = (category || 'all').toLowerCase().trim();
  switch (key) {
    case 'tourist_attractions':
    case 'tourist attractions':
      return ['nwr["tourism"~"attraction|viewpoint|museum|monument|theme_park|zoo|gallery"]'];
    case 'restaurants':
      return ['nwr["amenity"~"restaurant|cafe|fast_food|food_court"]'];
    case 'hotels':
      return ['nwr["tourism"~"hotel|guest_house|resort|hostel|motel"]'];
    case 'petrol_pumps':
    case 'petrol pumps':
      return ['nwr["amenity"="fuel"]'];
    case 'hospitals':
      return ['nwr["amenity"~"hospital|clinic"]'];
    case 'police_stations':
    case 'police stations':
      return ['nwr["amenity"="police"]'];
    case 'parking':
      return ['nwr["amenity"="parking"]'];
    case 'religious_places':
    case 'religious places':
      return ['nwr["amenity"="place_of_worship"]'];
    case 'historical_places':
    case 'historical places':
      return ['nwr["historic"]'];
    case 'nature_attractions':
    case 'nature attractions':
      return ['nwr["natural"~"peak|waterfall|beach|wood"]', 'nwr["leisure"~"park|nature_reserve"]'];
    default:
      return [
        'nwr["tourism"~"attraction|viewpoint|museum|hotel"]',
        'nwr["amenity"~"restaurant|fuel|hospital|police|parking|place_of_worship"]',
        'nwr["historic"]',
      ];
  }
}

function formatOsmAddress(tags = {}) {
  const parts = [
    tags['addr:housename'],
    tags['addr:street'],
    tags['addr:suburb'],
    tags['addr:city'] || tags['addr:town'] || tags['addr:village'],
    tags['addr:state'],
    tags['addr:postcode'],
  ].filter(Boolean);
  return parts.join(', ');
}

function normalizeOsmCategory(tags = {}) {
  if (tags.amenity === 'fuel') return 'Petrol pumps';
  if (tags.amenity === 'hospital' || tags.amenity === 'clinic') return 'Hospitals';
  if (tags.amenity === 'police') return 'Police stations';
  if (tags.amenity === 'parking') return 'Parking';
  if (tags.amenity === 'place_of_worship') return 'Religious places';
  if (tags.amenity === 'restaurant' || tags.amenity === 'cafe' || tags.amenity === 'fast_food') {
    return 'Restaurants';
  }
  if (tags.tourism === 'hotel' || tags.tourism === 'guest_house' || tags.tourism === 'resort') {
    return 'Hotels';
  }
  if (tags.historic) return 'Historical places';
  if (tags.natural || tags.leisure === 'nature_reserve' || tags.leisure === 'park') {
    return 'Nature attractions';
  }
  return 'Tourist attractions';
}

async function queryOverpass({ lat, lng, radiusMeters, filters }) {
  const bodyFilters = filters.map((f) => `${f}(around:${radiusMeters},${lat},${lng});`).join('\n');
  const query = `[out:json][timeout:12];\n(\n${bodyFilters}\n);\nout center 40;`;
  const res = await executeTrackedRequest({
    providerKey: 'overpass_poi',
    serviceName: 'OSM Overpass POI',
    endpointCategory: 'nearby_overpass',
    sourceModule: 'map_service',
    httpMethod: 'POST',
    runner: () =>
      axios.post(env.overpassBaseUrl, `data=${encodeURIComponent(query)}`, {
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'User-Agent': env.mapUserAgent,
        },
        timeout: 14000,
      }),
  });
  return Array.isArray(res.data?.elements) ? res.data.elements : [];
}

function deduplicatePlaces(items) {
  const unique = [];
  for (const item of items) {
    const exists = unique.some(
      (u) =>
        u.name.toLowerCase() === item.name.toLowerCase() &&
        haversineKm(u.latitude, u.longitude, item.latitude, item.longitude) < 0.15,
    );
    if (!exists) unique.push(item);
  }
  return unique;
}

async function getNearbyPlaces({ lat, lng, radiusKm = 10, category = 'all', limit = 25 }) {
  const latitude = Number(lat);
  const longitude = Number(lng);
  if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    throw new AppError('Valid lat and lng are required', 400);
  }
  const safeRadiusKm = Math.min(50, Math.max(1, Number(radiusKm) || 10));
  const safeLimit = Math.min(50, Math.max(1, Number(limit) || 25));
  const cacheKey = `nearby:${latitude.toFixed(2)},${longitude.toFixed(2)}:${safeRadiusKm}:${category}`;
  const cached = getCached(cacheKey);
  if (cached) return cached;

  const places = [];

  // 1. Curated MySQL destinations within radius
  try {
    const [rows] = await pool.query(
      `SELECT d.id, d.name, d.address, d.latitude, d.longitude, d.opening_hours,
              c.name AS city_name, s.name AS state_name, cat.name AS category_name,
              (6371 * ACOS(
                LEAST(1, COS(RADIANS(?)) * COS(RADIANS(d.latitude)) *
                COS(RADIANS(d.longitude) - RADIANS(?)) +
                SIN(RADIANS(?)) * SIN(RADIANS(d.latitude)))
              )) AS distance_km
       FROM destinations d
       JOIN cities c ON c.id = d.city_id
       JOIN states s ON s.id = d.state_id
       JOIN destination_categories cat ON cat.id = d.category_id
       WHERE d.is_active = TRUE AND d.deleted_at IS NULL
       HAVING distance_km <= ?
       ORDER BY distance_km ASC
       LIMIT 20`,
      [latitude, longitude, latitude, safeRadiusKm],
    );
    for (const r of rows) {
      places.push({
        id: `db_${r.id}`,
        destinationId: String(r.id),
        name: r.name,
        category: r.category_name,
        address: r.address || `${r.city_name}, ${r.state_name}`,
        latitude: Number(r.latitude),
        longitude: Number(r.longitude),
        distanceKm: Number(Number(r.distance_km).toFixed(2)),
        openingHours: r.opening_hours || null,
        rating: null,
        reviewsNote: 'Curated destination (OSM nearby comparison)',
        source: 'mysql_curated',
      });
    }
  } catch (_) {}

  // 2. OSM Overpass POIs (never invent ratings/reviews/hours)
  try {
    const elements = await queryOverpass({
      lat: latitude,
      lng: longitude,
      radiusMeters: Math.round(safeRadiusKm * 1000),
      filters: overpassFilterForCategory(category),
    });
    for (const el of elements) {
      const tags = el.tags || {};
      const name = tags.name || tags['name:en'];
      const pLat = el.lat ?? el.center?.lat;
      const pLng = el.lon ?? el.center?.lon;
      if (!name || !Number.isFinite(pLat) || !Number.isFinite(pLng)) continue;
      places.push({
        id: `osm_${el.type}_${el.id}`,
        destinationId: null,
        name,
        category: normalizeOsmCategory(tags),
        address: formatOsmAddress(tags),
        latitude: Number(pLat),
        longitude: Number(pLng),
        distanceKm: Number(haversineKm(latitude, longitude, pLat, pLng).toFixed(2)),
        openingHours: tags.opening_hours || null,
        rating: null,
        reviewsNote: 'Ratings & reviews unavailable (OSM data)',
        source: 'osm_overpass',
      });
    }
  } catch (err) {
    console.warn('[MapService] Overpass nearby warning:', err.message);
  }

  const deduped = deduplicatePlaces(places)
    .sort((a, b) => a.distanceKm - b.distanceKm)
    .slice(0, safeLimit);

  const payload = {
    provider: env.poiProvider,
    attribution: '© OpenStreetMap contributors',
    items: deduped,
  };
  setCached(cacheKey, payload);
  return payload;
}

async function getRestaurantsAlongRoute({ points, bufferKm = 5, limit = 30 }) {
  if (!Array.isArray(points) || points.length === 0) {
    throw new AppError('Route points array [{lat, lng}] is required', 400);
  }
  const normalizedPts = points
    .map((p) => ({ lat: Number(p.lat), lng: Number(p.lng) }))
    .filter((p) => Number.isFinite(p.lat) && Number.isFinite(p.lng));

  if (normalizedPts.length === 0) {
    throw new AppError('Valid route coordinates are required', 400);
  }

  const sampleCount = Math.min(5, normalizedPts.length);
  const sampled = [];
  for (let i = 0; i < sampleCount; i++) {
    const idx = Math.floor((i * (normalizedPts.length - 1)) / Math.max(1, sampleCount - 1));
    sampled.push(normalizedPts[idx]);
  }

  const cacheKey = `rest_route:${sampled.map((p) => `${p.lat.toFixed(2)},${p.lng.toFixed(2)}`).join('|')}:${bufferKm}`;
  const cached = getCached(cacheKey);
  if (cached) return cached;

  const safeBufferKm = Math.min(20, Math.max(1, Number(bufferKm) || 5));
  const safeLimit = Math.min(50, Math.max(1, Number(limit) || 30));
  const collected = [];

  for (const pt of sampled) {
    // Curated MySQL restaurants if available
    try {
      const [rows] = await pool.query(
        `SELECT id, name, address, latitude, longitude, photo_url, opening_hours_text,
                is_vegetarian, is_highway_dhaba,
                (6371 * ACOS(
                  LEAST(1, COS(RADIANS(?)) * COS(RADIANS(latitude)) *
                  COS(RADIANS(longitude) - RADIANS(?)) +
                  SIN(RADIANS(?)) * SIN(RADIANS(latitude)))
                )) AS distance_km
         FROM restaurants
         HAVING distance_km <= ?
         ORDER BY distance_km ASC
         LIMIT 10`,
        [pt.lat, pt.lng, pt.lat, safeBufferKm],
      );
      for (const r of rows) {
        collected.push({
          id: `db_rest_${r.id}`,
          name: r.name,
          category: r.is_highway_dhaba ? 'Highway Dhaba' : 'Restaurant',
          address: r.address || '',
          latitude: Number(r.latitude),
          longitude: Number(r.longitude),
          photoUrl: r.photo_url || null,
          openingHours: r.opening_hours_text || null,
          rating: null,
          reviewsNote: 'Ratings & reviews unavailable (OSM/local data)',
          source: 'mysql_restaurants',
        });
      }
    } catch (_) {}

    // OSM Overpass query
    try {
      const elements = await queryOverpass({
        lat: pt.lat,
        lng: pt.lng,
        radiusMeters: Math.round(safeBufferKm * 1000),
        filters: ['nwr["amenity"~"restaurant|cafe|fast_food|food_court"]'],
      });
      for (const el of elements) {
        const tags = el.tags || {};
        const name = tags.name || tags['name:en'];
        const pLat = el.lat ?? el.center?.lat;
        const pLng = el.lon ?? el.center?.lon;
        if (!name || !Number.isFinite(pLat) || !Number.isFinite(pLng)) continue;
        collected.push({
          id: `osm_${el.type}_${el.id}`,
          name,
          category: tags.cuisine ? `${tags.amenity || 'Restaurant'} (${tags.cuisine})` : (tags.amenity || 'Restaurant'),
          address: formatOsmAddress(tags),
          latitude: Number(pLat),
          longitude: Number(pLng),
          photoUrl: null,
          openingHours: tags.opening_hours || null,
          rating: null,
          reviewsNote: 'Ratings & reviews unavailable (OSM data)',
          source: 'osm_overpass',
        });
      }
    } catch (err) {
      console.warn('[MapService] Overpass restaurants warning:', err.message);
    }
  }

  const withDistance = deduplicatePlaces(collected).map((r) => {
    let minDist = Infinity;
    for (const pt of normalizedPts) {
      const d = haversineKm(pt.lat, pt.lng, r.latitude, r.longitude);
      if (d < minDist) minDist = d;
    }
    return {
      ...r,
      distanceFromRouteKm: Number(minDist.toFixed(2)),
    };
  });

  const sorted = withDistance
    .filter((r) => r.distanceFromRouteKm <= safeBufferKm + 1)
    .sort((a, b) => a.distanceFromRouteKm - b.distanceFromRouteKm)
    .slice(0, safeLimit);

  const payload = {
    provider: env.poiProvider,
    attribution: '© OpenStreetMap contributors',
    items: sorted,
  };
  setCached(cacheKey, payload);
  return payload;
}

module.exports = {
  getMapConfig,
  calculateRoute,
  optimizeTrip,
  geocodePlace,
  reverseGeocode,
  getNearbyPlaces,
  getRestaurantsAlongRoute,
};
