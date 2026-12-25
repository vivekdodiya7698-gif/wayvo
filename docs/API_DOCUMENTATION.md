# TripMitra AI – REST API Documentation

Base URL (Development): `http://localhost:5000/api`
Response envelope: `{ "success": boolean, "message"?: string, "data": ... }`

## Authentication (`/api/auth`)
- `POST /api/auth/register` — Create user account (`{ name, email, mobileNumber, password }`) -> returns `{ user, token, refreshToken }`.
- `POST /api/auth/login` — Authenticate user/admin (`{ email, password }`) -> returns `{ user, token, refreshToken }`.
- `POST /api/auth/refresh` — Rotate refresh token (`{ refreshToken }`) -> returns `{ user, token, refreshToken }`.
- `POST /api/auth/logout` — Revoke `refreshToken`.
- `POST /api/auth/forgot-password` — Generate 6-digit OTP (10m expiry, max 5 verification attempts).
- `POST /api/auth/reset-password` — Verify OTP & update bcrypt password hash.
- `GET /api/auth/profile` / `PUT /api/auth/profile` (JWT required) — Read/update user profile & alert preferences.
- `POST /api/auth/deactivate` (JWT required) — Soft-deactivate user account.
- `DELETE /api/auth/account` (JWT required) — Soft-delete user account.

## Destinations & Dynamic Images (`/api/destinations`, `/api/maps`)
- `GET /api/destinations`, `GET /api/destinations/search`, `GET /api/destinations/:id`, `GET /api/destinations/:id/history`
- `GET /api/destinations/states`, `GET /api/destinations/categories`, `GET /api/destinations/nearby`
- `GET /api/destinations/:id/images` / `/photos` — Curated DB images ordered by `is_primary`, `sort_order`.
- `GET /api/maps/place-images?name=...&city=...&state=...&lat=...&lng=...&destinationId=...` — Curated DB first, then Wikimedia REST + coordinate GeoSearch fallback (`thumbnailUrl` + full-res `imageUrl`, cached 24h).
- `POST/PUT/DELETE /api/destinations/:id/photos` (Admin `content_admin` / `super_admin`).

## Maps, OSRM Routing & POIs (`/api/maps`)
- `GET /api/maps/config` — Tile URL, attribution (`© OpenStreetMap contributors`), provider metadata.
- `GET /api/maps/route?coordinates=lng,lat;lng,lat` — OSRM driving route geometry, road km, duration, steps.
- `GET /api/maps/optimize?coordinates=...` — OSRM Trip optimization service.
- `GET /api/maps/geocode?q=...` / `GET /api/maps/reverse?lat=...&lng=...`
- `GET /api/maps/nearby?lat=...&lng=...&radiusKm=10&category=...`
- `GET|POST /api/maps/restaurants-along-route`

## Trips, Itineraries, Expenses & Live Sharing (`/api/trips`, `/api/tracking`)
- `GET/PUT /api/trips/preferences` — Hotel/restaurant & travel preferences.
- `POST /api/trips/plan-itinerary` — Day-wise smart itinerary with optional hotels/restaurants.
- `GET/POST /api/trips`, `GET /api/trips/:id`, `PATCH /api/trips/:id/status`
- `GET/POST /api/trips/:id/expenses`, `DELETE /api/trips/:id/expenses/:expenseId` — Persistent expense ledger (`fuel`, `hotel`, `food`, `toll`, `parking`, `other`).
- `GET /api/trips/:id/summary` — Structured trip summary payload for reports/PDF export.
- `POST /api/tracking/share`, `/stop`, `/ping`, `GET /track/:token` — Consent-based Socket.IO + OpenStreetMap tracking links.

## Hotels & Restaurants (`/api/hotels`, `/api/restaurants`)
- `GET /api/hotels`, `GET /api/hotels/:id`, `GET/POST/DELETE /api/hotels/favourites` (`/:id/favourite`), Admin `POST/PUT/PATCH/DELETE`
- `GET /api/restaurants`, `GET /api/restaurants/categories`, `GET/POST/DELETE /api/restaurants/favourites` (`/:id/favourite`), Admin `POST/PUT/PATCH/DELETE`

## Weather & AI Assistant (`/api/weather`, `/api/ai`)
- `GET /api/weather/current?lat=...&lon=...` & `/api/weather/forecast?lat=...&lon=...` (OpenWeatherMap One Call 3.0, 20m/60m shared cache, daily quota guard)
- `GET /api/weather/usage` — Live UTC daily usage counter.
- `POST /api/ai/plan`, `POST /api/ai/tips` — Grounded Gemini / deterministic curated planner (`ai_assistant` feature flag protected).

## Bootstrap Sync & Support (`/api/app/bootstrap`, `/api/support`)
- `GET /api/app/bootstrap` — Returns active feature flags, published home banners, CMS content pages/tips, public map/weather/app settings, and active announcements.
- `POST /api/support/tickets`, `GET /api/support/tickets/mine`

## Admin Platform Control (`/api/admin`) — Role-Protected
- `POST /api/admin/auth/login`, `GET /api/admin/auth/me`
- `GET /api/admin/dashboard`, `/users`, `PATCH /api/admin/users/:id`, `GET /api/admin/trips`
- `GET/POST/PUT/DELETE /api/admin/destinations`, `/export-csv`, `/import-csv`
- `GET/PUT /api/admin/weather`, `/maps`, `/features/:flagKey`, `/settings`
- `GET/POST/PUT /api/admin/api-providers`, `POST /api/admin/api-providers/:id/test`, `POST /api/admin/api-credentials`, `GET /api/admin/api-usage`, `/api-logs`, `/api-logs/export-csv`, `/api-alerts`, `PATCH /api/admin/api-alerts/:id/ack`
- `GET/POST/PUT/DELETE /api/admin/content`, `/content/banners`, `/content/pages`, `GET/POST /api/admin/notifications`, `GET/PATCH /api/admin/support`, `GET /api/admin/audit-logs`, `GET /api/admin/system-health`, `GET/POST /api/admin/admins`
