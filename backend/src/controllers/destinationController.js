const destinationService = require('../services/destinationService');
const destinationInfoService = require('../services/destinationInfoService');
const { pool } = require('../config/database');
const { success } = require('../utils/apiResponse');

async function getStates(req, res, next) {
  try {
    const states = await destinationService.listStates();
    return success(res, { states });
  } catch (err) {
    return next(err);
  }
}

async function getCategories(req, res, next) {
  try {
    const categories = await destinationService.listCategories();
    return success(res, { categories });
  } catch (err) {
    return next(err);
  }
}

async function getDestinations(req, res, next) {
  try {
    const result = await destinationService.listDestinations(req.query);
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

async function getNearby(req, res, next) {
  try {
    const items = await destinationService.getNearbyDestinations(req.query);
    return success(res, { items });
  } catch (err) {
    return next(err);
  }
}

async function getById(req, res, next) {
  try {
    const destination = await destinationService.getDestinationById(req.params.id);
    return success(res, { destination });
  } catch (err) {
    return next(err);
  }
}

async function getHistory(req, res, next) {
  try {
    const history = await destinationService.getDestinationHistory(req.params.id);
    return success(res, { history });
  } catch (err) {
    return next(err);
  }
}

async function getSpecialInfo(req, res, next) {
  try {
    const specialInfo = await destinationInfoService.getDestinationSpecialInfo(
      req.params.id,
    );
    return success(res, { specialInfo });
  } catch (err) {
    return next(err);
  }
}

async function getSchedule(req, res, next) {
  try {
    const schedule = await destinationInfoService.getDestinationScheduleBundle(
      req.params.id,
      req.query.date || null,
    );
    return success(res, { schedule });
  } catch (err) {
    return next(err);
  }
}

async function getDestinationFavourites(req, res, next) {
  try {
    const [rows] = await pool.query(
      `SELECT d.id, d.name, d.district, d.latitude, d.longitude,
              c.name AS city_name, s.name AS state_name, cat.name AS category_name
       FROM destination_favourites df
       JOIN destinations d ON d.id = df.destination_id
       JOIN cities c ON c.id = d.city_id
       JOIN states s ON s.id = d.state_id
       JOIN destination_categories cat ON cat.id = d.category_id
       WHERE df.user_id = ? AND d.deleted_at IS NULL
       ORDER BY df.created_at DESC`,
      [req.user.userId],
    );
    return success(res, { items: rows });
  } catch (err) {
    return next(err);
  }
}

async function addDestinationFavourite(req, res, next) {
  try {
    await pool.query(
      'INSERT IGNORE INTO destination_favourites (user_id, destination_id) VALUES (?, ?)',
      [req.user.userId, Number(req.params.id)],
    );
    return success(res, { saved: true, destinationId: Number(req.params.id) }, 'Destination saved');
  } catch (err) {
    return next(err);
  }
}

async function removeDestinationFavourite(req, res, next) {
  try {
    await pool.query(
      'DELETE FROM destination_favourites WHERE user_id = ? AND destination_id = ?',
      [req.user.userId, Number(req.params.id)],
    );
    return success(res, { removed: true, destinationId: Number(req.params.id) }, 'Removed from saved');
  } catch (err) {
    return next(err);
  }
}

module.exports = {
  getStates,
  getCategories,
  getDestinations,
  getNearby,
  getById,
  getHistory,
  getSpecialInfo,
  getSchedule,
  getDestinationFavourites,
  addDestinationFavourite,
  removeDestinationFavourite,
};
