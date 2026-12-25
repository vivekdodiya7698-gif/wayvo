const express = require('express');
const ctrl = require('../controllers/adminPlatformController');
const authController = require('../controllers/authController');
const destinationInfoService = require('../services/destinationInfoService');
const tripExpenseService = require('../services/tripExpenseService');
const weatherTestService = require('../services/weatherTestService');
const adminSvc = require('../services/adminPlatformService');
const { success } = require('../utils/apiResponse');
const { requireAuth } = require('../middleware/authMiddleware');
const { requireAdmin, requireAdminRole, requireAdminPermission } = require('../middleware/adminMiddleware');
const { ALL_PERMISSION_KEYS, DEFAULT_ROLE_PERMISSIONS, hasAdminPermission } = require('../utils/adminPermissions');

function requireWeatherTestingAccess(req, res, next) {
  if (
    req.user?.adminRole === 'super_admin' ||
    hasAdminPermission(req.user, 'weather') ||
    hasAdminPermission(req.user, 'api_providers')
  ) {
    return next();
  }
  return res.status(403).json({
    success: false,
    message: '403 Forbidden: Super Admin or authorized Weather/API Admin access required.',
  });
}

const router = express.Router();

// Admin auth & isolated multi-session endpoints (backed by `admins` + `admin_refresh_tokens`)
router.post('/auth/login', authController.adminLogin);
router.post('/auth/refresh', authController.refresh);
router.post('/auth/logout', requireAuth, requireAdmin, authController.adminLogout);
router.post('/auth/verify-password', requireAuth, requireAdmin, authController.verifyAdminPassword);
router.get('/auth/me', requireAuth, requireAdmin, authController.getAdminProfile);

// All routes below require authenticated admin
router.use(requireAuth, requireAdmin);

// 1. Dashboard Overview
router.get('/dashboard', requireAdminPermission('dashboard'), ctrl.getDashboard);

// 2. Users & Trips & Support
router.get('/users', requireAdminPermission('users'), ctrl.listUsers);
router.patch('/users/:id', requireAdminPermission('users'), ctrl.updateUserStatus);
router.get('/trips', requireAdminPermission('trips'), ctrl.listTrips);
router.get('/expense-categories', requireAdminPermission('trips'), async (req, res, next) => {
  try {
    return success(res, await tripExpenseService.listExpenseCategories({ includeInactive: true }));
  } catch (err) {
    return next(err);
  }
});
router.post('/expense-categories', requireAdminPermission('trips'), async (req, res, next) => {
  try {
    const items = await tripExpenseService.upsertExpenseCategory(req.body || {});
    return success(res, items, 'Expense category saved', 201);
  } catch (err) {
    return next(err);
  }
});
router.put('/expense-categories/:id', requireAdminPermission('trips'), async (req, res, next) => {
  try {
    const items = await tripExpenseService.upsertExpenseCategory({ ...(req.body || {}), id: req.params.id });
    return success(res, items, 'Expense category updated');
  } catch (err) {
    return next(err);
  }
});
router.delete('/expense-categories/:id', requireAdminPermission('trips'), async (req, res, next) => {
  try {
    const items = await tripExpenseService.deleteExpenseCategory(req.params.id);
    return success(res, items, 'Expense category deactivated/removed');
  } catch (err) {
    return next(err);
  }
});
router.get('/support', requireAdminPermission('support'), ctrl.listSupportTickets);
router.patch('/support/:id', requireAdminPermission('support'), ctrl.updateSupportTicket);

// 3. Destinations, CMS, Notifications
router.get('/destinations/taxonomies', ctrl.getTaxonomies);
router.get('/destinations/export-csv', requireAdminPermission('destinations'), ctrl.exportDestinationsCsv);
router.post('/destinations/import-csv', requireAdminPermission('destinations'), ctrl.importDestinationsCsv);
router.get('/destinations', requireAdminPermission('destinations'), ctrl.listDestinations);
router.post('/destinations', requireAdminPermission('destinations'), ctrl.createDestination);
router.put('/destinations/:id', requireAdminPermission('destinations'), ctrl.updateDestination);
router.delete('/destinations/:id', requireAdminPermission('destinations'), ctrl.deleteDestination);

router.get('/destinations/:id/special-info', async (req, res, next) => {
  try {
    return success(
      res,
      await destinationInfoService.getDestinationSpecialInfo(req.params.id, {
        includeUnpublished: true,
      }),
    );
  } catch (err) {
    return next(err);
  }
});
router.put(
  '/destinations/:id/special-info',
  requireAdminRole('content_admin', 'super_admin'),
  async (req, res, next) => {
    try {
      const data = await destinationInfoService.upsertSpecialInfo(
        req.user.userId,
        req.params.id,
        req.body || {},
      );
      await adminSvc.recordAdminAudit(
        req.user.userId,
        'upsert_special_info',
        'destination_special_info',
        req.params.id,
        { languageCode: req.body?.languageCode || 'en' },
      );
      return success(res, data, 'Destination special information saved');
    } catch (err) {
      return next(err);
    }
  },
);
router.get('/destinations/:id/schedule', async (req, res, next) => {
  try {
    return success(
      res,
      await destinationInfoService.getDestinationScheduleBundle(req.params.id),
    );
  } catch (err) {
    return next(err);
  }
});
router.put(
  '/destinations/:id/schedule',
  requireAdminRole('content_admin', 'super_admin'),
  async (req, res, next) => {
    try {
      const data = await destinationInfoService.upsertScheduleBundle(
        req.user.userId,
        req.params.id,
        req.body || {},
      );
      await adminSvc.recordAdminAudit(
        req.user.userId,
        'upsert_schedule',
        'destination_schedule',
        req.params.id,
      );
      return success(res, data, 'Visiting schedule updated');
    } catch (err) {
      return next(err);
    }
  },
);

