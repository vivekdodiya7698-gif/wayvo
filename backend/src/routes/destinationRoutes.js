const express = require('express');
const destinationController = require('../controllers/destinationController');
const destinationImageController = require('../controllers/destinationImageController');
const { requireAuth } = require('../middleware/authMiddleware');
const { requireAdminRole } = require('../middleware/adminMiddleware');

const router = express.Router();

router.get('/states', destinationController.getStates);
router.get('/categories', destinationController.getCategories);
router.get('/favourites', requireAuth, destinationController.getDestinationFavourites);
router.post('/:id/favourite', requireAuth, destinationController.addDestinationFavourite);
router.delete('/:id/favourite', requireAuth, destinationController.removeDestinationFavourite);
router.get('/search', destinationController.getDestinations);
router.get('/nearby', destinationController.getNearby);
router.get('/:id/history', destinationController.getHistory);
router.get('/:id/special-info', destinationController.getSpecialInfo);
router.get('/:id/schedule', destinationController.getSchedule);
router.get('/:id/photos', destinationImageController.getPhotos);
router.get('/:id/images', destinationImageController.getPhotos);
router.get('/:id/dynamic-images', destinationImageController.getDynamicPlaceImages);
router.post(
  '/:id/photos/reorder',
  requireAuth,
  requireAdminRole('content_admin', 'super_admin'),
  destinationImageController.reorderPhotos,
);
router.post(
  '/:id/photos',
  requireAuth,
  requireAdminRole('content_admin', 'super_admin'),
  destinationImageController.addPhoto,
);
router.put(
  '/:id/photos/:photoId',
  requireAuth,
  requireAdminRole('content_admin', 'super_admin'),
  destinationImageController.updatePhoto,
);
router.delete(
  '/:id/photos/:photoId',
  requireAuth,
  requireAdminRole('content_admin', 'super_admin'),
  destinationImageController.deletePhoto,
);
router.get('/:id', destinationController.getById);
router.get('/', destinationController.getDestinations);

module.exports = router;
