const jwt = require('jsonwebtoken');
const env = require('../config/environment');
const { pool } = require('../config/database');
const { fail } = require('../utils/apiResponse');
const { resolveEffectivePermissions } = require('../utils/adminPermissions');

async function requireAuth(req, res, next) {
  try {
    const authHeader = req.headers.authorization || '';
    if (!authHeader.startsWith('Bearer ')) {
      return fail(res, 'Authentication token required', 401);
    }
    const token = authHeader.slice(7).trim();
    const decoded = jwt.verify(token, env.jwtSecret);

    if (decoded.accountType === 'admin') {
      const [adminRows] = await pool.query(
        'SELECT id, name, email, username, mobile_number, admin_role, permissions_json, is_active, is_blocked FROM admins WHERE id = ? AND deleted_at IS NULL LIMIT 1',
        [decoded.userId],
      );
      if (adminRows.length === 0) {
        return fail(res, 'Admin account not found or deleted', 401);
      }
      if (adminRows[0].is_blocked || adminRows[0].is_active === 0) {
        return fail(res, 'Admin account is blocked or deactivated', 403);
      }

      if (decoded.sessionId) {
        const [sessRows] = await pool.query(
          `SELECT id FROM admin_refresh_tokens
           WHERE admin_id = ? AND session_id = ? AND revoked_at IS NULL AND expires_at > NOW()
           LIMIT 1`,
          [decoded.userId, decoded.sessionId],
        );
        if (sessRows.length === 0) {
          return fail(res, 'Admin session expired or revoked', 401);
        }
      }

      const aRow = adminRows[0];
      const permissions = resolveEffectivePermissions(
        aRow.admin_role,
        aRow.permissions_json,
      );
      req.user = {
        ...aRow,
        userId: aRow.id,
        adminId: aRow.id,
        role: 'admin',
        adminRole: aRow.admin_role,
        permissions,
        sessionId: decoded.sessionId || null,
        accountType: 'admin',
      };
      return next();
    }

    const [rows] = await pool.query(
      'SELECT id, name, email, mobile_number, role, admin_role, is_active, is_blocked, alerts_enabled, location_sharing_enabled FROM users WHERE id = ? AND deleted_at IS NULL LIMIT 1',
      [decoded.userId],
    );

    if (rows.length === 0) {
      return fail(res, 'Account not found or deleted', 401);
    }
    if (rows[0].is_blocked || rows[0].is_active === 0) {
      return fail(res, 'Account is blocked or deactivated by administrator', 403);
    }

    const row = rows[0];
    req.user = {
      ...row,
      userId: row.id,
      adminRole:
        row.admin_role && row.admin_role !== 'none'
          ? row.admin_role
          : (row.role === 'admin' ? 'super_admin' : 'none'),
    };
    return next();
  } catch (err) {
    return fail(res, 'Invalid or expired authentication token', 401);
  }
}

async function optionalAuth(req, res, next) {
  const authHeader = req.headers.authorization || '';
  if (!authHeader.startsWith('Bearer ')) {
    req.user = null;
    return next();
  }
  return requireAuth(req, res, next);
}

module.exports = { requireAuth, optionalAuth };
