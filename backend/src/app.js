const fs = require('fs');
const path = require('path');
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');
const { pingDatabase } = require('./config/database');
const { apiLimiter, adminLimiter } = require('./middleware/rateLimitMiddleware');
const { notFoundHandler, errorHandler } = require('./middleware/errorMiddleware');
const authRoutes = require('./routes/authRoutes');
const destinationRoutes = require('./routes/destinationRoutes');
const weatherRoutes = require('./routes/weatherRoutes');
const tripRoutes = require('./routes/tripRoutes');
const hotelRoutes = require('./routes/hotelRoutes');
const restaurantRoutes = require('./routes/restaurantRoutes');
const adminUploadRoutes = require('./routes/adminUploadRoutes');
const adminPlatformRoutes = require('./routes/adminPlatformRoutes');
const aiRoutes = require('./routes/aiRoutes');
const appPublicRoutes = require('./routes/appPublicRoutes');
const mapRoutes = require('./routes/mapRoutes');
const trackingRoutes = require('./routes/trackingRoutes');
const privacyRoutes = require('./routes/privacyRoutes');
const fuelRoutes = require('./routes/fuelRoutes');
const { renderTrackingPage } = require('./views/trackPage');

const app = express();

app.use(
  helmet({
    contentSecurityPolicy: {
      directives: {
        defaultSrc: ["'self'"],
        scriptSrc: ["'self'", "'unsafe-inline'", 'https://unpkg.com'],
        styleSrc: ["'self'", "'unsafe-inline'", 'https://unpkg.com'],
        imgSrc: [
          "'self'",
          'data:',
          'https:',
          'https://tile.openstreetmap.org',
          'https://*.tile.openstreetmap.org',
        ],
        connectSrc: ["'self'", 'ws:', 'wss:'],
      },
    },
  }),
);
app.use(cors());
app.use(express.json({ limit: '8mb' }));
app.use(morgan('dev'));
app.use('/uploads', express.static(path.resolve(__dirname, '../uploads')));
app.use('/api', apiLimiter);

const adminDistDir = path.resolve(__dirname, '../../admin/dist');
if (fs.existsSync(adminDistDir)) {
  app.use('/admin', express.static(adminDistDir));
  app.get('/admin/*', (req, res) => {
    res.sendFile(path.join(adminDistDir, 'index.html'));
  });
}

app.get('/track/:token', (req, res) => {
  res.setHeader('Content-Type', 'text/html; charset=utf-8');
  return res.send(renderTrackingPage(req.params.token));
});

app.get('/api/health', async (req, res) => {
  try {
    const dbOk = await pingDatabase();
    return res.json({
      success: true,
      service: 'TripMitra AI API',
      database: dbOk ? 'connected' : 'disconnected',
      timestamp: new Date().toISOString(),
    });
  } catch (err) {
    return res.status(503).json({
      success: false,
      service: 'TripMitra AI API',
      database: 'error',
      message: err.message,
    });
  }
});

app.use('/api/auth', authRoutes);
app.use('/api/destinations', destinationRoutes);
app.use('/api/weather', weatherRoutes);
app.use('/api/trips', tripRoutes);
app.use('/api/hotels', hotelRoutes);
app.use('/api/restaurants', restaurantRoutes);
app.use('/api/admin', adminLimiter, adminUploadRoutes);
app.use('/api/admin', adminLimiter, adminPlatformRoutes);
app.use('/api/ai', aiRoutes);
app.use('/api/maps', mapRoutes);
app.use('/api/tracking', trackingRoutes);
app.use('/api/privacy', privacyRoutes);
app.use('/api/fuel', fuelRoutes);
app.use('/api', appPublicRoutes);

app.use(notFoundHandler);
app.use(errorHandler);

module.exports = app;
