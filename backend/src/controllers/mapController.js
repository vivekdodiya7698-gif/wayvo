const mapService = require('../services/mapService');
const { success } = require('../utils/apiResponse');

async function getConfig(req, res) {
  return success(res, mapService.getMapConfig());
}

async function getRoute(req, res, next) {
  try {
    const result = await mapService.calculateRoute({
      coordinates: req.query.coordinates,
      alternatives: req.query.alternatives,
      steps: req.query.steps,
    });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

async function optimizeTrip(req, res, next) {
  try {
    const result = await mapService.optimizeTrip({
      coordinates: req.query.coordinates,
      roundtrip: req.query.roundtrip === 'true',
      source: req.query.source || 'first',
      destination: req.query.destination || 'last',
    });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

async function geocode(req, res, next) {
  try {
    const result = await mapService.geocodePlace({
      q: req.query.q,
      limit: req.query.limit,
    });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

async function reverse(req, res, next) {
  try {
    const result = await mapService.reverseGeocode({
      lat: req.query.lat,
      lng: req.query.lng,
    });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

async function getNearby(req, res, next) {
  try {
    const result = await mapService.getNearbyPlaces({
      lat: req.query.lat,
      lng: req.query.lng,
      radiusKm: req.query.radiusKm,
      category: req.query.category,
      limit: req.query.limit,
    });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

async function getRestaurantsAlongRoute(req, res, next) {
  try {
    let points = req.body?.points;
    if (!points && typeof req.query.points === 'string') {
      points = req.query.points.split(';').map((pair) => {
        const [lat, lng] = pair.split(',').map(Number);
        return { lat, lng };
      });
    }
    const result = await mapService.getRestaurantsAlongRoute({
      points,
      bufferKm: req.body?.bufferKm || req.query.bufferKm,
      limit: req.body?.limit || req.query.limit,
    });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

module.exports = {
  getConfig,
  getRoute,
  optimizeTrip,
  geocode,
  reverse,
  getNearby,
  getRestaurantsAlongRoute,
};
