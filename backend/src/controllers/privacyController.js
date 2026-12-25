const privacyService = require('../services/privacyService');
const { success } = require('../utils/apiResponse');

async function getConsents(req, res, next) {
  try {
    const data = await privacyService.getPrivacyConsents(req.user.userId);
    return success(res, data);
  } catch (err) {
    return next(err);
  }
}

async function completeIntro(req, res, next) {
  try {
    const data = await privacyService.completePermissionsIntro(
      req.user.userId,
      req.body || {},
    );
    return success(res, data, 'Permissions introduction recorded');
  } catch (err) {
    return next(err);
  }
}

async function updateConsents(req, res, next) {
  try {
    const data = await privacyService.updatePrivacyConsents(
      req.user.userId,
      req.body || {},
    );
    return success(res, data, 'Privacy preferences updated');
  } catch (err) {
    return next(err);
  }
}

async function withdrawConsent(req, res, next) {
  try {
    const data = await privacyService.withdrawConsent(
      req.user.userId,
      req.body || {},
    );
    return success(res, data, 'Consent withdrawn');
  } catch (err) {
    return next(err);
  }
}

module.exports = {
  getConsents,
  completeIntro,
  updateConsents,
  withdrawConsent,
};
