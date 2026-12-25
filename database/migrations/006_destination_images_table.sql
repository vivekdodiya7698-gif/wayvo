-- Migration 006: Explicit destination_images table matching Dynamic Location-Based Image schema

USE tripmitra_db;

CREATE TABLE IF NOT EXISTS destination_images (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  destination_id BIGINT UNSIGNED NOT NULL,
  image_url VARCHAR(500) NOT NULL,
  thumbnail_url VARCHAR(500) NULL,
  image_source VARCHAR(80) NOT NULL DEFAULT 'curated',
  image_attribution VARCHAR(300) NULL,
  is_primary TINYINT(1) NOT NULL DEFAULT 0,
  sort_order INT NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX idx_dest_images_dest (destination_id, is_primary),
  CONSTRAINT fk_dest_images_dest FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE
);
