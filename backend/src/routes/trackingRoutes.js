const express = require('express');
const { requireAuth } = require('../middleware/authMiddleware');
const trackingController = require('../controllers/trackingController');

const router = express.Router();

// Starting, pushing GPS updates, and stopping live sharing strictly require authenticated owner JWT
router.post('/start', requireAuth, trackingController.startSharing);
router.post('/:token/location', requireAuth, trackingController.updateLocation);
router.post('/:token/stop', requireAuth, trackingController.stopSharing);
// Authorized viewer link with unguessable active token
router.get('/:token', trackingController.getSession);

module.exports = router;
