const express = require('express');
const mapController = require('../controllers/mapController');
const destinationImageController = require('../controllers/destinationImageController');

const router = express.Router();

router.get('/config', mapController.getConfig);
router.get('/route', mapController.getRoute);
router.get('/optimize', mapController.optimizeTrip);
router.get('/geocode', mapController.geocode);
router.get('/reverse', mapController.reverse);
router.get('/nearby', mapController.getNearby);
router.get('/place-images', destinationImageController.getDynamicPlaceImages);
router.get('/restaurants-along-route', mapController.getRestaurantsAlongRoute);
router.post('/restaurants-along-route', mapController.getRestaurantsAlongRoute);

module.exports = router;
