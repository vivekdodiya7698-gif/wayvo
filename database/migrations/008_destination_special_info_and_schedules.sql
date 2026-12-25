-- Migration 008: Bilingual Destination Special Info (EN/GU) + Multi-Slot Visiting Schedules

USE tripmitra_db;

CREATE TABLE IF NOT EXISTS destination_special_info (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  destination_id BIGINT UNSIGNED NOT NULL,
  language_code ENUM('en', 'gu') NOT NULL DEFAULT 'en',
  about_place TEXT NULL,
  why_special TEXT NULL,
  history_background TEXT NULL,
  historical_importance TEXT NULL,
  cultural_religious_importance TEXT NULL,
  famous_attractions TEXT NULL,
  interesting_facts TEXT NULL,
  architecture_unique_features TEXT NULL,
  best_time_to_visit VARCHAR(500) NULL,
  travel_tips TEXT NULL,
  fact_source ENUM('verified_curated', 'ai_suggested') NOT NULL DEFAULT 'verified_curated',
  is_published BOOLEAN NOT NULL DEFAULT TRUE,
  verified_by_admin_id BIGINT UNSIGNED NULL,
  last_verified_at DATETIME NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_dest_info_lang (destination_id, language_code),
  CONSTRAINT fk_spec_info_dest FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS destination_schedules (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  destination_id BIGINT UNSIGNED NOT NULL UNIQUE,
  timezone VARCHAR(64) NOT NULL DEFAULT 'Asia/Kolkata',
  weekly_closed_day VARCHAR(40) NULL,
  lunch_break_info VARCHAR(200) NULL,
  last_entry_time VARCHAR(60) NULL,
  entry_fee_verified TEXT NULL,
  required_booking_info TEXT NULL,
  festival_special_timings TEXT NULL,
  is_temporarily_closed BOOLEAN NOT NULL DEFAULT FALSE,
  temporary_closure_reason VARCHAR(300) NULL,
  verification_source VARCHAR(240) NULL,
  is_verified BOOLEAN NOT NULL DEFAULT FALSE,
  last_verified_at DATE NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT fk_sched_dest FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS destination_schedule_slots (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  destination_id BIGINT UNSIGNED NOT NULL,
  day_of_week TINYINT NULL COMMENT '0=Sunday..6=Saturday; NULL for special_date override',
  special_date DATE NULL,
  slot_label VARCHAR(100) NULL,
  open_time TIME NULL,
  close_time TIME NULL,
  is_closed BOOLEAN NOT NULL DEFAULT FALSE,
  notes VARCHAR(200) NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_sched_slot_dest FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE,
  INDEX idx_sched_slot_day (destination_id, day_of_week, special_date)
) ENGINE=InnoDB;
