const { pool } = require('../config/database');
const { AppError } = require('../utils/apiResponse');
const trackingService = require('./trackingService');

const CURRENT_CONSENT_VERSION = '1.0';

const DEFAULT_PRIVACY_POLICY =
  'TripMitra AI only accesses optional permissions (Location, Notifications, Camera, Photos, Microphone, File Export) when you use those specific features. '
  + 'We do not store a continuous GPS breadcrumb trail. Live location sharing uses explicit consent and unguessable expiring links that you can stop anytime.';

const DEFAULT_TERMS =
  'TripMitra AI provides route, weather, and travel planning tools on an informational basis. Always follow local traffic and safety advisories. '
  + 'Optional permissions can be revoked at any time in Settings -> Permissions & Privacy without losing access to core trip planning.';

async function ensureUserPrivacyRow(connOrPool, userId) {
  await connOrPool.query(
    `INSERT IGNORE INTO user_privacy_preferences (user_id, consent_version)
     VALUES (?, ?)`,
    [Number(userId), CURRENT_CONSENT_VERSION],
  );
}

function formatPrivacyRow(row) {
  return {
    userId: Number(row.user_id),
    permissionsIntroCompleted: Boolean(row.permissions_intro_completed),
    permissionsIntroSkipped: Boolean(row.permissions_intro_skipped),
    permissionsIntroCompletedAt: row.permissions_intro_completed_at
      ? new Date(row.permissions_intro_completed_at).toISOString()
      : null,
    liveLocationSharingConsent: Boolean(row.live_location_sharing_consent),
    liveLocationConsentAt: row.live_location_consent_at
      ? new Date(row.live_location_consent_at).toISOString()
      : null,
    backgroundLocationConsent: Boolean(row.background_location_consent),
    backgroundLocationConsentAt: row.background_location_consent_at
      ? new Date(row.background_location_consent_at).toISOString()
      : null,
    weatherAlertsConsent: Boolean(row.weather_alerts_consent),
    weatherAlertsConsentAt: row.weather_alerts_consent_at
      ? new Date(row.weather_alerts_consent_at).toISOString()
      : null,
    voiceAssistantConsent: Boolean(row.voice_assistant_consent),
    voiceAssistantConsentAt: row.voice_assistant_consent_at
      ? new Date(row.voice_assistant_consent_at).toISOString()
      : null,
    analyticsConsent: Boolean(row.analytics_consent),
    consentVersion: row.consent_version || CURRENT_CONSENT_VERSION,
    updatedAt: row.updated_at ? new Date(row.updated_at).toISOString() : null,
  };
}

async function getPrivacyConsents(userId) {
  await ensureUserPrivacyRow(pool, userId);
  const [rows] = await pool.query(
    'SELECT * FROM user_privacy_preferences WHERE user_id = ? LIMIT 1',
    [Number(userId)],
  );
  const [logs] = await pool.query(
    `SELECT id, consent_type, granted, consent_version, source, created_at
     FROM user_consent_logs
     WHERE user_id = ?
     ORDER BY created_at DESC, id DESC
     LIMIT 25`,
    [Number(userId)],
  );

  // Pull published Privacy Policy & Terms from CMS if available
  const [cmsRows] = await pool.query(
    `SELECT content_key, title, body
     FROM app_content
     WHERE is_published = 1 AND content_key IN ('privacy_policy', 'terms_conditions')`,
  );
  let privacyPolicy = DEFAULT_PRIVACY_POLICY;
  let termsConditions = DEFAULT_TERMS;
  for (const r of cmsRows) {
    if (r.content_key === 'privacy_policy' && r.body) privacyPolicy = r.body;
    if (r.content_key === 'terms_conditions' && r.body) termsConditions = r.body;
  }

  return {
    preferences: formatPrivacyRow(rows[0]),
    consentHistory: logs.map((l) => ({
      id: l.id,
      consentType: l.consent_type,
      granted: Boolean(l.granted),
      consentVersion: l.consent_version,
      source: l.source,
      createdAt: l.created_at ? new Date(l.created_at).toISOString() : null,
    })),
    policies: {
      consentVersion: CURRENT_CONSENT_VERSION,
      privacyPolicy,
      termsConditions,
    },
  };
}

