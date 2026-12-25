# WAYVO — Mobile App (OpenStreetMap + OSRM Edition)

Smart Weather-Aware Tour Guide for All-India travel, powered entirely by open-source mapping without Google Maps API keys.

## Mapping & Navigation Stack

- **Map Rendering:** `flutter_map` + OpenStreetMap (`https://tile.openstreetmap.org/{z}/{x}/{y}.png`, configurable via `--dart-define=OSM_TILE_URL=...`)
- **Coordinates & Geodesy:** `latlong2`
- **Road Routing & Optimization:** OSRM (`/route/v1/driving/` and `/trip/v1/driving/`, configurable via `--dart-define=OSRM_BASE_URL=...`)
- **Geocoding:** Curated MySQL destination database for instant search suggestions + configurable Nominatim/backend lookup on submit (`--dart-define=NOMINATIM_BASE_URL=...`)
- **Nearby POIs & Restaurants Along Route:** Curated MySQL places + Overpass API (`--dart-define=OVERPASS_BASE_URL=...`) with caching & deduplication
- **GPS Location:** `geolocator` + `permission_handler` (Android & iOS)
- **Live GPS Sharing:** Express + `socket_io_client` + Leaflet/OSM web viewer (`/track/:token`) + WhatsApp / system share (`url_launcher`, `share_plus`)

## Provider Configuration (`--dart-define`)

```bash
flutter run \
  --dart-define=MAP_PROVIDER=osm \
  --dart-define=ROUTING_PROVIDER=osrm \
  --dart-define=GEOCODING_PROVIDER=configurable \
  --dart-define=POI_PROVIDER=configurable \
  --dart-define=API_BASE_URL=http://10.0.2.2:5000/api
```

## Production Hosting Guidelines

- **Tiles:** Do not bulk-download or scrape `tile.openstreetmap.org`; use a hosted OSM tile provider or self-hosted tile server in production, and always display `© OpenStreetMap contributors`.
- **Routing:** Host a dedicated OSRM / Valhalla instance for production traffic.
- **Geocoding:** Do not run live keystroke autocomplete against public Nominatim; use the MySQL destination database for autocomplete and self-host Nominatim/Photon for high-volume geocoding.

## Running Checks

```bash
flutter analyze
flutter test
```
