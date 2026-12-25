const axios = require('axios');
const env = require('../config/environment');
const { pool } = require('../config/database');
const {
  ALLOWED_DESTINATION_SQL_IN,
  resolvePermittedStopDestination,
} = require('../config/allowedDestinations');
const { AppError } = require('../utils/apiResponse');
const {
  sanitizeLocationName,
  shortLocationLabel,
  sanitizeTripTitle,
} = require('../utils/locationFormatter');
const hotelService = require('./hotelService');
const restaurantService = require('./restaurantService');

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

function normalizeTripStatus(rawStatus, fallback = 'upcoming') {
  const s = String(rawStatus || '').trim().toLowerCase();
  if (s === 'planned' || s === 'upcoming') return 'upcoming';
  if (['active', 'paused', 'completed', 'cancelled'].includes(s)) return s;
  return fallback;
}

function serializeRoutePolyline(raw) {
  if (!raw) return null;
  if (typeof raw === 'string') return raw.slice(0, 60000);
  try {
    return JSON.stringify(raw).slice(0, 60000);
  } catch (_) {
    return null;
  }
}

function parseRoutePolyline(raw) {
  if (!raw) return [];
  if (Array.isArray(raw)) return raw;
  try {
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch (_) {
    return [];
  }
}

function travelModeMultiplier(mode) {
  switch (String(mode || 'car').toLowerCase()) {
    case 'bike':
      return 1.15;
    case 'public_transport':
      return 1.35;
    default:
      return 1.0;
  }
}

async function computeRouteLegs({ startLat, startLng, stops, travelMode = 'car' }) {
  const mult = travelModeMultiplier(travelMode);
  const points = [
    { lat: Number(startLat), lng: Number(startLng) },
    ...stops.map((s) => ({ lat: Number(s.latitude), lng: Number(s.longitude) })),
  ];

  // Try OSRM driving route first
  try {
    const coordStr = points.map((p) => `${p.lng},${p.lat}`).join(';');
    const res = await axios.get(`${env.osrmBaseUrl}/route/v1/driving/${coordStr}`, {
      params: { overview: 'false', steps: 'false' },
      headers: { 'User-Agent': env.mapUserAgent },
      timeout: 7000,
    });
    const route = res.data?.routes?.[0];
    if (route && Array.isArray(route.legs) && route.legs.length === stops.length) {
      return {
        isOsrmVerified: true,
        legs: route.legs.map((l) => ({
          distanceKm: Number(((l.distance || 0) / 1000).toFixed(1)),
          durationMin: Math.max(5, Math.round(((l.duration || 0) / 60) * mult)),
        })),
      };
    }
  } catch (_) {
    // Fallback cleanly to road-factor estimate when OSRM is unreachable
  }

  const speedKmh = travelMode === 'bike' ? 45 : (travelMode === 'public_transport' ? 40 : 55);
  const legs = [];
  for (let i = 0; i < stops.length; i += 1) {
    const prev = points[i];
    const curr = points[i + 1];
    const roadEstKm = Number((haversineKm(prev.lat, prev.lng, curr.lat, curr.lng) * 1.24).toFixed(1));
    const durMin = Math.max(10, Math.round((roadEstKm / speedKmh) * 60));
    legs.push({ distanceKm: roadEstKm, durationMin: durMin });
  }
  return { isOsrmVerified: false, legs };
}

async function resolveValidDestinationId(conn, rawId, stopName = '') {
  return resolvePermittedStopDestination(conn, {
    destinationId: rawId,
    name: stopName,
  });
}

async function resolveDestinationRecord(conn, rawId, stopName = '') {
  const id = await resolveValidDestinationId(conn, rawId, stopName);
  const [rows] = await conn.query(
    'SELECT id, name FROM destinations WHERE id = ? LIMIT 1',
    [id],
  );
  return {
    id,
    name: rows[0]?.name || (stopName ? String(stopName).trim() : ''),
  };
}

async function getPreferences({ userId = null, deviceKey = 'default_guest' }) {
  const [rows] = await pool.query(
    userId
      ? 'SELECT * FROM user_trip_preferences WHERE user_id = ? LIMIT 1'
      : 'SELECT * FROM user_trip_preferences WHERE device_key = ? LIMIT 1',
    [userId || deviceKey],
  );
  if (rows.length === 0) {
    return {
      travelMode: 'car',
      startDate: null,
      returnDate: null,
      travellersCount: 2,
      roomsCount: 1,
      hotelRequired: false,
      restaurantsRequired: false,
      hotelBudgetPerNightInr: 4000,
      foodBudgetPerPersonInr: 400,
      preferredHotelCategory: 'all',
      preferredFoodType: 'all',
    };
  }
  const p = rows[0];
  return {
    travelMode: p.travel_mode || 'car',
    startDate: p.start_date ? p.start_date.toISOString().slice(0, 10) : null,
    returnDate: p.return_date ? p.return_date.toISOString().slice(0, 10) : null,
    travellersCount: Number(p.travellers_count || 2),
    roomsCount: Number(p.rooms_count || 1),
    hotelRequired: Boolean(p.hotel_required),
    restaurantsRequired: Boolean(p.restaurant_suggestions_required),
    hotelBudgetPerNightInr:
      p.hotel_budget_per_night_inr != null ? Number(p.hotel_budget_per_night_inr) : null,
    foodBudgetPerPersonInr:
      p.food_budget_per_person_inr != null ? Number(p.food_budget_per_person_inr) : null,
    preferredHotelCategory: p.preferred_hotel_category || 'all',
    preferredFoodType: p.preferred_food_type || 'all',
  };
}

async function savePreferences({
  userId = null,
  deviceKey = 'default_guest',
  travelMode = 'car',
  startDate = null,
  returnDate = null,
  travellersCount = 2,
  roomsCount = 1,
  hotelRequired = false,
  restaurantsRequired = false,
  hotelBudgetPerNightInr = null,
  foodBudgetPerPersonInr = null,
  preferredHotelCategory = 'all',
  preferredFoodType = 'all',
}) {
  const validMode = ['car', 'bike', 'public_transport'].includes(travelMode)
    ? travelMode
    : 'car';

  if (userId) {
    await pool.query(
      `INSERT INTO user_trip_preferences
        (user_id, travel_mode, start_date, return_date, travellers_count, rooms_count,
         hotel_required, restaurant_suggestions_required, hotel_budget_per_night_inr,
         food_budget_per_person_inr, preferred_hotel_category, preferred_food_type)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE
         travel_mode = VALUES(travel_mode),
         start_date = VALUES(start_date),
         return_date = VALUES(return_date),
         travellers_count = VALUES(travellers_count),
         rooms_count = VALUES(rooms_count),
         hotel_required = VALUES(hotel_required),
         restaurant_suggestions_required = VALUES(restaurant_suggestions_required),
         hotel_budget_per_night_inr = VALUES(hotel_budget_per_night_inr),
         food_budget_per_person_inr = VALUES(food_budget_per_person_inr),
         preferred_hotel_category = VALUES(preferred_hotel_category),
         preferred_food_type = VALUES(preferred_food_type)`,
      [
        userId,
        validMode,
        startDate || null,
        returnDate || null,
        Math.max(1, Number(travellersCount || 1)),
        Math.max(1, Number(roomsCount || 1)),
        hotelRequired ? 1 : 0,
        restaurantsRequired ? 1 : 0,
        hotelBudgetPerNightInr != null ? Number(hotelBudgetPerNightInr) : null,
        foodBudgetPerPersonInr != null ? Number(foodBudgetPerPersonInr) : null,
        preferredHotelCategory || 'all',
        preferredFoodType || 'all',
      ],
    );
  } else {
    await pool.query(
      `INSERT INTO user_trip_preferences
        (device_key, travel_mode, start_date, return_date, travellers_count, rooms_count,
         hotel_required, restaurant_suggestions_required, hotel_budget_per_night_inr,
         food_budget_per_person_inr, preferred_hotel_category, preferred_food_type)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE
         travel_mode = VALUES(travel_mode),
         start_date = VALUES(start_date),
         return_date = VALUES(return_date),
         travellers_count = VALUES(travellers_count),
         rooms_count = VALUES(rooms_count),
         hotel_required = VALUES(hotel_required),
         restaurant_suggestions_required = VALUES(restaurant_suggestions_required),
         hotel_budget_per_night_inr = VALUES(hotel_budget_per_night_inr),
         food_budget_per_person_inr = VALUES(food_budget_per_person_inr),
         preferred_hotel_category = VALUES(preferred_hotel_category),
         preferred_food_type = VALUES(preferred_food_type)`,
      [
        deviceKey || 'default_guest',
        validMode,
        startDate || null,
        returnDate || null,
        Math.max(1, Number(travellersCount || 1)),
        Math.max(1, Number(roomsCount || 1)),
        hotelRequired ? 1 : 0,
        restaurantsRequired ? 1 : 0,
        hotelBudgetPerNightInr != null ? Number(hotelBudgetPerNightInr) : null,
        foodBudgetPerPersonInr != null ? Number(foodBudgetPerPersonInr) : null,
        preferredHotelCategory || 'all',
        preferredFoodType || 'all',
      ],
    );
  }

  return getPreferences({ userId, deviceKey });
}

/**
 * Builds a complete smart day-wise itinerary preserving user stop order.
 * Only fetches/attaches hotels & restaurants when explicitly requested by user preferences.
 */
async function planSmartItinerary(payload = {}, authContext = {}) {
  const {
    startName = 'Starting Location',
    startLat,
    startLng,
    stops = [],
    startDate = null,
    returnDate = null,
    travellersCount = 2,
    roomsCount = 1,
    travelMode = 'car',
    isMultiDay = true,
    hotelRequired = false,
    restaurantsRequired = false,
    hotelBudgetPerNightInr = null,
    foodBudgetPerPersonInr = null,
    preferredHotelCategory = 'all',
    preferredFoodType = 'all',
  } = payload;

  if (startLat == null || startLng == null || !Array.isArray(stops) || stops.length === 0) {
    throw new AppError('startLat, startLng and at least 1 published destination stop are required.', 400);
  }
  if (stops.length > 25) {
    throw new AppError('A single trip can contain at most 25 stops.', 400);
  }
  for (const s of stops) {
    await resolvePermittedStopDestination(pool, s);
  }

  const { isOsrmVerified, legs } = await computeRouteLegs({
    startLat,
    startLng,
    stops,
    travelMode,
  });

  // Compute target trip days from date range or distance
  let requestedDays = 1;
  if (isMultiDay) {
    if (startDate && returnDate) {
      const diffMs = Date.parse(returnDate) - Date.parse(startDate);
      if (Number.isFinite(diffMs) && diffMs >= 0) {
        requestedDays = Math.min(14, Math.max(1, Math.round(diffMs / 86400000) + 1));
      }
    }
    if (requestedDays === 1 && stops.length > 1) {
      requestedDays = Math.min(stops.length, Math.max(1, stops.length));
    }
  }

  // Group stops across days smoothly
  const totalStops = stops.length;
  const days = [];
  const dailyBudgetMins = 330; // ~5.5h driving cap per day before suggesting overnight stay

  if (!isMultiDay || requestedDays <= 1) {
    let dayDist = 0;
    let dayDur = 0;
    for (const l of legs) {
      dayDist += l.distanceKm;
      dayDur += l.durationMin;
    }
    days.push({
      dayNo: 1,
      fromName: startName,
      stopsIndices: stops.map((_, idx) => idx),
      distanceKm: Number(dayDist.toFixed(1)),
      durationMin: dayDur,
    });
  } else {
    // Spread stops into Day 1..N while keeping sequence intact
    let curDay = 1;
    let curDist = 0;
    let curDur = 0;
    let curIndices = [];
    let dayOrigin = startName;

    for (let i = 0; i < totalStops; i += 1) {
      const leg = legs[i];
      const shouldSplit =
        curIndices.length > 0 &&
        (curDur + leg.durationMin > dailyBudgetMins ||
          (stops.length >= requestedDays && curDay < requestedDays));

      if (shouldSplit) {
        const lastIdx = curIndices[curIndices.length - 1];
        days.push({
          dayNo: curDay,
          fromName: dayOrigin,
          stopsIndices: curIndices,
          distanceKm: Number(curDist.toFixed(1)),
          durationMin: curDur,
        });
        curDay += 1;
        dayOrigin = stops[lastIdx].name;
        curDist = 0;
        curDur = 0;
        curIndices = [];
      }
      curDist += leg.distanceKm;
      curDur += leg.durationMin;
      curIndices.push(i);
    }
    if (curIndices.length > 0) {
      days.push({
        dayNo: curDay,
        fromName: dayOrigin,
        stopsIndices: curIndices,
        distanceKm: Number(curDist.toFixed(1)),
        durationMin: curDur,
      });
    }
  }

  // Load active destinations once to match nearby recommended attractions per day
  const [destRows] = await pool.query(
    'SELECT id, name, district, category_id, latitude, longitude FROM destinations WHERE is_active = 1',
  );

  const enrichedDays = [];
  for (let dIdx = 0; dIdx < days.length; dIdx += 1) {
    const d = days[dIdx];
    const lastStopIdx = d.stopsIndices[d.stopsIndices.length - 1];
    const endStop = stops[lastStopIdx];
    const dayStops = d.stopsIndices.map((idx) => stops[idx]);
    const hasOvernight = dIdx < days.length - 1 || (isMultiDay && hotelRequired);

    // Suggested route breaks based on driving duration
    const breaks = [];
    if (d.distanceKm >= 90 || d.durationMin >= 110) {
      breaks.push({
        title: 'Midway Fuel & Refreshment Break',
        afterMinutes: Math.round(d.durationMin * 0.45),
        note: `Take a 20 min rest & hydration stop (~${Math.round(d.distanceKm * 0.45)} km along route).`,
      });
    }
    if (d.distanceKm >= 220 || d.durationMin >= 240) {
      breaks.push({
        title: 'Afternoon Stretch & Check-in Prep',
        afterMinutes: Math.round(d.durationMin * 0.78),
        note: 'Inspect upcoming weather & fuel level before final approach.',
      });
    }

    // Nearby attractions near endStop
    const nearbyAttractions = destRows
      .filter((attr) => Number(attr.id) !== Number(endStop.destinationId))
      .map((attr) => ({
        id: attr.id,
        name: attr.name,
        district: attr.district || '',
        latitude: Number(attr.latitude),
        longitude: Number(attr.longitude),
        distanceKm: Number(
          haversineKm(endStop.latitude, endStop.longitude, attr.latitude, attr.longitude).toFixed(1),
        ),
      }))
      .filter((attr) => attr.distanceKm <= 35)
      .sort((a, b) => a.distanceKm - b.distanceKm)
      .slice(0, 3);

    // Optional Hotels & Restaurants strictly when enabled by user preferences
    let suggestedHotels = [];
    if (hotelRequired) {
      suggestedHotels = await hotelService.listHotels(
        {
          lat: endStop.latitude,
          lon: endStop.longitude,
          radiusKm: 35,
          maxBudget: hotelBudgetPerNightInr,
          category: preferredHotelCategory,
        },
        authContext,
      );
      suggestedHotels = suggestedHotels.slice(0, 4);
    }

    let suggestedRestaurants = [];
    if (restaurantsRequired) {
      const wpStr = dayStops.map((s) => `${s.latitude},${s.longitude}`).join(';');
      suggestedRestaurants = await restaurantService.listRestaurants(
        {
          waypoints: wpStr,
          lat: endStop.latitude,
          lon: endStop.longitude,
          radiusKm: 25,
          maxBudget: foodBudgetPerPersonInr,
          category: preferredFoodType !== 'all' ? preferredFoodType : undefined,
        },
        authContext,
      );
      suggestedRestaurants = suggestedRestaurants.slice(0, 4);
    }

    enrichedDays.push({
      dayNo: d.dayNo,
      title: `Day ${d.dayNo}: ${d.fromName} → ${endStop.name}`,
      fromName: d.fromName,
      toName: endStop.name,
      stopNames: dayStops.map((s) => s.name),
      distanceKm: d.distanceKm,
      estimatedDurationMin: d.durationMin,
      overnightStop: hasOvernight
        ? {
            name: endStop.name,
            latitude: Number(endStop.latitude),
            longitude: Number(endStop.longitude),
          }
        : null,
      recommendedBreaks: breaks,
      recommendedPlaces: nearbyAttractions,
      suggestedHotels,
      suggestedRestaurants,
    });
  }

  const totalDistanceKm = Number(
    legs.reduce((sum, l) => sum + l.distanceKm, 0).toFixed(1),
  );
  const totalDurationMin = legs.reduce((sum, l) => sum + l.durationMin, 0);

  return {
    isOsrmVerified,
    travelMode,
    startDate,
    returnDate,
    travellersCount: Number(travellersCount || 1),
    roomsCount: Number(roomsCount || 1),
    totalDays: enrichedDays.length,
    totalDistanceKm,
    totalDurationMin,
    hotelRequired: Boolean(hotelRequired),
    restaurantsRequired: Boolean(restaurantsRequired),
    days: enrichedDays,
  };
}

async function createTrip({
  userId = null,
  title,
  startName,
  startLat,
  startLng,
  routeMode = 'manual',
  status = 'active',
  plannedDistanceKm = 0,
  estimatedDurationMin = 0,
  routePolyline = null,
  startDate = null,
  returnDate = null,
  travellersCount = 1,
  travelMode = 'car',
  isMultiDay = false,
  hotelRequired = false,
  restaurantsRequired = false,
  stops = [],
  itineraryDays = [],
}) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const validStatus = normalizeTripStatus(status, 'upcoming');
    const isStartedActive = validStatus === 'active';
    const validRouteMode = ['shortest', 'fastest', 'manual'].includes(routeMode)
      ? routeMode
      : 'manual';
    const validMode = ['car', 'bike', 'public_transport'].includes(travelMode)
      ? travelMode
      : 'car';

    if (!Array.isArray(stops) || stops.length === 0) {
      throw new AppError('Select at least 1 published destination for your trip.', 400);
    }
    if (stops.length > 25) {
      throw new AppError('A single trip can contain at most 25 stops.', 400);
    }

    // Ensure at most one active trip per user when explicitly starting a new active trip.
    if (isStartedActive) {
      await conn.query(
        `UPDATE trips
         SET status = 'paused'
         WHERE user_id = ? AND status = 'active' AND deleted_at IS NULL`,
        [userId],
      );
    }

    const nonReplacedStops = stops.filter((s) => s.status !== 'replaced');
    const orderedStops = [...(nonReplacedStops.length > 0 ? nonReplacedStops : stops)].sort(
      (a, b) => Number(a.seq ?? 0) - Number(b.seq ?? 0),
    );
    const lastStop = orderedStops[orderedStops.length - 1];
    const finalDestRecord = await resolveDestinationRecord(
      conn,
      lastStop.destinationId,
      lastStop.name,
    );
    const finalDestId = finalDestRecord.id;

    const cleanStartName = sanitizeLocationName(startName, 'Current Location');
    const fallbackTitle = finalDestRecord.name
      ? `${shortLocationLabel(cleanStartName)} to ${finalDestRecord.name}`
      : 'Planned Trip';
    const cleanTitle = sanitizeTripTitle(title || fallbackTitle, cleanStartName);

    const [tripResult] = await conn.query(
      `INSERT INTO trips
        (user_id, title, start_name, start_lat, start_lng, final_destination_id,
         route_mode, status, planned_distance_km, actual_distance_km,
         estimated_duration_min, route_polyline, start_at,
         start_date, return_date, travellers_count, travel_mode,
         is_multi_day, hotel_required, restaurants_required)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, CASE WHEN ? THEN NOW() ELSE NULL END, ?, ?, ?, ?, ?, ?, ?)`,
      [
        userId,
        cleanTitle,
        cleanStartName,
        Number(startLat),
        Number(startLng),
        finalDestId,
        validRouteMode,
        validStatus,
        Number(plannedDistanceKm || 0),
        Math.max(0, Math.round(Number(estimatedDurationMin || 0))),
        serializeRoutePolyline(routePolyline),
        isStartedActive ? 1 : 0,
        startDate || null,
        returnDate || null,
        Math.max(1, Number(travellersCount || 1)),
        validMode,
        isMultiDay ? 1 : 0,
        hotelRequired ? 1 : 0,
        restaurantsRequired ? 1 : 0,
      ],
    );

    const tripId = tripResult.insertId;

    for (let i = 0; i < stops.length; i += 1) {
      const stop = stops[i];
      const destRecord = await resolveDestinationRecord(
        conn,
        stop.destinationId,
        stop.name,
      );
      const dbDestId = destRecord.id;
      const stopName = destRecord.name || (stop.name ? String(stop.name).trim() : `Stop ${i + 1}`);
      const stopStatus = ['upcoming', 'completed', 'skipped', 'replaced'].includes(stop.status)
        ? stop.status
        : 'upcoming';

      await conn.query(
        `INSERT INTO trip_stops
          (trip_id, destination_id, custom_name, custom_lat, custom_lng,
           seq, day_no, status, distance_from_prev_km, eta_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        [
          tripId,
          dbDestId,
          String(stopName).slice(0, 180),
          stop.latitude != null ? Number(stop.latitude) : null,
          stop.longitude != null ? Number(stop.longitude) : null,
          Number(stop.seq ?? i + 1),
          Number(stop.dayNo ?? 1),
          stopStatus,
          Number(stop.distanceFromPrevKm || 0),
          stop.etaIso ? new Date(stop.etaIso) : null,
        ],
      );
    }

    if (Array.isArray(itineraryDays)) {
      for (const day of itineraryDays) {
        await conn.query(
          `INSERT INTO trip_itineraries
            (trip_id, day_no, title, summary, from_name, to_name, distance_km,
             estimated_duration_min, overnight_stop_name, overnight_lat, overnight_lng,
             recommended_breaks_json, recommended_places_json)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            tripId,
            Number(day.dayNo || 1),
            String(day.title || `Day ${day.dayNo || 1}`).slice(0, 180),
            day.summary || null,
            sanitizeLocationName(day.fromName || cleanStartName, 'Current Location').slice(0, 180),
            sanitizeLocationName(day.toName || 'Stop', 'Destination').slice(0, 180),
            Number(day.distanceKm || 0),
            Math.max(0, Math.round(Number(day.estimatedDurationMin || 0))),
            day.overnightStop?.name || null,
            day.overnightStop?.latitude || null,
            day.overnightStop?.longitude || null,
            JSON.stringify(day.recommendedBreaks || []),
            JSON.stringify(day.recommendedPlaces || []),
          ],
        );
      }
    }

    await conn.commit();
    return getTripById(tripId);
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

