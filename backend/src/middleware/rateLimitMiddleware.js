const rateLimit = require('express-rate-limit');
const env = require('../config/environment');

const isProd = env.nodeEnv === 'production';

const apiLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: isProd ? 600 : 2000,
  standardHeaders: true,
  legacyHeaders: false,
  skip: (req) => req.path === '/health' || req.path.startsWith('/admin'),
  message: { success: false, message: 'Too many requests. Please try again shortly.' },
});

const adminLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: isProd ? 1000 : 5000,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: (req) => {
    const auth = req.headers?.authorization || '';
    // Separate rate-limit buckets per bearer session token when present so
    // multiple admins or local dev clients never block each other.
    return auth ? `admin:${auth.slice(-24)}` : `ip:${req.ip || 'unknown'}`;
  },
  message: { success: false, message: 'Too many requests. Please try again shortly.' },
});

const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 30,
  standardHeaders: true,
  legacyHeaders: false,
  message: { success: false, message: 'Too many authentication attempts. Try again later.' },
});

module.exports = { apiLimiter, adminLimiter, authLimiter };