router.get('/content', requireAdminPermission('cms'), ctrl.getCms);
router.post('/content/banners', requireAdminPermission('cms'), ctrl.createBanner);
router.put('/content/banners/:id', requireAdminPermission('cms'), ctrl.updateBanner);
router.delete('/content/banners/:id', requireAdminPermission('cms'), ctrl.deleteBanner);
router.put('/content/pages', requireAdminPermission('cms'), ctrl.upsertContentPage);

router.get('/notifications', requireAdminPermission('notifications'), ctrl.listNotifications);
router.post('/notifications', requireAdminPermission('notifications'), ctrl.createNotification);

// 4. Weather, Maps, Feature Control, App Settings
router.get('/weather', requireAdminPermission('weather'), (req, res, next) => {
  req.query.category = 'weather';
  return ctrl.getSettings(req, res, next);
});
router.put('/weather', requireAdminPermission('weather'), (req, res, next) => {
  req.body = { ...req.body, category: 'weather' };
  return ctrl.updateSettings(req, res, next);
});

// 4b. Manual Weather Testing (isolated simulation — never mutates live weather cache or history)
router.get('/weather/testing', requireWeatherTestingAccess, (req, res) => {
  return success(res, weatherTestService.getAdminStatus(), 'Weather testing status fetched');
});
router.post('/weather/testing/apply', requireWeatherTestingAccess, async (req, res, next) => {
  try {
    const result = await weatherTestService.applyTestWeather(req.user, req.body || {});
    return success(res, result, 'TEST WEATHER MODE activated', 201);
  } catch (err) {
    return next(err);
  }
});
router.post('/weather/testing/test-alert', requireWeatherTestingAccess, async (req, res, next) => {
  try {
    const alert = await weatherTestService.triggerTestAlert(req.user, req.body || {});
    return success(res, alert, 'Sample TEST alert generated');
  } catch (err) {
    return next(err);
  }
});
router.post('/weather/testing/reset', requireWeatherTestingAccess, async (req, res, next) => {
  try {
    const result = await weatherTestService.resetToLiveWeather(req.user);
    return success(res, result, 'Reset to Live Weather complete');
  } catch (err) {
    return next(err);
  }
});
router.get('/maps', requireAdminPermission('maps'), (req, res, next) => {
  req.query.category = 'map';
  return ctrl.getSettings(req, res, next);
});
router.put('/maps', requireAdminPermission('maps'), (req, res, next) => {
  req.body = { ...req.body, category: 'map' };
  return ctrl.updateSettings(req, res, next);
});

router.get('/features', requireAdminPermission('features'), ctrl.listFeatureFlags);
router.put('/features/:flagKey', requireAdminPermission('features'), ctrl.toggleFeatureFlag);

router.get('/settings', requireAdminPermission('settings'), ctrl.getSettings);
router.put('/settings', requireAdminPermission('settings'), ctrl.updateSettings);

// 5. API Management, Credentials Vault, Usage, Logs, Costs (Super Admin OR API Admin WITH explicit permission!)
router.get('/api-providers', requireAdminPermission('api_providers'), ctrl.listApiProviders);
router.post('/api-providers', requireAdminPermission('api_providers'), ctrl.createApiProvider);
router.put('/api-providers/:id', requireAdminPermission('api_providers'), ctrl.updateApiProvider);
router.post('/api-providers/:id/test', requireAdminPermission('api_providers'), ctrl.testApiProvider);
router.post('/api-credentials', requireAdminPermission('api_credentials'), ctrl.saveApiCredential);
router.get('/api-usage', requireAdminPermission('api_usage'), ctrl.getApiUsage);
router.get('/api-logs', requireAdminPermission('api_logs'), ctrl.listApiLogs);
router.get('/api-logs/export-csv', requireAdminPermission('api_logs'), ctrl.exportApiLogsCsv);
router.get('/api-alerts', requireAdminPermission('api_costs'), ctrl.listApiAlerts);
router.patch('/api-alerts/:id/ack', requireAdminPermission('api_costs'), ctrl.acknowledgeAlert);

// 6. Audit Logs, System Health & Super Admin Account/Session Management
router.get('/audit-logs', requireAdminPermission('audit_logs'), ctrl.listAuditLogs);
router.get('/system-health', requireAdminPermission('system_health'), ctrl.getSystemHealth);
router.get('/permissions-meta', requireAdminRole('super_admin'), (req, res) => {
  return success(res, {
    allPermissions: ALL_PERMISSION_KEYS,
    roleDefaults: DEFAULT_ROLE_PERMISSIONS,
  });
});
router.get('/admins', requireAdminPermission('admins'), ctrl.listAdmins);
router.post('/admins', requireAdminPermission('admins'), ctrl.upsertAdmin);
router.get('/admins/:id/sessions', requireAdminPermission('admins'), async (req, res, next) => {
  try {
    return success(res, await adminSvc.listAdminSessions(req.params.id));
  } catch (err) {
    return next(err);
  }
});
router.post('/admins/:id/revoke-sessions', requireAdminPermission('admins'), async (req, res, next) => {
  try {
    return success(
      res,
      await adminSvc.revokeAdminSessions(req.user.userId, req.params.id),
      'All active sessions for this admin have been revoked',
    );
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
