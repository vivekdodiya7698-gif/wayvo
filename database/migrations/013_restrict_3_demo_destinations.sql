-- Migration 013: Strictly Restrict Active Destinations to 3 Permitted Demo Locations
-- 1. Statue of Unity (id = 1) - Ekta Nagar, Gujarat
-- 2. Somnath Temple (id = 3) - Somnath, Gujarat
-- 3. Taj Mahal (id = 15) - Agra, Uttar Pradesh

USE tripmitra_db;

-- Standardize city labels for Ekta Nagar and Somnath
UPDATE cities
SET name = 'Ekta Nagar', district = 'Narmada'
WHERE id = 1;

UPDATE cities
SET name = 'Somnath', district = 'Gir Somnath'
WHERE id = 3;

-- Preserve & polish the 3 allowed destinations
UPDATE destinations
SET address = 'Sardar Sarovar Dam, Ekta Nagar, Gujarat 393151',
    is_active = 1,
    is_featured = 1,
    is_popular = 1,
    deleted_at = NULL
WHERE id = 1;

UPDATE destinations
SET address = 'Prabhas Patan, Somnath, Gujarat 362268',
    is_active = 1,
    is_featured = 1,
    is_popular = 1,
    deleted_at = NULL
WHERE id = 3;

UPDATE destinations
SET is_active = 1,
    is_featured = 1,
    is_popular = 1,
    deleted_at = NULL
WHERE id = 15;

-- Detach non-cascading restaurant links cleanly so no orphaned destination_ids remain
UPDATE restaurants
SET destination_id = NULL
WHERE destination_id IS NOT NULL AND destination_id NOT IN (1, 3, 15);

-- Remove weather records for disallowed destinations
DELETE FROM weather_records
WHERE destination_id NOT IN (1, 3, 15);

-- Remove all other destinations safely (CASCADE & SET NULL FKs preserve users, trips, admins, API settings)
DELETE FROM destinations
WHERE id NOT IN (1, 3, 15);
