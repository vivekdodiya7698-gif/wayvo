const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const axios = require('axios');
const env = require('../config/environment');
const { pool, withTransaction } = require('../config/database');
const { AppError } = require('../utils/apiResponse');
const { trackExternalCall } = require('./apiUsageTrackingService');

const UPLOAD_DIR = path.resolve(__dirname, '../../uploads/destinations');
const IMAGE_CACHE_TTL_MS = 24 * 60 * 60 * 1000; // 24 hours
const dynamicImageCache = new Map();
const inFlightImageFetches = new Map();

function ensureUploadDir() {
  if (!fs.existsSync(UPLOAD_DIR)) {
    fs.mkdirSync(UPLOAD_DIR, { recursive: true });
  }
}

function getCachedImages(key) {
  const entry = dynamicImageCache.get(key);
  if (!entry) return null;
  if (Date.now() > entry.expiresAt) {
    dynamicImageCache.delete(key);
    return null;
  }
  return entry.value;
}

function setCachedImages(key, value) {
  if (dynamicImageCache.size > 400) {
    const oldest = dynamicImageCache.keys().next().value;
    if (oldest) dynamicImageCache.delete(oldest);
  }
  dynamicImageCache.set(key, { value, expiresAt: Date.now() + IMAGE_CACHE_TTL_MS });
}

function mapImageRow(r) {
  const url = r.image_url || r.photo_url;
  return {
    id: Number(r.id),
    destinationId: Number(r.destination_id),
    imageUrl: url,
    photoUrl: url,
    thumbnailUrl: r.thumbnail_url || url,
    caption: r.caption || null,
    imageAttribution: r.image_attribution || r.attribution || null,
    attribution: r.image_attribution || r.attribution || null,
    imageSource: r.image_source || r.source || 'curated',
    source: r.image_source || r.source || 'curated',
    isPrimary: Boolean(r.is_primary),
    sortOrder: Number(r.sort_order ?? 1),
    createdAt: r.created_at,
  };
}

const ALLOWED_MIME_EXT = {
  'image/jpeg': 'jpg',
  'image/jpg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
};

function detectImageTypeFromMagic(buffer) {
  if (!buffer || buffer.length < 12) return null;
  // JPEG: FF D8 FF
  if (buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) return 'jpg';
  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (buffer[0] === 0x89 && buffer[1] === 0x50 && buffer[2] === 0x4e && buffer[3] === 0x47) return 'png';
  // WebP: RIFF....WEBP
  if (
    buffer.subarray(0, 4).toString('ascii') === 'RIFF' &&
    buffer.subarray(8, 12).toString('ascii') === 'WEBP'
  ) {
    return 'webp';
  }
  return null;
}

function saveBase64Image({ imageBase64, mimeType = 'image/jpeg' }) {
  ensureUploadDir();
  const dataUrlMatch = String(imageBase64).match(/^data:(image\/[a-zA-Z0-9.+-]+);base64,(.+)$/i);
  const resolvedMime = (dataUrlMatch ? dataUrlMatch[1] : String(mimeType)).toLowerCase();
  if (!ALLOWED_MIME_EXT[resolvedMime]) {
    throw new AppError('Only JPEG, PNG, and WebP images are allowed', 400);
  }
  const cleanBase64 = dataUrlMatch
    ? dataUrlMatch[2]
    : String(imageBase64).replace(/^data:image\/[^;]+;base64,/, '');
  const buffer = Buffer.from(cleanBase64, 'base64');
  if (buffer.length === 0 || buffer.length > 5 * 1024 * 1024) {
    throw new AppError('Uploaded image must be between 1 byte and 5 MB', 400);
  }
  const detectedExt = detectImageTypeFromMagic(buffer);
  if (!detectedExt) {
    throw new AppError('Invalid image file contents (expected valid JPEG, PNG, or WebP)', 400);
  }
  const fileHash = crypto.createHash('sha256').update(buffer).digest('hex');
  const fileName = `${crypto.randomUUID()}.${detectedExt}`;
  const filePath = path.join(UPLOAD_DIR, fileName);
  fs.writeFileSync(filePath, buffer);
  return { url: `/uploads/destinations/${fileName}`, fileHash };
}

