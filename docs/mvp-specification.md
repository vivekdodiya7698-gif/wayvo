# Smart Weather-Aware Tour Guide — MVP Specification & Analysis

Source: `temp/Smart Weather-Aware Tour Guide MVP Specification.docx` (Prepared by Claude · 13 December 2026)

---

## 1. Product Overview & Tech Stack

A mobile app where a traveller picks 2–5 destinations, gets an optimized (possibly multi-day) route, navigates it (via external Google Maps), is checked in automatically on arrival (geofencing + manual fallback), and receives weather alerts before reaching the next stop, with options to skip or swap for an indoor alternative. An admin web panel manages all content and rules.

| Layer | Choice |
| :--- | :--- |
| Mobile app | Flutter (Android first, then iOS) |
| Admin panel | Flutter Web (separate project sharing a `models` package) |
| Backend API | Node.js with NestJS (REST, JWT) |
| Database | MySQL 8 |
| Jobs & cache | Cron jobs inside NestJS, cache tables in MySQL (`weather_cache`) |
| Maps | Google Maps SDK, Google Routes API, Places API |
| Weather | OpenWeatherMap (One Call, for hourly forecast) |
| Push | Firebase Cloud Messaging (notifications only; no Firestore) |
| Images | S3-compatible storage |

> **Architectural rule:** Flutter must never connect to MySQL directly. All data goes through the NestJS backend, which also keeps weather and routing API keys secret.

```mermaid
flowchart LR
  A[Flutter app] --> B[NestJS API]
  W[Flutter Web admin] --> B
  B --> D[(MySQL)]
  B --> G[Google Routes and Places]
  B --> O[OpenWeatherMap]
  B --> F[Firebase push]
  F --> A
```

---

## 2. MVP Scope & Mockup Fixes

### Included in MVP
- Email/password & Google login, forgot password (OTP)
- Destination list, search, category filter, and detail view
- Tour planning with 2–5 stops per tour (supports multi-day tours)
- Route optimization, route preview (drag to reorder / re-optimize)
- Live map & external Google Maps turn-by-turn launch
- Auto check-in (geofence + offline queue + manual "I've arrived" + undo)
- Weather details & proactive weather alerts (cron + push + in-app)
- Skip stop & indoor alternatives / replace stop
- Tour summary, paginated tour history, notifications, profile & settings
- Flutter Web admin panel

### Deferred (Post-MVP)
- Bookings and payments, hotels, offline maps, reviews, group tours, multiple languages, AI recommendations, built-in turn-by-turn voice navigation.

### Required Fixes to Original Mockup
1. **Distances / multi-day:** Kevadia, Modhera, Patan, and Jamnagar are hundreds of km apart (not 186 km). Support multi-day tours and show day-wise stops.
2. **Alert actions:** Offer `"Skip this stop"`, `"Find safe alternative"`, and `"Keep it"` (do not make `"Cancel & End Tour"` the main action).
3. **Sample data:** Verify every opening hour, ticket price, and place name (including `"Jamnagar Palace"`) before launch. Seed 20–30 verified Gujarat destinations including nearby indoor places.
4. **Selection rule:** Allow **2 to 5** stops (changed from 4 to 5) so short trips work.
5. **Database:** MySQL 8 replaces Firestore.

---

## 3. Mobile App Screens (18)

Every screen must implement **loading**, **empty**, **error**, and **no-internet** states.

| # | Screen | Contents & Actions | Logic & States |
| :- | :--- | :--- | :--- |
| 1 | Splash / Welcome | Logo, Get Started, Login | Valid token goes to Home or active tour |
| 2 | Register / Login | Name, email, password, Google sign-in | Inline validation, wrong password message |
| 3 | Forgot password | Email, OTP, new password | OTP expires in 10 min, max 5 attempts |
| 4 | Permissions | Explain location and notification use | Manual mode if denied |
| 5 | Home | Resume active tour, New tour, popular places, history | Empty state for new users |
| 6 | Plan your tour | Search, category filter, checkbox list with weather | Max 5; button disabled below 2 |
| 7 | Destination details | Photos, hours, ticket price, summary, weather, Add | Show "Closed today" badge |
| 8 | Route preview | Start point, date & time, ordered stops, km, time | Drag to reorder, Re-optimize, Start tour |
| 9 | Live map | Markers, polyline, GPS dot, current stop card | Navigate button, manual "I've arrived" |
| 10 | Arrival | Success tick, next stop, Start navigation | Undo check-in |
| 11 | Weather alert | Severity, stop name, forecast | Skip, Alternative, Keep |
| 12 | Skip stop | Confirm and recalculate | Shows new distance and ETA |
| 13 | Weather details | Temp, rain %, humidity, wind, clouds, next hours | Show "Updated at" time |
| 14 | Alternatives | Indoor places with distance and hours | Replace the risky stop |
| 15 | Tour summary | Stop statuses, total km and time, End tour | Also used for history detail |
| 16 | Tour history | Past tours | Paginated |
| 17 | Notifications | Alert and reminder list | Tap opens the tour |
| 18 | Profile & settings | Edit profile, units, alert toggle, logout, delete account | Confirm before deleting |

