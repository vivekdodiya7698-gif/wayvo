const restaurantService = require('../services/restaurantService');
const { success, fail } = require('../utils/apiResponse');

function resolveActor(req) {
  return {
    userId: req.user?.id || null,
    deviceKey: req.headers['x-device-key'] ? String(req.headers['x-device-key']) : 'default_guest',
  };
}

async function getRestaurants(req, res, next) {
  try {
    const items = await restaurantService.listRestaurants(req.query, resolveActor(req));
    return success(res, items, 'Restaurants fetched');
  } catch (err) {
    next(err);
  }
}

async function getCategories(req, res, next) {
  try {
    const items = await restaurantService.listCategories();
    return success(res, items, 'Restaurant categories fetched');
  } catch (err) {
    next(err);
  }
}

async function createCategory(req, res, next) {
  try {
    const cat = await restaurantService.createCategory(req.body?.name);
    return success(res, cat, 'Category created', 201);
  } catch (err) {
    next(err);
  }
}

async function getFavourites(req, res, next) {
  try {
    const items = await restaurantService.listFavourites(resolveActor(req));
    return success(res, items, 'Favourite restaurants fetched');
  } catch (err) {
    next(err);
  }
}

async function addFavourite(req, res, next) {
  try {
    const ok = await restaurantService.setFavourite(req.params.id, resolveActor(req), true);
    if (!ok) return fail(res, 'Valid curated restaurant ID is required', 400);
    return success(res, { restaurantId: Number(req.params.id), isFavourite: true }, 'Saved to favourites');
  } catch (err) {
    next(err);
  }
}

async function removeFavourite(req, res, next) {
  try {
    const ok = await restaurantService.setFavourite(req.params.id, resolveActor(req), false);
    if (!ok) return fail(res, 'Valid restaurant ID is required', 400);
    return success(res, { restaurantId: Number(req.params.id), isFavourite: false }, 'Removed from favourites');
  } catch (err) {
    next(err);
  }
}

async function createRestaurant(req, res, next) {
  try {
    const { name, latitude, longitude } = req.body || {};
    if (!name || latitude == null || longitude == null) {
      return fail(res, 'name, latitude and longitude are required', 400);
    }
    const rest = await restaurantService.createRestaurant(req.body);
    return success(res, rest, 'Restaurant created', 201);
  } catch (err) {
    next(err);
  }
}

async function updateRestaurant(req, res, next) {
  try {
    const rest = await restaurantService.updateRestaurant(req.params.id, req.body || {});
    if (!rest) return fail(res, 'Restaurant not found', 404);
    return success(res, rest, 'Restaurant updated');
  } catch (err) {
    next(err);
  }
}

async function toggleRestaurant(req, res, next) {
  try {
    const rest = await restaurantService.toggleRestaurantStatus(
      req.params.id,
      Boolean(req.body?.isActive),
    );
    if (!rest) return fail(res, 'Restaurant not found', 404);
    return success(res, rest, 'Restaurant visibility updated');
  } catch (err) {
    next(err);
  }
}

async function deleteRestaurant(req, res, next) {
  try {
    const deleted = await restaurantService.deleteRestaurant(req.params.id);
    if (!deleted) return fail(res, 'Restaurant not found', 404);
    return success(res, { deleted: true }, 'Restaurant deleted');
  } catch (err) {
    next(err);
  }
}

async function addRestaurantImage(req, res, next) {
  try {
    const { photoUrl, caption, attribution, isPrimary } = req.body || {};
    if (!photoUrl) return fail(res, 'photoUrl is required', 400);
    const img = await restaurantService.addRestaurantImage(req.params.id, {
      photoUrl,
      caption,
      attribution,
      isPrimary,
    });
    return success(res, img, 'Restaurant image added', 201);
  } catch (err) {
    next(err);
  }
}

async function deleteRestaurantImage(req, res, next) {
  try {
    const deleted = await restaurantService.deleteRestaurantImage(
      req.params.id,
      req.params.imageId,
    );
    if (!deleted) return fail(res, 'Restaurant image not found', 404);
    return success(res, { deleted: true }, 'Restaurant image deleted');
  } catch (err) {
    next(err);
  }
}

module.exports = {
  getRestaurants,
  getCategories,
  createCategory,
  getFavourites,
  addFavourite,
  removeFavourite,
  createRestaurant,
  updateRestaurant,
  toggleRestaurant,
  deleteRestaurant,
  addRestaurantImage,
  deleteRestaurantImage,
};
