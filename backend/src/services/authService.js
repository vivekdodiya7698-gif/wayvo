const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const env = require('../config/environment');
const { pool } = require('../config/database');
const { AppError } = require('../utils/apiResponse');
const { resolveEffectivePermissions } = require('../utils/adminPermissions');

function hashToken(raw) {
  return crypto.createHash('sha256').update(String(raw)).digest('hex');
}

function signToken(user, sessionId = null) {
  return jwt.sign(
    {
      userId: user.id,
      accountType: user.accountType || 'user',
      role: user.role,
      adminRole: user.adminRole || 'none',
      ...(sessionId ? { sessionId } : {}),
    },
    env.jwtSecret,
    { expiresIn: env.jwtExpiresIn },
  );
}

function sanitizeAdmin(row) {
  const adminRole = row.admin_role || 'super_admin';
  return {
    id: row.id,
    name: row.name,
    email: row.email,
    username: row.username || null,
    mobileNumber: row.mobile_number,
    role: 'admin',
    adminRole,
    permissions: resolveEffectivePermissions(adminRole, row.permissions_json),
    accountType: 'admin',
    profilePhotoUrl: row.profile_photo_url,
    isActive: row.is_active == null ? true : Boolean(row.is_active),
  };
}

async function logAdminAuthAudit({
  adminId,
  adminRole,
  action,
  sessionId = null,
  deviceInfo = null,
  ipAddress = null,
  details = null,
}) {
  try {
    await pool.query(
      `INSERT INTO admin_audit_logs
        (admin_id, admin_role, session_id, device_info, ip_address, action, entity_type, entity_id, details_json)
       VALUES (?, ?, ?, ?, ?, ?, 'admin_session', ?, ?)`,
      [
        Number(adminId),
        adminRole || null,
        sessionId || null,
        deviceInfo ? String(deviceInfo).slice(0, 190) : null,
        ipAddress ? String(ipAddress).slice(0, 60) : null,
        action,
        Number(adminId),
        details ? JSON.stringify(details) : null,
      ],
    );
  } catch (_) {}
}

async function issueAdminRefreshToken(
  adminId,
  { deviceInfo = null, ipAddress = null, userAgent = null, sessionId = null } = {},
) {
  const raw = crypto.randomBytes(36).toString('hex');
  const sid = sessionId || crypto.randomUUID();
  const tokenHash = hashToken(raw);
  try {
    await pool.query(
      `INSERT INTO admin_refresh_tokens
        (admin_id, session_id, token_hash, device_info, ip_address, user_agent, expires_at)
       VALUES (?, ?, ?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL 30 DAY))`,
      [
        adminId,
        sid,
        tokenHash,
        deviceInfo ? String(deviceInfo).slice(0, 190) : null,
        ipAddress ? String(ipAddress).slice(0, 60) : null,
        userAgent ? String(userAgent).slice(0, 240) : null,
      ],
    );
  } catch (_) {}
  return { refreshToken: raw, sessionId: sid };
}

async function issueRefreshToken(userId, deviceInfo = null) {
  const raw = crypto.randomBytes(36).toString('hex');
  const tokenHash = hashToken(raw);
  try {
    await pool.query(
      `INSERT INTO user_refresh_tokens (user_id, token_hash, device_info, expires_at)
       VALUES (?, ?, ?, DATE_ADD(NOW(), INTERVAL 30 DAY))`,
      [userId, tokenHash, deviceInfo ? String(deviceInfo).slice(0, 190) : null],
    );
  } catch (_) {}
  return raw;
}

