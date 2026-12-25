const jwt = require('jsonwebtoken');
const { Server } = require('socket.io');
const env = require('../config/environment');
const trackingService = require('../services/trackingService');

function initTrackingSocket(httpServer) {
  const io = new Server(httpServer, {
    cors: {
      origin: env.frontendUrl === '*' ? '*' : '*',
      methods: ['GET', 'POST'],
    },
  });

  // Extract verified JWT when connected by mobile client or authenticated user
  io.use((socket, next) => {
    try {
      const rawAuth =
        socket.handshake.auth?.token ||
        (socket.handshake.headers?.authorization || '').replace(/^Bearer\s+/i, '');
      if (rawAuth && String(rawAuth).trim()) {
        const decoded = jwt.verify(String(rawAuth).trim(), env.jwtSecret);
        socket.user = {
          userId: decoded.userId,
          role: decoded.role,
          accountType: decoded.accountType || 'user',
        };
      } else {
        socket.user = null;
      }
    } catch (_) {
      socket.user = null;
    }
    next();
  });

  io.on('connection', (socket) => {
    // Reject unauthorized subscriptions to private user/trip channels
    socket.on('user:subscribe', (targetUserId) => {
      if (!socket.user || Number(socket.user.userId) !== Number(targetUserId)) {
        socket.emit('tracking:error', {
          code: 'UNAUTHORIZED',
          message: 'Unauthorized private user subscription rejected',
        });
        return;
      }
      socket.join(`user:${socket.user.userId}`);
    });

    socket.on('tracking:join', async (shareToken) => {
      if (typeof shareToken !== 'string' || shareToken.trim().length < 16) {
        socket.emit('tracking:error', {
          code: 'UNAUTHORIZED',
          message: 'Valid active share token is required to subscribe',
        });
        return;
      }
      const cleanToken = shareToken.trim();
      try {
        const session = await trackingService.getSession({ token: cleanToken });
        if (!session.isActive) {
          socket.emit('tracking:error', {
            code: 'UNAUTHORIZED',
            message: 'Tracking session expired or stopped',
          });
          return;
        }
        socket.join(`track:${cleanToken}`);
        if (session.latestLocation) {
          socket.emit('tracking:location', {
            shareToken: cleanToken,
            ...session.latestLocation,
            lastUpdatedAt: session.lastUpdatedAt,
            isActive: session.isActive,
          });
        }
      } catch (err) {
        socket.emit('tracking:error', {
          code: 'UNAUTHORIZED',
          message: err.message || 'Tracking session not found',
        });
      }
    });

    socket.on('tracking:leave', (shareToken) => {
      if (typeof shareToken === 'string') {
        socket.leave(`track:${shareToken}`);
      }
    });

    socket.on('tracking:update', async (payload = {}) => {
      try {
        if (!socket.user?.userId) {
          socket.emit('tracking:error', {
            code: 'UNAUTHORIZED',
            message: 'Authentication required to broadcast GPS coordinates',
          });
          return;
        }
        const token = payload.shareToken;
        if (typeof token !== 'string' || token.length < 16) return;
        const session = await trackingService.updateLocation({
          token,
          userId: socket.user.userId,
          latitude: payload.latitude,
          longitude: payload.longitude,
          speedKmh: payload.speedKmh,
          accuracyM: payload.accuracyM,
        });
        io.to(`track:${token}`).emit('tracking:location', {
          shareToken: token,
          ...session.latestLocation,
          lastUpdatedAt: session.lastUpdatedAt,
          isActive: session.isActive,
        });
      } catch (err) {
        socket.emit('tracking:error', {
          code: (err.statusCode || err.status) === 403 ? 'FORBIDDEN' : 'UNAUTHORIZED',
          message: err.message,
        });
      }
    });

    socket.on('tracking:stop', async (shareToken) => {
      try {
        if (!socket.user?.userId) {
          socket.emit('tracking:error', {
            code: 'UNAUTHORIZED',
            message: 'Authentication required to stop sharing',
          });
          return;
        }
        if (typeof shareToken !== 'string') return;
        await trackingService.stopSharing({
          token: shareToken,
          userId: socket.user.userId,
        });
        io.to(`track:${shareToken}`).emit('tracking:stopped', {
          shareToken,
          isActive: false,
        });
      } catch (err) {
        socket.emit('tracking:error', {
          code: (err.statusCode || err.status) === 403 ? 'FORBIDDEN' : 'UNAUTHORIZED',
          message: err.message,
        });
      }
    });
  });

  return io;
}

module.exports = { initTrackingSocket };
