const crypto = require('crypto');
const env = require('../config/environment');
const { pool } = require('../config/database');
const { AppError } = require('../utils/apiResponse');

// In-memory store ensures live sharing works seamlessly in dev/offline DB setups too.
const activeSessions = new Map();

function hashToken(token) {
  return crypto.createHash('sha256').update(token).digest('hex');
}

function formatSessionResponse(session) {
  const baseUrl = env.trackingBaseUrl.replace(/\/$/, '');
  return {
    shareToken: session.shareToken,
    trackingUrl: `${baseUrl}/${session.shareToken}`,
    tripId: session.tripId,
    tripTitle: session.tripTitle,
    sharerName: session.sharerName,
    isActive: session.isActive && new Date(session.expiresAt).getTime() > Date.now(),
    expiresAt: session.expiresAt,
    lastUpdatedAt: session.lastUpdatedAt,
    latestLocation: session.latestLocation,
    mapConfig: {
      provider: env.mapProvider,
      tileUrlTemplate: env.osmTileUrl,
      attribution: '© OpenStreetMap contributors',
    },
  };
}

async function startSharing({
  userId = null,
  tripId = null,
  tripTitle = 'TripMitra Live Trip',
  sharerName = 'TripMitra Traveller',
  expiresInHours = 4,
  latitude = null,
  longitude = null,
}) {
  if (!userId) {
    throw new AppError('Authentication required to start live GPS sharing', 401);
  }
  // Enforce explicit consent check when user has withdrawn or disabled live sharing
  try {
    const [consentRows] = await pool.query(
      `SELECT u.location_sharing_enabled,
              p.live_location_sharing_consent,
              p.live_location_consent_at
       FROM users u
       LEFT JOIN user_privacy_preferences p ON p.user_id = u.id
       WHERE u.id = ? LIMIT 1`,
      [Number(userId)],
    );
    if (consentRows.length > 0) {
      const c = consentRows[0];
      if (
        Number(c.location_sharing_enabled) === 0 ||
        (c.live_location_consent_at != null && Number(c.live_location_sharing_consent) === 0)
      ) {
        throw new AppError(
          'Live location sharing consent is withdrawn or disabled. Enable consent in Settings -> Permissions & Privacy.',
          403,
        );
      }
    }
  } catch (err) {
    if (err instanceof AppError) throw err;
  }
  if (tripId && Number.isFinite(Number(tripId))) {
    const [tripRows] = await pool.query(
      'SELECT id, user_id FROM trips WHERE id = ? AND deleted_at IS NULL LIMIT 1',
      [Number(tripId)],
    );
    if (tripRows.length === 0) {
      throw new AppError('Trip not found', 404);
    }
    if (Number(tripRows[0].user_id) !== Number(userId)) {
      throw new AppError('Access denied: cannot share another user\'s trip', 403);
    }
  }

  const shareToken = crypto.randomBytes(12).toString('hex');
  const tokenHash = hashToken(shareToken);
  const safeHours = Math.min(24, Math.max(0.5, Number(expiresInHours) || 4));
  const expiresAtDate = new Date(Date.now() + safeHours * 3600 * 1000);

  let dbShareId = null;
  if (userId && tripId && Number.isFinite(Number(tripId))) {
    try {
      const [result] = await pool.query(
        `INSERT INTO trip_shares (trip_id, owner_user_id, token_hash, is_active, expires_at)
         VALUES (?, ?, ?, TRUE, ?)`,
        [Number(tripId), Number(userId), tokenHash, expiresAtDate],
      );
      dbShareId = result.insertId;
    } catch (_) {}
  }

  const nowIso = new Date().toISOString();
  const hasInitialCoords =
    Number.isFinite(Number(latitude)) && Number.isFinite(Number(longitude));

  const session = {
    shareToken,
    tokenHash,
    dbShareId,
    ownerUserId: Number(userId),
    tripId: tripId ? String(tripId) : null,
    tripTitle: String(tripTitle || 'TripMitra Live Trip'),
    sharerName: String(sharerName || 'TripMitra Traveller'),
    isActive: true,
    expiresAt: expiresAtDate.toISOString(),
    lastUpdatedAt: hasInitialCoords ? nowIso : null,
    latestLocation: hasInitialCoords
      ? {
          latitude: Number(latitude),
          longitude: Number(longitude),
          speedKmh: 0,
          accuracyM: null,
          recordedAt: nowIso,
        }
      : null,
  };

  activeSessions.set(shareToken, session);
  return formatSessionResponse(session);
}

