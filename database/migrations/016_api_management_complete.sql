-- Migration 016: Complete API Provider Runtime Controls, Caching TTL & Optional EV/Fuel/Maps Integrations
USE tripmitra_db;

UPDATE api_providers SET cache_ttl_seconds = 1200 WHERE provider_key = 'openweathermap';
UPDATE api_providers SET cache_ttl_seconds = 300 WHERE provider_key = 'osrm_routing';
UPDATE api_providers SET cache_ttl_seconds = 86400 WHERE provider_key = 'osm_tiles';
UPDATE api_providers SET cache_ttl_seconds = 900 WHERE provider_key = 'nominatim_geocoding';
UPDATE api_providers SET cache_ttl_seconds = 900 WHERE provider_key = 'overpass_poi';
UPDATE api_providers SET cache_ttl_seconds = 0 WHERE provider_key = 'gemini_ai';
UPDATE api_providers SET cache_ttl_seconds = 86400 WHERE provider_key = 'wikimedia_images';
UPDATE api_providers SET cache_ttl_seconds = 0 WHERE provider_key = 'fcm_push';

INSERT IGNORE INTO api_providers
  (provider_key, provider_name, service_type, endpoint_url, environment, is_active, requires_key, daily_limit, monthly_limit, cache_ttl_seconds, pricing_unit, cost_per_unit_usd)
VALUES
  ('open_charge_map', 'Open Charge Map EV Stations API', 'other', 'https://api.openchargemap.io/v3/poi', 'development', 0, 1, 1000, 25000, 900, 'free', 0),
  ('fuel_price_api', 'Live Fuel Price Provider (Configurable)', 'other', '', 'development', 0, 1, 500, 10000, 3600, 'per_call', NULL),
  ('google_maps_platform', 'Google Maps Platform (Optional Fallback)', 'routing', 'https://maps.googleapis.com/maps/api', 'development', 0, 1, 1000, 20000, 900, 'per_1000_calls', NULL);
