const destinationImageService = require('../services/destinationImageService');
const { success } = require('../utils/apiResponse');

async function getPhotos(req, res, next) {
  try {
    const photos = await destinationImageService.listDestinationPhotos(req.params.id);
    return success(res, { photos });
  } catch (err) {
    return next(err);
  }
}

async function addPhoto(req, res, next) {
  try {
    const body = req.body || {};
    const photo = await destinationImageService.addDestinationPhoto({
      destinationId: req.params.id,
      photoUrl: body.photoUrl,
      imageUrl: body.imageUrl,
      imageBase64: body.imageBase64,
      mimeType: body.mimeType,
      caption: body.caption,
      attribution: body.attribution,
      imageAttribution: body.imageAttribution,
      isPrimary: body.isPrimary,
      sortOrder: body.sortOrder,
      source: body.source || body.imageSource || 'admin_upload',
      imageSource: body.imageSource,
      adminUserId: req.user?.userId || req.user?.id || null,
    });
    return success(res, { photo }, 'Destination image added', 201);
  } catch (err) {
    return next(err);
  }
}

async function updatePhoto(req, res, next) {
  try {
    const body = req.body || {};
    const photo = await destinationImageService.updateDestinationPhoto({
      destinationId: req.params.id,
      photoId: req.params.photoId,
      photoUrl: body.photoUrl,
      imageUrl: body.imageUrl,
      imageBase64: body.imageBase64,
      mimeType: body.mimeType,
      caption: body.caption,
      attribution: body.attribution,
      imageAttribution: body.imageAttribution,
      isPrimary: body.isPrimary,
      sortOrder: body.sortOrder,
      adminUserId: req.user?.userId || req.user?.id || null,
    });
    return success(res, { photo }, 'Destination image updated');
  } catch (err) {
    return next(err);
  }
}

async function reorderPhotos(req, res, next) {
  try {
    const photos = await destinationImageService.reorderDestinationPhotos({
      destinationId: req.params.id,
      orderedIds: req.body?.orderedIds || [],
      adminUserId: req.user?.userId || req.user?.id || null,
    });
    return success(res, { photos }, 'Gallery order updated');
  } catch (err) {
    return next(err);
  }
}

async function deletePhoto(req, res, next) {
  try {
    const result = await destinationImageService.deleteDestinationPhoto({
      destinationId: req.params.id,
      photoId: req.params.photoId,
      adminUserId: req.user?.userId || req.user?.id || null,
    });
    return success(res, result, 'Destination image deleted');
  } catch (err) {
    return next(err);
  }
}

async function getDynamicPlaceImages(req, res, next) {
  try {
    const result = await destinationImageService.fetchDynamicLocationImages({
      name: req.query.name,
      city: req.query.city,
      state: req.query.state,
      lat: req.query.lat,
      lng: req.query.lng ?? req.query.lon,
      destinationId: req.query.destinationId || req.params.id,
      limit: req.query.limit,
    });
    return success(res, result);
  } catch (err) {
    return next(err);
  }
}

module.exports = {
  getPhotos,
  addPhoto,
  updatePhoto,
  reorderPhotos,
  deletePhoto,
  getDynamicPlaceImages,
};
