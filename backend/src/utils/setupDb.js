const fs = require('fs');
const path = require('path');
const mysql = require('mysql2/promise');
const bcrypt = require('bcryptjs');
const env = require('../config/environment');
const { seedDestinationSpecialInfoAndSchedules } = require('./seedDestinationSpecialInfo');

async function runSetup() {
  const conn = await mysql.createConnection({
    host: env.db.host,
    user: env.db.user,
    password: env.db.password,
    port: env.db.port,
    multipleStatements: true,
  });

  try {
    const schemaPath = path.resolve(__dirname, '../../../database/schema.sql');
    const seedPath = path.resolve(__dirname, '../../../database/seed.sql');

    const schemaSql = fs.readFileSync(schemaPath, 'utf8');
    const seedSql = fs.readFileSync(seedPath, 'utf8');

    console.log('Applying database/schema.sql...');
    await conn.query(schemaSql);

    await conn.query(`USE \`${env.db.database}\``);

    // Ensure destination_photos has attribution and source columns on existing DBs
    const [photoCols] = await conn.query('SHOW COLUMNS FROM destination_photos');
    const colNames = photoCols.map((c) => c.Field);
    if (!colNames.includes('attribution')) {
      await conn.query(
        'ALTER TABLE destination_photos ADD COLUMN attribution VARCHAR(300) NULL AFTER caption',
      );
    }
    if (!colNames.includes('source')) {
      await conn.query(
        "ALTER TABLE destination_photos ADD COLUMN source VARCHAR(80) NOT NULL DEFAULT 'curated' AFTER attribution",
      );
    }

    // Ensure trips supports paused status and nullable guest user_id
    await conn.query(
      "ALTER TABLE trips MODIFY COLUMN user_id BIGINT UNSIGNED NULL, MODIFY COLUMN status ENUM('upcoming','active','paused','completed','cancelled') NOT NULL DEFAULT 'upcoming'",
    );

    // Ensure weather_records supports extended live weather fields
    const [weatherCols] = await conn.query('SHOW COLUMNS FROM weather_records');
    const weatherColNames = weatherCols.map((c) => c.Field);
    if (!weatherColNames.includes('visibility_meters')) {
      await conn.query(
        'ALTER TABLE weather_records ADD COLUMN visibility_meters INT NULL AFTER rain_probability',
      );
    }
    if (!weatherColNames.includes('rain_mm')) {
      await conn.query(
        'ALTER TABLE weather_records ADD COLUMN rain_mm DECIMAL(6,2) NULL AFTER visibility_meters',
      );
    }
    if (!weatherColNames.includes('snow_mm')) {
      await conn.query(
        'ALTER TABLE weather_records ADD COLUMN snow_mm DECIMAL(6,2) NULL AFTER rain_mm',
      );
    }
    if (!weatherColNames.includes('provider')) {
      await conn.query(
        'ALTER TABLE weather_records ADD COLUMN provider VARCHAR(40) NULL AFTER snow_mm',
      );
    }

    await conn.query(`
      CREATE TABLE IF NOT EXISTS weather_api_usage (
        usage_date CHAR(10) PRIMARY KEY,
        calls_count INT UNSIGNED NOT NULL DEFAULT 0,
        daily_limit INT UNSIGNED NOT NULL DEFAULT 1000,
        last_call_at DATETIME NULL,
        updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
      )
    `);

    // Migration 005: Smart Trip Planning, Hotels, Restaurants, Itineraries, Preferences
    const mig005Path = path.resolve(
      __dirname,
      '../../../database/migrations/005_smart_trip_hotels_restaurants.sql',
    );
    const mig005Sql = fs.readFileSync(mig005Path, 'utf8');
    await conn.query(mig005Sql);

    // Migration 006: destination_images table + backfill from destination_photos
    const mig006Path = path.resolve(
      __dirname,
      '../../../database/migrations/006_destination_images_table.sql',
    );
    const mig006Sql = fs.readFileSync(mig006Path, 'utf8');
    await conn.query(mig006Sql);

    await conn.query(`
      INSERT INTO destination_images
        (destination_id, image_url, thumbnail_url, image_source, image_attribution, is_primary, sort_order, created_at)
      SELECT dp.destination_id, dp.photo_url, dp.photo_url, COALESCE(dp.source, 'curated'),
             dp.attribution, dp.is_primary, dp.sort_order, dp.created_at
      FROM destination_photos dp
      WHERE NOT EXISTS (
        SELECT 1 FROM destination_images di
        WHERE di.destination_id = dp.destination_id AND di.image_url = dp.photo_url
      )
    `);

    const ensureColumn = async (table, col, alterSql) => {
      const [cols] = await conn.query(`SHOW COLUMNS FROM \`${table}\``);
      if (!cols.some((c) => c.Field === col)) {
        await conn.query(`ALTER TABLE \`${table}\` ${alterSql}`);
      }
    };

    await ensureColumn(
      'restaurants',
      'destination_id',
      'ADD COLUMN destination_id BIGINT UNSIGNED NULL AFTER city_id',
    );
    await ensureColumn(
      'restaurants',
      'category_id',
      'ADD COLUMN category_id BIGINT UNSIGNED NULL AFTER destination_id',
    );
    await ensureColumn(
      'restaurants',
      'food_type',
      "ADD COLUMN food_type ENUM('pure_veg','veg','non_veg','multi') NOT NULL DEFAULT 'multi' AFTER is_vegetarian",
    );
    await ensureColumn(
      'restaurants',
      'cuisine_tags',
      'ADD COLUMN cuisine_tags VARCHAR(240) NULL AFTER food_type',
    );
    await ensureColumn(
      'restaurants',
      'avg_price_per_person_inr',
      'ADD COLUMN avg_price_per_person_inr DECIMAL(10,2) NULL AFTER cuisine_tags',
    );
    await ensureColumn(
      'restaurants',
      'is_budget_friendly',
      'ADD COLUMN is_budget_friendly TINYINT(1) NOT NULL DEFAULT 0 AFTER avg_price_per_person_inr',
    );
    await ensureColumn(
      'restaurants',
      'is_active',
      'ADD COLUMN is_active TINYINT(1) NOT NULL DEFAULT 1 AFTER is_budget_friendly',
    );
    await ensureColumn(
      'restaurants',
      'source',
      "ADD COLUMN source VARCHAR(60) NOT NULL DEFAULT 'curated' AFTER is_active",
    );

    await ensureColumn('trips', 'start_date', 'ADD COLUMN start_date DATE NULL AFTER start_at');
    await ensureColumn('trips', 'return_date', 'ADD COLUMN return_date DATE NULL AFTER start_date');
    await ensureColumn(
      'trips',
      'travellers_count',
      'ADD COLUMN travellers_count INT NOT NULL DEFAULT 1 AFTER return_date',
    );
    await ensureColumn(
      'trips',
      'travel_mode',
      "ADD COLUMN travel_mode ENUM('car','bike','public_transport') NOT NULL DEFAULT 'car' AFTER travellers_count",
    );
    await ensureColumn(
      'trips',
      'is_multi_day',
      'ADD COLUMN is_multi_day TINYINT(1) NOT NULL DEFAULT 0 AFTER travel_mode',
    );
    await ensureColumn(
      'trips',
      'hotel_required',
      'ADD COLUMN hotel_required TINYINT(1) NOT NULL DEFAULT 0 AFTER is_multi_day',
    );
    await ensureColumn(
      'trips',
      'restaurants_required',
      'ADD COLUMN restaurants_required TINYINT(1) NOT NULL DEFAULT 0 AFTER hotel_required',
    );
    await ensureColumn(
      'trip_stops',
      'day_no',
      'ADD COLUMN day_no INT NOT NULL DEFAULT 1 AFTER seq',
    );

    // Seed restaurant categories (10 required filters)
    const categories = [
      ['Vegetarian', 'vegetarian'],
      ['Non-Vegetarian', 'non-vegetarian'],
      ['Pure Vegetarian', 'pure-vegetarian'],
      ['Gujarati', 'gujarati'],
      ['Punjabi', 'punjabi'],
      ['South Indian', 'south-indian'],
      ['Fast Food', 'fast-food'],
      ['Cafe', 'cafe'],
      ['Budget-friendly', 'budget-friendly'],
      ['Family Restaurant', 'family-restaurant'],
    ];
    for (const [name, slug] of categories) {
      await conn.query(
        'INSERT IGNORE INTO restaurant_categories (name, slug) VALUES (?, ?)',
        [name, slug],
      );
    }

    // Seed curated hotels if empty
    const [hotelCnt] = await conn.query('SELECT COUNT(*) AS cnt FROM hotels');
    if (hotelCnt[0].cnt === 0) {
      const seedHotels = [
        {
          destId: 7,
          cityId: 7,
          name: 'Sabarmati Riverside Stay',
          category: 'standard',
          address: 'Ashram Road, Ahmedabad, Gujarat',
          desc: 'Clean business & family stay near Sabarmati Riverfront and Science City.',
          lat: 23.0418,
          lng: 72.5797,
          price: 2800,
          bookingUrl: 'https://www.openstreetmap.org/?mlat=23.0418&mlon=72.5797',
          img: 'https://images.unsplash.com/photo-1566073771259-6a8506099945?auto=format&fit=crop&w=900&q=80',
          amenities: ['Wi-Fi', 'Parking', 'AC', 'Breakfast'],
        },
        {
          destId: 1,
          cityId: 1,
          name: 'Narmada Valley Eco Resort',
          category: 'resort',
          address: 'Ekta Nagar Road, Kevadia, Gujarat',
          desc: 'Nature resort close to Statue of Unity viewing gallery with shuttle access.',
          lat: 21.8482,
          lng: 73.7041,
          price: 4600,
          bookingUrl: 'https://www.openstreetmap.org/?mlat=21.8482&mlon=73.7041',
          img: 'https://images.unsplash.com/photo-1582719478250-c89cae4dc85b?auto=format&fit=crop&w=900&q=80',
          amenities: ['Pool', 'Parking', 'Restaurant', 'Wi-Fi', 'Family Rooms'],
        },
        {
          destId: 1,
          cityId: 1,
          name: 'Kevadia Comfort Guest House',
          category: 'guest_house',
          address: 'Garudeshwar Circle, Kevadia, Gujarat',
          desc: 'Budget-friendly guest rooms 3 km from Statue of Unity complex.',
          lat: 21.8561,
          lng: 73.6889,
          price: 1500,
          bookingUrl: 'https://www.openstreetmap.org/?mlat=21.8561&mlon=73.6889',
          img: 'https://images.unsplash.com/photo-1590490360182-c33d57733427?auto=format&fit=crop&w=900&q=80',
          amenities: ['Wi-Fi', 'Parking', 'Hot Water'],
        },
        {
          destId: null,
          cityId: null,
          name: 'Alkapuri Plaza Vadodara',
          category: 'premium',
          address: 'RC Dutt Road, Alkapuri, Vadodara, Gujarat',
          desc: 'Central highway stopover hotel in Vadodara for Kevadia–Surat travellers.',
          lat: 22.3106,
          lng: 73.1726,
          price: 4200,
          bookingUrl: 'https://www.openstreetmap.org/?mlat=22.3106&mlon=73.1726',
          img: 'https://images.unsplash.com/photo-1551882547-ff40c63fe5fa?auto=format&fit=crop&w=900&q=80',
          amenities: ['Wi-Fi', 'Gym', 'EV Charging', 'Restaurant', 'AC'],
        },
        {
          destId: null,
          cityId: null,
          name: 'Tapi Riverfront Inn Surat',
          category: 'budget',
          address: 'Athwa Gate, Surat, Gujarat',
          desc: 'Convenient transit hotel near NH48 & Surat railway corridor.',
          lat: 21.1865,
          lng: 72.8115,
          price: 1850,
          bookingUrl: 'https://www.openstreetmap.org/?mlat=21.1865&mlon=72.8115',
          img: 'https://images.unsplash.com/photo-1618773928121-c32242e63f39?auto=format&fit=crop&w=900&q=80',
          amenities: ['Wi-Fi', 'AC', '24x7 Check-in'],
        },
        {
          destId: 12,
          cityId: 11,
          name: 'Colaba Seafront Heritage Hotel',
          category: 'luxury',
          address: 'Apollo Bunder, Colaba, Mumbai, Maharashtra',
          desc: 'Luxury waterfront hotel steps away from Gateway of India.',
          lat: 18.9211,
          lng: 72.8331,
          price: 9800,
          bookingUrl: 'https://www.openstreetmap.org/?mlat=18.9211&mlon=72.8331',
          img: 'https://images.unsplash.com/photo-1542314831-068cd1dbfeeb?auto=format&fit=crop&w=900&q=80',
          amenities: ['Sea View', 'Spa', 'Wi-Fi', 'Valet Parking', 'Restaurant'],
        },
        {
          destId: 5,
          cityId: 5,
          name: 'Gir Lion Trail Jungle Lodge',
          category: 'resort',
          address: 'Sasan Gir Main Road, Junagadh, Gujarat',
          desc: 'Eco resort bordering Gir National Park safari booking zone.',
          lat: 21.1684,
          lng: 70.5941,
          price: 5200,
          bookingUrl: 'https://www.openstreetmap.org/?mlat=21.1684&mlon=70.5941',
          img: 'https://images.unsplash.com/photo-1571896349842-33c89424de2d?auto=format&fit=crop&w=900&q=80',
          amenities: ['Pool', 'Parking', 'Safari Desk', 'Family Rooms'],
        },
        {
          destId: 3,
          cityId: 3,
          name: 'Prabhas Sagar Inn Somnath',
          category: 'standard',
          address: 'Somnath Mandir Bypass, Veraval, Gujarat',
          desc: 'Peaceful family stay within 1.5 km of Somnath Temple.',
          lat: 20.8919,
          lng: 70.4095,
          price: 2400,
          bookingUrl: 'https://www.openstreetmap.org/?mlat=20.8919&mlon=70.4095',
          img: 'https://images.unsplash.com/photo-1520250497591-112f2f40a3f4?auto=format&fit=crop&w=900&q=80',
          amenities: ['Wi-Fi', 'Parking', 'Pure Veg Kitchen', 'AC'],
        },
        {
          destId: 10,
          cityId: 9,
          name: 'Pichola Haveli Suites',
          category: 'premium',
          address: 'Chandpole, Udaipur, Rajasthan',
          desc: 'Traditional courtyard haveli overlooking Lake Pichola hills.',
          lat: 24.5789,
          lng: 73.6795,
          price: 5600,
          bookingUrl: 'https://www.openstreetmap.org/?mlat=24.5789&mlon=73.6795',
          img: 'https://images.unsplash.com/photo-1564501049412-61c2a3083791?auto=format&fit=crop&w=900&q=80',
          amenities: ['Rooftop Dining', 'Wi-Fi', 'Heritage View', 'AC'],
        },
        {
          destId: 20,
          cityId: 20,
          name: 'Beas Pine Chalet Manali',
          category: 'resort',
          address: 'Old Manali Club House Road, Himachal Pradesh',
          desc: 'Mountain chalet surrounded by apple orchards and snow peaks.',
          lat: 32.2535,
          lng: 77.1812,
          price: 3900,
          bookingUrl: 'https://www.openstreetmap.org/?mlat=32.2535&mlon=77.1812',
          img: 'https://images.unsplash.com/photo-1445019980597-93fa8acb246c?auto=format&fit=crop&w=900&q=80',
          amenities: ['Heater', 'Mountain View', 'Parking', 'Wi-Fi'],
        },
      ];

      for (const h of seedHotels) {
        const [ins] = await conn.query(
          `INSERT INTO hotels
            (destination_id, city_id, name, category, address, description, latitude, longitude, indicative_price_per_night_inr, price_is_indicative, booking_url, provider_rating, is_active)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, ?, NULL, 1)`,
          [
            h.destId,
            h.cityId,
            h.name,
            h.category,
            h.address,
            h.desc,
            h.lat,
            h.lng,
            h.price,
            h.bookingUrl,
          ],
        );
        await conn.query(
          `INSERT INTO hotel_images (hotel_id, photo_url, caption, attribution, source, is_primary, sort_order)
           VALUES (?, ?, ?, 'Unsplash Editorial', 'curated', 1, 1)`,
          [ins.insertId, h.img, h.name],
        );
        for (const am of h.amenities) {
          await conn.query(
            'INSERT IGNORE INTO hotel_amenities (hotel_id, amenity_name) VALUES (?, ?)',
            [ins.insertId, am],
          );
        }
      }
    }

    // Seed curated restaurants if empty
    const [restCnt] = await conn.query('SELECT COUNT(*) AS cnt FROM restaurants');
    if (restCnt[0].cnt === 0) {
      const [catRows] = await conn.query('SELECT id, slug FROM restaurant_categories');
      const catBySlug = Object.fromEntries(catRows.map((c) => [c.slug, c.id]));

      const seedRestaurants = [
        {
          destId: 7,
          cityId: 7,
          name: 'Amdavad Kathiyawadi Thal',
          address: 'SG Highway, Sola, Ahmedabad',
          lat: 23.0731,
          lng: 72.5174,
          foodType: 'pure_veg',
          catSlug: 'gujarati',
          cuisines: 'Gujarati, Pure Vegetarian, Family Restaurant',
          avgPrice: 320,
          isBudget: 1,
          isFamily: 1,
          isVeg: 1,
          hours: '11:00 AM - 10:30 PM',
          img: 'https://images.unsplash.com/photo-1585937421612-70a008356fbe?auto=format&fit=crop&w=900&q=80',
        },
        {
          destId: 1,
          cityId: 1,
          name: 'Ekta Nagar Spice Courtyard',
          address: 'Near Valley of Flowers Gate, Kevadia',
          lat: 21.8412,
          lng: 73.7155,
          foodType: 'pure_veg',
          catSlug: 'family-restaurant',
          cuisines: 'Pure Vegetarian, Gujarati, South Indian, Family Restaurant',
          avgPrice: 350,
          isBudget: 0,
          isFamily: 1,
          isVeg: 1,
          hours: '08:00 AM - 10:00 PM',
          img: 'https://images.unsplash.com/photo-1517248135467-4c7edcad34c4?auto=format&fit=crop&w=900&q=80',
        },
        {
          destId: null,
          cityId: null,
          name: 'Vadodara Highway Tandoor',
          address: 'NH48 Golden Chokdi, Vadodara',
          lat: 22.3418,
          lng: 73.2358,
          foodType: 'multi',
          catSlug: 'punjabi',
          cuisines: 'Punjabi, Vegetarian, Non-Vegetarian, Family Restaurant',
          avgPrice: 380,
          isBudget: 0,
          isFamily: 1,
          isVeg: 0,
          hours: '07:00 AM - 11:30 PM',
          img: 'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?auto=format&fit=crop&w=900&q=80',
        },
        {
          destId: null,
          cityId: null,
          name: 'Surat Locho & Chai Cafe',
          address: 'Piplod Main Road, Surat',
          lat: 21.1588,
          lng: 72.7712,
          foodType: 'pure_veg',
          catSlug: 'cafe',
          cuisines: 'Cafe, Fast Food, Budget-friendly, Pure Vegetarian',
          avgPrice: 160,
          isBudget: 1,
          isFamily: 1,
          isVeg: 1,
          hours: '07:00 AM - 10:30 PM',
          img: 'https://images.unsplash.com/photo-1501339847302-ac426a4a7cbb?auto=format&fit=crop&w=900&q=80',
        },
        {
          destId: 12,
          cityId: 11,
          name: 'Gateway Dakshin Kitchen',
          address: 'Kala Ghoda, Fort, Mumbai',
          lat: 18.9278,
          lng: 72.8321,
          foodType: 'multi',
          catSlug: 'south-indian',
          cuisines: 'South Indian, Vegetarian, Non-Vegetarian, Family Restaurant',
          avgPrice: 450,
          isBudget: 0,
          isFamily: 1,
          isVeg: 0,
          hours: '08:00 AM - 11:00 PM',
          img: 'https://images.unsplash.com/photo-1630383249896-424e482df921?auto=format&fit=crop&w=900&q=80',
        },
        {
          destId: 5,
          cityId: 5,
          name: 'Sasan Gir Dhaba & Grill',
          address: 'Mendarda Highway, Sasan Gir',
          lat: 21.1619,
          lng: 70.5988,
          foodType: 'veg',
          catSlug: 'budget-friendly',
          cuisines: 'Gujarati, Punjabi, Budget-friendly, Vegetarian',
          avgPrice: 240,
          isBudget: 1,
          isFamily: 1,
          isVeg: 1,
          hours: '07:30 AM - 10:30 PM',
          img: 'https://images.unsplash.com/photo-1552566626-52f8b828add9?auto=format&fit=crop&w=900&q=80',
        },
        {
          destId: 8,
          cityId: 8,
          name: 'Pink City Chokhi Rasoi',
          address: 'MI Road, Jaipur, Rajasthan',
          lat: 26.9154,
          lng: 75.8148,
          foodType: 'pure_veg',
          catSlug: 'family-restaurant',
          cuisines: 'Pure Vegetarian, Family Restaurant, Fast Food',
          avgPrice: 400,
          isBudget: 0,
          isFamily: 1,
          isVeg: 1,
          hours: '11:00 AM - 11:00 PM',
          img: 'https://images.unsplash.com/photo-1514933651103-005eec06c04b?auto=format&fit=crop&w=900&q=80',
        },
        {
          destId: 20,
          cityId: 20,
          name: 'Mall Road Cedar Bakehouse',
          address: 'Mall Road, Manali, Himachal Pradesh',
          lat: 32.2432,
          lng: 77.1892,
          foodType: 'multi',
          catSlug: 'fast-food',
          cuisines: 'Cafe, Fast Food, Non-Vegetarian, Budget-friendly',
          avgPrice: 290,
          isBudget: 1,
          isFamily: 1,
          isVeg: 0,
          hours: '08:30 AM - 10:00 PM',
          img: 'https://images.unsplash.com/photo-1559925393-8be0ec4767c8?auto=format&fit=crop&w=900&q=80',
        },
      ];

      for (const r of seedRestaurants) {
        const [ins] = await conn.query(
          `INSERT INTO restaurants
            (destination_id, category_id, city_id, name, address, latitude, longitude, rating, price_level, is_vegetarian, food_type, cuisine_tags, avg_price_per_person_inr, is_budget_friendly, is_family_friendly, photo_url, opening_hours_text, is_active, source)
           VALUES (?, ?, ?, ?, ?, ?, ?, NULL, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 'curated')`,
          [
            r.destId,
            catBySlug[r.catSlug] || null,
            r.cityId,
            r.name,
            r.address,
            r.lat,
            r.lng,
            r.isBudget ? 1 : 2,
            r.isVeg,
            r.foodType,
            r.cuisines,
            r.avgPrice,
            r.isBudget,
            r.isFamily,
            r.img,
            r.hours,
          ],
        );
        await conn.query(
          `INSERT INTO restaurant_images (restaurant_id, photo_url, caption, attribution, source, is_primary, sort_order)
           VALUES (?, ?, ?, 'Unsplash Editorial', 'curated', 1, 1)`,
          [ins.insertId, r.img, r.name],
        );
      }
    }

    console.log('Applying database/seed.sql...');
    await conn.query(seedSql);

    // Ensure a sample traveller and admin account exist with real bcrypt hashes.
    const demoPassHash = await bcrypt.hash('Password123', 10);
    const adminPassHash = await bcrypt.hash('Admin123!', 10);

    await conn.query(
      `INSERT IGNORE INTO users (name, email, mobile_number, password_hash, role)
       VALUES (?, ?, ?, ?, 'user')`,
      ['Aarav Patel', 'aarav.patel@example.com', '+91 9876543210', demoPassHash],
    );

    await conn.query(
      `INSERT IGNORE INTO users (name, email, mobile_number, password_hash, role)
       VALUES (?, ?, ?, ?, 'admin')`,
      ['TripMitra Admin', 'admin@tripmitra.in', '+91 9000000001', adminPassHash],
    );

    // Migration 007: RBAC Admin Roles, API Management, Usage Tracking, CMS, Flags, Support
    const [userCols] = await conn.query('SHOW COLUMNS FROM users');
    const userColNames = userCols.map((c) => c.Field);
    if (!userColNames.includes('admin_role')) {
      await conn.query(
        "ALTER TABLE users ADD COLUMN admin_role ENUM('none','super_admin','content_admin','support_admin') NOT NULL DEFAULT 'none' AFTER role",
      );
    }
    if (!userColNames.includes('is_active')) {
      await conn.query(
        'ALTER TABLE users ADD COLUMN is_active BOOLEAN NOT NULL DEFAULT TRUE AFTER is_blocked',
      );
    }
    if (!userColNames.includes('deactivated_at')) {
      await conn.query(
        'ALTER TABLE users ADD COLUMN deactivated_at DATETIME NULL AFTER deleted_at',
      );
    }
    await conn.query(
      "UPDATE users SET admin_role = 'super_admin' WHERE role = 'admin' AND admin_role = 'none'",
    );

    const mig007Path = path.resolve(
      __dirname,
      '../../../database/migrations/007_platform_admin_api_cms.sql',
    );
    const mig007Sql = fs.readFileSync(mig007Path, 'utf8');
    await conn.query(mig007Sql);

    // Seed default API providers (credentials are managed via Admin API Management & encrypted at rest)
    const defaultProviders = [
      ['openweathermap', 'OpenWeatherMap One Call 3.0', 'weather', 'https://api.openweathermap.org/data/3.0/onecall', 1, 1000, 'per_call', null],
      ['osrm_routing', 'OSRM Road Routing', 'routing', 'https://router.project-osrm.org/route/v1/driving', 0, null, 'free', 0],
      ['osm_tiles', 'OpenStreetMap Tile Server', 'map_tiles', 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', 0, null, 'free', 0],
      ['nominatim_geocoding', 'Nominatim Geocoding', 'geocoding', 'https://nominatim.openstreetmap.org', 0, null, 'free', 0],
      ['overpass_poi', 'OSM Overpass POI', 'nearby_places', 'https://overpass-api.de/api/interpreter', 0, null, 'free', 0],
      ['gemini_ai', 'Gemini AI Travel Assistant', 'ai', 'https://generativelanguage.googleapis.com/v1beta', 1, 1500, 'free', 0],
      ['wikimedia_images', 'Wikimedia Commons Media API', 'images', 'https://en.wikipedia.org/api/rest_v1', 0, null, 'free', 0],
      ['fcm_push', 'Firebase Cloud Messaging', 'notifications', 'https://fcm.googleapis.com/fcm/send', 1, null, 'free', 0],
    ];
    for (const [key, name, type, url, reqKey, dailyLim, pricingUnit, cost] of defaultProviders) {
      await conn.query(
        `INSERT IGNORE INTO api_providers
          (provider_key, provider_name, service_type, endpoint_url, environment, is_active, requires_key, daily_limit, pricing_unit, cost_per_unit_usd)
         VALUES (?, ?, ?, ?, 'development', 1, ?, ?, ?, ?)`,
        [key, name, type, url, reqKey, dailyLim, pricingUnit, cost],
      );
    }

    // Seed App Feature Flags (all active by default)
    const defaultFlags = [
      ['trip_planning', 'Smart Trip Planning', 'Multi-stop From/To route builder and planner'],
      ['multiple_destinations', 'Multiple Intermediate Destinations', 'Unlimited intermediate stops and reordering'],
      ['gps_tracking', 'Live GPS Tracking', 'Geolocation, auto check-in, and turn navigation'],
      ['location_sharing', 'Live Location Sharing', 'Secure Socket.IO tracking links and WhatsApp share'],
      ['weather', 'Live Weather & Alerts', 'OpenWeatherMap forecasts, route weather, and safety warnings'],
      ['nearby_attractions', 'Nearby Attractions', 'Curated DB & OSM Overpass nearby POIs'],
      ['hotel_suggestions', 'Optional Hotel Recommendations', 'Indicative hotel and stay discovery along routes'],
      ['restaurant_suggestions', 'Optional Restaurant Recommendations', 'Cuisine-filtered restaurants near stops and routes'],
      ['fuel_calculator', 'Fuel & Travel Cost Calculator', 'Road-distance fuel expense and trip budget tracking'],
      ['trip_history', 'Trip History', 'Planned, active, paused, completed, and cancelled trips'],
      ['pdf_export', 'PDF Itinerary Export', 'Exportable formatted trip summary and cost breakdown'],
      ['ai_assistant', 'AI Travel Assistant', 'Gemini-backed or curated day-wise itinerary and break suggestions'],
      ['offline_itinerary', 'Offline Itinerary Cache', 'Local cached itinerary access without connectivity'],
    ];
    for (const [flagKey, label, desc] of defaultFlags) {
      await conn.query(
        `INSERT IGNORE INTO app_feature_flags (flag_key, label, description, is_enabled)
         VALUES (?, ?, ?, 1)`,
        [flagKey, label, desc],
      );
    }

    // Seed App Settings
    const defaultSettings = [
      ['app_name', 'TripMitra AI', 'general', 1],
      ['support_email', 'support@tripmitra.in', 'general', 1],
      ['support_phone', '+91 90000 00001', 'general', 1],
      ['default_language', 'en', 'general', 1],
      ['default_currency', 'INR', 'general', 1],
      ['maintenance_mode', 'false', 'general', 1],
      ['min_supported_version', '1.0.0', 'general', 1],
      ['latest_app_version', '1.2.0', 'general', 1],
      ['force_update_message', 'A newer TripMitra AI release is available.', 'general', 1],
      ['weather_refresh_minutes', '20', 'weather', 1],
      ['weather_rain_warning_pct', '60', 'weather', 0],
      ['weather_wind_warning_kmh', '40', 'weather', 0],
      ['weather_heat_warning_c', '40', 'weather', 0],
      ['map_default_lat', '22.5937', 'map', 1],
      ['map_default_lng', '78.9629', 'map', 1],
      ['map_default_zoom', '5', 'map', 1],
      ['map_tile_url', 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', 'map', 1],
      ['map_attribution', '© OpenStreetMap contributors', 'map', 1],
      ['geofence_radius_meters', '250', 'map', 1],
    ];
    for (const [k, v, cat, pub] of defaultSettings) {
      await conn.query(
        `INSERT IGNORE INTO app_settings (setting_key, setting_value, category, is_public)
         VALUES (?, ?, ?, ?)`,
        [k, v, cat, pub],
      );
    }

    // Seed Home Banners & CMS Content if empty
    const [bannerCount] = await conn.query('SELECT COUNT(*) AS cnt FROM app_banners');
    if (bannerCount[0].cnt === 0) {
      await conn.query(
        `INSERT INTO app_banners (title, subtitle, image_url, action_type, action_target, sort_order, is_published) VALUES
         ('Discover Incredible India', 'Plan weather-smart multi-stop road trips with real OSRM road routes.', NULL, 'route', '/explore', 1, 1),
         ('Gujarat Heritage Circuit', 'Ahmedabad → Statue of Unity → Somnath → Dwarka with optional curated stays.', NULL, 'route', '/plan', 2, 1)`,
      );
    }

    const defaultContent = [
      ['about', 'page', 'About TripMitra AI', 'TripMitra AI is an OpenStreetMap & live weather-aware travel planning ecosystem built for Indian and global road travellers.'],
      ['help_faq', 'faq', 'Help & FAQ', '1. How are road distances calculated? Using OSRM driving routes (never straight-line coordinates).\n2. Do hotels/restaurants cost extra? No, hotel & restaurant discovery is completely optional and indicative.'],
      ['terms', 'policy', 'Terms & Conditions', 'Weather alerts and route ETAs are informational guidance tools. Always obey local road signage and official advisories.'],
      ['privacy', 'policy', 'Privacy Policy', 'Live GPS tracking links require explicit user consent, use random tokens, expire automatically, and can be revoked anytime.'],
      ['travel_tips', 'tip', 'Highway & Monsoon Travel Tips', 'Check route weather before departure, carry drinking water when heat exceeds 40°C, and download itineraries before hilly stretches.'],
      ['safety_info', 'page', 'Road Safety Information', 'In case of severe thunderstorms or <300m visibility, TripMitra recommends pausing travel or switching to indoor alternatives.'],
    ];
    for (const [k, type, title, body] of defaultContent) {
      await conn.query(
        `INSERT IGNORE INTO app_content (content_key, content_type, title, body, is_published)
         VALUES (?, ?, ?, ?, 1)`,
        [k, type, title, body],
      );
    }

    // Migration 008: Bilingual Special Info & Multi-Slot Visiting Schedules
    const mig008Path = path.resolve(
      __dirname,
      '../../../database/migrations/008_destination_special_info_and_schedules.sql',
    );
    const mig008Sql = fs.readFileSync(mig008Path, 'utf8');
    await conn.query(mig008Sql);
    await seedDestinationSpecialInfoAndSchedules(conn);

    // Migration 009: Dedicated separate `admins` table + backfill & FK repointing
    const mig009Path = path.resolve(
      __dirname,
      '../../../database/migrations/009_separate_admins_table.sql',
    );
    const mig009Sql = fs.readFileSync(mig009Path, 'utf8');
    await conn.query(mig009Sql);

    // Backfill existing admin rows from `users` into dedicated `admins` table
    await conn.query(`
      INSERT INTO admins (name, email, mobile_number, password_hash, admin_role, profile_photo_url, is_active, is_blocked, created_at)
      SELECT u.name, u.email, u.mobile_number, u.password_hash,
             IF(u.admin_role != 'none', u.admin_role, 'super_admin'),
             u.profile_photo_url, u.is_active, u.is_blocked, u.created_at
      FROM users u
      WHERE (u.role = 'admin' OR u.admin_role != 'none') AND u.deleted_at IS NULL
      ON DUPLICATE KEY UPDATE
        name = VALUES(name),
        admin_role = VALUES(admin_role)
    `);

    // Ensure seeded super_admin exists directly in `admins` table
    await conn.query(
      `INSERT IGNORE INTO admins (name, email, mobile_number, password_hash, admin_role, is_active)
       VALUES (?, ?, ?, ?, 'super_admin', 1)`,
      ['TripMitra Super Admin', 'admin@tripmitra.in', '+91 9000000001', adminPassHash],
    );

    // Repoint api_credentials.fk_cred_admin -> admins(id) if still referencing users(id)
    const [fkRows] = await conn.query(
      `SELECT CONSTRAINT_NAME, REFERENCED_TABLE_NAME
       FROM information_schema.REFERENTIAL_CONSTRAINTS
       WHERE CONSTRAINT_SCHEMA = ? AND TABLE_NAME = 'api_credentials'`,
      [env.db.database],
    );
    for (const fk of fkRows) {
      if (fk.REFERENCED_TABLE_NAME === 'users') {
        await conn.query(
          `ALTER TABLE api_credentials DROP FOREIGN KEY \`${fk.CONSTRAINT_NAME}\``,
        );
      }
    }
    const hasAdminFk = fkRows.some((fk) => fk.REFERENCED_TABLE_NAME === 'admins');
    if (!hasAdminFk) {
      await conn.query(
        'UPDATE api_credentials SET updated_by_admin_id = NULL WHERE updated_by_admin_id IS NOT NULL',
      );
      await conn.query(
        'ALTER TABLE api_credentials ADD CONSTRAINT fk_cred_admin_tbl FOREIGN KEY (updated_by_admin_id) REFERENCES admins(id) ON DELETE SET NULL',
      );
    }

    // Migration 010: Multi-admin username, custom permissions, session_id & rich audit columns
    const mig010Path = path.resolve(
      __dirname,
      '../../../database/migrations/010_multi_admin_rbac_sessions.sql',
    );
    const mig010Sql = fs.readFileSync(mig010Path, 'utf8');
    await conn.query(mig010Sql);

    const [adminCols] = await conn.query('SHOW COLUMNS FROM admins');
    const adminColNames = adminCols.map((c) => c.Field);
    if (!adminColNames.includes('username')) {
      await conn.query(
        'ALTER TABLE admins ADD COLUMN username VARCHAR(80) UNIQUE NULL AFTER email',
      );
    }
    if (!adminColNames.includes('permissions_json')) {
      await conn.query(
        'ALTER TABLE admins ADD COLUMN permissions_json TEXT NULL AFTER admin_role',
      );
    }

    const [artCols] = await conn.query('SHOW COLUMNS FROM admin_refresh_tokens');
    const artColNames = artCols.map((c) => c.Field);
    if (!artColNames.includes('session_id')) {
      await conn.query(
        'ALTER TABLE admin_refresh_tokens ADD COLUMN session_id VARCHAR(64) NULL AFTER admin_id',
      );
      await conn.query(
        'CREATE INDEX idx_admin_refresh_session ON admin_refresh_tokens (session_id)',
      );
    }
    if (!artColNames.includes('ip_address')) {
      await conn.query(
        'ALTER TABLE admin_refresh_tokens ADD COLUMN ip_address VARCHAR(64) NULL AFTER device_info',
      );
    }
    if (!artColNames.includes('user_agent')) {
      await conn.query(
        'ALTER TABLE admin_refresh_tokens ADD COLUMN user_agent VARCHAR(255) NULL AFTER ip_address',
      );
    }

    const [aalCols] = await conn.query('SHOW COLUMNS FROM admin_audit_logs');
    const aalColNames = aalCols.map((c) => c.Field);
    if (!aalColNames.includes('admin_role')) {
      await conn.query(
        'ALTER TABLE admin_audit_logs ADD COLUMN admin_role VARCHAR(40) NULL AFTER admin_id',
      );
    }
    if (!aalColNames.includes('session_id')) {
      await conn.query(
        'ALTER TABLE admin_audit_logs ADD COLUMN session_id VARCHAR(64) NULL AFTER admin_role',
      );
    }
    if (!aalColNames.includes('device_info')) {
      await conn.query(
        'ALTER TABLE admin_audit_logs ADD COLUMN device_info VARCHAR(200) NULL AFTER session_id',
      );
    }
    if (!aalColNames.includes('ip_address')) {
      await conn.query(
        'ALTER TABLE admin_audit_logs ADD COLUMN ip_address VARCHAR(64) NULL AFTER device_info',
      );
    }

    await conn.query(
      "UPDATE admins SET username = 'superadmin' WHERE email = 'admin@tripmitra.in' AND (username IS NULL OR username = '')",
    );

    const [contentPass, supportPass, apiPass] = await Promise.all([
      bcrypt.hash('Content123!', 10),
      bcrypt.hash('Support123!', 10),
      bcrypt.hash('ApiAdmin123!', 10),
    ]);
    await conn.query(
      `INSERT IGNORE INTO admins (name, email, username, password_hash, admin_role, is_active)
       VALUES
       ('TripMitra Content Admin', 'content.admin@tripmitra.in', 'contentadmin', ?, 'content_admin', 1),
       ('TripMitra Support Admin', 'support.admin@tripmitra.in', 'supportadmin', ?, 'support_admin', 1),
       ('TripMitra API Admin', 'api.admin@tripmitra.in', 'apiadmin', ?, 'api_admin', 1)`,
      [contentPass, supportPass, apiPass],
    );

    // Migration 011: Strict User Data Isolation (`destination_favourites`)
    const mig011Path = path.resolve(
      __dirname,
      '../../../database/migrations/011_strict_user_isolation.sql',
    );
    const mig011Sql = fs.readFileSync(mig011Path, 'utf8');
    await conn.query(mig011Sql);

    // Migration 012: User Privacy Preferences & Explicit Consent Logs
    const mig012Path = path.resolve(
      __dirname,
      '../../../database/migrations/012_user_privacy_consents.sql',
    );
    const mig012Sql = fs.readFileSync(mig012Path, 'utf8');
    await conn.query(mig012Sql);

    // Migration 013: Strictly restrict active destinations to 3 permitted demo locations (1, 3, 15)
    const mig013Path = path.resolve(
      __dirname,
      '../../../database/migrations/013_restrict_3_demo_destinations.sql',
    );
    const mig013Sql = fs.readFileSync(mig013Path, 'utf8');
    await conn.query(mig013Sql);

    // Migration 014: WAYVO Trip Expenses Management & Categories
    const mig014Path = path.resolve(
      __dirname,
      '../../../database/migrations/014_trip_expenses_management.sql',
    );
    const mig014Sql = fs.readFileSync(mig014Path, 'utf8');
    await conn.query(mig014Sql);

    await ensureColumn('trip_expenses', 'currency', "ADD COLUMN currency CHAR(3) NOT NULL DEFAULT 'INR' AFTER actual_amount");
    await ensureColumn('trip_expenses', 'payment_method', "ADD COLUMN payment_method VARCHAR(40) NOT NULL DEFAULT 'UPI' AFTER currency");
    await ensureColumn('trip_expenses', 'paid_by', 'ADD COLUMN paid_by VARCHAR(120) NULL AFTER payment_method');
    await ensureColumn('trip_expenses', 'is_shared', 'ADD COLUMN is_shared TINYINT(1) NOT NULL DEFAULT 0 AFTER paid_by');
    await ensureColumn('trip_expenses', 'split_type', "ADD COLUMN split_type ENUM('none','equal','custom') NOT NULL DEFAULT 'none' AFTER is_shared");
    await ensureColumn('trip_expenses', 'splits_json', 'ADD COLUMN splits_json JSON NULL AFTER split_type');
    await ensureColumn('trip_expenses', 'location_name', 'ADD COLUMN location_name VARCHAR(200) NULL AFTER spent_at');
    await ensureColumn('trip_expenses', 'location_lat', 'ADD COLUMN location_lat DECIMAL(10,7) NULL AFTER location_name');
    await ensureColumn('trip_expenses', 'location_lng', 'ADD COLUMN location_lng DECIMAL(10,7) NULL AFTER location_lat');
    await ensureColumn('trip_expenses', 'receipt_url', 'ADD COLUMN receipt_url VARCHAR(500) NULL AFTER notes');
    await ensureColumn('trip_expenses', 'estimated_fuel_snapshot_inr', 'ADD COLUMN estimated_fuel_snapshot_inr DECIMAL(12,2) NULL AFTER estimated_amount');

    // Migration 015: Restore the 5 Approved Main Destinations (Taj Mahal, Statue of Unity, Somnath, Gir, Dwarkadhish)
    const mig015Path = path.resolve(
      __dirname,
      '../../../database/migrations/015_five_approved_destinations.sql',
    );
    const mig015Sql = fs.readFileSync(mig015Path, 'utf8');
    await conn.query(mig015Sql);

    // Migration 016: API Management cache_ttl_seconds & optional EV/Fuel/Maps provider rows
    await ensureColumn(
      'api_providers',
      'cache_ttl_seconds',
      'ADD COLUMN cache_ttl_seconds INT UNSIGNED NOT NULL DEFAULT 900 AFTER monthly_limit',
    );
    const mig016Path = path.resolve(
      __dirname,
      '../../../database/migrations/016_api_management_complete.sql',
    );
    const mig016Sql = fs.readFileSync(mig016Path, 'utf8');
    await conn.query(mig016Sql);

    await seedDestinationSpecialInfoAndSchedules(conn);

    const [states] = await conn.query('SELECT COUNT(*) AS cnt FROM states');
    const [cats] = await conn.query('SELECT COUNT(*) AS cnt FROM destination_categories');
    const [dests] = await conn.query('SELECT COUNT(*) AS cnt FROM destinations');

    console.log(
      `Setup complete! States/UTs: ${states[0].cnt}, Categories: ${cats[0].cnt}, Destinations: ${dests[0].cnt}`,
    );
  } finally {
    await conn.end();
  }
}

runSetup().catch((err) => {
  console.error('Database setup failed:', err);
  process.exit(1);
});