async function listDestinationPhotos(destinationId) {
  const destId = Number(destinationId);
  const [rows] = await pool.query(
    `SELECT id, destination_id, image_url, thumbnail_url, caption, file_hash, image_source, image_attribution, is_primary, sort_order, created_at
     FROM destination_images
     WHERE destination_id = ?
     ORDER BY is_primary DESC, sort_order ASC, id ASC`,
    [destId],
  );
  return rows.map(mapImageRow);
}

async function addDestinationPhoto({
  destinationId,
  photoUrl,
  imageUrl,
  imageBase64 = null,
  mimeType = 'image/jpeg',
  caption = null,
  attribution = null,
  imageAttribution = null,
  isPrimary = false,
  sortOrder = 0,
  source = 'admin_upload',
  imageSource = null,
  adminUserId = null,
}) {
  const destId = Number(destinationId);
  if (!Number.isFinite(destId) || destId <= 0) {
    throw new AppError('Valid destination id is required', 400);
  }

  let resolvedUrl = String(imageUrl || photoUrl || '').trim();
  let fileHash = null;
  if (imageBase64) {
    const saved = saveBase64Image({ imageBase64, mimeType });
    resolvedUrl = saved.url;
    fileHash = saved.fileHash;
  }
  if (!resolvedUrl) {
    throw new AppError('imageUrl or imageBase64 is required', 400);
  }

  const finalSource = imageSource || source || 'admin_upload';
  const finalAttr = imageAttribution || attribution || 'Admin Upload';
  const finalCaption = caption ? String(caption).trim().slice(0, 300) : null;

  return withTransaction(async (conn) => {
    const [destRows] = await conn.query(
      'SELECT id, name FROM destinations WHERE id = ? AND deleted_at IS NULL LIMIT 1',
      [destId],
    );
    if (destRows.length === 0) {
      throw new AppError('Destination not found', 404);
    }

    // Prevent duplicate uploads (same SHA-256 content or identical URL for this destination)
    if (fileHash) {
      const [dupHash] = await conn.query(
        'SELECT id FROM destination_images WHERE destination_id = ? AND file_hash = ? LIMIT 1',
        [destId, fileHash],
      );
      if (dupHash.length > 0) {
        if (resolvedUrl.startsWith('/uploads/destinations/')) {
          try {
            fs.unlinkSync(path.join(UPLOAD_DIR, path.basename(resolvedUrl)));
          } catch (_) {}
        }
        throw new AppError('This photograph is already uploaded for this destination.', 409);
      }
    }
    const [dupUrl] = await conn.query(
      'SELECT id FROM destination_images WHERE destination_id = ? AND image_url = ? LIMIT 1',
      [destId, resolvedUrl],
    );
    if (dupUrl.length > 0) {
      throw new AppError('This image URL is already attached to this destination.', 409);
    }

    const [existingCount] = await conn.query(
      'SELECT COUNT(*) AS cnt, COALESCE(MAX(sort_order), 0) AS max_sort FROM destination_images WHERE destination_id = ?',
      [destId],
    );
    const nextSort = sortOrder && Number(sortOrder) > 0
      ? Number(sortOrder)
      : Number(existingCount[0].max_sort || 0) + 1;
    const shouldPrimary = Boolean(isPrimary) || existingCount[0].cnt === 0;
    if (shouldPrimary) {
      await conn.query('UPDATE destination_images SET is_primary = 0 WHERE destination_id = ?', [
        destId,
      ]);
    }

    const [ins] = await conn.query(
      `INSERT INTO destination_images
        (destination_id, image_url, thumbnail_url, caption, file_hash, image_source, image_attribution, is_primary, sort_order)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [destId, resolvedUrl, resolvedUrl, finalCaption, fileHash, finalSource, finalAttr, shouldPrimary ? 1 : 0, nextSort],
    );

    // Keep destination_photos mirrored for legacy compatibility
    try {
      if (shouldPrimary) {
        await conn.query('UPDATE destination_photos SET is_primary = FALSE WHERE destination_id = ?', [
          destId,
        ]);
      }
      await conn.query(
        `INSERT INTO destination_photos (destination_id, photo_url, caption, attribution, source, is_primary, sort_order)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
        [destId, resolvedUrl, finalCaption || destRows[0].name, finalAttr, finalSource, shouldPrimary ? 1 : 0, nextSort],
      );
    } catch (_) {}

    if (adminUserId) {
      await conn.query(
        `INSERT INTO admin_audit_logs (admin_id, action, entity_type, entity_id, details_json)
         VALUES (?, 'add_photo', 'destination_image', ?, ?)`,
        [Number(adminUserId), ins.insertId, JSON.stringify({ destinationId: destId, imageUrl: resolvedUrl })],
      );
    }

    const [createdRows] = await conn.query('SELECT * FROM destination_images WHERE id = ? LIMIT 1', [
      ins.insertId,
    ]);
    return mapImageRow(createdRows[0]);
  });
}

