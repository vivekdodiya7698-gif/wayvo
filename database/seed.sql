-- TripMitra AI - Seed Data
-- All 28 Indian States + 8 Union Territories, 14 categories, cities, curated destinations, photos, history, and initial weather snapshots.

USE tripmitra_db;

-- 1. All 28 States + 8 Union Territories
INSERT IGNORE INTO states (id, name, code, type, region) VALUES
(1, 'Andhra Pradesh', 'AP', 'state', 'South'),
(2, 'Arunachal Pradesh', 'AR', 'state', 'Northeast'),
(3, 'Assam', 'AS', 'state', 'Northeast'),
(4, 'Bihar', 'BR', 'state', 'East'),
(5, 'Chhattisgarh', 'CG', 'state', 'Central'),
(6, 'Goa', 'GA', 'state', 'West'),
(7, 'Gujarat', 'GJ', 'state', 'West'),
(8, 'Haryana', 'HR', 'state', 'North'),
(9, 'Himachal Pradesh', 'HP', 'state', 'North'),
(10, 'Jharkhand', 'JH', 'state', 'East'),
(11, 'Karnataka', 'KA', 'state', 'South'),
(12, 'Kerala', 'KL', 'state', 'South'),
(13, 'Madhya Pradesh', 'MP', 'state', 'Central'),
(14, 'Maharashtra', 'MH', 'state', 'West'),
(15, 'Manipur', 'MN', 'state', 'Northeast'),
(16, 'Meghalaya', 'ML', 'state', 'Northeast'),
(17, 'Mizoram', 'MZ', 'state', 'Northeast'),
(18, 'Nagaland', 'NL', 'state', 'Northeast'),
(19, 'Odisha', 'OD', 'state', 'East'),
(20, 'Punjab', 'PB', 'state', 'North'),
(21, 'Rajasthan', 'RJ', 'state', 'North'),
(22, 'Sikkim', 'SK', 'state', 'Northeast'),
(23, 'Tamil Nadu', 'TN', 'state', 'South'),
(24, 'Telangana', 'TS', 'state', 'South'),
(25, 'Tripura', 'TR', 'state', 'Northeast'),
(26, 'Uttar Pradesh', 'UP', 'state', 'North'),
(27, 'Uttarakhand', 'UK', 'state', 'North'),
(28, 'West Bengal', 'WB', 'state', 'East'),
(29, 'Andaman and Nicobar Islands', 'AN', 'ut', 'Islands'),
(30, 'Chandigarh', 'CH', 'ut', 'North'),
(31, 'Dadra and Nagar Haveli and Daman and Diu', 'DN', 'ut', 'West'),
(32, 'Delhi', 'DL', 'ut', 'North'),
(33, 'Jammu and Kashmir', 'JK', 'ut', 'North'),
(34, 'Ladakh', 'LA', 'ut', 'North'),
(35, 'Lakshadweep', 'LD', 'ut', 'Islands'),
(36, 'Puducherry', 'PY', 'ut', 'South');

-- 2. All 14 Categories
INSERT IGNORE INTO destination_categories (id, name, slug, icon_name) VALUES
(1, 'Historical Places', 'historical-places', 'account_balance'),
(2, 'Religious Places', 'religious-places', 'temple_hindu'),
(3, 'Hill Stations', 'hill-stations', 'terrain'),
(4, 'Beaches', 'beaches', 'beach_access'),
(5, 'Waterfalls', 'waterfalls', 'water'),
(6, 'Lakes', 'lakes', 'waves'),
(7, 'Forts', 'forts', 'castle'),
(8, 'Museums', 'museums', 'museum'),
(9, 'Adventure Places', 'adventure-places', 'hiking'),
(10, 'Wildlife Sanctuaries', 'wildlife-sanctuaries', 'pets'),
(11, 'Nature Attractions', 'nature-attractions', 'park'),
(12, 'Family Attractions', 'family-attractions', 'family_restroom'),
(13, 'Shopping Places', 'shopping-places', 'shopping_bag'),
(14, 'Famous Tourist Destinations', 'famous-tourist-destinations', 'star');

-- 3. Cities for permitted demo destinations
INSERT IGNORE INTO cities (id, state_id, name, district, latitude, longitude, is_popular) VALUES
(1, 7, 'Ekta Nagar', 'Narmada', 21.8380000, 73.7191000, TRUE),
(3, 7, 'Somnath', 'Gir Somnath', 20.8880000, 70.4012000, TRUE),
(15, 26, 'Agra', 'Agra', 27.1751000, 78.0421000, TRUE);

