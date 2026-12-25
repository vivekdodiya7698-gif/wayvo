const express = require('express');
const hotelController = require('../controllers/hotelController');
const { requireAuth, optionalAuth } = require('../middleware/authMiddleware');
const { requireAdmin } = require('../middleware/adminMiddleware');

const router = express.Router();

router.get('/favourites', requireAuth, hotelController.getFavourites);
router.post('/:id/favourite', requireAuth, hotelController.addFavourite);
router.delete('/:id/favourite', requireAuth, hotelController.removeFavourite);

router.get('/', optionalAuth, hotelController.getHotels);
router.post('/', requireAuth, requireAdmin, hotelController.createHotel);
router.put('/:id', requireAuth, requireAdmin, hotelController.updateHotel);
router.patch('/:id/toggle', requireAuth, requireAdmin, hotelController.toggleHotel);
router.delete('/:id', requireAuth, requireAdmin, hotelController.deleteHotel);
router.post('/:id/images', requireAuth, requireAdmin, hotelController.addHotelImage);
router.delete('/:id/images/:imageId', requireAuth, requireAdmin, hotelController.deleteHotelImage);

module.exports = router;
