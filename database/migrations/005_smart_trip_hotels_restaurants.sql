-- Migration 005: Smart Trip Planning, Hotels, Restaurants, Favourites,
-- Itineraries, and User Trip Preferences

USE tripmitra_db;

CREATE TABLE IF NOT EXISTS hotels (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  destination_id BIGINT UNSIGNED NULL,
  city_id BIGINT UNSIGNED NULL,
  name VARCHAR(180) NOT NULL,
  category ENUM('budget','standard','premium','luxury','resort','guest_house') NOT NULL DEFAULT 'standard',
  address VARCHAR(300) NOT NULL,
  description TEXT NULL,
  latitude DECIMAL(10,7) NOT NULL,
  longitude DECIMAL(10,7) NOT NULL,
  indicative_price_per_night_inr DECIMAL(10,2) NULL,
  price_is_indicative TINYINT(1) NOT NULL DEFAULT 1,
  booking_url VARCHAR(500) NULL,
  provider_rating DECIMAL(3,2) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  INDEX idx_hotels_coords (latitude, longitude),
  INDEX idx_hotels_category (category, is_active),
  CONSTRAINT fk_hotels_destination FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE SET NULL,
  CONSTRAINT fk_hotels_city FOREIGN KEY (city_id) REFERENCES cities(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS hotel_images (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  hotel_id BIGINT UNSIGNED NOT NULL,
  photo_url VARCHAR(500) NOT NULL,
  caption VARCHAR(250) NULL,
  attribution VARCHAR(300) NULL,
  source VARCHAR(80) NOT NULL DEFAULT 'curated',
  is_primary TINYINT(1) NOT NULL DEFAULT 0,
  sort_order INT NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_hotel_images_hotel FOREIGN KEY (hotel_id) REFERENCES hotels(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS hotel_amenities (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  hotel_id BIGINT UNSIGNED NOT NULL,
  amenity_name VARCHAR(100) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_hotel_amenity (hotel_id, amenity_name),
  CONSTRAINT fk_hotel_amenities_hotel FOREIGN KEY (hotel_id) REFERENCES hotels(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS restaurant_categories (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(80) NOT NULL,
  slug VARCHAR(80) NOT NULL UNIQUE,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS restaurant_images (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  restaurant_id BIGINT UNSIGNED NOT NULL,
  photo_url VARCHAR(500) NOT NULL,
  caption VARCHAR(250) NULL,
  attribution VARCHAR(300) NULL,
  source VARCHAR(80) NOT NULL DEFAULT 'curated',
  is_primary TINYINT(1) NOT NULL DEFAULT 0,
  sort_order INT NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_restaurant_images_rest FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS trip_itineraries (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  trip_id BIGINT UNSIGNED NOT NULL,
  day_no INT NOT NULL DEFAULT 1,
  title VARCHAR(180) NOT NULL,
  summary VARCHAR(500) NULL,
  from_name VARCHAR(180) NOT NULL,
  to_name VARCHAR(180) NOT NULL,
  distance_km DECIMAL(10,2) NOT NULL DEFAULT 0,
  estimated_duration_min INT NOT NULL DEFAULT 0,
  overnight_stop_name VARCHAR(180) NULL,
  overnight_lat DECIMAL(10,7) NULL,
  overnight_lng DECIMAL(10,7) NULL,
  recommended_breaks_json TEXT NULL,
  recommended_places_json TEXT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_itineraries_trip FOREIGN KEY (trip_id) REFERENCES trips(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS hotel_favourites (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NULL,
  device_key VARCHAR(120) NULL,
  hotel_id BIGINT UNSIGNED NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_hotel_fav_user (user_id, hotel_id),
  UNIQUE KEY uq_hotel_fav_device (device_key, hotel_id),
  CONSTRAINT fk_hotel_fav_hotel FOREIGN KEY (hotel_id) REFERENCES hotels(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS restaurant_favourites (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NULL,
  device_key VARCHAR(120) NULL,
  restaurant_id BIGINT UNSIGNED NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE KEY uq_rest_fav_user (user_id, restaurant_id),
  UNIQUE KEY uq_rest_fav_device (device_key, restaurant_id),
  CONSTRAINT fk_rest_fav_rest FOREIGN KEY (restaurant_id) REFERENCES restaurants(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS user_trip_preferences (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NULL,
  device_key VARCHAR(120) NULL,
  trip_id BIGINT UNSIGNED NULL,
  travel_mode ENUM('car','bike','public_transport') NOT NULL DEFAULT 'car',
  start_date DATE NULL,
  return_date DATE NULL,
  travellers_count INT NOT NULL DEFAULT 2,
  rooms_count INT NOT NULL DEFAULT 1,
  hotel_required TINYINT(1) NOT NULL DEFAULT 0,
  restaurant_suggestions_required TINYINT(1) NOT NULL DEFAULT 0,
  hotel_budget_per_night_inr DECIMAL(10,2) NULL,
  food_budget_per_person_inr DECIMAL(10,2) NULL,
  preferred_hotel_category VARCHAR(40) NULL,
  preferred_food_type VARCHAR(60) NULL,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_pref_user (user_id),
  UNIQUE KEY uq_pref_device (device_key)
);
