const axios = require('axios');
const env = require('../config/environment');
const {
  executeTrackedRequest,
  trackExternalCall,
  getProviderRuntimeConfig,
} = require('./apiUsageTrackingService');
const { sanitizeLocationName } = require('../utils/locationFormatter');
const { AppError } = require('../utils/apiResponse');

const STATION_CACHE_TTL_MS = 15 * 60 * 1000;
const stationCache = new Map();

function haversineKm(lat1, lng1, lat2, lng2) {
  const toRad = (d) => (d * Math.PI) / 180;
  const r = 6371;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * r * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function minDistanceToRouteKm(lat, lng, routePoints) {
  let minDist = Infinity;
  for (const pt of routePoints) {
    const d = haversineKm(lat, lng, Number(pt.lat), Number(pt.lng));
    if (d < minDist) minDist = d;
  }
  return minDist;
}

function formatOsmAddress(tags = {}) {
  const parts = [
    tags['addr:housename'],
    tags['addr:street'],
    tags['addr:suburb'],
    tags['addr:city'] || tags['addr:town'] || tags['addr:village'],
    tags['addr:state'],
  ].filter(Boolean);
  return parts.join(', ');
}

function resolveRegionFromCoordinates(points = [], stateHint = '') {
  const hint = String(stateHint || '').trim().toLowerCase();
  if (hint.includes('uttar pradesh') || hint.includes('agra')) {
    return 'uttar_pradesh';
  }
  if (hint.includes('gujarat') || hint.includes('somnath') || hint.includes('ekta')) {
    return 'gujarat';
  }

  for (const p of points) {
    const lat = Number(p.lat);
    const lng = Number(p.lng);
    if (!Number.isFinite(lat) || !Number.isFinite(lng)) continue;
    // Agra / Uttar Pradesh corridor roughly lat 25..30, lng 77..84
    if (lat >= 25.0 && lat <= 30.5 && lng >= 77.0 && lng <= 84.5) {
      return 'uttar_pradesh';
    }
    // Gujarat corridor roughly lat 20..24.7, lng 68..74.5
    if (lat >= 20.0 && lat <= 24.8 && lng >= 68.0 && lng <= 74.6) {
      return 'gujarat';
    }
  }
  return 'india_avg';
}

const REGIONAL_RATE_TABLE = {
  gujarat: {
    regionKey: 'gujarat',
    locationLabel: 'Gujarat (Ekta Nagar / Somnath / Ahmedabad)',
    source: 'WAYVO Regional Fuel & Tariff Reference (Estimated)',
    prices: {
      petrol: { fuelType: 'petrol', label: 'Petrol', unit: 'L', priceInr: 94.65 },
      diesel: { fuelType: 'diesel', label: 'Diesel', unit: 'L', priceInr: 90.35 },
      cng: { fuelType: 'cng', label: 'CNG', unit: 'kg', priceInr: 76.90 },
      ev: { fuelType: 'ev', label: 'EV Charging', unit: 'kWh', priceInr: 12.00 },
    },
  },
  uttar_pradesh: {
    regionKey: 'uttar_pradesh',
    locationLabel: 'Uttar Pradesh (Agra / Taj Mahal Corridor)',
    source: 'WAYVO Regional Fuel & Tariff Reference (Estimated)',
    prices: {
      petrol: { fuelType: 'petrol', label: 'Petrol', unit: 'L', priceInr: 94.56 },
      diesel: { fuelType: 'diesel', label: 'Diesel', unit: 'L', priceInr: 87.65 },
      cng: { fuelType: 'cng', label: 'CNG', unit: 'kg', priceInr: 82.50 },
      ev: { fuelType: 'ev', label: 'EV Charging', unit: 'kWh', priceInr: 13.50 },
    },
  },
  india_avg: {
    regionKey: 'india_avg',
    locationLabel: 'India Regional Estimate',
    source: 'WAYVO Regional Fuel & Tariff Reference (Estimated)',
    prices: {
      petrol: { fuelType: 'petrol', label: 'Petrol', unit: 'L', priceInr: 96.72 },
      diesel: { fuelType: 'diesel', label: 'Diesel', unit: 'L', priceInr: 89.62 },
      cng: { fuelType: 'cng', label: 'CNG', unit: 'kg', priceInr: 78.50 },
      ev: { fuelType: 'ev', label: 'EV Charging', unit: 'kWh', priceInr: 12.50 },
    },
  },
};

function getRegionalFuelPrices({ points = [], state = '' } = {}) {
  const regionKey = resolveRegionFromCoordinates(points, state);
  const template = REGIONAL_RATE_TABLE[regionKey] || REGIONAL_RATE_TABLE.india_avg;
  const updatedAt = new Date().toISOString();

  const items = Object.values(template.prices).map((entry) => ({
    ...entry,
    source: template.source,
    location: template.locationLabel,
    updatedAt,
    isVerifiedLivePrice: false,
    isEstimatedRegionalPrice: true,
  }));

  return {
    regionKey: template.regionKey,
    location: template.locationLabel,
    source: template.source,
    updatedAt,
    disclaimer:
      'Regional reference rates are approximate. Check station tariff boards before refuelling or charging.',
    prices: items,
  };
}

function detectSupportedFuels(tags = {}) {
  if (tags.amenity === 'charging_station') {
    return ['ev'];
  }
  const supported = [];
  if (tags['fuel:petrol'] === 'yes' || tags['fuel:octane_91'] === 'yes' || tags['fuel:octane_95'] === 'yes') {
    supported.push('petrol');
  }
  if (tags['fuel:diesel'] === 'yes') {
    supported.push('diesel');
  }
  if (tags['fuel:cng'] === 'yes') {
    supported.push('cng');
  }
  if (tags['fuel:electricity'] === 'yes') {
    supported.push('ev');
  }
  // Standard Indian highway fuel stations generally dispense Petrol & Diesel even when OSM omits sub-tags
  if (supported.length === 0) {
    return ['petrol', 'diesel'];
  }
  return supported;
}

async function fetchStationsAlongRoute({ points = [], bufferKm = 8, limit = 24, state = '' } = {}) {
  const validPts = (Array.isArray(points) ? points : [])
    .map((p) => ({ lat: Number(p.lat ?? p.latitude), lng: Number(p.lng ?? p.longitude) }))
    .filter((p) => Number.isFinite(p.lat) && Number.isFinite(p.lng));

  if (validPts.length === 0) {
    throw new AppError('At least one route coordinate is required to fetch route fuel/EV stations', 400);
  }

  const regional = getRegionalFuelPrices({ points: validPts, state });
  const safeLimit = Math.min(40, Math.max(1, Number(limit) || 24));
  const safeBufferKm = Math.min(20, Math.max(1, Number(bufferKm) || 8));

  // Sample up to 4 evenly spaced route waypoints to keep Overpass polite
  const sampleCount = Math.min(4, validPts.length);
  const samples = [];
  for (let i = 0; i < sampleCount; i += 1) {
    const idx = Math.floor((i * (validPts.length - 1)) / Math.max(1, sampleCount - 1));
    samples.push(validPts[idx]);
  }

  const cacheKey = `fuel_stations:${samples
    .map((s) => `${s.lat.toFixed(2)},${s.lng.toFixed(2)}`)
    .join('|')}:${safeBufferKm}`;

  const cachedEntry = stationCache.get(cacheKey);
  if (cachedEntry && Date.now() < cachedEntry.expiresAt) {
    trackExternalCall({
      providerKey: 'overpass_poi',
      serviceName: 'OSM Overpass Fuel & EV Stations',
      endpointCategory: 'route_fuel_stations',
      sourceModule: 'fuel_service',
      isCacheHit: true,
    });
    return {
      ...regional,
      ...cachedEntry.value,
      fromCache: true,
    };
  }

  const stations = [];
  let providerStatus = 'ok';
  const overpassCfg = await getProviderRuntimeConfig('overpass_poi', {
    defaultTtlMs: STATION_CACHE_TTL_MS,
    defaultEndpoint: env.overpassBaseUrl,
  });

  if (overpassCfg.isActive) {
    try {
      const radiusMeters = Math.round(safeBufferKm * 1000);
      const clauses = samples
        .map(
          (s) =>
            `nwr["amenity"~"fuel|charging_station"](around:${radiusMeters},${s.lat},${s.lng});`,
        )
        .join('\n');
      const query = `[out:json][timeout:12];\n(\n${clauses}\n);\nout center 45;`;

      const res = await executeTrackedRequest({
        providerKey: 'overpass_poi',
        serviceName: 'OSM Overpass Fuel & EV Stations',
        endpointCategory: 'route_fuel_stations',
        sourceModule: 'fuel_service',
        httpMethod: 'POST',
        runner: () =>
          axios.post(overpassCfg.endpointUrl, `data=${encodeURIComponent(query)}`, {
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'User-Agent': env.mapUserAgent,
            },
            timeout: 12000,
          }),
      });

      const elements = Array.isArray(res.data?.elements) ? res.data.elements : [];
      const seen = new Set();

      for (const el of elements) {
        const tags = el.tags || {};
        const lat = Number(el.lat ?? el.center?.lat);
        const lng = Number(el.lon ?? el.center?.lon);
        if (!Number.isFinite(lat) || !Number.isFinite(lng)) continue;

        const distKm = minDistanceToRouteKm(lat, lng, validPts);
        if (distKm > safeBufferKm) continue;

        const isEv = tags.amenity === 'charging_station' || tags['fuel:electricity'] === 'yes';
        const defaultName = isEv
          ? `${tags.operator || tags.brand || 'Public'} EV Charging Station`
          : `${tags.brand || tags.operator || 'Highway'} Fuel Pump`;
        const name = tags.name || tags['name:en'] || defaultName;
        const dedupeKey = `${name.toLowerCase()}:${lat.toFixed(3)},${lng.toFixed(3)}`;
        if (seen.has(dedupeKey)) continue;
        seen.add(dedupeKey);

        const supportedFuels = detectSupportedFuels(tags);

        // Station-specific prices ONLY when verified OSM fee/charge tag is present; never fabricate
        const rawVerifiedEvCharge = tags.charge || tags['fee:amount'] || null;
        const verifiedPrices = rawVerifiedEvCharge
          ? { note: String(rawVerifiedEvCharge) }
          : null;

        stations.push({
          id: `osm_station_${el.type}_${el.id}`,
          name,
          brand: tags.brand || tags.operator || null,
          stationKind: tags.amenity === 'charging_station' ? 'ev_charging' : 'fuel_pump',
          supportedFuels,
          address: sanitizeLocationName(formatOsmAddress(tags), 'Highway Location'),
          latitude: lat,
          longitude: lng,
          distanceFromRouteKm: Number(distKm.toFixed(2)),
          hasVerifiedStationPrice: Boolean(verifiedPrices),
          verifiedPrices,
          priceStatusNote: verifiedPrices
            ? `Station tariff tag: ${verifiedPrices.note}`
            : 'Station-specific price unavailable (OSM) — see regional estimates',
          source: 'OpenStreetMap (Overpass)',
        });
      }
    } catch (err) {
      providerStatus = 'unavailable';
      console.warn('[FuelService] Overpass route stations warning:', err.message);
    }
  } else {
    providerStatus = 'disabled';
  }

  // Optional Open Charge Map EV enrichment when configured & enabled by Admin/.env
  const ocmCfg = await getProviderRuntimeConfig('open_charge_map', {
    defaultEndpoint: 'https://api.openchargemap.io/v3/poi',
  });
  if (ocmCfg.isActive && ocmCfg.apiKey && samples.length > 0) {
    try {
      const mid = samples[Math.floor(samples.length / 2)];
      const ocmRes = await executeTrackedRequest({
        providerKey: 'open_charge_map',
        serviceName: 'Open Charge Map EV API',
        endpointCategory: 'ev_stations',
        sourceModule: 'fuel_service',
        runner: () =>
          axios.get(ocmCfg.endpointUrl, {
            params: {
              output: 'json',
              countrycode: 'IN',
              latitude: mid.lat,
              longitude: mid.lng,
              distance: safeBufferKm,
              distanceunit: 'KM',
              maxresults: 15,
              compact: true,
              verbose: false,
            },
            headers: {
              'X-API-Key': ocmCfg.apiKey,
              'User-Agent': env.mapUserAgent,
            },
            timeout: 8000,
          }),
      });
      const pois = Array.isArray(ocmRes.data) ? ocmRes.data : [];
      for (const poi of pois) {
        const addrInfo = poi.AddressInfo || {};
        const lat = Number(addrInfo.Latitude);
        const lng = Number(addrInfo.Longitude);
        if (!Number.isFinite(lat) || !Number.isFinite(lng)) continue;
        const distKm = minDistanceToRouteKm(lat, lng, validPts);
        if (distKm > safeBufferKm) continue;

        const title = addrInfo.Title || 'EV Charging Station';
        const usageCost = poi.UsageCost ? String(poi.UsageCost).trim() : null;
        const connections = Array.isArray(poi.Connections) ? poi.Connections : [];
        const maxKw = connections.reduce((m, c) => Math.max(m, Number(c.PowerKW || 0)), 0);

        stations.push({
          id: `ocm_${poi.ID}`,
          name: title,
          brand: poi.OperatorInfo?.Title || null,
          stationKind: 'ev_charging',
          supportedFuels: ['ev'],
          address: sanitizeLocationName(
            [addrInfo.AddressLine1, addrInfo.Town, addrInfo.StateOrProvince]
              .filter(Boolean)
              .join(', '),
            'EV Charging Hub',
          ),
          latitude: lat,
          longitude: lng,
          distanceFromRouteKm: Number(distKm.toFixed(2)),
          hasVerifiedStationPrice: Boolean(usageCost),
          verifiedPrices: usageCost
            ? { note: `${usageCost}${maxKw > 0 ? ` · up to ${maxKw} kW` : ''}` }
            : null,
          priceStatusNote: usageCost
            ? `Open Charge Map tariff: ${usageCost}`
            : 'Tariff info not reported by operator — see regional EV estimate',
          source: 'Open Charge Map',
        });
      }
    } catch (err) {
      console.warn('[FuelService] Open Charge Map warning:', err.message);
    }
  }

  stations.sort((a, b) => a.distanceFromRouteKm - b.distanceFromRouteKm);

  const stationBundle = {
    stations: stations.slice(0, safeLimit),
    providerStatus,
    attribution: '© OpenStreetMap contributors',
  };

  const ttlMs = overpassCfg.cacheTtlMs > 0 ? overpassCfg.cacheTtlMs : STATION_CACHE_TTL_MS;
  stationCache.set(cacheKey, {
    value: stationBundle,
    expiresAt: Date.now() + ttlMs,
  });

  return {
    ...regional,
    ...stationBundle,
    fromCache: false,
  };
}

module.exports = {
  getRegionalFuelPrices,
  fetchStationsAlongRoute,
  resolveRegionFromCoordinates,
};
