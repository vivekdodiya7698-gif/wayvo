require('dotenv').config();

const env = {
  port: Number(process.env.PORT || 5000),
  nodeEnv: process.env.NODE_ENV || 'development',
  db: {
    host: process.env.DB_HOST || '127.0.0.1',
    user: process.env.DB_USER || 'root',
    password: process.env.DB_PASSWORD || '',
    database: process.env.DB_NAME || 'tripmitra_db',
    port: Number(process.env.DB_PORT || 3306),
  },
  jwtSecret: process.env.JWT_SECRET || 'tripmitra_dev_secret_change_in_production',
  jwtRefreshSecret:
    process.env.JWT_REFRESH_SECRET ||
    `${process.env.JWT_SECRET || 'tripmitra_dev_secret_change_in_production'}_refresh`,
  jwtExpiresIn: process.env.JWT_EXPIRES_IN || '7d',
  jwtRefreshExpiresIn: process.env.JWT_REFRESH_EXPIRES_IN || '30d',
  apiCredentialsSecret:
    process.env.API_CREDENTIALS_SECRET ||
    process.env.JWT_SECRET ||
    'tripmitra_dev_credentials_vault_key_change_me',
  mapProvider: process.env.MAP_PROVIDER || 'osm',
  routingProvider: process.env.ROUTING_PROVIDER || 'osrm',
  geocodingProvider: process.env.GEOCODING_PROVIDER || 'configurable',
  poiProvider: process.env.POI_PROVIDER || 'configurable',
  osmTileUrl: process.env.OSM_TILE_URL || 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  osrmBaseUrl: process.env.OSRM_BASE_URL || 'https://router.project-osrm.org',
  nominatimBaseUrl: process.env.NOMINATIM_BASE_URL || 'https://nominatim.openstreetmap.org',
  overpassBaseUrl: process.env.OVERPASS_BASE_URL || 'https://overpass-api.de/api/interpreter',
  mapUserAgent:
    process.env.MAP_USER_AGENT ||
    'TripMitraAI/1.0 (https://tripmitra.in; contact@tripmitra.in)',
  openWeatherKey: process.env.OPENWEATHER_API_KEY || '',
  openWeatherDailyLimit: Math.max(
    1,
    Number(process.env.OPENWEATHER_DAILY_LIMIT || 1000),
  ),
  openWeatherOneCallUrl:
    process.env.OPENWEATHER_ONECALL_URL ||
    'https://api.openweathermap.org/data/3.0/onecall',
  openWeatherTimeoutMs: Number(process.env.OPENWEATHER_TIMEOUT_MS || 8000),
  googleMapsApiKey: process.env.GOOGLE_MAPS_API_KEY || '',
  googleRoutesApiKey: process.env.GOOGLE_ROUTES_API_KEY || '',
  googlePlacesApiKey: process.env.GOOGLE_PLACES_API_KEY || '',
  googleGeocodingApiKey: process.env.GOOGLE_GEOCODING_API_KEY || '',
  fuelPriceApiKey: process.env.FUEL_PRICE_API_KEY || '',
  fuelPriceApiUrl: process.env.FUEL_PRICE_API_URL || '',
  evChargingApiKey: process.env.EV_CHARGING_API_KEY || '',
  geminiApiKey: process.env.GEMINI_API_KEY || '',
  geminiModel: process.env.GEMINI_MODEL || 'gemini-2.0-flash',
  fcmServerKey: process.env.FCM_SERVER_KEY || '',
  frontendUrl: process.env.FRONTEND_URL || 'http://localhost:3000',
  trackingBaseUrl: process.env.TRACKING_BASE_URL || 'http://localhost:5000/track',
};

module.exports = env;
