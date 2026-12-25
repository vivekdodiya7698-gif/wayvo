const hotelService = require('../services/hotelService');
const { success, fail } = require('../utils/apiResponse');

function resolveActor(req) {
  return {
    userId: req.user?.id || null,
    deviceKey: req.headers['x-device-key'] ? String(req.headers['x-device-key']) : 'default_guest',
  };
}

async function getHotels(req, res, next) {
  try {
    const items = await hotelService.listHotels(req.query, resolveActor(req));
    return success(res, items, 'Hotels fetched');
  } catch (err) {
    next(err);
  }
}

async function getFavourites(req, res, next) {
  try {
    const items = await hotelService.listFavourites(resolveActor(req));
    return success(res, items, 'Favourite hotels fetched');
  } catch (err) {
    next(err);
  }
}

async function addFavourite(req, res, next) {
  try {
    const ok = await hotelService.setFavourite(req.params.id, resolveActor(req), true);
    if (!ok) return fail(res, 'Valid curated hotel ID is required', 400);
    return success(res, { hotelId: Number(req.params.id), isFavourite: true }, 'Saved to favourites');
  } catch (err) {
    next(err);
  }
}

async function removeFavourite(req, res, next) {
  try {
    const ok = await hotelService.setFavourite(req.params.id, resolveActor(req), false);
    if (!ok) return fail(res, 'Valid hotel ID is required', 400);
    return success(res, { hotelId: Number(req.params.id), isFavourite: false }, 'Removed from favourites');
  } catch (err) {
    next(err);
  }
}

async function createHotel(req, res, next) {
  try {
    const { name, address, latitude, longitude } = req.body || {};
    if (!name || !address || latitude == null || longitude == null) {
      return fail(res, 'name, address, latitude and longitude are required', 400);
    }
    const hotel = await hotelService.createHotel(req.body);
    return success(res, hotel, 'Hotel created', 201);
  } catch (err) {
    next(err);
  }
}

async function updateHotel(req, res, next) {
  try {
    const hotel = await hotelService.updateHotel(req.params.id, req.body || {});
    if (!hotel) return fail(res, 'Hotel not found', 404);
    return success(res, hotel, 'Hotel updated');
  } catch (err) {
    next(err);
  }
}

async function toggleHotel(req, res, next) {
  try {
    const hotel = await hotelService.toggleHotelStatus(
      req.params.id,
      Boolean(req.body?.isActive),
    );
    if (!hotel) return fail(res, 'Hotel not found', 404);
    return success(res, hotel, 'Hotel visibility updated');
  } catch (err) {
    next(err);
  }
}

async function deleteHotel(req, res, next) {
  try {
    const deleted = await hotelService.deleteHotel(req.params.id);
    if (!deleted) return fail(res, 'Hotel not found', 404);
    return success(res, { deleted: true }, 'Hotel deleted');
  } catch (err) {
    next(err);
  }
}

async function addHotelImage(req, res, next) {
  try {
    const { photoUrl, caption, attribution, isPrimary } = req.body || {};
    if (!photoUrl) return fail(res, 'photoUrl is required', 400);
    const img = await hotelService.addHotelImage(req.params.id, {
      photoUrl,
      caption,
      attribution,
      isPrimary,
    });
    return success(res, img, 'Hotel image added', 201);
  } catch (err) {
    next(err);
  }
}

async function deleteHotelImage(req, res, next) {
  try {
    const deleted = await hotelService.deleteHotelImage(req.params.id, req.params.imageId);
    if (!deleted) return fail(res, 'Hotel image not found', 404);
    return success(res, { deleted: true }, 'Hotel image deleted');
  } catch (err) {
    next(err);
  }
}

module.exports = {
  getHotels,
  getFavourites,
  addFavourite,
  removeFavourite,
  createHotel,
  updateHotel,
  toggleHotel,
  deleteHotel,
  addHotelImage,
  deleteHotelImage,
};