function sanitizeUser(row, privacyRow = null) {
  const effectiveAdminRole =
    row.admin_role && row.admin_role !== 'none'
      ? row.admin_role
      : (row.role === 'admin' ? 'super_admin' : 'none');

  return {
    id: row.id,
    name: row.name,
    email: row.email,
    mobileNumber: row.mobile_number,
    role: row.role,
    adminRole: effectiveAdminRole,
    profilePhotoUrl: row.profile_photo_url,
    alertsEnabled: Boolean(row.alerts_enabled),
    locationSharingEnabled: Boolean(row.location_sharing_enabled),
    permissionsIntroCompleted: privacyRow ? Boolean(privacyRow.permissions_intro_completed) : false,
    liveLocationSharingConsent: privacyRow ? Boolean(privacyRow.live_location_sharing_consent) : false,
    isActive: row.is_active == null ? true : Boolean(row.is_active),
  };
}

async function register({ name, email, mobileNumber, password }) {
  if (!name || !email || !password) {
    throw new AppError('Name, email, and password are required', 400);
  }
  if (password.length < 6) {
    throw new AppError('Password must be at least 6 characters', 400);
  }

  const normalizedEmail = email.trim().toLowerCase();
  const [existing] = await pool.query(
    'SELECT id FROM users WHERE email = ? LIMIT 1',
    [normalizedEmail],
  );
  if (existing.length > 0) {
    throw new AppError('An account with this email already exists', 409);
  }

  const passwordHash = await bcrypt.hash(password, 10);
  const [result] = await pool.query(
    `INSERT INTO users (name, email, mobile_number, password_hash, role, admin_role, is_active)
     VALUES (?, ?, ?, ?, 'user', 'none', 1)`,
    [name.trim(), normalizedEmail, mobileNumber?.trim() || null, passwordHash],
  );

  const [rows] = await pool.query(
    'SELECT * FROM users WHERE id = ? LIMIT 1',
    [result.insertId],
  );
  const user = sanitizeUser(rows[0]);
  const refreshToken = await issueRefreshToken(user.id);
  return { user, token: signToken(user), refreshToken };
}

async function adminLogin({
  email,
  username,
  password,
  deviceInfo,
  ipAddress = null,
  userAgent = null,
}) {
  const loginKey = String(email || username || '').trim().toLowerCase();
  if (!loginKey || !password) {
    throw new AppError('Email or username and password are required', 400);
  }
  const [rows] = await pool.query(
    'SELECT * FROM admins WHERE (email = ? OR username = ?) AND deleted_at IS NULL LIMIT 1',
    [loginKey, loginKey],
  );
  if (rows.length === 0) {
    throw new AppError('Invalid admin credentials', 401);
  }
  const row = rows[0];
  if (row.is_blocked || row.is_active === 0) {
    throw new AppError('Admin account is blocked or deactivated', 403);
  }
  const valid = await bcrypt.compare(password, row.password_hash);
  if (!valid) {
    throw new AppError('Invalid admin credentials', 401);
  }
  await pool.query('UPDATE admins SET last_login_at = NOW() WHERE id = ?', [row.id]);
  const admin = sanitizeAdmin(row);
  const { refreshToken, sessionId } = await issueAdminRefreshToken(admin.id, {
    deviceInfo: deviceInfo || userAgent || 'Web Admin Browser',
    ipAddress,
    userAgent,
  });
  await logAdminAuthAudit({
    adminId: admin.id,
    adminRole: admin.adminRole,
    action: 'admin_login',
    sessionId,
    deviceInfo: deviceInfo || userAgent || 'Web Admin Browser',
    ipAddress,
  });
  return {
    user: admin,
    admin,
    token: signToken(admin, sessionId),
    refreshToken,
    sessionId,
  };
}

async function adminLogout({
  adminId = null,
  adminRole = null,
  sessionId = null,
  refreshToken = null,
  deviceInfo = null,
  ipAddress = null,
}) {
  if (sessionId) {
    await pool.query(
      'UPDATE admin_refresh_tokens SET revoked_at = NOW() WHERE session_id = ?',
      [sessionId],
    );
  }
  if (refreshToken) {
    await pool.query(
      'UPDATE admin_refresh_tokens SET revoked_at = NOW() WHERE token_hash = ?',
      [hashToken(refreshToken.trim())],
    );
  }
  if (adminId) {
    await logAdminAuthAudit({
      adminId,
      adminRole,
      action: 'admin_logout',
      sessionId,
      deviceInfo,
      ipAddress,
    });
  }
  return { loggedOut: true };
}

