-- Migration 015: Restore the 5 Approved Main Destinations
-- 1. Taj Mahal – Agra (id = 15)
-- 2. Statue of Unity – Ekta Nagar (id = 1)
-- 3. Somnath Temple – Somnath (id = 3)
-- 4. Gir National Park – Sasan Gir (id = 5)
-- 5. Dwarkadhish Temple – Dwarka (id = 4)

USE tripmitra_db;

INSERT IGNORE INTO cities (id, state_id, name, district, latitude, longitude, is_popular) VALUES
(4, 7, 'Dwarka', 'Devbhumi Dwarka', 22.2376000, 68.9674000, TRUE),
(5, 7, 'Sasan Gir', 'Junagadh', 21.1243000, 70.8240000, TRUE);

INSERT IGNORE INTO destinations
(id, state_id, city_id, category_id, name, slug, district, address, summary, latitude, longitude, opening_hours, ticket_price_adult, ticket_price_child, visit_minutes, rating, is_indoor, is_featured, is_popular, is_active, deleted_at)
VALUES
(4, 7, 4, 2, 'Dwarkadhish Temple', 'dwarkadhish-temple', 'Devbhumi Dwarka', 'Dwarka, Gujarat 361335', 'Ancient Chalukya-style temple dedicated to Lord Krishna, one of the sacred Char Dham pilgrimage sites.', 22.2376000, 68.9674000, '06:30 AM - 09:30 PM', 0.00, 0.00, 90, 4.90, FALSE, TRUE, TRUE, 1, NULL),
(5, 7, 5, 10, 'Gir National Park', 'gir-national-park', 'Junagadh', 'Sasan Gir, Junagadh, Gujarat 362135', 'The only natural habitat of the wild Asiatic Lion across dry deciduous forests and savannahs.', 21.1243000, 70.8240000, '06:00 AM - 05:30 PM (Closed Monsoons)', 800.00, 400.00, 180, 4.70, FALSE, TRUE, TRUE, 1, NULL);

UPDATE destinations
SET is_active = 1, is_featured = 1, is_popular = 1, deleted_at = NULL
WHERE id IN (1, 3, 4, 5, 15);

-- Photos & images for Dwarkadhish Temple (4) and Gir National Park (5) without touching 1, 3, 15
INSERT INTO destination_images (destination_id, image_url, thumbnail_url, image_source, image_attribution, is_primary, sort_order)
SELECT 4, 'https://images.unsplash.com/photo-1524492412937-b28074a5d7da?auto=format&fit=crop&w=900&q=80', 'https://images.unsplash.com/photo-1524492412937-b28074a5d7da?auto=format&fit=crop&w=900&q=80', 'curated', 'Dwarkadhish Temple Archive', 1, 1
WHERE NOT EXISTS (SELECT 1 FROM destination_images WHERE destination_id = 4);

INSERT INTO destination_photos (destination_id, photo_url, caption, attribution, source, is_primary, sort_order)
SELECT 4, 'https://images.unsplash.com/photo-1524492412937-b28074a5d7da?auto=format&fit=crop&w=900&q=80', 'Dwarkadhish Temple, Dwarka', 'Curated Heritage Archive', 'curated', TRUE, 1
WHERE NOT EXISTS (SELECT 1 FROM destination_photos WHERE destination_id = 4);

INSERT INTO destination_images (destination_id, image_url, thumbnail_url, image_source, image_attribution, is_primary, sort_order)
SELECT 5, 'https://upload.wikimedia.org/wikipedia/commons/thumb/6/6e/Asiatic_Lioness_in_Gir.jpg/960px-Asiatic_Lioness_in_Gir.jpg', 'https://upload.wikimedia.org/wikipedia/commons/thumb/6/6e/Asiatic_Lioness_in_Gir.jpg/960px-Asiatic_Lioness_in_Gir.jpg', 'wikimedia_commons', 'Wikimedia Commons (CC BY-SA 4.0)', 1, 1
WHERE NOT EXISTS (SELECT 1 FROM destination_images WHERE destination_id = 5);

INSERT INTO destination_photos (destination_id, photo_url, caption, attribution, source, is_primary, sort_order)
SELECT 5, 'https://upload.wikimedia.org/wikipedia/commons/thumb/6/6e/Asiatic_Lioness_in_Gir.jpg/960px-Asiatic_Lioness_in_Gir.jpg', 'Asiatic Lion in Gir National Park', 'Wikimedia Commons (CC BY-SA 4.0)', 'wikimedia_commons', TRUE, 1
WHERE NOT EXISTS (SELECT 1 FROM destination_photos WHERE destination_id = 5);

INSERT INTO destination_history
(destination_id, historical_background, construction_period, important_events, architecture, cultural_significance, famous_facts, tourist_tips)
SELECT 4, 'Dedicated to Lord Krishna as Dwarkadhish (King of Dwarka), revered as one of the four sacred Char Dham pilgrimage shrines.', '15th - 16th Century (Origins ~2000+ years)', 'Flag hoisted atop the shikhar five times daily as an enduring living tradition.', 'Five-storeyed limestone structure supported by 72 carved pillars with a 78-metre spire.', 'Central Vaishnavite and Char Dham pilgrimage landmark at the confluence of Gomti River and the Arabian Sea.', 'Entry via Swarga Dwar and exit via Moksha Dwar along 56 sacred steps.', 'Dress modestly; afternoon temple closure occurs 1:00 PM - 5:00 PM.'
WHERE NOT EXISTS (SELECT 1 FROM destination_history WHERE destination_id = 4);

INSERT INTO destination_history
(destination_id, historical_background, construction_period, important_events, architecture, cultural_significance, famous_facts, tourist_tips)
SELECT 5, 'Established as a sanctuary in 1965 to safeguard the critically endangered Asiatic Lion.', 'Declared Sanctuary 1965 · National Park 1975', 'Home to over 670 wild Asiatic Lions thriving through community conservation.', 'Dry deciduous teak forest, scrub savannah, and seven perennial river valleys.', 'Unique harmony between indigenous Maldhari pastoralists and free-ranging wildlife.', 'Only wild habitat for Asiatic Lions outside Africa.', 'Online safari permits via girlion.gujarat.gov.in are mandatory; closed mid-June to mid-October.'
WHERE NOT EXISTS (SELECT 1 FROM destination_history WHERE destination_id = 5);

-- Remove any other unapproved main destinations outside (1, 3, 4, 5, 15)
DELETE FROM weather_records WHERE destination_id NOT IN (1, 3, 4, 5, 15);
UPDATE restaurants SET destination_id = NULL WHERE destination_id IS NOT NULL AND destination_id NOT IN (1, 3, 4, 5, 15);
DELETE FROM destinations WHERE id NOT IN (1, 3, 4, 5, 15);