---

## 4. Admin Panel Pages (12)

Use a side menu layout, paginated tables, and verify admin role (`super_admin`, `editor`) on the server for every request.

| Page | Admin Capabilities |
| :--- | :--- |
| Login | Email and password; separate admin accounts |
| Dashboard | Users, active tours, completed tours, alerts today, top destinations |
| Destinations list | Search, filter, activate or deactivate |
| Add / edit destination | Name, city, map pin, category, indoor flag, weekday hours, ticket prices, visit duration, description, images, geofence radius |
| Categories | Create, edit, delete unused |
| Users | Search, view tour history, block or unblock |
| Tours | Filter by status and date, view stops and events |
| Weather alerts | Log of alerts and what each user chose |
| Weather rules | Edit thresholds for `warning` and `severe` |
| Broadcast | Send push to all users or those heading to one place |
| Reports | Popular places, skip rate, completion rate, CSV export |
| Settings and staff | Admin roles (`super_admin`, `editor`), API usage, app version |

---

## 5. Core Business Logic

### 5.1 Route Optimization
1. Start point = user's GPS position or a chosen city.
2. Fetch pairwise travel times via Google Routes API route matrix.
3. With at most 5 stops, test all permutations ($\le 5! = 120$).
4. For each order, simulate day-by-day:
   - `arrival = departure + drive time`
   - Wait if the destination is not yet open, then add `visit_minutes`.
   - If `arrival` is after closing, or the daily driving limit (default **8 hours**) is exceeded, advance to the next day.
5. Pick the permutation with **fewest days**, breaking ties by **least total drive time**.
6. Fetch the final route polyline and save stops with `seq`, `day_no`, and `eta`.

### 5.2 Auto Check-in
- Watch a geofence around the **next pending stop only** (default radius `200 m`, configurable per destination).
- Trigger check-in when inside for **2 minutes** AND GPS accuracy `< 50 m`.
- If offline, queue the check-in locally on the phone and sync later; server deduplicates.
- Always keep manual `"I've arrived"` button (background location is unreliable on some Android OEMs).

### 5.3 Weather Alerts
- NestJS cron runs every **15 minutes** for `active` tours, checking the forecast for the **next stop at its ETA**.
- Cache forecasts for **30 minutes** per destination (`weather_cache`).
- Default rules (editable in `weather_rules`):
  - **Good:** None of the thresholds triggered -> no action.
  - **Warning:** Rain chance $\ge 60\%$, OR wind $\ge 40$ km/h, OR temperature $\ge 42^\circ\text{C}$ -> Push + banner.
  - **Severe:** Thunderstorm, OR heavy rain ($\ge 7.5$ mm/h), OR wind $\ge 60$ km/h -> Push + full-screen alert.
- Do not repeat an alert for the same stop unless severity escalates (`UNIQUE (tour_stop_id, level)`).
- Indoor places (`is_indoor = TRUE`) only alert at **Severe** (travel risk).
- App must display an advisory disclaimer stating official weather warnings take precedence.

### 5.4 Skip & Indoor Alternatives
- **Skip:** Mark stop `skipped`, recalculate remaining stops from current GPS position, save updated route.
- **Alternatives:** Find active indoor places within **10 km** of the risky stop that are open at the stop's ETA, sorted by distance. Query local MySQL `destinations` first; fall back to Google Places API if `< 3` results.
- **Replace:** Mark old stop `replaced`, insert new destination in the same position, recalculate route.

### 5.5 State Machines
- **Tour:** `planned` -> `active` -> `completed` | `cancelled` (at most **1 active tour** per user).
- **Stop:** `pending` -> `reached` | `skipped` | `replaced`.
- A tour completes when no stop remains `pending`, or when the user taps **End tour**.

---

## 6. MySQL 8 Schema