async function verifyAdminPassword(adminId, password) {
  if (!password) throw new AppError('Password confirmation is required', 400);
  const [rows] = await pool.query(
    'SELECT password_hash FROM admins WHERE id = ? AND deleted_at IS NULL LIMIT 1',
    [Number(adminId)],
  );
  if (rows.length === 0) throw new AppError('Admin not found', 404);
  const valid = await bcrypt.compare(password, rows[0].password_hash);
  if (!valid) throw new AppError('Incorrect password', 401);
  return { verified: true };
}

async function getAdminProfile(adminId) {
  const [rows] = await pool.query(
    'SELECT * FROM admins WHERE id = ? AND deleted_at IS NULL LIMIT 1',
    [adminId],
  );
  if (rows.length === 0) {
    throw new AppError('Admin account not found', 404);
  }
  return sanitizeAdmin(rows[0]);
}

async function login({ email, password, deviceInfo }) {
  if (!email || !password) {
    throw new AppError('Email and password are required', 400);
  }
  const normalizedEmail = email.trim().toLowerCase();
  const [rows] = await pool.query(
    'SELECT * FROM users WHERE email = ? AND deleted_at IS NULL LIMIT 1',
    [normalizedEmail],
  );
  if (rows.length === 0) {
    // Allow admins in dedicated `admins` table to sign in seamlessly if hitting /auth/login
    const [adminRows] = await pool.query(
      'SELECT * FROM admins WHERE email = ? AND deleted_at IS NULL LIMIT 1',
      [normalizedEmail],
    );
    if (adminRows.length > 0) {
      return adminLogin({ email, password, deviceInfo });
    }
    throw new AppError('Invalid email or password', 401);
  }
  const row = rows[0];
  if (row.is_blocked) {
    throw new AppError('This account has been blocked', 403);
  }
  if (row.is_active === 0 || row.deactivated_at != null) {
    throw new AppError('This account has been deactivated. Contact support to restore.', 403);
  }
  const valid = await bcrypt.compare(password, row.password_hash);
  if (!valid) {
    throw new AppError('Invalid email or password', 401);
  }
  // If account also lives in dedicated `admins` table, return its canonical admin session
  const [adminMatch] = await pool.query(
    'SELECT * FROM admins WHERE email = ? AND deleted_at IS NULL LIMIT 1',
    [normalizedEmail],
  );
  if (adminMatch.length > 0) {
    await pool.query('UPDATE admins SET last_login_at = NOW() WHERE id = ?', [adminMatch[0].id]);
    const admin = sanitizeAdmin(adminMatch[0]);
    const { refreshToken, sessionId } = await issueAdminRefreshToken(admin.id, {
      deviceInfo,
    });
    return { user: admin, admin, token: signToken(admin, sessionId), refreshToken, sessionId };
  }
  let privacyRow = null;
  try {
    const [pRows] = await pool.query(
      'SELECT * FROM user_privacy_preferences WHERE user_id = ? LIMIT 1',
      [row.id],
    );
    privacyRow = pRows[0] || null;
  } catch (_) {}
  const user = sanitizeUser(row, privacyRow);
  const refreshToken = await issueRefreshToken(user.id, deviceInfo);
  return { user, token: signToken(user), refreshToken };
}

