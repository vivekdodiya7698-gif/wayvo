-- TripMitra AI - Complete Relational MySQL / MariaDB Schema
-- Database: tripmitra_db

CREATE DATABASE IF NOT EXISTS tripmitra_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE tripmitra_db;

-- 1. users
CREATE TABLE IF NOT EXISTS users (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(120) NOT NULL,
  email VARCHAR(160) NOT NULL UNIQUE,
  mobile_number VARCHAR(20),
  password_hash VARCHAR(255) NOT NULL,
  role ENUM('user', 'admin') NOT NULL DEFAULT 'user',
  profile_photo_url VARCHAR(500),
  alerts_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  location_sharing_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  is_blocked BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  deleted_at TIMESTAMP NULL DEFAULT NULL,
  INDEX idx_users_role (role),
  INDEX idx_users_deleted (deleted_at)
) ENGINE=InnoDB;

-- 2. states (28 States + 8 Union Territories)
CREATE TABLE IF NOT EXISTS states (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100) NOT NULL UNIQUE,
  code VARCHAR(10) NOT NULL UNIQUE,
  type ENUM('state', 'ut') NOT NULL DEFAULT 'state',
  region VARCHAR(50) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 3. cities
CREATE TABLE IF NOT EXISTS cities (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  state_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(120) NOT NULL,
  district VARCHAR(120) NOT NULL,
  latitude DECIMAL(10, 7) NOT NULL,
  longitude DECIMAL(10, 7) NOT NULL,
  is_popular BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_cities_state FOREIGN KEY (state_id) REFERENCES states(id) ON DELETE RESTRICT,
  UNIQUE KEY uq_city_state (state_id, name),
  INDEX idx_cities_name (name),
  INDEX idx_cities_district (district)
) ENGINE=InnoDB;

-- 4. destination_categories (14 canonical categories)
CREATE TABLE IF NOT EXISTS destination_categories (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100) NOT NULL UNIQUE,
  slug VARCHAR(100) NOT NULL UNIQUE,
  icon_name VARCHAR(60) NOT NULL DEFAULT 'place',
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 5. destinations
CREATE TABLE IF NOT EXISTS destinations (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  state_id BIGINT UNSIGNED NOT NULL,
  city_id BIGINT UNSIGNED NOT NULL,
  category_id BIGINT UNSIGNED NOT NULL,
  name VARCHAR(180) NOT NULL,
  slug VARCHAR(180) NOT NULL UNIQUE,
  district VARCHAR(120) NOT NULL,
  address VARCHAR(300) NOT NULL,
  summary TEXT NOT NULL,
  latitude DECIMAL(10, 7) NOT NULL,
  longitude DECIMAL(10, 7) NOT NULL,
  opening_hours VARCHAR(160),
  ticket_price_adult DECIMAL(10, 2) DEFAULT 0.00,
  ticket_price_child DECIMAL(10, 2) DEFAULT 0.00,
  visit_minutes INT NOT NULL DEFAULT 90,
  rating DECIMAL(3, 2) DEFAULT NULL,
  is_indoor BOOLEAN NOT NULL DEFAULT FALSE,
  is_featured BOOLEAN NOT NULL DEFAULT FALSE,
  is_popular BOOLEAN NOT NULL DEFAULT FALSE,
  google_place_id VARCHAR(255) DEFAULT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  deleted_at TIMESTAMP NULL DEFAULT NULL,
  CONSTRAINT fk_dest_state FOREIGN KEY (state_id) REFERENCES states(id) ON DELETE RESTRICT,
  CONSTRAINT fk_dest_city FOREIGN KEY (city_id) REFERENCES cities(id) ON DELETE RESTRICT,
  CONSTRAINT fk_dest_category FOREIGN KEY (category_id) REFERENCES destination_categories(id) ON DELETE RESTRICT,
  INDEX idx_dest_coords (latitude, longitude),
  INDEX idx_dest_name (name),
  INDEX idx_dest_popular (is_popular, is_featured),
  INDEX idx_dest_active (is_active, deleted_at)
) ENGINE=InnoDB;

