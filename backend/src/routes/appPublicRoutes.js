const express = require('express');
const { pool } = require('../config/database');
const { requireAuth, optionalAuth } = require('../middleware/authMiddleware');
const tripExpenseService = require('../services/tripExpenseService');
const { success, fail } = require('../utils/apiResponse');

const router = express.Router();

router.get('/expense-categories', async (req, res, next) => {
  try {
    return success(res, await tripExpenseService.listExpenseCategories());
  } catch (err) {
    return next(err);
  }
});

/**
 * Unified bootstrap endpoint syncing Mobile App with Admin Panel changes:
 * - Feature Flags (13 toggles)
 * - Published Home Banners
 * - Published CMS Pages & Travel Tips
 * - Public App / Map / Weather Settings
 * - Latest Active Announcements
 */
router.get('/app/bootstrap', async (req, res) => {
  try {
    const [flagRows] = await pool.query('SELECT flag_key, is_enabled FROM app_feature_flags');
    const featureFlags = {};
    for (const r of flagRows) {
      featureFlags[r.flag_key] = Boolean(r.is_enabled);
    }

    const [bannerRows] = await pool.query(
      `SELECT id, title, subtitle, image_url, action_type, action_target, sort_order
       FROM app_banners
       WHERE is_published = 1
       ORDER BY sort_order ASC, id ASC`,
    );

    const [contentRows] = await pool.query(
      `SELECT content_key, content_type, title, body
       FROM app_content
       WHERE is_published = 1
       ORDER BY content_type ASC, id ASC`,
    );

    const [settingRows] = await pool.query(
      'SELECT setting_key, setting_value, category FROM app_settings WHERE is_public = 1',
    );
    const settings = {};
    for (const s of settingRows) {
      settings[s.setting_key] = s.setting_value;
    }

    const [notifRows] = await pool.query(
      `SELECT id, title, body, type, sent_at, created_at
       FROM app_notifications
       WHERE status = 'sent'
       ORDER BY COALESCE(sent_at, created_at) DESC
       LIMIT 10`,
    );

    return success(res, {
      featureFlags,
      banners: bannerRows,
      content: contentRows,
      settings,
      announcements: notifRows,
      syncedAt: new Date().toISOString(),
    });
  } catch (err) {
    return fail(res, `Bootstrap sync failed: ${err.message}`, 500);
  }
});

router.post('/support/tickets', optionalAuth, async (req, res, next) => {
  try {
    const { subject, message, category = 'feedback', email = null } = req.body || {};
    if (!subject || !message) {
      return fail(res, 'Subject and message are required', 400);
    }
    const allowedCats = ['bug', 'feedback', 'trip_help', 'account', 'other'];
    const safeCat = allowedCats.includes(category) ? category : 'feedback';
    const userId = req.user?.id || null;
    const userEmail = email || req.user?.email || null;

    const [ins] = await pool.query(
      `INSERT INTO support_tickets (user_id, user_email, subject, category, status, priority)
       VALUES (?, ?, ?, ?, 'open', 'medium')`,
      [userId, userEmail, String(subject).trim().slice(0, 200), safeCat],
    );
    await pool.query(
      `INSERT INTO support_ticket_messages (ticket_id, sender_type, sender_id, message, is_internal_note)
       VALUES (?, 'user', ?, ?, 0)`,
      [ins.insertId, userId, String(message).trim()],
    );
    return success(res, { ticketId: ins.insertId, status: 'open' }, 'Support ticket submitted', 201);
  } catch (err) {
    return next(err);
  }
});

router.get('/support/tickets/mine', requireAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT id, subject, category, status, priority, created_at, updated_at
       FROM support_tickets
       WHERE user_id = ?
       ORDER BY updated_at DESC
       LIMIT 30`,
      [req.user.userId],
    );
    return success(res, rows);
  } catch (err) {
    return next(err);
  }
});

router.get('/support/tickets/:id', requireAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(
      'SELECT * FROM support_tickets WHERE id = ? LIMIT 1',
      [Number(req.params.id)],
    );
    if (rows.length === 0) return fail(res, 'Support ticket not found', 404);
    if (Number(rows[0].user_id) !== Number(req.user.userId)) {
      return fail(res, 'Access denied: ticket belongs to another user', 403);
    }
    return success(res, rows[0]);
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
