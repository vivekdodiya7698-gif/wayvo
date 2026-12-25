const express = require('express');
const { requireAuth } = require('../middleware/authMiddleware');
const privacyController = require('../controllers/privacyController');

const router = express.Router();

// Every privacy & consent operation is strictly bound to req.user.userId from verified JWT.
router.get('/consents', requireAuth, privacyController.getConsents);
router.put('/consents', requireAuth, privacyController.updateConsents);
router.post('/intro-complete', requireAuth, privacyController.completeIntro);
router.post('/withdraw', requireAuth, privacyController.withdrawConsent);

module.exports = router;
