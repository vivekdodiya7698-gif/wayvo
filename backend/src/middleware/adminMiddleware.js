const { fail } = require('../utils/apiResponse');
const { hasAdminPermission } = require('../utils/adminPermissions');

function resolveEffectiveAdminRole(user) {
  if (!user) return 'none';
  if (user.adminRole && user.adminRole !== 'none') return user.adminRole;
  if (user.role === 'admin') return 'super_admin';
  return 'none';
}

function requireAdmin(req, res, next) {
  const effective = resolveEffectiveAdminRole(req.user);
  if (effective === 'none') {
    return fail(res, 'Admin privileges required', 403);
  }
  req.adminRole = effective;
  return next();
}

function requireAdminRole(...allowedRoles) {
  return (req, res, next) => {
    const effective = resolveEffectiveAdminRole(req.user);
    if (effective === 'none') {
      return fail(res, 'Admin privileges required', 403);
    }
    if (effective === 'super_admin' || allowedRoles.includes(effective)) {
      req.adminRole = effective;
      return next();
    }
    return fail(
      res,
      `Insufficient role permissions (${effective} cannot access this module)`,
      403,
    );
  };
}

function requireAdminPermission(permKey) {
  return (req, res, next) => {
    const effective = resolveEffectiveAdminRole(req.user);
    if (effective === 'none') {
      return fail(res, 'Admin privileges required', 403);
    }
    if (hasAdminPermission(req.user, permKey)) {
      req.adminRole = effective;
      return next();
    }
    return fail(
      res,
      `Permission denied: '${permKey}' access has not been granted to ${effective}`,
      403,
    );
  };
}

module.exports = {
  requireAdmin,
  requireAdminRole,
  requireAdminPermission,
  resolveEffectiveAdminRole,
};
