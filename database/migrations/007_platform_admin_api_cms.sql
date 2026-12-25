-- Migration 007: RBAC Admins, Auth Refresh/OTP Tokens, API Management,
-- API Usage Analytics/Costs/Alerts/Health, CMS, Feature Flags, App Settings, Support

USE tripmitra_db;

CREATE TABLE IF NOT EXISTS user_refresh_tokens (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  token_hash VARCHAR(128) NOT NULL UNIQUE,
  device_info VARCHAR(200) NULL,
  expires_at DATETIME NOT NULL,
  revoked_at DATETIME NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_refresh_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_refresh_user (user_id, revoked_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS password_reset_tokens (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  otp_hash VARCHAR(128) NOT NULL,
  attempts INT UNSIGNED NOT NULL DEFAULT 0,
  expires_at DATETIME NOT NULL,
  used_at DATETIME NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_otp_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX idx_otp_user (user_id, expires_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS api_providers (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  provider_key VARCHAR(60) NOT NULL UNIQUE,
  provider_name VARCHAR(120) NOT NULL,
  service_type ENUM('weather','map_tiles','routing','geocoding','nearby_places','ai','images','notifications','other') NOT NULL DEFAULT 'other',
  endpoint_url VARCHAR(500) NOT NULL,
  environment ENUM('development','staging','production') NOT NULL DEFAULT 'development',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  requires_key BOOLEAN NOT NULL DEFAULT FALSE,
  daily_limit INT UNSIGNED NULL,
  monthly_limit INT UNSIGNED NULL,
  pricing_unit ENUM('free','per_call','per_1000_calls') NOT NULL DEFAULT 'free',
  cost_per_unit_usd DECIMAL(12, 6) NULL DEFAULT NULL,
  last_success_at DATETIME NULL,
  last_error VARCHAR(500) NULL,
  last_config_updated_at DATETIME NULL,
  config_json TEXT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  INDEX idx_provider_service (service_type, is_active)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS api_credentials (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  provider_id BIGINT UNSIGNED NOT NULL,
  credential_label VARCHAR(120) NOT NULL DEFAULT 'Primary Key',
  encrypted_key TEXT NOT NULL,
  masked_key VARCHAR(64) NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  updated_by_admin_id BIGINT UNSIGNED NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_cred_provider FOREIGN KEY (provider_id) REFERENCES api_providers(id) ON DELETE CASCADE,
  CONSTRAINT fk_cred_admin FOREIGN KEY (updated_by_admin_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS api_usage_logs (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  request_id VARCHAR(64) NOT NULL,
  provider_id BIGINT UNSIGNED NULL,
  provider_key VARCHAR(60) NOT NULL,
  service_name VARCHAR(120) NOT NULL,
  endpoint_category VARCHAR(80) NOT NULL,
  http_method VARCHAR(12) NOT NULL DEFAULT 'GET',
  source_module VARCHAR(80) NOT NULL DEFAULT 'backend',
  user_id BIGINT UNSIGNED NULL,
  response_time_ms INT UNSIGNED NOT NULL DEFAULT 0,
  http_status INT UNSIGNED NULL,
  success BOOLEAN NOT NULL DEFAULT TRUE,
  error_category VARCHAR(80) NULL,
  retry_count TINYINT UNSIGNED NOT NULL DEFAULT 0,
  billable_units DECIMAL(10, 4) NOT NULL DEFAULT 1.0000,
  estimated_cost_usd DECIMAL(12, 6) NULL DEFAULT NULL,
  is_cache_hit BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_usage_provider FOREIGN KEY (provider_id) REFERENCES api_providers(id) ON DELETE SET NULL,
  INDEX idx_usage_created (created_at),
  INDEX idx_usage_provider_time (provider_key, created_at),
  INDEX idx_usage_module (source_module),
  INDEX idx_usage_success (success, is_cache_hit)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS api_usage_daily (
  usage_date CHAR(10) NOT NULL,
  provider_key VARCHAR(60) NOT NULL,
  total_calls INT UNSIGNED NOT NULL DEFAULT 0,
  success_calls INT UNSIGNED NOT NULL DEFAULT 0,
  failed_calls INT UNSIGNED NOT NULL DEFAULT 0,
  cache_hits INT UNSIGNED NOT NULL DEFAULT 0,
  total_response_ms BIGINT UNSIGNED NOT NULL DEFAULT 0,
  estimated_cost_usd DECIMAL(12, 6) NOT NULL DEFAULT 0.000000,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (usage_date, provider_key)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS api_usage_monthly (
  usage_month CHAR(7) NOT NULL,
  provider_key VARCHAR(60) NOT NULL,
  total_calls INT UNSIGNED NOT NULL DEFAULT 0,
  success_calls INT UNSIGNED NOT NULL DEFAULT 0,
  failed_calls INT UNSIGNED NOT NULL DEFAULT 0,
  cache_hits INT UNSIGNED NOT NULL DEFAULT 0,
  estimated_cost_usd DECIMAL(12, 6) NOT NULL DEFAULT 0.000000,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (usage_month, provider_key)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS api_alerts (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  provider_id BIGINT UNSIGNED NULL,
  provider_key VARCHAR(60) NOT NULL,
  alert_type ENUM('threshold_50','threshold_75','threshold_90','threshold_100','high_error_rate','slow_response','rate_limit','expired_credentials') NOT NULL,
  severity ENUM('info','warning','critical') NOT NULL DEFAULT 'warning',
  threshold_pct INT NULL,
  message VARCHAR(400) NOT NULL,
  is_acknowledged BOOLEAN NOT NULL DEFAULT FALSE,
  acknowledged_by BIGINT UNSIGNED NULL,
  acknowledged_at DATETIME NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_api_alert_provider FOREIGN KEY (provider_id) REFERENCES api_providers(id) ON DELETE SET NULL,
  INDEX idx_api_alerts_ack (is_acknowledged, created_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS api_health_checks (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  provider_id BIGINT UNSIGNED NOT NULL,
  status ENUM('healthy','degraded','down','unconfigured') NOT NULL,
  response_time_ms INT UNSIGNED NOT NULL DEFAULT 0,
  message VARCHAR(300) NULL,
  checked_by_admin_id BIGINT UNSIGNED NULL,
  checked_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_health_provider FOREIGN KEY (provider_id) REFERENCES api_providers(id) ON DELETE CASCADE,
  INDEX idx_health_provider (provider_id, checked_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS app_banners (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(180) NOT NULL,
  subtitle VARCHAR(300) NULL,
  image_url VARCHAR(500) NULL,
  action_type ENUM('none','destination','route','external') NOT NULL DEFAULT 'none',
  action_target VARCHAR(300) NULL,
  sort_order INT NOT NULL DEFAULT 1,
  is_published BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS app_content (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  content_key VARCHAR(80) NOT NULL UNIQUE,
  content_type ENUM('page','tip','announcement','faq','policy') NOT NULL DEFAULT 'page',
  title VARCHAR(200) NOT NULL,
  body TEXT NOT NULL,
  metadata_json TEXT NULL,
  is_published BOOLEAN NOT NULL DEFAULT TRUE,
  updated_by_admin_id BIGINT UNSIGNED NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS app_notifications (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  title VARCHAR(180) NOT NULL,
  body VARCHAR(500) NOT NULL,
  type ENUM('weather_alert','trip_reminder','travel_alert','app_update','maintenance','announcement') NOT NULL DEFAULT 'announcement',
  target_group ENUM('all_users','active_trip_users','alerts_enabled') NOT NULL DEFAULT 'all_users',
  scheduled_at DATETIME NULL,
  sent_at DATETIME NULL,
  status ENUM('draft','scheduled','sent','cancelled') NOT NULL DEFAULT 'sent',
  created_by_admin_id BIGINT UNSIGNED NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS app_feature_flags (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  flag_key VARCHAR(80) NOT NULL UNIQUE,
  label VARCHAR(140) NOT NULL,
  description VARCHAR(300) NULL,
  is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  updated_by_admin_id BIGINT UNSIGNED NULL,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS app_settings (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  setting_key VARCHAR(100) NOT NULL UNIQUE,
  setting_value TEXT NOT NULL,
  category ENUM('general','weather','map','security') NOT NULL DEFAULT 'general',
  is_public BOOLEAN NOT NULL DEFAULT TRUE,
  updated_by_admin_id BIGINT UNSIGNED NULL,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS support_tickets (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NULL,
  user_email VARCHAR(160) NULL,
  subject VARCHAR(200) NOT NULL,
  category ENUM('bug','feedback','trip_help','account','other') NOT NULL DEFAULT 'feedback',
  status ENUM('open','in_progress','resolved','closed') NOT NULL DEFAULT 'open',
  priority ENUM('low','medium','high') NOT NULL DEFAULT 'medium',
  internal_notes TEXT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_ticket_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL,
  INDEX idx_ticket_status (status, created_at)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS support_ticket_messages (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  ticket_id BIGINT UNSIGNED NOT NULL,
  sender_type ENUM('user','admin') NOT NULL,
  sender_id BIGINT UNSIGNED NULL,
  message TEXT NOT NULL,
  is_internal_note BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_ticket_msg FOREIGN KEY (ticket_id) REFERENCES support_tickets(id) ON DELETE CASCADE
) ENGINE=InnoDB;
