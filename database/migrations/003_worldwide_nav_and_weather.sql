-- Migration 003: Support paused trips, nullable guest user_id on trips,
-- and extended meteorological fields (visibility, rain_mm, snow_mm, provider).

USE tripmitra_db;

ALTER TABLE trips
  MODIFY COLUMN user_id BIGINT UNSIGNED NULL,
  MODIFY COLUMN status ENUM('upcoming','active','paused','completed','cancelled') NOT NULL DEFAULT 'upcoming';

ALTER TABLE weather_records
  ADD COLUMN visibility_meters INT NULL AFTER rain_probability,
  ADD COLUMN rain_mm DECIMAL(6,2) NULL AFTER visibility_meters,
  ADD COLUMN snow_mm DECIMAL(6,2) NULL AFTER rain_mm,
  ADD COLUMN provider VARCHAR(40) NULL AFTER snow_mm;