async function updateDestinationPhoto({
  destinationId,
  photoId,
  photoUrl,
  imageUrl,
  imageBase64 = null,
  mimeType = 'image/jpeg',
  caption,
  attribution,
  imageAttribution,
  isPrimary,
  sortOrder,
  adminUserId = null,
}) {
  const destId = Number(destinationId);
  const pId = Number(photoId);

  return withTransaction(async (conn) => {
    const [rows] = await conn.query(
      'SELECT * FROM destination_images WHERE id = ? AND destination_id = ? LIMIT 1',
      [pId, destId],
    );
    if (rows.length === 0) {
      throw new AppError('Destination image not found', 404);
    }
    const cur = rows[0];

    let nextUrl = String(imageUrl || photoUrl || cur.image_url).trim();
    let nextHash = cur.file_hash || null;
    if (imageBase64) {
      const saved = saveBase64Image({ imageBase64, mimeType });
      nextUrl = saved.url;
      nextHash = saved.fileHash;
    }
    const nextCaption = caption !== undefined
      ? (caption ? String(caption).trim().slice(0, 300) : null)
      : (cur.caption || null);
    const nextAttr = (imageAttribution ?? attribution) !== undefined
      ? (imageAttribution ?? attribution)
      : cur.image_attribution;
    const nextSort = sortOrder !== undefined ? Number(sortOrder) : cur.sort_order;
    const nextPrimary = isPrimary !== undefined ? Boolean(isPrimary) : Boolean(cur.is_primary);

    if (nextPrimary) {
      await conn.query('UPDATE destination_images SET is_primary = 0 WHERE destination_id = ?', [
        destId,
      ]);
    }

    await conn.query(
      `UPDATE destination_images
       SET image_url = ?, thumbnail_url = ?, caption = ?, file_hash = ?, image_attribution = ?, is_primary = ?, sort_order = ?
       WHERE id = ?`,
      [nextUrl, nextUrl, nextCaption, nextHash, nextAttr, nextPrimary ? 1 : 0, nextSort, pId],
    );

    try {
      if (nextPrimary) {
        await conn.query('UPDATE destination_photos SET is_primary = FALSE WHERE destination_id = ?', [
          destId,
        ]);
      }
      await conn.query(
        `UPDATE destination_photos
         SET photo_url = ?, caption = ?, attribution = ?, is_primary = ?, sort_order = ?
         WHERE destination_id = ? AND photo_url = ?`,
        [nextUrl, nextCaption, nextAttr, nextPrimary ? 1 : 0, nextSort, destId, cur.image_url],
      );
    } catch (_) {}

    if (adminUserId) {
      await conn.query(
        `INSERT INTO admin_audit_logs (admin_id, action, entity_type, entity_id, details_json)
         VALUES (?, 'update_photo', 'destination_image', ?, ?)`,
        [Number(adminUserId), pId, JSON.stringify({ destinationId: destId, imageUrl: nextUrl })],
      );
    }

    const [updated] = await conn.query('SELECT * FROM destination_images WHERE id = ? LIMIT 1', [pId]);
    return mapImageRow(updated[0]);
  });
}

