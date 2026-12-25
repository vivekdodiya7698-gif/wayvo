const express = require('express');
const weatherController = require('../controllers/weatherController');
const { optionalAuth } = require('../middleware/authMiddleware');

const router = express.Router();

router.use(optionalAuth);
router.get('/test-status', weatherController.getTestStatus);
router.get('/destination/:id', weatherController.getDestinationWeather);
router.get('/current', weatherController.getCoordinatesWeather);
router.get('/forecast', weatherController.getForecastWeather);
router.get('/route', weatherController.getRouteWeather);
router.post('/route', weatherController.getRouteWeather);
router.get('/usage', weatherController.getUsage);

module.exports = router;
