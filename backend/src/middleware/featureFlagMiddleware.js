const { pool } = require('../config/database');
const { fail } = require('../utils/apiResponse');

async function isFeatureEnabled(flagKey) {
  try {
    const [rows] = await pool.query(
      'SELECT is_enabled FROM app_feature_flags WHERE flag_key = ? LIMIT 1',
      [flagKey],
    );
    if (rows.length === 0) return true;
    return Boolean(rows[0].is_enabled);
  } catch (_) {
    return true;
  }
}

function requireFeature(flagKey, friendlyName) {
  return async (req, res, next) => {
    const enabled = await isFeatureEnabled(flagKey);
    if (!enabled) {
      return fail(
        res,
        `${friendlyName || flagKey} is currently disabled by administrator.`,
        403,
      );
    }
    return next();
  };
}

module.exports = {
  isFeatureEnabled,
  requireFeature,
};
