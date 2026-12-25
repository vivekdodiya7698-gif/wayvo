const express = require('express');
const restaurantController = require('../controllers/restaurantController');
const { requireAuth, optionalAuth } = require('../middleware/authMiddleware');
const { requireAdmin } = require('../middleware/adminMiddleware');

const router = express.Router();

router.get('/categories', restaurantController.getCategories);
router.post('/categories', requireAuth, requireAdmin, restaurantController.createCategory);
router.get('/favourites', requireAuth, restaurantController.getFavourites);
router.post('/:id/favourite', requireAuth, restaurantController.addFavourite);
router.delete('/:id/favourite', requireAuth, restaurantController.removeFavourite);

router.get('/', optionalAuth, restaurantController.getRestaurants);
router.post('/', requireAuth, requireAdmin, restaurantController.createRestaurant);
router.put('/:id', requireAuth, requireAdmin, restaurantController.updateRestaurant);
router.patch('/:id/toggle', requireAuth, requireAdmin, restaurantController.toggleRestaurant);
router.delete('/:id', requireAuth, requireAdmin, restaurantController.deleteRestaurant);
router.post('/:id/images', requireAuth, requireAdmin, restaurantController.addRestaurantImage);
router.delete(
  '/:id/images/:imageId',
  requireAuth,
  requireAdmin,
  restaurantController.deleteRestaurantImage,
);

module.exports = router;