async function completePermissionsIntro(userId, { skipped = false, consentVersion } = {}) {
  const version = String(consentVersion || CURRENT_CONSENT_VERSION).slice(0, 32);
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    await ensureUserPrivacyRow(conn, userId);
    await conn.query(
      `UPDATE user_privacy_preferences
       SET permissions_intro_completed = 1,
           permissions_intro_skipped = ?,
           permissions_intro_completed_at = NOW(),
           consent_version = ?
       WHERE user_id = ?`,
      [skipped ? 1 : 0, version, Number(userId)],
    );
    await conn.query(
      `INSERT INTO user_consent_logs (user_id, consent_type, granted, consent_version, source)
       VALUES (?, 'permissions_intro', ?, ?, 'intro_screen')`,
      [Number(userId), skipped ? 0 : 1, version],
    );
    await conn.commit();
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
  return getPrivacyConsents(userId);
}

async function updatePrivacyConsents(userId, body = {}) {
  const version = String(body.consentVersion || CURRENT_CONSENT_VERSION).slice(0, 32);
  const source = String(body.source || 'settings').slice(0, 64);

  const updates = [];
  const params = [];
  const logEntries = [];

  if (typeof body.liveLocationSharingConsent === 'boolean') {
    updates.push('live_location_sharing_consent = ?, live_location_consent_at = NOW()');
    params.push(body.liveLocationSharingConsent ? 1 : 0);
    logEntries.push(['live_location_sharing', body.liveLocationSharingConsent]);
  }
  if (typeof body.backgroundLocationConsent === 'boolean') {
    updates.push('background_location_consent = ?, background_location_consent_at = NOW()');
    params.push(body.backgroundLocationConsent ? 1 : 0);
    logEntries.push(['background_location', body.backgroundLocationConsent]);
  }
  if (typeof body.weatherAlertsConsent === 'boolean') {
    updates.push('weather_alerts_consent = ?, weather_alerts_consent_at = NOW()');
    params.push(body.weatherAlertsConsent ? 1 : 0);
    logEntries.push(['weather_alerts', body.weatherAlertsConsent]);
  }
  if (typeof body.voiceAssistantConsent === 'boolean') {
    updates.push('voice_assistant_consent = ?, voice_assistant_consent_at = NOW()');
    params.push(body.voiceAssistantConsent ? 1 : 0);
    logEntries.push(['voice_assistant', body.voiceAssistantConsent]);
  }
  if (typeof body.analyticsConsent === 'boolean') {
    updates.push('analytics_consent = ?');
    params.push(body.analyticsConsent ? 1 : 0);
    logEntries.push(['analytics', body.analyticsConsent]);
  }

  if (updates.length === 0) {
    throw new AppError('At least one valid consent preference must be supplied', 400);
  }

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    await ensureUserPrivacyRow(conn, userId);
    updates.push('consent_version = ?');
    params.push(version, Number(userId));
    await conn.query(
      `UPDATE user_privacy_preferences SET ${updates.join(', ')} WHERE user_id = ?`,
      params,
    );

    if (typeof body.liveLocationSharingConsent === 'boolean') {
      await conn.query(
        'UPDATE users SET location_sharing_enabled = ? WHERE id = ?',
        [body.liveLocationSharingConsent ? 1 : 0, Number(userId)],
      );
    }
    if (typeof body.weatherAlertsConsent === 'boolean') {
      await conn.query(
        'UPDATE users SET alerts_enabled = ? WHERE id = ?',
        [body.weatherAlertsConsent ? 1 : 0, Number(userId)],
      );
    }

    for (const [type, granted] of logEntries) {
      await conn.query(
        `INSERT INTO user_consent_logs (user_id, consent_type, granted, consent_version, source)
         VALUES (?, ?, ?, ?, ?)`,
        [Number(userId), type, granted ? 1 : 0, version, source],
      );
    }
    await conn.commit();
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }

  // If live location sharing consent was withdrawn, immediately revoke active shares for this user
  if (body.liveLocationSharingConsent === false) {
    await trackingService.stopAllSharesForUser(userId);
  }

  return getPrivacyConsents(userId);
}

async function withdrawConsent(userId, { consentType, source = 'settings' } = {}) {
  const map = {
    live_location_sharing: { liveLocationSharingConsent: false, source },
    background_location: { backgroundLocationConsent: false, source },
    weather_alerts: { weatherAlertsConsent: false, source },
    voice_assistant: { voiceAssistantConsent: false, source },
    analytics: { analyticsConsent: false, source },
  };
  const payload = map[consentType];
  if (!payload) {
    throw new AppError('Invalid consentType to withdraw', 400);
  }
  return updatePrivacyConsents(userId, payload);
}

module.exports = {
  CURRENT_CONSENT_VERSION,
  getPrivacyConsents,
  completePermissionsIntro,
  updatePrivacyConsents,
  withdrawConsent,
};
