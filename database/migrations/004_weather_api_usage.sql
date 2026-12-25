-- Migration 004: UTC Daily OpenWeatherMap API Usage Counter

USE tripmitra_db;

CREATE TABLE IF NOT EXISTS weather_api_usage (
  usage_date CHAR(10) PRIMARY KEY,
  calls_count INT UNSIGNED NOT NULL DEFAULT 0,
  daily_limit INT UNSIGNED NOT NULL DEFAULT 1000,
  last_call_at DATETIME NULL,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);
