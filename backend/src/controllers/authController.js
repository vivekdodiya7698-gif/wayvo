const authService = require('../services/authService');
const { success } = require('../utils/apiResponse');

async function register(req, res, next) {
  try {
    const data = await authService.register(req.body || {});
    return success(res, data, 'Account created successfully', 201);
  } catch (err) {
    return next(err);
  }
}

async function login(req, res, next) {
  try {
    const data = await authService.login(req.body || {});
    return success(res, data, 'Signed in successfully');
  } catch (err) {
    return next(err);
  }
}

async function adminLogin(req, res, next) {
  try {
    const data = await authService.adminLogin({
      ...(req.body || {}),
      ipAddress: req.ip,
      userAgent: req.headers['user-agent'] || null,
    });
    return success(res, data, 'Admin signed in successfully');
  } catch (err) {
    return next(err);
  }
}

async function adminLogout(req, res, next) {
  try {
    const data = await authService.adminLogout({
      adminId: req.user?.adminId || req.user?.userId || null,
      adminRole: req.user?.adminRole || null,
      sessionId: req.user?.sessionId || req.body?.sessionId || null,
      refreshToken: req.body?.refreshToken || null,
      deviceInfo: req.headers['user-agent'] || null,
      ipAddress: req.ip,
    });
    return success(res, data, 'Admin signed out cleanly');
  } catch (err) {
    return next(err);
  }
}

async function verifyAdminPassword(req, res, next) {
  try {
    const data = await authService.verifyAdminPassword(
      req.user.adminId || req.user.userId,
      req.body?.password,
    );
    return success(res, data, 'Password confirmed');
  } catch (err) {
    return next(err);
  }
}

async function getAdminProfile(req, res, next) {
  try {
    const admin = await authService.getAdminProfile(req.user.userId);
    return success(res, admin);
  } catch (err) {
    return next(err);
  }
}

async function refresh(req, res, next) {
  try {
    const data = await authService.refreshSession(req.body || {});
    return success(res, data, 'Session refreshed');
  } catch (err) {
    return next(err);
  }
}

async function logout(req, res, next) {
  try {
    await authService.revokeRefreshToken(req.body?.refreshToken);
    return success(res, { loggedOut: true }, 'Signed out');
  } catch (err) {
    return next(err);
  }
}

async function forgotPassword(req, res, next) {
  try {
    const data = await authService.requestPasswordReset(req.body || {});
    return success(res, data, data.message);
  } catch (err) {
    return next(err);
  }
}

async function resetPassword(req, res, next) {
  try {
    const data = await authService.resetPassword(req.body || {});
    return success(res, data, 'Password updated successfully');
  } catch (err) {
    return next(err);
  }
}

async function getProfile(req, res, next) {
  try {
    const user = await authService.getProfile(req.user.userId);
    return success(res, user);
  } catch (err) {
    return next(err);
  }
}

async function updateProfile(req, res, next) {
  try {
    const user = await authService.updateProfile(req.user.userId, req.body || {});
    return success(res, user, 'Profile updated');
  } catch (err) {
    return next(err);
  }
}

async function deactivateAccount(req, res, next) {
  try {
    const data = await authService.deactivateAccount(req.user.userId);
    return success(res, data, 'Account deactivated');
  } catch (err) {
    return next(err);
  }
}

async function deleteAccount(req, res, next) {
  try {
    const data = await authService.deleteAccount(req.user.userId);
    return success(res, data, 'Account scheduled for deletion');
  } catch (err) {
    return next(err);
  }
}

module.exports = {
  register,
  login,
  adminLogin,
  adminLogout,
  verifyAdminPassword,
  getAdminProfile,
  refresh,
  logout,
  forgotPassword,
  resetPassword,
  getProfile,
  updateProfile,
  deactivateAccount,
  deleteAccount,
};
