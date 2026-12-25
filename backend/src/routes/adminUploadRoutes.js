const fs = require('fs');
const path = require('path');
const express = require('express');
const { requireAuth } = require('../middleware/authMiddleware');
const { requireAdmin } = require('../middleware/adminMiddleware');
const { success, fail } = require('../utils/apiResponse');

const router = express.Router();
const uploadsDir = path.resolve(__dirname, '../../uploads');

router.post('/upload', requireAuth, requireAdmin, (req, res) => {
  try {
    const { filename, dataBase64 } = req.body || {};
    if (!dataBase64 || typeof dataBase64 !== 'string') {
      return fail(res, 'dataBase64 image payload is required', 400);
    }

    const match = dataBase64.match(/^data:(image\/(png|jpeg|jpg|webp));base64,(.+)$/i);
    if (!match) {
      return fail(res, 'Only PNG, JPEG, or WebP base64 images are allowed', 400);
    }

    const ext = match[2].toLowerCase() === 'jpeg' ? 'jpg' : match[2].toLowerCase();
    const buffer = Buffer.from(match[3], 'base64');
    if (buffer.length > 5 * 1024 * 1024) {
      return fail(res, 'Image size must be <= 5 MB', 400);
    }

    fs.mkdirSync(uploadsDir, { recursive: true });
    const safeBase = String(filename || 'listing')
      .replace(/\.[^.]+$/, '')
      .replace(/[^a-z0-9_-]+/gi, '_')
      .slice(0, 40);
    const outName = `${safeBase}_${Date.now()}.${ext}`;
    fs.writeFileSync(path.join(uploadsDir, outName), buffer);

    return success(
      res,
      { url: `/uploads/${outName}`, filename: outName },
      'Image uploaded',
      201,
    );
  } catch (err) {
    return fail(res, `Upload failed: ${err.message}`, 500);
  }
});

module.exports = router;
