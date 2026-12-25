const express = require('express');
const fuelService = require('../services/fuelService');
const { success } = require('../utils/apiResponse');

const router = express.Router();

// GET /api/fuel/prices?lat=...&lng=...&state=...
router.get('/prices', (req, res, next) => {
  try {
    const lat = Number(req.query.lat);
    const lng = Number(req.query.lng);
    const points = Number.isFinite(lat) && Number.isFinite(lng) ? [{ lat, lng }] : [];
    const data = fuelService.getRegionalFuelPrices({
      points,
      state: req.query.state || '',
    });
    return success(res, data);
  } catch (err) {
    return next(err);
  }
});

// POST /api/fuel/route-overview { points: [{lat, lng}], bufferKm, limit, state }
router.post('/route-overview', async (req, res, next) => {
  try {
    const body = req.body || {};
    const data = await fuelService.fetchStationsAlongRoute({
      points: body.points || [],
      bufferKm: body.bufferKm,
      limit: body.limit,
      state: body.state || '',
    });
    return success(res, data);
  } catch (err) {
    return next(err);
  }
});

// GET /api/fuel/stations-along-route?points=lat,lng;lat,lng&bufferKm=8
router.get('/stations-along-route', async (req, res, next) => {
  try {
    let points = [];
    if (typeof req.query.points === 'string') {
      points = req.query.points.split(';').map((pair) => {
        const [lat, lng] = pair.split(',').map(Number);
        return { lat, lng };
      });
    }
    const data = await fuelService.fetchStationsAlongRoute({
      points,
      bufferKm: req.query.bufferKm,
      limit: req.query.limit,
      state: req.query.state || '',
    });
    return success(res, data);
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
