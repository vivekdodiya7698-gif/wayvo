const express = require('express');
const aiService = require('../services/aiProviderService');
const { optionalAuth } = require('../middleware/authMiddleware');
const { requireFeature } = require('../middleware/featureFlagMiddleware');
const { success } = require('../utils/apiResponse');

const router = express.Router();

router.post('/plan', optionalAuth, requireFeature('ai_assistant', 'AI Travel Assistant'), async (req, res, next) => {
  try {
    const data = await aiService.generateTripSuggestions(req.body || {}, req.user?.id || null);
    return success(res, data, 'AI trip suggestions ready');
  } catch (err) {
    return next(err);
  }
});

router.post('/tips', optionalAuth, requireFeature('ai_assistant', 'AI Travel Assistant'), async (req, res, next) => {
  try {
    const data = await aiService.getTravelTips(req.body || {});
    return success(res, data, 'Travel tips fetched');
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