async function refreshSession({ refreshToken }) {
  if (!refreshToken || typeof refreshToken !== 'string') {
    throw new AppError('refreshToken is required', 400);
  }
  const tokenHash = hashToken(refreshToken.trim());

  const [adminTokenRows] = await pool.query(
    `SELECT rt.id AS rt_id, rt.admin_id, rt.session_id, rt.expires_at, rt.revoked_at, a.*
     FROM admin_refresh_tokens rt
     JOIN admins a ON a.id = rt.admin_id
     WHERE rt.token_hash = ? AND a.deleted_at IS NULL
     LIMIT 1`,
    [tokenHash],
  );
  if (adminTokenRows.length > 0) {
    const aRow = adminTokenRows[0];
    if (aRow.revoked_at || new Date(aRow.expires_at).getTime() < Date.now()) {
      throw new AppError('Refresh token expired or revoked', 401);
    }
    if (aRow.is_blocked || aRow.is_active === 0) {
      throw new AppError('Admin account is blocked or deactivated', 403);
    }
    await pool.query('UPDATE admin_refresh_tokens SET revoked_at = NOW() WHERE id = ?', [
      aRow.rt_id,
    ]);
    const admin = sanitizeAdmin(aRow);
    const issued = await issueAdminRefreshToken(admin.id, {
      sessionId: aRow.session_id || undefined,
    });
    return {
      user: admin,
      admin,
      token: signToken(admin, issued.sessionId),
      refreshToken: issued.refreshToken,
      sessionId: issued.sessionId,
    };
  }

  const [rows] = await pool.query(
    `SELECT rt.id AS rt_id, rt.user_id, rt.expires_at, rt.revoked_at, u.*
     FROM user_refresh_tokens rt
     JOIN users u ON u.id = rt.user_id
     WHERE rt.token_hash = ? AND u.deleted_at IS NULL
     LIMIT 1`,
    [tokenHash],
  );
  if (rows.length === 0) {
    throw new AppError('Invalid refresh token', 401);
  }
  const row = rows[0];
  if (row.revoked_at || new Date(row.expires_at).getTime() < Date.now()) {
    throw new AppError('Refresh token expired or revoked', 401);
  }
  if (row.is_blocked || row.is_active === 0) {
    throw new AppError('Account is blocked or deactivated', 403);
  }

  // Rotate refresh token cleanly
  await pool.query('UPDATE user_refresh_tokens SET revoked_at = NOW() WHERE id = ?', [
    row.rt_id,
  ]);
  const user = sanitizeUser(row);
  const nextRefresh = await issueRefreshToken(user.id);
  return { user, token: signToken(user), refreshToken: nextRefresh };
}

async function revokeRefreshToken(refreshToken) {
  if (!refreshToken) return;
  try {
    const hashed = hashToken(refreshToken.trim());
    await pool.query(
      'UPDATE user_refresh_tokens SET revoked_at = NOW() WHERE token_hash = ?',
      [hashed],
    );
    await pool.query(
      'UPDATE admin_refresh_tokens SET revoked_at = NOW() WHERE token_hash = ?',
      [hashed],
    );
  } catch (_) {}
}

async function requestPasswordReset({ email }) {
  if (!email) {
    throw new AppError('Email is required', 400);
  }
  const normalized = email.trim().toLowerCase();
  const [users] = await pool.query(
    'SELECT id FROM users WHERE email = ? AND deleted_at IS NULL LIMIT 1',
    [normalized],
  );
  if (users.length === 0) {
    return {
      sent: true,
      message: 'If this email exists, a 6-digit password reset code has been generated.',
    };
  }
  const otp = String(Math.floor(100000 + crypto.randomInt(900000)));
  await pool.query(
    `INSERT INTO password_reset_tokens (user_id, otp_hash, attempts, expires_at)
     VALUES (?, ?, 0, DATE_ADD(NOW(), INTERVAL 10 MINUTE))`,
    [users[0].id, hashToken(otp)],
  );
  return {
    sent: true,
    message: 'Password reset code generated (valid for 10 minutes).',
    ...(env.nodeEnv !== 'production' ? { devOtp: otp } : {}),
  };
}

