const trackingService = require('../services/trackingService');
const { success } = require('../utils/apiResponse');

async function startSharing(req, res, next) {
  try {
    const body = req.body || {};
    const session = await trackingService.startSharing({
      userId: req.user.userId,
      tripId: body.tripId,
      tripTitle: body.tripTitle,
      sharerName: body.sharerName || req.user.name,
      expiresInHours: body.expiresInHours,
      latitude: body.latitude,
      longitude: body.longitude,
    });
    return success(res, session, 'Live GPS sharing started', 201);
  } catch (err) {
    return next(err);
  }
}

async function updateLocation(req, res, next) {
  try {
    const token = req.params.token;
    const body = req.body || {};
    const session = await trackingService.updateLocation({
      token,
      userId: req.user.userId,
      latitude: body.latitude,
      longitude: body.longitude,
      speedKmh: body.speedKmh,
      accuracyM: body.accuracyM,
    });

    const io = req.app.get('io');
    if (io) {
      io.to(`track:${token}`).emit('tracking:location', {
        shareToken: token,
        ...session.latestLocation,
        lastUpdatedAt: session.lastUpdatedAt,
        isActive: session.isActive,
      });
    }

    return success(res, session, 'Location updated');
  } catch (err) {
    return next(err);
  }
}

async function stopSharing(req, res, next) {
  try {
    const token = req.params.token;
    const session = await trackingService.stopSharing({
      token,
      userId: req.user.userId,
    });

    const io = req.app.get('io');
    if (io) {
      io.to(`track:${token}`).emit('tracking:stopped', {
        shareToken: token,
        isActive: false,
      });
    }

    return success(res, session, 'Live GPS sharing stopped');
  } catch (err) {
    return next(err);
  }
}

async function getSession(req, res, next) {
  try {
    const session = await trackingService.getSession({ token: req.params.token });
    return success(res, session);
  } catch (err) {
    return next(err);
  }
}

module.exports = {
  startSharing,
  updateLocation,
  stopSharing,
  getSession,
};
