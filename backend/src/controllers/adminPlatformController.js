const adminSvc = require('../services/adminPlatformService');
const { success } = require('../utils/apiResponse');

const wrap = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);

exports.getDashboard = wrap(async (req, res) => {
  return success(res, await adminSvc.getDashboardOverview());
});

exports.listUsers = wrap(async (req, res) => {
  return success(res, await adminSvc.listUsers(req.query));
});

exports.updateUserStatus = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.updateUserStatus(req.user.userId, req.params.id, req.body || {}),
    'User status updated',
  );
});

exports.listDestinations = wrap(async (req, res) => {
  return success(res, await adminSvc.listAdminDestinations(req.query));
});

exports.getTaxonomies = wrap(async (req, res) => {
  return success(res, await adminSvc.getDestinationTaxonomies());
});

exports.createDestination = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.createDestination(req.user.userId, req.body || {}),
    'Destination created',
    201,
  );
});

exports.updateDestination = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.updateDestination(req.user.userId, req.params.id, req.body || {}),
    'Destination updated',
  );
});

exports.deleteDestination = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.deleteDestinationWithCheck(req.user.userId, req.params.id),
    'Destination removed',
  );
});

exports.exportDestinationsCsv = wrap(async (req, res) => {
  const csv = await adminSvc.exportDestinationsCsv();
  res.setHeader('Content-Type', 'text/csv; charset=utf-8');
  res.setHeader('Content-Disposition', 'attachment; filename="destinations.csv"');
  return res.send(csv);
});

exports.importDestinationsCsv = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.importDestinationsCsv(req.user.userId, req.body?.csvText || ''),
    'CSV imported',
  );
});

exports.listTrips = wrap(async (req, res) => {
  return success(res, await adminSvc.listAdminTrips(req.query));
});

exports.listApiProviders = wrap(async (req, res) => {
  return success(res, await adminSvc.listApiProviders());
});

exports.createApiProvider = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.upsertApiProvider(req.user.userId, null, req.body || {}),
    'API provider created',
    201,
  );
});

exports.updateApiProvider = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.upsertApiProvider(req.user.userId, req.params.id, req.body || {}),
    'API provider updated',
  );
});

exports.saveApiCredential = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.saveApiCredential(req.user.userId, req.body || {}),
    'Encrypted credential saved',
  );
});

exports.testApiProvider = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.testApiProviderConnection(req.user.userId, req.params.id),
    'Connectivity test completed',
  );
});

exports.getApiUsage = wrap(async (req, res) => {
  return success(res, await adminSvc.getApiUsageAnalytics(req.query));
});

exports.listApiLogs = wrap(async (req, res) => {
  return success(res, await adminSvc.listApiLogs(req.query));
});

exports.exportApiLogsCsv = wrap(async (req, res) => {
  const csv = await adminSvc.exportApiLogsCsv(req.query);
  res.setHeader('Content-Type', 'text/csv; charset=utf-8');
  res.setHeader('Content-Disposition', 'attachment; filename="api_usage_logs.csv"');
  return res.send(csv);
});

exports.listApiAlerts = wrap(async (req, res) => {
  return success(res, await adminSvc.listApiAlerts());
});

exports.acknowledgeAlert = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.acknowledgeApiAlert(req.user.userId, req.params.id),
    'Alert acknowledged',
  );
});

exports.getSettings = wrap(async (req, res) => {
  return success(res, await adminSvc.getSettingsByCategory(req.query.category || null));
});

exports.updateSettings = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.updateSettingsBulk(
      req.user.userId,
      req.body?.entries || [],
      req.body?.category || 'general',
    ),
    'Settings updated',
  );
});

exports.listFeatureFlags = wrap(async (req, res) => {
  return success(res, await adminSvc.listFeatureFlags());
});

exports.toggleFeatureFlag = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.toggleFeatureFlag(
      req.user.userId,
      req.params.flagKey,
      Boolean(req.body?.isEnabled),
      req.app.get('io'),
    ),
    'Feature flag updated',
  );
});

exports.getCms = wrap(async (req, res) => {
  return success(res, await adminSvc.getCmsData());
});

exports.createBanner = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.upsertBanner(req.user.userId, null, req.body || {}),
    'Banner created',
    201,
  );
});

exports.updateBanner = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.upsertBanner(req.user.userId, req.params.id, req.body || {}),
    'Banner updated',
  );
});

exports.deleteBanner = wrap(async (req, res) => {
  return success(res, await adminSvc.deleteBanner(req.user.userId, req.params.id), 'Banner deleted');
});

exports.upsertContentPage = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.upsertContentPage(req.user.userId, req.body || {}),
    'CMS content saved',
  );
});

exports.listNotifications = wrap(async (req, res) => {
  return success(res, await adminSvc.listAppNotifications());
});

exports.createNotification = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.createAppNotification(req.user.userId, req.body || {}, req.app.get('io')),
    'Notification processed',
    201,
  );
});

exports.listSupportTickets = wrap(async (req, res) => {
  return success(res, await adminSvc.listSupportTickets());
});

exports.updateSupportTicket = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.updateSupportTicket(req.user.userId, req.params.id, req.body || {}),
    'Support ticket updated',
  );
});

exports.listAuditLogs = wrap(async (req, res) => {
  return success(res, await adminSvc.listAuditLogs());
});

exports.getSystemHealth = wrap(async (req, res) => {
  return success(res, await adminSvc.getSystemHealth());
});

exports.listAdmins = wrap(async (req, res) => {
  return success(res, await adminSvc.listAdmins());
});

exports.upsertAdmin = wrap(async (req, res) => {
  return success(
    res,
    await adminSvc.createOrUpdateAdmin(req.user.userId, req.body || {}),
    'Admin account updated',
    201,
  );
});
