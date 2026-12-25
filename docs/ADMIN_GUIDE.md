# TripMitra AI – Web Admin Panel Guide

The React + TypeScript + Tailwind Web Admin Panel is built into `admin/dist/` and served directly by the Express backend at:

- `http://localhost:5000/admin` (or `http://localhost:5173/admin/` in Vite dev mode)

## Default Super Admin Login
- **Email:** `admin@tripmitra.in`
- **Password:** `Admin123!` (change immediately in production)

## Role-Based Access Control (RBAC)
1. **Super Admin (`super_admin`)**: Full access to all 21 sidebar modules, encrypted API credential vault, API analytics/costs/alerts, feature flags, weather/map/app settings, audit logs, system health, and admin role management.
2. **Content Admin (`content_admin`)**: Dashboard, Destinations CRUD & CSV import/export, Location Images upload/primary/delete, Hotels, Restaurants, CMS banners & pages, and Notifications.
3. **Support Admin (`support_admin`)**: Dashboard, Users list/block/deactivate, Trips overview (without private GPS coordinates), Support tickets & replies, and Notifications.

## Managing External API Credentials & Costs
- Open **API Management** -> **Add or Rotate API Key** -> pick provider (`OpenWeatherMap`, `Gemini AI`, `Firebase Cloud Messaging`) -> paste key.
- Keys are encrypted using **AES-256-GCM** (`cryptoVault.js`) via `API_CREDENTIALS_SECRET` and only masked previews (e.g., `abcd********1234`) are ever sent back to the browser.
- Click **Test** on any provider to run a live connectivity probe and log health check status under **System Health**.
- Cached responses (`weather_cache`, OSRM route cache, Wikimedia image cache) are logged with `is_cache_hit = 1` and **never increment external billable call counts**.

## Syncing Changes to the Mobile App
- Publishing destinations, updating photos, toggling **Feature Control** flags, editing CMS banners/pages, or saving **Map/Weather Settings** takes effect automatically when mobile clients call `GET /api/app/bootstrap` (or listen to Socket.IO `app:config_updated`).
