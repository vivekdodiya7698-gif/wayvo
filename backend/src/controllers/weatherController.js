const weatherService = require('../services/weatherService');
const weatherTestService = require('../services/weatherTestService');
const { success, fail } = require('../utils/apiResponse');

async function getDestinationWeather(req, res, next) {
  try {
    const testOverride = weatherTestService.getOverrideForRequest(req, {
      placeName: req.query.name ? String(req.query.name) : `Destination #${req.params.id}`,
    });
    if (testOverride) {
      return success(res, testOverride, 'TEST WEATHER MODE active');
    }
    const data = await weatherService.getWeatherByDestinationId(req.params.id);
    if (data.httpStatus === 429) {
      return res.status(429).json({
        success: false,
        message: data.error,
        data,
      });
    }
    return success(res, data, 'Weather fetched');
  } catch (err) {
    next(err);
  }
}

async function getCoordinatesWeather(req, res, next) {
  try {
    const lat = req.query.lat;
    const lon = req.query.lon ?? req.query.lng;
    const valid = weatherService.validateCoordinates(lat, lon);
    if (!valid) {
      return fail(
        res,
        'Valid lat (-90..90) and lon/lng (-180..180) query parameters are required',
        400,
      );
    }
    const name = req.query.name ? String(req.query.name) : null;
    const testOverride = weatherTestService.getOverrideForRequest(req, {
      placeName: name || 'Selected Location',
    });
    if (testOverride) {
      return success(res, testOverride, 'TEST WEATHER MODE active');
    }
    const data = await weatherService.getCurrentWeather(valid.lat, valid.lon, {
      placeName: name,
    });
    if (data.httpStatus === 429) {
      return res.status(429).json({
        success: false,
        message: data.error,
        data,
      });
    }
    return success(res, data, 'Weather fetched');
  } catch (err) {
    next(err);
  }
}

async function getForecastWeather(req, res, next) {
  try {
    const lat = req.query.lat;
    const lon = req.query.lon ?? req.query.lng;
    const valid = weatherService.validateCoordinates(lat, lon);
    if (!valid) {
      return fail(
        res,
        'Valid lat (-90..90) and lon/lng (-180..180) query parameters are required',
        400,
      );
    }
    const name = req.query.name ? String(req.query.name) : null;
    const testOverride = weatherTestService.getOverrideForRequest(req, {
      placeName: name || 'Selected Location',
    });
    if (testOverride) {
      return success(res, testOverride, 'TEST WEATHER MODE active');
    }
    const data = await weatherService.getForecastWeather(valid.lat, valid.lon, {
      placeName: name,
    });
    if (data.httpStatus === 429) {
      return res.status(429).json({
        success: false,
        message: data.error,
        data,
      });
    }
    return success(res, data, 'Forecast fetched');
  } catch (err) {
    next(err);
  }
}

async function getRouteWeather(req, res, next) {
  try {
    let stops = req.body?.stops;
    const thresholds = req.body?.thresholds;

    if (!Array.isArray(stops) && typeof req.query.waypoints === 'string') {
      stops = req.query.waypoints
        .split(';')
        .map((pair, idx) => {
          const [latStr, lonStr, nameStr] = pair.split(',');
          return {
            name: nameStr || `Stop ${idx + 1}`,
            latitude: Number(latStr),
            longitude: Number(lonStr),
          };
        })
        .filter((s) => Number.isFinite(s.latitude) && Number.isFinite(s.longitude));
    }

    if (!Array.isArray(stops) || stops.length === 0) {
      return fail(res, 'At least one stop with latitude and longitude is required', 400);
    }
    const testSample = weatherTestService.getOverrideForRequest(req, {
      placeName: stops[0]?.name || 'Route Stop',
      thresholds,
    });
    if (testSample) {
      const testStops = stops.map((s) => {
        const snap = weatherTestService.getOverrideForRequest(req, {
          placeName: s.name || 'Route Stop',
          thresholds,
        });
        return {
          name: s.name || 'Route Stop',
          latitude: Number(s.latitude),
          longitude: Number(s.longitude ?? s.lng),
          etaIso: s.etaIso || null,
          forecastMatchedForEta: false,
          forecastTimestamp: snap.fetchedAt,
          weather: snap,
          alerts: snap.alerts || [],
        };
      });
      const allAlerts = testStops.flatMap((s) => s.alerts || []);
      return success(
        res,
        {
          available: true,
          isTestMode: true,
          dailyLimitReached: false,
          updatedAt: testSample.fetchedAt,
          stops: testStops,
          alerts: allAlerts,
          severeAlertsCount: allAlerts.filter((a) => a.severity === 'severe').length,
        },
        'TEST WEATHER MODE route weather active',
      );
    }
    const data = await weatherService.getWeatherAlongRoute({ stops, thresholds });
    return success(res, data, 'Route weather fetched');
  } catch (err) {
    next(err);
  }
}

async function getUsage(req, res, next) {
  try {
    const usage = await weatherService.getUsageStatus();
    return success(res, usage, 'OpenWeather API daily usage fetched');
  } catch (err) {
    next(err);
  }
}

async function getTestStatus(req, res) {
  const status = weatherTestService.getStatusForRequest(
    req,
    req.query.name ? String(req.query.name) : 'Current Location',
  );
  return success(res, status, status.active ? 'TEST WEATHER MODE active' : 'Live weather active');
}

module.exports = {
  getDestinationWeather,
  getCoordinatesWeather,
  getForecastWeather,
  getRouteWeather,
  getUsage,
  getTestStatus,
};
