const env = require('../config/environment');

function escapeHtml(str) {
  return String(str || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function renderTrackingPage(token) {
  const safeToken = escapeHtml(token);
  const tileUrl = escapeHtml(env.osmTileUrl);

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>TripMitra AI — Live OpenStreetMap Trip Tracking</title>
  <link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css" />
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; font-family: system-ui, -apple-system, sans-serif; }
    body { background: #F1F6FD; color: #122B52; height: 100vh; display: flex; flex-direction: column; }
    header { background: #122B52; color: #fff; padding: 14px 18px; display: flex; justify-content: space-between; align-items: center; }
    header h1 { font-size: 16px; font-weight: 700; }
    .badge { background: #179B4B; color: #fff; padding: 4px 10px; border-radius: 999px; font-size: 12px; font-weight: 600; }
    .badge.stopped { background: #D92D35; }
    #map { flex: 1; width: 100%; }
    footer { background: #fff; border-top: 1px solid #DDE6F3; padding: 12px 18px; display: flex; flex-wrap: wrap; gap: 16px; justify-content: space-between; font-size: 13px; }
    .meta strong { color: #122B52; }
  </style>
</head>
<body>
  <header>
    <div>
      <h1 id="tripTitle">TripMitra AI Live Tracking</h1>
      <small id="sharerInfo">Connecting to live GPS stream...</small>
    </div>
    <span id="statusBadge" class="badge">Live</span>
  </header>
  <div id="map"></div>
  <footer>
    <div class="meta"><strong>Coordinates:</strong> <span id="coordsText">Waiting for GPS...</span></div>
    <div class="meta"><strong>Last updated:</strong> <span id="updatedText">--</span></div>
    <div class="meta"><strong>Expires:</strong> <span id="expiresText">--</span></div>
  </footer>
  <script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>
  <script src="/socket.io/socket.io.js"></script>
  <script>
    const token = ${JSON.stringify(safeToken)};
    const tileUrl = ${JSON.stringify(tileUrl)};
    const map = L.map('map').setView([22.5937, 78.9629], 5);
    L.tileLayer(tileUrl, {
      maxZoom: 19,
      attribution: '&copy; OpenStreetMap contributors'
    }).addTo(map);

    let marker = null;
    let accuracyCircle = null;

    function updatePosition(data) {
      if (!data || typeof data.latitude !== 'number' || typeof data.longitude !== 'number') return;
      const latlng = [data.latitude, data.longitude];
      if (!marker) {
        marker = L.marker(latlng).addTo(map);
        map.setView(latlng, 14);
      } else {
        marker.setLatLng(latlng);
      }
      if (data.accuracyM) {
        if (!accuracyCircle) {
          accuracyCircle = L.circle(latlng, { radius: data.accuracyM, color: '#1668E3', fillOpacity: 0.12 }).addTo(map);
        } else {
          accuracyCircle.setLatLng(latlng).setRadius(data.accuracyM);
        }
      }
      document.getElementById('coordsText').textContent = data.latitude.toFixed(5) + ', ' + data.longitude.toFixed(5);
      document.getElementById('updatedText').textContent = data.recordedAt ? new Date(data.recordedAt).toLocaleString() : 'Just now';
    }

    fetch('/api/tracking/' + encodeURIComponent(token))
      .then((r) => r.json())
      .then((json) => {
        if (!json.success) throw new Error(json.message || 'Not found');
        const s = json.data;
        document.getElementById('tripTitle').textContent = s.tripTitle || 'TripMitra AI Live Tracking';
        document.getElementById('sharerInfo').textContent = 'Shared by ' + (s.sharerName || 'Traveller');
        document.getElementById('expiresText').textContent = new Date(s.expiresAt).toLocaleString();
        if (!s.isActive) {
          const b = document.getElementById('statusBadge');
          b.textContent = 'Stopped / Expired';
          b.classList.add('stopped');
        }
        if (s.latestLocation) updatePosition(s.latestLocation);
      })
      .catch((err) => {
        document.getElementById('sharerInfo').textContent = err.message;
        const b = document.getElementById('statusBadge');
        b.textContent = 'Unavailable';
        b.classList.add('stopped');
      });

    const socket = io();
    socket.on('connect', () => socket.emit('tracking:join', token));
    socket.on('tracking:location', (data) => updatePosition(data));
    socket.on('tracking:stopped', () => {
      const b = document.getElementById('statusBadge');
      b.textContent = 'Stopped';
      b.classList.add('stopped');
    });
  </script>
</body>
</html>`;
}

module.exports = { renderTrackingPage };
