-- Migration 002: Add attribution and source columns to destination_photos
USE tripmitra_db;

ALTER TABLE destination_photos
  ADD COLUMN IF NOT EXISTS attribution VARCHAR(300) NULL AFTER caption,
  ADD COLUMN IF NOT EXISTS source VARCHAR(80) NOT NULL DEFAULT 'curated' AFTER attribution;
