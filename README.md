# TripMitra AI – Smart Weather-Aware Travel Planning Ecosystem

Full-stack travel planning platform connecting **Flutter (Android & iOS)**, **Node.js + Express + Socket.IO**, **MySQL 8 / MariaDB**, and a **React + TypeScript + Tailwind CSS Web Admin Panel**.

## Key Implemented Capabilities
1. **Interactive OpenStreetMap & OSRM Navigation (No Google Maps API Required):** India & Worldwide maps (`flutter_map`, `latlong2`, `geolocator`), multi-stop From -> Intermediate -> To drag-and-drop builder, turn-by-turn road routing & trip optimization, geofence auto check-in, and real-time Socket.IO `/track/:token` + WhatsApp location sharing.
2. **Dynamic Location-Based Image System:** MySQL `destination_images` table + Wikimedia Commons REST + coordinate GeoSearch fallback (`thumbnailUrl` + full-res `imageUrl`, cached 24h), swipeable carousels, full-screen pinch-zoom viewer, neutral location-named placeholders (never hardcoded Taj Mahal).
3. **OpenWeatherMap One Call 3.0 & Temperature Color Rules:** Live route weather & official alerts, 1,000/day mutex + SQL quota guard, 20m/60m shared cache, temperature classification (`<20°C` Blue, `20–39.9°C` Green, `40–49.9°C` Yellow, `≥50°C` Orange), and condition-adaptive weather card styling.
4. **Smart Planner, Fuel & Expenses, Optional Hotels & Restaurants:** Day-wise multi-day itineraries, road-distance fuel calculator (Petrol/Diesel/CNG/EV), persistent expense ledger (`fuel`, `hotel`, `food`, `toll`, `parking`, `other`), formatted trip summary export/share, and strictly optional Hotels (6 categories) & Restaurants (10 categories).
5. **AI Travel Assistant:** Grounded itinerary & break suggestion generator (`POST /api/ai/plan`) supporting configurable Gemini AI or deterministic curated DB fallback.
6. **Centralized 21-Module Web Admin Panel & Encrypted API Vault:** React TypeScript + Tailwind + Dark Mode dashboard with RBAC (`super_admin`, `content_admin`, `support_admin`), AES-256-GCM encrypted API credential management, real API call tracking & cost analytics (excluding cache hits from billable calls), CSV import/export, CMS banners/pages, feature flag toggles synced live via `/api/app/bootstrap`, support tickets, audit logs, and system health monitoring.

## Documentation & Quick Links
- [Setup & Windows 11 Run Commands](docs/SETUP_GUIDE.md)
- [REST API Reference](docs/API_DOCUMENTATION.md)
- [Admin Panel & RBAC Guide](docs/ADMIN_GUIDE.md)
- [Environment Template](backend/.env.example)

## Delivery Status Notes
- **External Credentials Required for Full Live External Calls:** `OPENWEATHER_API_KEY` (weather), optional `GEMINI_API_KEY` (live LLM generation — falls back cleanly to curated planner when unset), optional `FCM_SERVER_KEY` (remote device push delivery; in-app/DB & Socket notifications work without FCM).
- **Production Infrastructure Recommendations:** Public OSM tiles (`tile.openstreetmap.org`), public OSRM (`router.project-osrm.org`), and public Nominatim have rate/usage policies—configure hosted or self-hosted endpoints via `.env` or Admin **API Management** before high-volume production traffic.
