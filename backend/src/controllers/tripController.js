const tripService = require('../services/tripService');
const tripExpenseService = require('../services/tripExpenseService');
const { success, fail } = require('../utils/apiResponse');

function resolveActor(req) {
  return {
    userId: req.user?.userId || req.user?.id || null,
    deviceKey: null,
  };
}

async function createTrip(req, res, next) {
  try {
    const body = req.body || {};
    if (body.startLat == null || body.startLng == null || !Array.isArray(body.stops)) {
      return fail(res, 'startLat, startLng and stops are required', 400);
    }
    const trip = await tripService.createTrip({
      userId: req.user.userId,
      title: body.title,
      startName: body.startName,
      startLat: body.startLat,
      startLng: body.startLng,
      routeMode: body.routeMode,
      status: body.status,
      plannedDistanceKm: body.plannedDistanceKm,
      estimatedDurationMin: body.estimatedDurationMin,
      routePolyline: body.routePolyline,
      startDate: body.startDate,
      returnDate: body.returnDate,
      travellersCount: body.travellersCount,
      travelMode: body.travelMode,
      isMultiDay: body.isMultiDay,
      hotelRequired: body.hotelRequired,
      restaurantsRequired: body.restaurantsRequired,
      stops: body.stops,
      itineraryDays: body.itineraryDays,
    });
    return success(res, trip, 'Trip saved', 201);
  } catch (err) {
    next(err);
  }
}

async function getActiveTrip(req, res, next) {
  try {
    const trip = await tripService.getActiveTrip(req.user.userId);
    return success(res, trip, trip ? 'Active trip fetched' : 'No active trip');
  } catch (err) {
    next(err);
  }
}

async function listTrips(req, res, next) {
  try {
    const trips = await tripService.listTrips({
      userId: req.user.userId,
      limit: req.query.limit,
    });
    return success(res, trips, 'Trips fetched');
  } catch (err) {
    next(err);
  }
}

async function getTrip(req, res, next) {
  try {
    const trip = await tripService.getTripById(req.params.id, req.user.userId);
    if (!trip) return fail(res, 'Trip not found', 404);
    return success(res, trip, 'Trip fetched');
  } catch (err) {
    next(err);
  }
}

async function updateTripStatus(req, res, next) {
  try {
    const trip = await tripService.updateTripStatus(
      req.params.id,
      req.body || {},
      req.user.userId,
    );
    if (!trip) return fail(res, 'Trip not found', 404);
    return success(res, trip, 'Trip status updated');
  } catch (err) {
    next(err);
  }
}

async function deleteTrip(req, res, next) {
  try {
    const result = await tripService.deleteTrip(req.params.id, req.user.userId);
    if (!result) return fail(res, 'Trip not found', 404);
    return success(res, result, 'Trip deleted');
  } catch (err) {
    next(err);
  }
}

async function planItinerary(req, res, next) {
  try {
    const body = req.body || {};
    if (body.startLat == null || body.startLng == null || !Array.isArray(body.stops) || body.stops.length === 0) {
      return fail(res, 'startLat, startLng and stops are required', 400);
    }
    const plan = await tripService.planSmartItinerary(body, resolveActor(req));
    return success(res, plan, 'Smart itinerary generated');
  } catch (err) {
    next(err);
  }
}

async function getPreferences(req, res, next) {
  try {
    const prefs = await tripService.getPreferences(resolveActor(req));
    return success(res, prefs, 'Trip preferences fetched');
  } catch (err) {
    next(err);
  }
}

async function savePreferences(req, res, next) {
  try {
    const prefs = await tripService.savePreferences({
      ...resolveActor(req),
      ...(req.body || {}),
    });
    return success(res, prefs, 'Trip preferences saved');
  } catch (err) {
    next(err);
  }
}

async function listExpenseCategories(req, res, next) {
  try {
    const items = await tripExpenseService.listExpenseCategories();
    return success(res, items, 'Expense categories fetched');
  } catch (err) {
    next(err);
  }
}

async function listExpenses(req, res, next) {
  try {
    const actorId = req.user?.userId || req.user?.id || null;
    const data = await tripExpenseService.listExpenses(req.params.id, actorId, req.query || {});
    return success(res, data, 'Trip expenses fetched');
  } catch (err) {
    next(err);
  }
}

async function addExpense(req, res, next) {
  try {
    const actorId = req.user?.userId || req.user?.id || null;
    const data = await tripExpenseService.addExpense(
      req.params.id,
      actorId,
      req.body || {},
    );
    return success(res, data, 'Trip expense added', 201);
  } catch (err) {
    next(err);
  }
}

async function updateExpense(req, res, next) {
  try {
    const actorId = req.user?.userId || req.user?.id || null;
    const data = await tripExpenseService.updateExpense(
      req.params.id,
      req.params.expenseId,
      actorId,
      req.body || {},
    );
    return success(res, data, 'Trip expense updated');
  } catch (err) {
    next(err);
  }
}

async function deleteExpense(req, res, next) {
  try {
    const actorId = req.user?.userId || req.user?.id || null;
    const data = await tripExpenseService.deleteExpense(
      req.params.id,
      req.params.expenseId,
      actorId,
    );
    return success(res, data, 'Trip expense removed');
  } catch (err) {
    next(err);
  }
}

async function uploadExpenseReceipt(req, res, next) {
  try {
    const actorId = req.user?.userId || req.user?.id || null;
    const data = await tripExpenseService.saveExpenseReceipt(
      req.params.id,
      actorId,
      req.body || {},
    );
    return success(res, data, 'Receipt uploaded', 201);
  } catch (err) {
    next(err);
  }
}

async function getTripSummary(req, res, next) {
  try {
    const actorId = req.user?.userId || req.user?.id || null;
    const data = await tripExpenseService.getTripSummary(req.params.id, actorId);
    return success(res, data, 'Trip summary generated');
  } catch (err) {
    next(err);
  }
}

module.exports = {
  createTrip,
  getActiveTrip,
  listTrips,
  getTrip,
  updateTripStatus,
  deleteTrip,
  planItinerary,
  getPreferences,
  savePreferences,
  listExpenseCategories,
  listExpenses,
  addExpense,
  updateExpense,
  deleteExpense,
  uploadExpenseReceipt,
  getTripSummary,
};