async function getTripById(tripId, ownerUserId = null) {
  const [trips] = await pool.query(
    `SELECT t.id, t.user_id, t.title, t.start_name, t.start_lat, t.start_lng,
            t.final_destination_id,
            fd.name AS final_dest_name,
            COALESCE(fc.name, fd.district, '') AS final_dest_city,
            t.route_mode, t.status,
            t.planned_distance_km, t.actual_distance_km, t.estimated_duration_min, t.route_polyline,
            t.start_date, t.return_date, t.travellers_count, t.travel_mode, t.is_multi_day,
            t.hotel_required, t.restaurants_required, t.start_at, t.completed_at, t.created_at, t.updated_at
     FROM trips t
     LEFT JOIN destinations fd ON fd.id = t.final_destination_id
     LEFT JOIN cities fc ON fc.id = fd.city_id
     WHERE t.id = ? AND t.deleted_at IS NULL
     LIMIT 1`,
    [tripId],
  );
  if (trips.length === 0) return null;

  const trip = trips[0];
  if (ownerUserId != null && Number(trip.user_id) !== Number(ownerUserId)) {
    throw new AppError('Access denied: you do not own this trip', 403);
  }
  const [stops] = await pool.query(
    `SELECT ts.id, ts.destination_id, ts.custom_name, ts.custom_lat, ts.custom_lng,
            ts.seq, ts.day_no, ts.status, ts.distance_from_prev_km, ts.eta_at, ts.arrived_at,
            d.name AS dest_name, d.latitude AS dest_lat, d.longitude AS dest_lng,
            COALESCE(c.name, d.district, '') AS city
     FROM trip_stops ts
     LEFT JOIN destinations d ON d.id = ts.destination_id
     LEFT JOIN cities c ON c.id = d.city_id
     WHERE ts.trip_id = ?
     ORDER BY ts.seq ASC`,
    [tripId],
  );

  const [itineraries] = await pool.query(
    'SELECT * FROM trip_itineraries WHERE trip_id = ? ORDER BY day_no ASC',
    [tripId],
  );

  const formattedStops = stops.map((s) => ({
    id: s.id,
    destinationId: s.destination_id,
    // Prefer authoritative destination record name from destinations table;
    // gracefully fall back to saved custom_name if record is unavailable.
    name: s.dest_name || s.custom_name || 'Destination unavailable',
    latitude: Number(s.custom_lat ?? s.dest_lat ?? 0),
    longitude: Number(s.custom_lng ?? s.dest_lng ?? 0),
    city: s.city || '',
    seq: s.seq,
    dayNo: s.day_no || 1,
    status: s.status,
    distanceFromPrevKm: Number(s.distance_from_prev_km),
    etaAt: s.eta_at,
    arrivedAt: s.arrived_at,
  }));

  const visibleStops = formattedStops.filter((s) => s.status !== 'replaced');
  const lastStop = visibleStops.length > 0 ? visibleStops[visibleStops.length - 1] : null;
  const finalDestinationId = lastStop?.destinationId ?? trip.final_destination_id ?? null;
  const finalDestinationName = lastStop?.name || trip.final_dest_name || null;
  const finalDestinationCity = lastStop?.city || trip.final_dest_city || '';

  const cleanStartName = sanitizeLocationName(trip.start_name, 'Current Location');
  const fallbackTitle = finalDestinationName
    ? `${shortLocationLabel(cleanStartName)} to ${finalDestinationName}`
    : 'Planned Trip';
  return {
    id: trip.id,
    userId: trip.user_id,
    title: sanitizeTripTitle(trip.title || fallbackTitle, cleanStartName),
    startName: cleanStartName,
    startLat: Number(trip.start_lat),
    startLng: Number(trip.start_lng),
    finalDestinationId,
    finalDestinationName,
    finalDestinationCity,
    routeMode: trip.route_mode,
    status: trip.status,
    plannedDistanceKm: Number(trip.planned_distance_km),
    actualDistanceKm: Number(trip.actual_distance_km),
    estimatedDurationMin: Number(trip.estimated_duration_min),
    routePolyline: parseRoutePolyline(trip.route_polyline),
    startDate: trip.start_date,
    returnDate: trip.return_date,
    travellersCount: Number(trip.travellers_count || 1),
    travelMode: trip.travel_mode || 'car',
    isMultiDay: Boolean(trip.is_multi_day),
    hotelRequired: Boolean(trip.hotel_required),
    restaurantsRequired: Boolean(trip.restaurants_required),
    startAt: trip.start_at,
    completedAt: trip.completed_at,
    createdAt: trip.created_at,
    updatedAt: trip.updated_at,
    stops: formattedStops,
    itineraryDays: itineraries.map((it) => ({
      dayNo: it.day_no,
      title: sanitizeTripTitle(it.title, cleanStartName),
      summary: it.summary,
      fromName: sanitizeLocationName(it.from_name, cleanStartName),
      toName: sanitizeLocationName(it.to_name, 'Destination'),
      distanceKm: Number(it.distance_km),
      estimatedDurationMin: Number(it.estimated_duration_min),
      overnightStop: it.overnight_stop_name
        ? {
            name: it.overnight_stop_name,
            latitude: Number(it.overnight_lat),
            longitude: Number(it.overnight_lng),
          }
        : null,
    })),
  };
}

