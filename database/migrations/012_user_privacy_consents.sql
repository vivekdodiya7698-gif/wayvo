-- Migration 012: User Privacy Preferences & Explicit Consent Audit Logs (Strictly Isolated Per User)

USE tripmitra_db;

CREATE TABLE IF NOT EXISTS user_privacy_preferences (
  user_id BIGINT UNSIGNED PRIMARY KEY,
  permissions_intro_completed BOOLEAN NOT NULL DEFAULT FALSE,
  permissions_intro_skipped BOOLEAN NOT NULL DEFAULT FALSE,
  permissions_intro_completed_at DATETIME NULL,
  live_location_sharing_consent BOOLEAN NOT NULL DEFAULT FALSE,
  live_location_consent_at DATETIME NULL,
  background_location_consent BOOLEAN NOT NULL DEFAULT FALSE,
  background_location_consent_at DATETIME NULL,
  weather_alerts_consent BOOLEAN NOT NULL DEFAULT TRUE,
  weather_alerts_consent_at DATETIME NULL,
  voice_assistant_consent BOOLEAN NOT NULL DEFAULT FALSE,
  voice_assistant_consent_at DATETIME NULL,
  analytics_consent BOOLEAN NOT NULL DEFAULT FALSE,
  consent_version VARCHAR(32) NOT NULL DEFAULT '1.0',
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_user_privacy_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS user_consent_logs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  consent_type ENUM(
    'permissions_intro',
    'live_location_sharing',
    'background_location',
    'weather_alerts',
    'voice_assistant',
    'analytics',
    'privacy_policy',
    'terms_conditions'
  ) NOT NULL,
  granted BOOLEAN NOT NULL,
  consent_version VARCHAR(32) NOT NULL DEFAULT '1.0',
  source VARCHAR(64) NOT NULL DEFAULT 'app',
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_consent_log_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_consent_user_time (user_id, created_at)
) ENGINE=InnoDB;
