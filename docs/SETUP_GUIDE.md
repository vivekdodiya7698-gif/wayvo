# TripMitra AI – Windows 11 Setup & Run Guide

## Prerequisites
- **Node.js** 20+ (`node -v`)
- **MySQL 8 / MariaDB** running locally on `127.0.0.1:3306`
- **Flutter SDK** (`C:\src\flutter\bin\flutter.bat`) + Android Studio / Emulator for Mobile

## 1. Environment Configuration (`backend/.env`)
Copy `backend/.env.example` to `backend/.env` and generate random secrets:
```powershell
node -e "console.log(require('crypto').randomBytes(48).toString('hex'))"
```
Required / optional variables:
- `DB_HOST`, `DB_USER`, `DB_PASSWORD`, `DB_NAME=tripmitra_db`
- `JWT_SECRET`, `JWT_REFRESH_SECRET`, `API_CREDENTIALS_SECRET`
- `OPENWEATHER_API_KEY=` (for live weather) & `OPENWEATHER_DAILY_LIMIT=1000`
- `GEMINI_API_KEY=` (optional; deterministic curated planner works if unset)

## 2. Database Setup & Migrations (Windows 11 PowerShell)
```powershell
cd "d:\Smart wather and trip guide\backend"
npm.cmd install
node src/utils/setupDb.js
```
This applies `database/schema.sql`, migrations `001`–`007` (including `destination_images`, `hotels`, `restaurants`, `api_providers`, `api_credentials`, `api_usage_logs`, `app_feature_flags`, `app_content`, `support_tickets`), and seeds Indian States, Categories, Destinations, Hotels, Restaurants, Feature Flags, and Default Admins.

## 3. Build React TypeScript + Tailwind Admin Panel
```powershell
cd "d:\Smart wather and trip guide\admin"
npm.cmd install
npm.cmd run build
```

## 4. Start Backend Server (Serves API + Socket.IO + `/admin` + `/track/:token`)
```powershell
cd "d:\Smart wather and trip guide\backend"
node src/server.js
```
Open Web Admin at: `http://localhost:5000/admin`

## 5. Run Flutter Mobile App
```powershell
cd "d:\Smart wather and trip guide\mobile"
C:\src\flutter\bin\flutter.bat pub get
C:\src\flutter\bin\flutter.bat analyze
C:\src\flutter\bin\flutter.bat run
```
(Optional custom backend URL override: `--dart-define=API_BASE_URL=http://10.0.2.2:5000/api`)

## 6. Run All Automated Tests (Windows 11)
```powershell
# Backend tests (4 suites)
cd "d:\Smart wather and trip guide\backend"
node --test tests/destinationImages.test.js tests/smartPlannerHotelsRestaurants.test.js tests/weatherOneCall.test.js tests/platformAdminApiTracking.test.js

# Admin TypeScript check & production build
cd "d:\Smart wather and trip guide\admin"
.\node_modules\.bin\tsc.cmd --noEmit
npm.cmd run build

# Flutter static analyzer & full test suite
cd "d:\Smart wather and trip guide\mobile"
C:\src\flutter\bin\flutter.bat analyze
C:\src\flutter\bin\flutter.bat test
```