async function getActiveTrip(ownerUserId) {
  if (!ownerUserId) {
    throw new AppError('Authentication required to view active trip', 401);
  }
  const [rows] = await pool.query(
    `SELECT id
     FROM trips
     WHERE user_id = ?
       AND deleted_at IS NULL
       AND status IN ('active', 'paused')
     ORDER BY
       CASE WHEN status = 'active' THEN 0 ELSE 1 END,
       COALESCE(start_at, updated_at, created_at) DESC,
       id DESC
     LIMIT 1`,
    [Number(ownerUserId)],
  );
  if (rows.length === 0) return null;
  return getTripById(rows[0].id, Number(ownerUserId));
}

async function listTrips({ userId, limit = 25 }) {
  if (!userId) {
    throw new AppError('Authentication required to view personal trips', 401);
  }
  const safeLimit = Math.min(Math.max(Number(limit) || 25, 1), 100);
  const [rows] = await pool.query(
    `SELECT id FROM trips WHERE deleted_at IS NULL AND user_id = ? ORDER BY created_at DESC LIMIT ?`,
    [Number(userId), safeLimit],
  );

  const items = await Promise.all(rows.map((r) => getTripById(r.id, Number(userId))));
  return items.filter(Boolean);
}

async function updateTripStatus(
  tripId,
  { status, actualDistanceKm, routePolyline, stops = [] },
  ownerUserId,
) {
  if (!ownerUserId) {
    throw new AppError('Authentication required', 401);
  }
  const existing = await getTripById(tripId, ownerUserId);
  if (!existing) return null;

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();

    const validStatus = normalizeTripStatus(status, existing.status || 'upcoming');
    const isActivating = validStatus === 'active';
    const isCompleted = validStatus === 'completed';

    // Keep at most one active trip per user by safely pausing any other active trip.
    if (isActivating) {
      await conn.query(
        `UPDATE trips
         SET status = 'paused'
         WHERE user_id = ? AND status = 'active' AND id != ? AND deleted_at IS NULL`,
        [Number(ownerUserId), Number(tripId)],
      );
    }

    await conn.query(
      `UPDATE trips
       SET status = ?,
           actual_distance_km = COALESCE(?, actual_distance_km),
           route_polyline = COALESCE(?, route_polyline),
           start_at = CASE WHEN ? THEN COALESCE(start_at, NOW()) ELSE start_at END,
           completed_at = CASE WHEN ? THEN COALESCE(completed_at, NOW()) ELSE completed_at END
       WHERE id = ? AND user_id = ? AND deleted_at IS NULL`,
      [
        validStatus,
        actualDistanceKm != null ? Number(actualDistanceKm) : null,
        routePolyline != null ? serializeRoutePolyline(routePolyline) : null,
        isActivating ? 1 : 0,
        isCompleted ? 1 : 0,
        tripId,
        Number(ownerUserId),
      ],
    );

    if (Array.isArray(stops) && stops.length > 0) {
      for (const s of stops) {
        if (!s.seq && !s.id) continue;
        const stopStatus = ['upcoming', 'completed', 'skipped', 'replaced'].includes(s.status)
          ? s.status
          : 'upcoming';
        const isReached = stopStatus === 'completed';
        if (s.id) {
          await conn.query(
            `UPDATE trip_stops
             SET status = ?,
                 arrived_at = CASE WHEN ? THEN COALESCE(arrived_at, NOW()) ELSE arrived_at END
             WHERE id = ? AND trip_id = ?`,
            [stopStatus, isReached, s.id, tripId],
          );
        } else {
          await conn.query(
            `UPDATE trip_stops
             SET status = ?,
                 arrived_at = CASE WHEN ? THEN COALESCE(arrived_at, NOW()) ELSE arrived_at END
             WHERE trip_id = ? AND seq = ?`,
            [stopStatus, isReached, tripId, Number(s.seq)],
          );
        }
      }
    }

    await conn.commit();
    return getTripById(tripId, ownerUserId);
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

async function deleteTrip(tripId, ownerUserId) {
  if (!ownerUserId) {
    throw new AppError('Authentication required', 401);
  }
  const existing = await getTripById(tripId, ownerUserId);
  if (!existing) return null;
  await pool.query(
    'UPDATE trips SET deleted_at = NOW() WHERE id = ? AND user_id = ? AND deleted_at IS NULL',
    [Number(tripId), Number(ownerUserId)],
  );
  return { deleted: true, tripId: Number(tripId) };
}

module.exports = {
  createTrip,
  getTripById,
  getActiveTrip,
  listTrips,
  updateTripStatus,
  deleteTrip,
  getPreferences,
  savePreferences,
  planSmartItinerary,
};