```sql
CREATE TABLE users (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  email VARCHAR(150) NOT NULL UNIQUE,
  password_hash VARCHAR(255),
  google_id VARCHAR(100) UNIQUE,
  is_blocked BOOLEAN DEFAULT FALSE,
  alerts_enabled BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE admins (
  id INT AUTO_INCREMENT PRIMARY KEY,
  email VARCHAR(150) NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  role ENUM('super_admin','editor') NOT NULL
);

CREATE TABLE user_tokens (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT NOT NULL,
  refresh_hash VARCHAR(255),
  fcm_token VARCHAR(255),
  expires_at DATETIME,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE password_otps (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT NOT NULL,
  otp_hash VARCHAR(255) NOT NULL,
  attempts TINYINT DEFAULT 0,
  expires_at DATETIME NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE categories (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(80) NOT NULL UNIQUE
);

CREATE TABLE destinations (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  category_id INT NOT NULL,
  name VARCHAR(150) NOT NULL,
  city VARCHAR(100) NOT NULL,
  description TEXT,
  latitude DECIMAL(10,7) NOT NULL,
  longitude DECIMAL(10,7) NOT NULL,
  is_indoor BOOLEAN DEFAULT FALSE,
  adult_price DECIMAL(8,2),
  child_price DECIMAL(8,2),
  visit_minutes INT DEFAULT 90,
  geofence_m INT DEFAULT 200,
  google_place_id VARCHAR(255),
  is_active BOOLEAN DEFAULT TRUE,
  FOREIGN KEY (category_id) REFERENCES categories(id),
  INDEX (latitude, longitude)
);

CREATE TABLE destination_hours (
  destination_id BIGINT NOT NULL,
  weekday TINYINT NOT NULL,
  opens TIME,
  closes TIME,
  is_closed BOOLEAN DEFAULT FALSE,
  PRIMARY KEY (destination_id, weekday),
  FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE
);

CREATE TABLE destination_images (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  destination_id BIGINT NOT NULL,
  url VARCHAR(500) NOT NULL,
  sort_order INT DEFAULT 0,
  FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE
);

CREATE TABLE tours (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT NOT NULL,
  status ENUM('planned','active','completed','cancelled') DEFAULT 'planned',
  start_lat DECIMAL(10,7),
  start_lng DECIMAL(10,7),
  start_at DATETIME,
  total_km DECIMAL(8,2),
  total_minutes INT,
  route_polyline MEDIUMTEXT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  INDEX (status)
);

CREATE TABLE tour_stops (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  tour_id BIGINT NOT NULL,
  destination_id BIGINT NOT NULL,
  seq INT NOT NULL,
  day_no INT DEFAULT 1,
  status ENUM('pending','reached','skipped','replaced') DEFAULT 'pending',
  eta DATETIME,
  reached_at DATETIME,
  FOREIGN KEY (tour_id) REFERENCES tours(id) ON DELETE CASCADE,
  FOREIGN KEY (destination_id) REFERENCES destinations(id)
);

CREATE TABLE weather_cache (
  destination_id BIGINT PRIMARY KEY,
  payload JSON NOT NULL,
  fetched_at DATETIME NOT NULL,
  FOREIGN KEY (destination_id) REFERENCES destinations(id) ON DELETE CASCADE
);

CREATE TABLE weather_rules (
  level ENUM('warning','severe') PRIMARY KEY,
  rain_prob INT,
  rain_mm DECIMAL(5,2),
  wind_kmh INT,
  temp_c INT
);

CREATE TABLE weather_alerts (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  tour_stop_id BIGINT NOT NULL,
  level ENUM('warning','severe') NOT NULL,
  message VARCHAR(255),
  user_action ENUM('none','keep','skip','replace') DEFAULT 'none',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  UNIQUE (tour_stop_id, level),
  FOREIGN KEY (tour_stop_id) REFERENCES tour_stops(id) ON DELETE CASCADE
);

CREATE TABLE notifications (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT NOT NULL,
  title VARCHAR(150),
  body VARCHAR(500),
  is_read BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);
```

---

## 7. REST API (`/api/v1`)

All endpoints except auth require a valid JWT.

| Method & Path | Purpose |
| :--- | :--- |
| `POST /auth/register`, `/auth/login`, `/auth/google` | Sign up and sign in |
| `POST /auth/refresh`, `/auth/forgot`, `/auth/reset` | Token refresh and password reset |
| `GET, PATCH, DELETE /me` | Profile and account deletion |
| `POST /me/device` | Save FCM push token |
| `GET /destinations`, `/destinations/:id` | List, search, details |
| `GET /destinations/:id/weather` | Current and hourly forecast |
| `POST /tours/optimize` | Preview optimized stop order & ETAs |
| `POST /tours`, `GET /tours`, `GET /tours/:id` | Create and view tours |
| `POST /tours/:id/start`, `/tours/:id/end` | Start or end tour |
| `POST /stops/:id/checkin`, `/stops/:id/undo` | Check-in and undo check-in |
| `POST /stops/:id/skip`, `/stops/:id/replace` | Skip/replace stop and re-route |
| `GET /stops/:id/alternatives` | Indoor replacement options |
| `GET /notifications` | Notification list |
| `/admin/*` | Admin login, CRUD, reports, broadcast |