-- 6. destination_photos
CREATE TABLE IF NOT EXISTS destination_photos (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  destination_id BIGINT UNSIGNED NOT NULL,
  photo_url VARCHAR(500) NOT NULL,
  caption VARCHAR(200),
  attribution VARCHAR(300) NULL,
  source VARCHAR(80) NOT NULL DEFAULT 'curated',
  is_primary BOOLEAN NOT NULL DEFAULT FALSE,
  sort_order INT NOT NULL DEFAULT 0,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_photo_dest FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE,
  INDEX idx_photo_dest (destination_id, sort_order)
) ENGINE=InnoDB;

-- 7. destination_history
CREATE TABLE IF NOT EXISTS destination_history (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  destination_id BIGINT UNSIGNED NOT NULL UNIQUE,
  historical_background TEXT NOT NULL,
  construction_period VARCHAR(120),
  important_events TEXT,
  architecture TEXT,
  cultural_significance TEXT,
  famous_facts TEXT,
  tourist_tips TEXT,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_history_dest FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- 8. trips
CREATE TABLE IF NOT EXISTS trips (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  title VARCHAR(180) NOT NULL,
  start_name VARCHAR(160) NOT NULL,
  start_lat DECIMAL(10, 7) NOT NULL,
  start_lng DECIMAL(10, 7) NOT NULL,
  final_destination_id BIGINT UNSIGNED NULL,
  route_mode ENUM('shortest', 'fastest', 'manual') NOT NULL DEFAULT 'fastest',
  status ENUM('upcoming', 'active', 'completed', 'cancelled') NOT NULL DEFAULT 'upcoming',
  planned_distance_km DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
  actual_distance_km DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
  estimated_duration_min INT NOT NULL DEFAULT 0,
  route_polyline MEDIUMTEXT,
  total_budget_inr DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
  start_at DATETIME NULL,
  completed_at DATETIME NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  deleted_at TIMESTAMP NULL DEFAULT NULL,
  CONSTRAINT fk_trips_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_trips_final_dest FOREIGN KEY (final_destination_id) REFERENCES destinations(id) ON DELETE SET NULL,
  INDEX idx_trips_user_status (user_id, status),
  INDEX idx_trips_deleted (deleted_at)
) ENGINE=InnoDB;

-- 9. trip_stops
CREATE TABLE IF NOT EXISTS trip_stops (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  trip_id BIGINT UNSIGNED NOT NULL,
  destination_id BIGINT UNSIGNED NULL,
  custom_name VARCHAR(180),
  custom_lat DECIMAL(10, 7),
  custom_lng DECIMAL(10, 7),
  seq INT NOT NULL,
  is_locked BOOLEAN NOT NULL DEFAULT FALSE,
  status ENUM('upcoming', 'completed', 'skipped', 'replaced') NOT NULL DEFAULT 'upcoming',
  distance_from_prev_km DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
  eta_at DATETIME NULL,
  arrived_at DATETIME NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_stop_trip FOREIGN KEY (trip_id) REFERENCES trips(id) ON DELETE CASCADE,
  CONSTRAINT fk_stop_dest FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE SET NULL,
  INDEX idx_stop_trip_seq (trip_id, seq)
) ENGINE=InnoDB;

-- 10. saved_destinations
CREATE TABLE IF NOT EXISTS saved_destinations (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  destination_id BIGINT UNSIGNED NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_saved_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_saved_dest FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE,
  UNIQUE KEY uq_saved_user_dest (user_id, destination_id)
) ENGINE=InnoDB;

-- 11. weather_records
CREATE TABLE IF NOT EXISTS weather_records (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  destination_id BIGINT UNSIGNED NULL,
  latitude DECIMAL(10, 7) NOT NULL,
  longitude DECIMAL(10, 7) NOT NULL,
  temperature_c DECIMAL(5, 2) NOT NULL,
  feels_like_c DECIMAL(5, 2) NOT NULL,
  weather_condition VARCHAR(80) NOT NULL,
  weather_description VARCHAR(160) NOT NULL,
  weather_icon VARCHAR(20) NOT NULL,
  humidity INT NOT NULL,
  wind_speed_kmh DECIMAL(6, 2) NOT NULL,
  cloud_coverage INT NOT NULL DEFAULT 0,
  rain_probability INT NOT NULL DEFAULT 0,
  forecast_json JSON NULL,
  fetched_at DATETIME NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_weather_dest FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE,
  INDEX idx_weather_dest_fetched (destination_id, fetched_at),
  INDEX idx_weather_coords (latitude, longitude)
) ENGINE=InnoDB;

-- 12. weather_alerts
CREATE TABLE IF NOT EXISTS weather_alerts (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  trip_id BIGINT UNSIGNED NOT NULL,
  trip_stop_id BIGINT UNSIGNED NOT NULL,
  destination_id BIGINT UNSIGNED NULL,
  severity ENUM('info', 'warning', 'severe') NOT NULL,
  title VARCHAR(160) NOT NULL,
  message VARCHAR(500) NOT NULL,
  user_action ENUM('none', 'continue', 'skip', 'alternative') NOT NULL DEFAULT 'none',
  alert_time DATETIME NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_alert_trip FOREIGN KEY (trip_id) REFERENCES trips(id) ON DELETE CASCADE,
  CONSTRAINT fk_alert_stop FOREIGN KEY (trip_stop_id) REFERENCES trip_stops(id) ON DELETE CASCADE,
  CONSTRAINT fk_alert_dest FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE SET NULL,
  INDEX idx_alerts_trip (trip_id, severity)
) ENGINE=InnoDB;

-- 13. restaurants
CREATE TABLE IF NOT EXISTS restaurants (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  google_place_id VARCHAR(255) UNIQUE,
  name VARCHAR(180) NOT NULL,
  address VARCHAR(300),
  city_id BIGINT UNSIGNED NULL,
  latitude DECIMAL(10, 7) NOT NULL,
  longitude DECIMAL(10, 7) NOT NULL,
  rating DECIMAL(3, 2) DEFAULT NULL,
  price_level TINYINT NULL,
  is_vegetarian BOOLEAN NOT NULL DEFAULT FALSE,
  is_family_friendly BOOLEAN NOT NULL DEFAULT TRUE,
  is_highway_dhaba BOOLEAN NOT NULL DEFAULT FALSE,
  photo_url VARCHAR(500),
  opening_hours_text VARCHAR(200),
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_rest_city FOREIGN KEY (city_id) REFERENCES cities(id) ON DELETE SET NULL,
  INDEX idx_rest_coords (latitude, longitude)
) ENGINE=InnoDB;

-- 14. restaurant_reviews
CREATE TABLE IF NOT EXISTS restaurant_reviews (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  restaurant_id BIGINT UNSIGNED NOT NULL,
  author_name VARCHAR(120) NOT NULL,
  rating TINYINT NOT NULL,
  review_text TEXT,
  relative_time_desc VARCHAR(80),
  source VARCHAR(40) NOT NULL DEFAULT 'google_places',
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_rev_rest FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- 15. vehicles
CREATE TABLE IF NOT EXISTS vehicles (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  vehicle_name VARCHAR(120) NOT NULL,
  vehicle_type VARCHAR(60) NOT NULL,
  fuel_type ENUM('petrol', 'diesel', 'cng', 'ev') NOT NULL,
  mileage_km_per_unit DECIMAL(8, 2) NOT NULL,
  default_fuel_rate DECIMAL(8, 2) NOT NULL,
  is_default BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  deleted_at TIMESTAMP NULL DEFAULT NULL,
  CONSTRAINT fk_vehicle_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_vehicles_user (user_id, deleted_at)
) ENGINE=InnoDB;

-- 16. fuel_expenses
CREATE TABLE IF NOT EXISTS fuel_expenses (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  trip_id BIGINT UNSIGNED NOT NULL,
  vehicle_id BIGINT UNSIGNED NULL,
  fuel_type ENUM('petrol', 'diesel', 'cng', 'ev') NOT NULL,
  distance_km DECIMAL(10, 2) NOT NULL,
  mileage DECIMAL(8, 2) NOT NULL,
  fuel_rate DECIMAL(8, 2) NOT NULL,
  fuel_required DECIMAL(10, 2) NOT NULL,
  total_cost DECIMAL(12, 2) NOT NULL,
  passenger_count INT NOT NULL DEFAULT 1,
  cost_per_km DECIMAL(10, 2) NOT NULL,
  cost_per_passenger DECIMAL(12, 2) NOT NULL,
  is_estimate BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_fuel_trip FOREIGN KEY (trip_id) REFERENCES trips(id) ON DELETE CASCADE,
  CONSTRAINT fk_fuel_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE SET NULL
) ENGINE=InnoDB;

-- 17. trip_expenses
CREATE TABLE IF NOT EXISTS trip_expenses (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  trip_id BIGINT UNSIGNED NOT NULL,
  user_id BIGINT UNSIGNED NOT NULL,
  category ENUM('fuel', 'toll', 'hotel', 'food', 'restaurant', 'tickets', 'parking', 'shopping', 'other') NOT NULL,
  title VARCHAR(160) NOT NULL,
  estimated_amount DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
  actual_amount DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
  notes VARCHAR(300),
  spent_at DATETIME NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  deleted_at TIMESTAMP NULL DEFAULT NULL,
  CONSTRAINT fk_exp_trip FOREIGN KEY (trip_id) REFERENCES trips(id) ON DELETE CASCADE,
  CONSTRAINT fk_exp_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_exp_trip (trip_id, category)
) ENGINE=InnoDB;

-- 18. check_ins
CREATE TABLE IF NOT EXISTS check_ins (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  trip_id BIGINT UNSIGNED NOT NULL,
  trip_stop_id BIGINT UNSIGNED NOT NULL,
  user_id BIGINT UNSIGNED NOT NULL,
  latitude DECIMAL(10, 7) NOT NULL,
  longitude DECIMAL(10, 7) NOT NULL,
  accuracy_m DECIMAL(7, 2) NULL,
  check_in_type ENUM('auto', 'manual') NOT NULL DEFAULT 'manual',
  checked_in_at DATETIME NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_checkin_trip FOREIGN KEY (trip_id) REFERENCES trips(id) ON DELETE CASCADE,
  CONSTRAINT fk_checkin_stop FOREIGN KEY (trip_stop_id) REFERENCES trip_stops(id) ON DELETE CASCADE,
  CONSTRAINT fk_checkin_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  UNIQUE KEY uq_checkin_stop (trip_stop_id)
) ENGINE=InnoDB;

-- 19. trip_shares
CREATE TABLE IF NOT EXISTS trip_shares (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  trip_id BIGINT UNSIGNED NOT NULL,
  owner_user_id BIGINT UNSIGNED NOT NULL,
  token_hash VARCHAR(128) NOT NULL UNIQUE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  expires_at DATETIME NOT NULL,
  revoked_at DATETIME NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_share_trip FOREIGN KEY (trip_id) REFERENCES trips(id) ON DELETE CASCADE,
  CONSTRAINT fk_share_user FOREIGN KEY (owner_user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_share_active (is_active, expires_at)
) ENGINE=InnoDB;

-- 20. shared_location_updates
CREATE TABLE IF NOT EXISTS shared_location_updates (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  trip_share_id BIGINT UNSIGNED NOT NULL,
  latitude DECIMAL(10, 7) NOT NULL,
  longitude DECIMAL(10, 7) NOT NULL,
  speed_kmh DECIMAL(6, 2) NULL,
  recorded_at DATETIME NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_loc_share FOREIGN KEY (trip_share_id) REFERENCES trip_shares(id) ON DELETE CASCADE,
  INDEX idx_loc_share_time (trip_share_id, recorded_at)
) ENGINE=InnoDB;

-- 21. notifications
CREATE TABLE IF NOT EXISTS notifications (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  trip_id BIGINT UNSIGNED NULL,
  type VARCHAR(60) NOT NULL,
  title VARCHAR(160) NOT NULL,
  body VARCHAR(500) NOT NULL,
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_notif_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_notif_trip FOREIGN KEY (trip_id) REFERENCES trips(id) ON DELETE SET NULL,
  INDEX idx_notif_user_read (user_id, is_read)
) ENGINE=InnoDB;

-- 22. admin_logs
CREATE TABLE IF NOT EXISTS admin_logs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  admin_user_id BIGINT UNSIGNED NOT NULL,
  action VARCHAR(100) NOT NULL,
  entity_type VARCHAR(80) NOT NULL,
  entity_id BIGINT UNSIGNED NULL,
  details_json JSON NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_adminlog_user FOREIGN KEY (admin_user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_adminlog_created (created_at)
) ENGINE=InnoDB;
