const express = require('express');
const tripController = require('../controllers/tripController');
const { requireAuth, optionalAuth } = require('../middleware/authMiddleware');

const router = express.Router();

router.get('/expense-categories', tripController.listExpenseCategories);
router.get('/preferences', requireAuth, tripController.getPreferences);
router.put('/preferences', requireAuth, tripController.savePreferences);
router.post('/plan-itinerary', optionalAuth, tripController.planItinerary);

router.get('/', requireAuth, tripController.listTrips);
router.get('/active', requireAuth, tripController.getActiveTrip);
router.post('/', requireAuth, tripController.createTrip);
router.get('/:id', requireAuth, tripController.getTrip);
router.get('/:id/summary', requireAuth, tripController.getTripSummary);
router.get('/:id/expenses', requireAuth, tripController.listExpenses);
router.post('/:id/expenses', requireAuth, tripController.addExpense);
router.put('/:id/expenses/:expenseId', requireAuth, tripController.updateExpense);
router.patch('/:id/expenses/:expenseId', requireAuth, tripController.updateExpense);
router.post('/:id/expenses/receipt', requireAuth, tripController.uploadExpenseReceipt);
router.delete('/:id/expenses/:expenseId', requireAuth, tripController.deleteExpense);
router.patch('/:id/status', requireAuth, tripController.updateTripStatus);
router.delete('/:id', requireAuth, tripController.deleteTrip);

module.exports = router;