---

## 8. Flutter App Structure & Packages

```text
lib/
  core/        theme, router, api client, errors, constants
  features/    auth/ destinations/ planner/ tour_map/
               weather/ alerts/ history/ profile/
    data/          models, repositories
    presentation/  screens, widgets, providers
  services/    location, geofence, push, local storage
```

Suggested packages: `flutter_riverpod`, `go_router`, `dio`, `google_maps_flutter`, `geolocator`, a maintained geofencing plugin, `firebase_messaging`, `flutter_secure_storage`, `cached_network_image`, `url_launcher`, `google_sign_in`. Admin panel is a separate Flutter Web project sharing a `models` package.

---

## 9. Security, Privacy & Build Plan

- **Auth & ownership:** Argon2 or bcrypt password hashing, HTTPS, short-lived access tokens, server-side ownership checks on every tour/stop.
- **Abuse & key protection:** Rate-limit login, OTP, and route optimization; restrict in-app Maps API key by Android package name & SHA-1/SHA-256 signature; keep Routes/Places/OpenWeatherMap keys on backend.
- **Privacy & compliance:** Do not store a continuous GPS breadcrumb trail—store check-ins only; publish privacy policy and support account deletion; follow Google Maps terms on caching & attribution; daily MySQL backups.
- **Timeline (10 weeks, 2 devs):** W1 setup/UI/DB -> W2–3 auth, destinations, admin -> W4–5 planner, optimize, live map -> W6 geofencing, check-in, summary -> W7 weather, alerts, push, skip/alternatives -> W8 admin reports/staff -> W9 field road testing -> W10 Play Store release.
- **Acceptance tests:** 5-stop tour ordered respecting opening hours; screen-off geofence check-in works; simulated storm sends 1 alert; skipping updates route; offline recovery works.

---

## 10. MVP Analysis: Gaps, Risks & Decisions Needed Before Implementation

1. **Places API fallback vs. `tour_stops.destination_id` FK:**
   - Section 5.4 falls back to Google Places API when `< 3` indoor alternatives exist in MySQL, yet `tour_stops.destination_id` is `NOT NULL` referencing `destinations(id)`.
   - *Design decision:* Either auto-persist selected Places API alternatives into `destinations` (e.g., `is_active = FALSE` or `source = 'google_places'`) or store external place snapshots directly on `tour_stops`.
2. **`weather_rules` missing thunderstorm & comparison metadata:**
   - `Severe` includes `"Thunderstorm"`, but `weather_rules` has only `(level, rain_prob, rain_mm, wind_kmh, temp_c)`—no `thunderstorm_alert` boolean or OWM condition code list.
3. **Missing schema fields required by UI/Admin specs:**
   - `users`: needs unit preferences (Screen 18: °C/°F, km/mi) and Google-only (`password_hash IS NULL`) guards on login/forgot-password.
   - `notifications`: needs `tour_id` / `type` / `target_id` so Screen 17 can deep-link to the tour on tap.
   - `tours`: needs `ended_at` / `cancelled_at` and an event log (or audit trail) for Admin "view stops and events".
   - `user_tokens`: mixing `refresh_hash` and `fcm_token` without `device_id`/`platform` can cause token collisions on multi-device logins.
4. **Route optimization edge cases:**
   - Need defined behavior when a stop is closed on the simulated weekday (`destination_hours.is_closed`), when `arrival + visit_minutes > closes`, or when overnight waiting occurs (advance to next day's `opens` vs waiting mid-day).
   - Clarify whether mid-tour `skip` / `replace` preserves the user's remaining stop sequence (if manually reordered on Screen 8) or re-runs full optimization.
5. **Check-in undo & tour completion coupling:**
   - Since a tour auto-completes when no stop is `pending`, `POST /stops/:id/undo` on the final stop must revert `tours.status` from `completed` back to `active` and re-arm the client geofence.
6. **Offline check-in across consecutive stops:**
   - Because geofencing watches the *next stop only*, if a user checks in to stop $N$ offline and travels to stop $N+1$ before regaining connectivity, the mobile app must advance its local active-stop pointer immediately when queuing the offline check-in.
7. **Stale ETAs & 48h forecast horizon:**
   - Cron checks weather at `tour_stops.eta`, which goes stale during delays unless ETAs are refreshed on check-in/skip/replace or periodic active-tour updates. Also, OWM One Call hourly forecasts cover 48h; multi-day tours beyond 48h must fall back to daily forecasts or defer alerts until within 48h.
8. **S3 upload & API quota tracking:**
   - Admin requires image uploads (S3) and "API usage" reporting, which need presigned upload endpoints and an API call counter/logging mechanism not yet listed in `/api/v1` or the SQL schema.