async function reorderDestinationPhotos({ destinationId, orderedIds = [], adminUserId = null }) {
  const destId = Number(destinationId);
  if (!Array.isArray(orderedIds) || orderedIds.length === 0) {
    throw new AppError('orderedIds array is required', 400);
  }
  return withTransaction(async (conn) => {
    for (let i = 0; i < orderedIds.length; i += 1) {
      const id = Number(orderedIds[i]);
      if (!Number.isFinite(id) || id <= 0) continue;
      await conn.query(
        'UPDATE destination_images SET sort_order = ? WHERE id = ? AND destination_id = ?',
        [i + 1, id, destId],
      );
    }
    if (adminUserId) {
      await conn.query(
        `INSERT INTO admin_audit_logs (admin_id, action, entity_type, entity_id, details_json)
         VALUES (?, 'reorder_photos', 'destination_image', ?, ?)`,
        [Number(adminUserId), destId, JSON.stringify({ orderedIds })],
      );
    }
    const [rows] = await conn.query(
      `SELECT id, destination_id, image_url, thumbnail_url, caption, file_hash, image_source, image_attribution, is_primary, sort_order, created_at
       FROM destination_images
       WHERE destination_id = ?
       ORDER BY is_primary DESC, sort_order ASC, id ASC`,
      [destId],
    );
    return rows.map(mapImageRow);
  });
}

async function deleteDestinationPhoto({ destinationId, photoId, adminUserId = null }) {
  const destId = Number(destinationId);
  const pId = Number(photoId);

  return withTransaction(async (conn) => {
    const [rows] = await conn.query(
      'SELECT * FROM destination_images WHERE id = ? AND destination_id = ? LIMIT 1',
      [pId, destId],
    );
    if (rows.length === 0) {
      throw new AppError('Destination image not found', 404);
    }
    const target = rows[0];

    await conn.query('DELETE FROM destination_images WHERE id = ?', [pId]);
    try {
      await conn.query(
        'DELETE FROM destination_photos WHERE destination_id = ? AND photo_url = ?',
        [destId, target.image_url],
      );
    } catch (_) {}

    if (target.is_primary) {
      const [nextRows] = await conn.query(
        'SELECT id FROM destination_images WHERE destination_id = ? ORDER BY sort_order ASC, id ASC LIMIT 1',
        [destId],
      );
      if (nextRows.length > 0) {
        await conn.query('UPDATE destination_images SET is_primary = 1 WHERE id = ?', [
          nextRows[0].id,
        ]);
      }
    }

    if (adminUserId) {
      await conn.query(
        `INSERT INTO admin_audit_logs (admin_id, action, entity_type, entity_id, details_json)
         VALUES (?, 'delete_photo', 'destination_image', ?, ?)`,
        [Number(adminUserId), pId, JSON.stringify({ destinationId: destId })],
      );
    }

    return { deleted: true, photoId: pId, destinationId: destId };
  });
}

function isUnwantedMedia(url) {
  const lower = String(url || '').toLowerCase();
  return (
    !lower ||
    lower.endsWith('.svg') ||
    lower.endsWith('.ogv') ||
    lower.endsWith('.webm') ||
    lower.includes('flag_of_') ||
    lower.includes('locator_map') ||
    lower.includes('_map.') ||
    lower.includes('commons-logo')
  );
}