-- 4. Curated Destinations (Strictly 3 Allowed Locations)
INSERT IGNORE INTO destinations
(id, state_id, city_id, category_id, name, slug, district, address, summary, latitude, longitude, opening_hours, ticket_price_adult, ticket_price_child, visit_minutes, rating, is_indoor, is_featured, is_popular) VALUES
(1, 7, 1, 14, 'Statue of Unity', 'statue-of-unity', 'Narmada', 'Sardar Sarovar Dam, Ekta Nagar, Gujarat 393151', 'World''s tallest statue (182 m) honouring Sardar Vallabhbhai Patel with a viewing gallery, museum, and Valley of Flowers.', 21.8380000, 73.7191000, '08:00 AM - 06:00 PM (Tue-Sun)', 380.00, 200.00, 150, 4.80, FALSE, TRUE, TRUE),
(3, 7, 3, 2, 'Somnath Temple', 'somnath-temple', 'Gir Somnath', 'Prabhas Patan, Somnath, Gujarat 362268', 'First among the twelve sacred Jyotirlinga shrines of Shiva, perched dramatically beside the Arabian Sea.', 20.8880000, 70.4012000, '06:00 AM - 10:00 PM', 0.00, 0.00, 90, 4.90, FALSE, TRUE, TRUE),
(15, 26, 15, 1, 'Taj Mahal', 'taj-mahal', 'Agra', 'Dharmapuri, Forest Colony, Tajganj, Agra, UP 282001', 'UNESCO ivory-white marble mausoleum on the Yamuna river bank built by Emperor Shah Jahan.', 27.1751000, 78.0421000, '06:00 AM - 06:30 PM (Closed Fri)', 50.00, 0.00, 150, 4.90, FALSE, TRUE, TRUE);

-- 5. Location-matched curated photos (strictly for the 3 allowed destinations)
INSERT IGNORE INTO destination_photos (destination_id, photo_url, caption, attribution, source, is_primary, sort_order) VALUES
(1, 'https://upload.wikimedia.org/wikipedia/commons/thumb/0/07/Statue_of_Unity.jpg/960px-Statue_of_Unity.jpg', 'Statue of Unity, Ekta Nagar', 'Wikimedia Commons (CC BY-SA 4.0)', 'wikimedia_commons', TRUE, 1),
(1, 'https://images.unsplash.com/photo-1587474260584-136574528ed5?auto=format&fit=crop&w=900&q=80', 'Narmada Valley & Memorial Complex', 'Unsplash License', 'curated', FALSE, 2),
(3, 'https://images.unsplash.com/photo-1582510003544-4d00b7f74220?auto=format&fit=crop&w=900&q=80', 'Somnath Temple Coastal Shrine', 'Unsplash License', 'curated', TRUE, 1),
(15, 'https://images.unsplash.com/photo-1564507592333-c60657eea523?auto=format&fit=crop&w=900&q=80', 'Taj Mahal, Agra', 'Unsplash License', 'curated', TRUE, 1),
(15, 'https://images.unsplash.com/photo-1548013146-72479768bada?auto=format&fit=crop&w=900&q=80', 'Taj Mahal Gardens & Reflections', 'Unsplash License', 'curated', FALSE, 2);

-- 6. Historical Records (strictly for the 3 allowed destinations)
INSERT IGNORE INTO destination_history
(destination_id, historical_background, construction_period, important_events, architecture, cultural_significance, famous_facts, tourist_tips) VALUES
(1, 'Built to honour Sardar Vallabhbhai Patel, India''s first Deputy Prime Minister and Home Minister, who united 562 princely states.', '2013 - 2018', 'Inaugurated on 31 October 2018 on Sardar Patel''s 143rd birth anniversary.', '182-metre bronze-clad steel and reinforced concrete structure engineered for high wind resistance.', 'Symbolizes national integration and engineering achievement on Sadhu Bet island.', 'Tallest statue in the world, visible from over 7 km away.', 'Book viewing gallery slots early; closed on Mondays for maintenance.'),
(3, 'Revered across centuries as the first of the twelve sacred Jyotirlinga shrines of Lord Shiva on the coast of Prabhas Patan, Somnath.', 'Ancient Heritage (Rebuilt 1951)', 'Consecrated in 1951 under Dr. Rajendra Prasad and Sardar Patel''s initiative.', 'Traditional Chalukya (Kailash Mahameru Prasad) sandstone craftsmanship carved by Sompura artisans.', 'Unbroken spiritual heritage overlooking the Arabian Sea and Triveni Sangam.', 'The Baan Stambh pillar notes an uninterrupted sea line straight to the South Pole.', 'Evening Aarti (7:00 PM) and the sound-and-light show are highlights; use cloakrooms for phones.'),
(15, 'Commissioned by Mughal Emperor Shah Jahan in memory of his wife Mumtaz Mahal on the southern bank of the Yamuna.', '1632 - 1653 CE', 'Designated a UNESCO World Heritage Site in 1983.', 'Symmetrical Indo-Islamic Mughal architecture crafted from translucent Makrana marble inlaid with pietra dura gemstones.', 'Pinnacle of Mughal craftsmanship blending Persian, Timurid, and Indian styles.', 'Four outer minarets tilt slightly outward to protect the main tomb in earthquakes.', 'Closed on Fridays; sunrise entry offers cooler temperatures and fewer crowds.');
