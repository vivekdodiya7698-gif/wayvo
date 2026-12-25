const ALL_PERMISSION_KEYS = [
  'dashboard',
  'users',
  'destinations',
  'images',
  'hotels',
  'restaurants',
  'trips',
  'weather',
  'maps',
  'api_providers',
  'api_credentials',
  'api_usage',
  'api_logs',
  'api_costs',
  'cms',
  'notifications',
  'features',
  'settings',
  'support',
  'audit_logs',
  'system_health',
  'admins',
];

const DEFAULT_ROLE_PERMISSIONS = {
  super_admin: [...ALL_PERMISSION_KEYS],
  content_admin: [
    'dashboard',
    'destinations',
    'images',
    'hotels',
    'restaurants',
    'cms',
    'notifications',
  ],
  support_admin: [
    'dashboard',
    'users',
    'trips',
    'support',
    'notifications',
  ],
  // API Admin starts with dashboard only; API permissions must be explicitly granted by Super Admin
  api_admin: ['dashboard'],
};

function parseCustomPermissions(rawJson) {
  if (!rawJson) return null;
  try {
    const parsed = typeof rawJson === 'string' ? JSON.parse(rawJson) : rawJson;
    if (Array.isArray(parsed)) {
      return parsed
        .map(String)
        .filter((k) => ALL_PERMISSION_KEYS.includes(k));
    }
  } catch (_) {}
  return null;
}

function resolveEffectivePermissions(adminRole, rawPermissionsJson = null) {
  if (adminRole === 'super_admin') {
    return [...ALL_PERMISSION_KEYS];
  }
  const custom = parseCustomPermissions(rawPermissionsJson);
  if (custom !== null) {
    return Array.from(new Set(['dashboard', ...custom]));
  }
  return [...(DEFAULT_ROLE_PERMISSIONS[adminRole] || ['dashboard'])];
}

function hasAdminPermission(adminUser, permKey) {
  if (!adminUser) return false;
  if (adminUser.adminRole === 'super_admin') return true;
  const perms = Array.isArray(adminUser.permissions)
    ? adminUser.permissions
    : resolveEffectivePermissions(adminUser.adminRole);
  return perms.includes(permKey);
}

module.exports = {
  ALL_PERMISSION_KEYS,
  DEFAULT_ROLE_PERMISSIONS,
  parseCustomPermissions,
  resolveEffectivePermissions,
  hasAdminPermission,
};