async function appendWikipediaPageImages(
  pageTitle,
  cleanName,
  destinationId,
  photos,
  safeLimit,
  httpGet = axios.get,
) {
  const summaryRes = await httpGet(
    `https://en.wikipedia.org/api/rest_v1/page/summary/${encodeURIComponent(pageTitle)}`,
    { headers: { 'User-Agent': env.mapUserAgent }, timeout: 6000 },
  );

  const fullLead = summaryRes.data?.originalimage?.source || summaryRes.data?.thumbnail?.source;
  const thumbLead = summaryRes.data?.thumbnail?.source || fullLead;
  if (fullLead && !isUnwantedMedia(fullLead) && !photos.some((p) => p.imageUrl === fullLead)) {
    photos.push({
      id: null,
      destinationId: destinationId ? Number(destinationId) : null,
      imageUrl: fullLead,
      photoUrl: fullLead,
      thumbnailUrl: thumbLead,
      caption: summaryRes.data?.title || cleanName,
      imageAttribution: 'Wikimedia Commons / Wikipedia',
      attribution: 'Wikimedia Commons / Wikipedia',
      imageSource: 'wikipedia_rest',
      source: 'wikipedia_rest',
      isPrimary: photos.length === 0,
      sortOrder: photos.length + 1,
    });
  }

  const mediaRes = await httpGet(
    `https://en.wikipedia.org/api/rest_v1/page/media-list/${encodeURIComponent(pageTitle)}`,
    { headers: { 'User-Agent': env.mapUserAgent }, timeout: 6000 },
  );
  const mediaItems = mediaRes.data?.items || [];
  for (const item of mediaItems) {
    if (photos.length >= safeLimit) break;
    if (item.type !== 'image') continue;
    const srcset = item.srcset || [];
    const bestSrc = srcset.length > 0 ? srcset[srcset.length - 1].src : item.src;
    const thumbSrc = srcset.length > 0 ? srcset[0].src : bestSrc;
    if (!bestSrc) continue;
    const fullUrl = bestSrc.startsWith('//') ? `https:${bestSrc}` : bestSrc;
    const thumbUrl = (thumbSrc || bestSrc).startsWith('//')
      ? `https:${thumbSrc || bestSrc}`
      : (thumbSrc || bestSrc);
    if (isUnwantedMedia(fullUrl)) continue;
    if (!photos.some((p) => p.imageUrl === fullUrl)) {
      const attrText = item.artist?.text || 'Wikimedia Commons';
      photos.push({
        id: null,
        destinationId: destinationId ? Number(destinationId) : null,
        imageUrl: fullUrl,
        photoUrl: fullUrl,
        thumbnailUrl: thumbUrl,
        caption: item.caption?.text || cleanName,
        imageAttribution: attrText,
        attribution: attrText,
        imageSource: 'wikimedia_commons',
        source: 'wikimedia_commons',
        isPrimary: photos.length === 0,
        sortOrder: photos.length + 1,
      });
    }
  }
}

/**
 * Resolves verified DB destination_images first, then Wikipedia/Wikimedia Commons
 * using destination name, city, state, AND geographic coordinates (GeoSearch).
 * Caches thumbnails + full-resolution URLs and deduplicates in-flight fetches.
 */