async function resetPassword({ email, otp, newPassword }) {
  if (!email || !otp || !newPassword) {
    throw new AppError('Email, OTP code, and newPassword are required', 400);
  }
  if (String(newPassword).length < 6) {
    throw new AppError('New password must be at least 6 characters', 400);
  }
  const normalized = email.trim().toLowerCase();
  const [users] = await pool.query(
    'SELECT id FROM users WHERE email = ? AND deleted_at IS NULL LIMIT 1',
    [normalized],
  );
  if (users.length === 0) {
    throw new AppError('Invalid reset code or email', 400);
  }
  const userId = users[0].id;
  const [tokens] = await pool.query(
    `SELECT * FROM password_reset_tokens
     WHERE user_id = ? AND used_at IS NULL
     ORDER BY id DESC LIMIT 1`,
    [userId],
  );
  if (tokens.length === 0) {
    throw new AppError('No active reset request found', 400);
  }
  const record = tokens[0];
  if (new Date(record.expires_at).getTime() < Date.now()) {
    throw new AppError('Reset code has expired. Request a new code.', 400);
  }
  if (record.attempts >= 5) {
    throw new AppError('Too many failed attempts. Request a new reset code.', 429);
  }
  if (hashToken(otp.trim()) !== record.otp_hash) {
    await pool.query(
      'UPDATE password_reset_tokens SET attempts = attempts + 1 WHERE id = ?',
      [record.id],
    );
    throw new AppError('Invalid verification code', 400);
  }

  const passwordHash = await bcrypt.hash(newPassword, 10);
  await pool.query('UPDATE users SET password_hash = ? WHERE id = ?', [passwordHash, userId]);
  await pool.query('UPDATE password_reset_tokens SET used_at = NOW() WHERE id = ?', [
    record.id,
  ]);
  await pool.query('UPDATE user_refresh_tokens SET revoked_at = NOW() WHERE user_id = ?', [
    userId,
  ]);
  return { reset: true };
}

async function getProfile(userId) {
  const [rows] = await pool.query(
    'SELECT * FROM users WHERE id = ? AND deleted_at IS NULL LIMIT 1',
    [userId],
  );
  if (rows.length === 0) {
    throw new AppError('User not found', 404);
  }
  return sanitizeUser(rows[0]);
}

async function updateProfile(
  userId,
  { name, mobileNumber, alertsEnabled, locationSharingEnabled, profilePhotoUrl },
) {
  await pool.query(
    `UPDATE users
     SET name = COALESCE(?, name),
         mobile_number = COALESCE(?, mobile_number),
         profile_photo_url = COALESCE(?, profile_photo_url),
         alerts_enabled = COALESCE(?, alerts_enabled),
         location_sharing_enabled = COALESCE(?, location_sharing_enabled)
     WHERE id = ? AND deleted_at IS NULL`,
    [
      name?.trim() || null,
      mobileNumber?.trim() || null,
      profilePhotoUrl?.trim() || null,
      typeof alertsEnabled === 'boolean' ? (alertsEnabled ? 1 : 0) : null,
      typeof locationSharingEnabled === 'boolean' ? (locationSharingEnabled ? 1 : 0) : null,
      userId,
    ],
  );
  return getProfile(userId);
}

async function deactivateAccount(userId) {
  await pool.query(
    'UPDATE users SET is_active = 0, deactivated_at = NOW() WHERE id = ?',
    [userId],
  );
  await pool.query(
    'UPDATE user_refresh_tokens SET revoked_at = NOW() WHERE user_id = ?',
    [userId],
  );
  return { deactivated: true };
}

async function deleteAccount(userId) {
  await pool.query(
    'UPDATE users SET deleted_at = CURRENT_TIMESTAMP, is_active = 0 WHERE id = ?',
    [userId],
  );
  await pool.query(
    'UPDATE user_refresh_tokens SET revoked_at = NOW() WHERE user_id = ?',
    [userId],
  );
  return { deleted: true };
}

module.exports = {
  register,
  login,
  adminLogin,
  adminLogout,
  verifyAdminPassword,
  getAdminProfile,
  refreshSession,
  revokeRefreshToken,
  requestPasswordReset,
  resetPassword,
  getProfile,
  updateProfile,
  deactivateAccount,
  deleteAccount,
  sanitizeUser,
  sanitizeAdmin,
};
