# Project Memory: Smart Weather-Aware Tour Guide (MVP)

This file captures the canonical MVP architecture, business rules, and known specification gaps from `temp/Smart Weather-Aware Tour Guide MVP Specification.docx`. Full specification and schema SQL live in `docs/mvp-specification.md`.

## 1. Stack & Architecture Rules
- **Mobile app:** Flutter (Android first, then iOS) — packages: `flutter_riverpod`, `go_router`, `dio`, `google_maps_flutter`, `geolocator`, geofencing plugin, `firebase_messaging`, `flutter_secure_storage`, `cached_network_image`, `url_launcher`, `google_sign_in`.
- **Admin panel:** Separate Flutter Web project sharing a `models` package with mobile (side-menu layout, paginated tables, server-side role checks for `super_admin` / `editor`).
- **Backend API:** Node.js + NestJS (REST under `/api/v1`, JWT auth, internal Cron jobs).
- **Database:** MySQL 8 (replaces Firestore). **Never** connect Flutter directly to MySQL; all DB access and external API keys (Google Routes, Google Places, OpenWeatherMap) stay on the NestJS backend.
- **External services:** Google Maps SDK (client, restricted by package + signature), Google Routes & Places APIs (backend), OpenWeatherMap One Call (backend, cached 30 min in `weather_cache`), Firebase Cloud Messaging (push only), S3-compatible storage (destination images).

## 2. MVP Scope & Mockup Corrections
- **Included:** Email/Google login, OTP password reset (10m expiry, 5 attempts), 2–5 stop tour planner, multi-day route optimization, live map + external Google Maps launch, geofence + manual auto check-in (with offline sync & undo), 15-min weather alert cron, skip & indoor alternatives/replace, tour summary & paginated history, notifications, profile/settings (with account deletion), admin panel.
- **Deferred:** Bookings/payments, hotels, offline maps, reviews, group tours, multi-language, AI recommendations, built-in turn-by-turn voice navigation.
- **Mockup fixes enforced:**
  - Support **2 to 5** stops (not 4 to 5) and **multi-day** tours with day-wise stops.
  - Alert actions must be **"Skip this stop"**, **"Find safe alternative"**, and **"Keep it"** (not "Cancel & End Tour").
  - Verify all Gujarat seed data (20–30 destinations, including nearby indoor options per major stop and verifying "Jamnagar Palace").

## 3. Core Logic & Constraints
- **Route optimization:** Pairwise drive times from Google Routes API matrix; brute-force all permutations ($\le 5! = 120$); simulate arrival, opening-hour wait, and `visit_minutes`; spill to next day if after closing or daily drive limit (default 8h) exceeded; minimize days, then total drive time.
- **Auto check-in:** Monitor geofence for **next pending stop only** (default 200m, per-destination `geofence_m`), trigger after 2 min dwell with GPS accuracy `< 50 m`. Support offline queue + server deduplication, and always keep manual `"I've arrived"`.
- **Weather alerts:** Cron every 15 min for `active` tours checking next stop at `eta`.
  - `warning`: rain $\ge 60\%$ OR wind $\ge 40$ km/h OR temp $\ge 42^\circ\text{C}$ (push + banner).
  - `severe`: thunderstorm OR rain $\ge 7.5$ mm/h OR wind $\ge 60$ km/h (push + full-screen).
  - Indoor stops (`is_indoor = TRUE`) alert only on `severe`. Deduplicate per `(tour_stop_id, level)` unless severity escalates. Include advisory disclaimer.
- **Skip / Alternatives / Replace:** `skip` marks stop `skipped` and reroutes remaining stops from current GPS. `alternatives` queries active indoor places within 10 km open at ETA (MySQL first, Google Places fallback if `< 3`). `replace` marks old stop `replaced`, inserts replacement in same slot, and recalculates.
- **State machines:** Tour: `planned -> active -> completed | cancelled` (max 1 `active` tour per user). Stop: `pending -> reached | skipped | replaced`.
- **Privacy & Security:** Argon2/bcrypt passwords, ownership checks on every tour/stop, rate-limiting on login/OTP/optimize, **no GPS breadcrumb trail stored** (check-ins only), daily MySQL backups.
- **Mobile UI:** 18 screens; every screen requires loading, empty, error, and no-internet states.

## 4. Known Spec Gaps to Address During Design/Implementation
1. **Places API FK mismatch:** `tour_stops.destination_id` is `NOT NULL` referencing `destinations(id)`, so Places API fallback alternatives need an auto-persisted destination record (`source`/`is_active=false`) or nullable FK + place snapshot.
2. **Schema additions needed:** `weather_rules` lacks a thunderstorm condition flag; `users` lacks unit preferences (`°C/°F`, `km/mi`); `notifications` lacks `tour_id`/deep-link target; `tours` lacks completion timestamps & event audit trail; `user_tokens` needs `device_id`/platform separation.
3. **Optimization & mid-tour reroute edge cases:** Define handling when `is_closed = TRUE` on a weekday or `arrival + visit_minutes > closes`, and clarify whether mid-tour `skip`/`replace` preserves manual drag-reordered stop sequences or re-optimizes.
4. **Offline & undo edge cases:** `POST /stops/:id/undo` on the last stop must revert `tours.status` from `completed` back to `active`. Offline check-in must advance the client's local next-stop geofence pointer.
5. **Forecast horizon & ETA drift:** OWM One Call hourly covers 48h (use daily fallback for day 3+ tours), and refresh `tour_stops.eta` on check-in/skip/replace.