async function updateLocation({
  token,
  userId = null,
  latitude,
  longitude,
  speedKmh = null,
  accuracyM = null,
}) {
  if (!userId) {
    throw new AppError('Authentication required', 401);
  }
  const session = activeSessions.get(token);
  if (!session) {
    throw new AppError('Tracking session not found or expired', 404);
  }
  if (Number(session.ownerUserId) !== Number(userId)) {
    throw new AppError('Access denied: you do not own this live sharing session', 403);
  }
  if (!session.isActive || new Date(session.expiresAt).getTime() <= Date.now()) {
    session.isActive = false;
    throw new AppError('Live sharing session has expired or been stopped', 410);
  }

  const lat = Number(latitude);
  const lng = Number(longitude);
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
    throw new AppError('Valid latitude and longitude are required', 400);
  }

  const now = new Date();
  const loc = {
    latitude: lat,
    longitude: lng,
    speedKmh: speedKmh !== null && Number.isFinite(Number(speedKmh)) ? Number(speedKmh) : null,
    accuracyM: accuracyM !== null && Number.isFinite(Number(accuracyM)) ? Number(accuracyM) : null,
    recordedAt: now.toISOString(),
  };

  session.latestLocation = loc;
  session.lastUpdatedAt = loc.recordedAt;

  if (session.dbShareId) {
    try {
      await pool.query(
        `INSERT INTO shared_location_updates (trip_share_id, latitude, longitude, speed_kmh, recorded_at)
         VALUES (?, ?, ?, ?, ?)`,
        [session.dbShareId, lat, lng, loc.speedKmh, now],
      );
    } catch (_) {}
  }

  return formatSessionResponse(session);
}

async function stopSharing({ token, userId = null }) {
  if (!userId) {
    throw new AppError('Authentication required', 401);
  }
  const session = activeSessions.get(token);
  if (!session) {
    throw new AppError('Tracking session not found', 404);
  }
  if (Number(session.ownerUserId) !== Number(userId)) {
    throw new AppError('Access denied: you do not own this live sharing session', 403);
  }
  session.isActive = false;

  if (session.dbShareId) {
    try {
      await pool.query(
        'UPDATE trip_shares SET is_active = FALSE, revoked_at = NOW() WHERE id = ?',
        [session.dbShareId],
      );
    } catch (_) {}
  }

  return formatSessionResponse(session);
}

async function getSession({ token }) {
  const session = activeSessions.get(token);
  if (session) {
    return formatSessionResponse(session);
  }

  // Fallback: check DB by tokenHash if server restarted
  try {
    const tokenHash = hashToken(token);
    const [rows] = await pool.query(
      `SELECT ts.*, t.title AS trip_title, u.name AS sharer_name
       FROM trip_shares ts
       JOIN trips t ON t.id = ts.trip_id
       JOIN users u ON u.id = ts.owner_user_id
       WHERE ts.token_hash = ? LIMIT 1`,
      [tokenHash],
    );
    if (rows.length > 0) {
      const share = rows[0];
      const [locs] = await pool.query(
        `SELECT latitude, longitude, speed_kmh, recorded_at
         FROM shared_location_updates
         WHERE trip_share_id = ?
         ORDER BY recorded_at DESC LIMIT 1`,
        [share.id],
      );
      const latest = locs[0]
        ? {
            latitude: Number(locs[0].latitude),
            longitude: Number(locs[0].longitude),
            speedKmh: locs[0].speed_kmh !== null ? Number(locs[0].speed_kmh) : null,
            accuracyM: null,
            recordedAt: new Date(locs[0].recorded_at).toISOString(),
          }
        : null;

      return formatSessionResponse({
        shareToken: token,
        tripId: String(share.trip_id),
        tripTitle: share.trip_title,
        sharerName: share.sharer_name,
        isActive: Boolean(share.is_active),
        expiresAt: new Date(share.expires_at).toISOString(),
        lastUpdatedAt: latest?.recordedAt || null,
        latestLocation: latest,
      });
    }
  } catch (_) {}

  throw new AppError('Tracking session not found', 404);
}

async function stopAllSharesForUser(userId) {
  if (!userId) return 0;
  let stopped = 0;
  for (const [, session] of activeSessions.entries()) {
    if (Number(session.ownerUserId) === Number(userId) && session.isActive) {
      session.isActive = false;
      stopped += 1;
    }
  }
  try {
    await pool.query(
      'UPDATE trip_shares SET is_active = FALSE, revoked_at = NOW() WHERE owner_user_id = ? AND is_active = TRUE',
      [Number(userId)],
    );
  } catch (_) {}
  return stopped;
}

module.exports = {
  startSharing,
  updateLocation,
  stopSharing,
  stopAllSharesForUser,
  getSession,
};
