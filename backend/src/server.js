const http = require('http');
const app = require('./app');
const env = require('./config/environment');
const { pingDatabase } = require('./config/database');
const { initTrackingSocket } = require('./sockets/trackingSocket');

async function start() {
  const server = http.createServer(app);
  const io = initTrackingSocket(server);
  app.set('io', io);

  try {
    await pingDatabase();
    console.log(`[DB] Connected to MySQL (${env.db.host}:${env.db.port}/${env.db.database})`);
  } catch (err) {
    console.warn(`[DB] Initial connection warning: ${err.message}`);
  }

  server.listen(env.port, () => {
    console.log(`[Server] TripMitra AI Backend listening on http://localhost:${env.port}`);
  });
}

start();