async function fetchDynamicLocationImages({
  name,
  city = '',
  state = '',
  lat = null,
  lng = null,
  destinationId = null,
  limit = 5,
  httpGet = axios.get,
}) {
  const safeLimit = Math.min(8, Math.max(1, Number(limit) || 5));

  // 1. Prefer admin-uploaded / curated MySQL destination_images first
  if (destinationId && Number.isFinite(Number(destinationId))) {
    try {
      const dbPhotos = await listDestinationPhotos(Number(destinationId));
      if (dbPhotos.length > 0) {
        return {
          source: 'mysql_destination_images',
          photos: dbPhotos.slice(0, safeLimit),
        };
      }
    } catch (_) {}
  }

  const cleanName = String(name || '').trim();
  const hasCoords =
    lat != null &&
    lng != null &&
    Number.isFinite(Number(lat)) &&
    Number.isFinite(Number(lng));
  if (!cleanName && !hasCoords) {
    return { source: 'none', photos: [] };
  }

  const cacheKey = `${cleanName.toLowerCase()}|${String(city).toLowerCase()}|${String(state).toLowerCase()}|${hasCoords ? `${Number(lat).toFixed(2)},${Number(lng).toFixed(2)}` : ''}`;
  const cached = getCachedImages(cacheKey);
  if (cached) {
    if (httpGet === axios.get) {
      trackExternalCall({
        providerKey: 'wikimedia_images',
        serviceName: 'Wikimedia Commons Media API',
        endpointCategory: 'place_images',
        sourceModule: 'image_service',
        isCacheHit: true,
      });
    }
    return cached;
  }

  if (inFlightImageFetches.has(cacheKey)) {
    return inFlightImageFetches.get(cacheKey);
  }

  const work = (async () => {
    const photos = [];
    const searchTerms = [
      [cleanName, city, state].filter(Boolean).join(' '),
      [cleanName, city].filter(Boolean).join(' '),
      cleanName,
    ].filter((t, i, arr) => t && arr.indexOf(t) === i);

    // 2. Wikipedia name/city/state search
    for (const term of searchTerms) {
      if (photos.length >= safeLimit) break;
      try {
        const searchRes = await httpGet('https://en.wikipedia.org/w/api.php', {
          params: {
            action: 'query',
            list: 'search',
            srsearch: term,
            srlimit: 2,
            format: 'json',
          },
          headers: { 'User-Agent': env.mapUserAgent },
          timeout: 6000,
        });
        const hits = searchRes.data?.query?.search || [];
        if (hits.length === 0) continue;
        await appendWikipediaPageImages(
          hits[0].title,
          cleanName || hits[0].title,
          destinationId,
          photos,
          safeLimit,
          httpGet,
        );
      } catch (_) {}
    }

    // 3. Coordinate-based Wikipedia GeoSearch fallback if < 2 photos and lat/lng given
    if (photos.length < 2 && hasCoords) {
      try {
        const geoRes = await httpGet('https://en.wikipedia.org/w/api.php', {
          params: {
            action: 'query',
            list: 'geosearch',
            gscoord: `${Number(lat)}|${Number(lng)}`,
            gsradius: 10000,
            gslimit: 3,
            format: 'json',
          },
          headers: { 'User-Agent': env.mapUserAgent },
          timeout: 6000,
        });
        const geoHits = geoRes.data?.query?.geosearch || [];
        for (const hit of geoHits) {
          if (photos.length >= safeLimit) break;
          await appendWikipediaPageImages(
            hit.title,
            cleanName || hit.title,
            destinationId,
            photos,
            safeLimit,
            httpGet,
          );
        }
      } catch (_) {}
    }

    const payload = {
      source: photos.length > 0 ? 'wikimedia_dynamic' : 'none',
      photos,
    };
    if (httpGet === axios.get) {
      trackExternalCall({
        providerKey: 'wikimedia_images',
        serviceName: 'Wikimedia Commons Media API',
        endpointCategory: 'place_images',
        sourceModule: 'image_service',
        httpStatus: 200,
        success: true,
        isCacheHit: false,
      });
    }
    setCachedImages(cacheKey, payload);
    return payload;
  })();

  inFlightImageFetches.set(cacheKey, work);
  try {
    return await work;
  } finally {
    inFlightImageFetches.delete(cacheKey);
  }
}

module.exports = {
  UPLOAD_DIR,
  listDestinationPhotos,
  addDestinationPhoto,
  updateDestinationPhoto,
  reorderDestinationPhotos,
  deleteDestinationPhoto,
  fetchDynamicLocationImages,
};
