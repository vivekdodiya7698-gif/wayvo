const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const { pool } = require('../config/database');
const { AppError } = require('../utils/apiResponse');

const DEFAULT_CATEGORIES = [
  { key: 'petrol', label: 'Petrol', summaryGroup: 'fuel', iconKey: 'local_gas_station', colorHex: '#E65100', isActive: true, sortOrder: 1 },
  { key: 'diesel', label: 'Diesel', summaryGroup: 'fuel', iconKey: 'local_gas_station', colorHex: '#D84315', isActive: true, sortOrder: 2 },
  { key: 'cng', label: 'CNG', summaryGroup: 'fuel', iconKey: 'propane_tank', colorHex: '#2E7D32', isActive: true, sortOrder: 3 },
  { key: 'ev_charging', label: 'EV Charging', summaryGroup: 'fuel', iconKey: 'ev_station', colorHex: '#0288D1', isActive: true, sortOrder: 4 },
  { key: 'food_drinks', label: 'Food & Drinks', summaryGroup: 'food', iconKey: 'restaurant', colorHex: '#F57C00', isActive: true, sortOrder: 5 },
  { key: 'hotel', label: 'Hotel / Accommodation', summaryGroup: 'hotel', iconKey: 'hotel', colorHex: '#7B1FA2', isActive: true, sortOrder: 6 },
  { key: 'toll', label: 'Toll Charges', summaryGroup: 'toll_parking', iconKey: 'toll', colorHex: '#1565C0', isActive: true, sortOrder: 7 },
  { key: 'parking', label: 'Parking', summaryGroup: 'toll_parking', iconKey: 'local_parking', colorHex: '#00838F', isActive: true, sortOrder: 8 },
  { key: 'vehicle_maintenance', label: 'Vehicle Maintenance', summaryGroup: 'other', iconKey: 'build_circle', colorHex: '#455A64', isActive: true, sortOrder: 9 },
  { key: 'shopping', label: 'Shopping', summaryGroup: 'other', iconKey: 'shopping_bag', colorHex: '#C2185B', isActive: true, sortOrder: 10 },
  { key: 'tickets', label: 'Tickets / Entry Fees', summaryGroup: 'other', iconKey: 'confirmation_number', colorHex: '#5E35B1', isActive: true, sortOrder: 11 },
  { key: 'other', label: 'Other Expenses', summaryGroup: 'other', iconKey: 'receipt_long', colorHex: '#546E7A', isActive: true, sortOrder: 12 },
];

const LEGACY_CATEGORY_META = {
  fuel: { label: 'Fuel', summaryGroup: 'fuel', colorHex: '#E65100' },
  food: { label: 'Food & Drinks', summaryGroup: 'food', colorHex: '#F57C00' },
  restaurant: { label: 'Food & Drinks', summaryGroup: 'food', colorHex: '#F57C00' },
};

const ALLOWED_PAYMENT_METHODS = ['UPI', 'Cash', 'Card', 'FASTag', 'Wallet', 'Other'];
const RECEIPTS_DIR = path.resolve(__dirname, '../../uploads/receipts');

function normalizePaymentMethod(raw) {
  const input = String(raw || 'UPI').trim().toLowerCase();
  const matched = ALLOWED_PAYMENT_METHODS.find((m) => m.toLowerCase() === input);
  return matched || 'UPI';
}

function parseSplitsJson(raw) {
  if (!raw) return [];
  if (Array.isArray(raw)) return raw;
  try {
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch (_) {
    return [];
  }
}

function sanitizeSplits(rawSplits, totalAmount, splitType) {
  if (splitType === 'none' || !Array.isArray(rawSplits) || rawSplits.length === 0) {
    return [];
  }
  const clean = rawSplits
    .map((s) => ({
      participant: String(s?.participant || '').trim().slice(0, 80),
      amountOwed: Number(Math.max(0, Number(s?.amountOwed ?? s?.amount ?? 0)).toFixed(2)),
    }))
    .filter((s) => s.participant.length > 0);

  if (clean.length === 0) return [];
  if (splitType === 'equal') {
    const perHead = Number((totalAmount / clean.length).toFixed(2));
    return clean.map((s, idx) => ({
      participant: s.participant,
      amountOwed:
        idx === clean.length - 1
          ? Number((totalAmount - perHead * (clean.length - 1)).toFixed(2))
          : perHead,
    }));
  }
  return clean;
}

function detectImageType(buffer) {
  if (buffer.length < 12) return null;
  // PNG: 89 50 4E 47
  if (buffer[0] === 0x89 && buffer[1] === 0x50 && buffer[2] === 0x4e && buffer[3] === 0x47) {
    return 'png';
  }
  // JPEG: FF D8 FF
  if (buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) {
    return 'jpg';
  }
  // WEBP: RIFF....WEBP
  if (
    buffer.subarray(0, 4).toString('ascii') === 'RIFF' &&
    buffer.subarray(8, 12).toString('ascii') === 'WEBP'
  ) {
    return 'webp';
  }
  return null;
}

async function verifyTripOwnership(tripId, userId) {
  if (!userId) {
    throw new AppError('Authentication required', 401);
  }
  const [rows] = await pool.query(
    'SELECT * FROM trips WHERE id = ? AND deleted_at IS NULL LIMIT 1',
    [Number(tripId)],
  );
  if (rows.length === 0) throw new AppError('Trip not found', 404);
  const trip = rows[0];
  if (Number(trip.user_id) !== Number(userId)) {
    throw new AppError('Access denied: you do not own this trip', 403);
  }
  return trip;
}

async function listExpenseCategories({ includeInactive = false } = {}) {
  try {
    const [rows] = await pool.query(
      `SELECT id, category_key, label, summary_group, icon_key, color_hex, is_active, sort_order
       FROM expense_categories
       ${includeInactive ? '' : 'WHERE is_active = 1'}
       ORDER BY sort_order ASC, id ASC`,
    );
    if (rows.length > 0) {
      return rows.map((r) => ({
        id: Number(r.id),
        key: r.category_key,
        label: r.label,
        summaryGroup: r.summary_group,
        iconKey: r.icon_key,
        colorHex: r.color_hex,
        isActive: Boolean(r.is_active),
        sortOrder: Number(r.sort_order),
      }));
    }
  } catch (_) {
    // Fallback if table isn't migrated yet
  }
  return DEFAULT_CATEGORIES;
}

async function upsertExpenseCategory(payload = {}) {
  const key = String(payload.key || payload.categoryKey || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9_]+/g, '_')
    .slice(0, 64);
  const label = String(payload.label || '').trim().slice(0, 80);
  if (!key || !label) {
    throw new AppError('Category key and label are required', 400);
  }
  const validGroups = ['fuel', 'food', 'hotel', 'toll_parking', 'other'];
  const summaryGroup = validGroups.includes(payload.summaryGroup) ? payload.summaryGroup : 'other';
  const iconKey = String(payload.iconKey || 'receipt_long').trim().slice(0, 40);
  const colorHex = /^#[0-9a-f]{6}$/i.test(String(payload.colorHex || ''))
    ? String(payload.colorHex)
    : '#546E7A';
  const isActive = payload.isActive === false ? 0 : 1;
  const sortOrder = Math.max(1, Math.min(999, Number(payload.sortOrder || 50)));

  if (payload.id) {
    await pool.query(
      `UPDATE expense_categories
       SET label = ?, summary_group = ?, icon_key = ?, color_hex = ?, is_active = ?, sort_order = ?
       WHERE id = ?`,
      [label, summaryGroup, iconKey, colorHex, isActive, sortOrder, Number(payload.id)],
    );
  } else {
    await pool.query(
      `INSERT INTO expense_categories (category_key, label, summary_group, icon_key, color_hex, is_active, sort_order)
       VALUES (?, ?, ?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE
         label = VALUES(label),
         summary_group = VALUES(summary_group),
         icon_key = VALUES(icon_key),
         color_hex = VALUES(color_hex),
         is_active = VALUES(is_active),
         sort_order = VALUES(sort_order)`,
      [key, label, summaryGroup, iconKey, colorHex, isActive, sortOrder],
    );
  }
  return listExpenseCategories({ includeInactive: true });
}

async function deleteExpenseCategory(categoryId) {
  const [rows] = await pool.query(
    'SELECT category_key FROM expense_categories WHERE id = ? LIMIT 1',
    [Number(categoryId)],
  );
  if (rows.length === 0) throw new AppError('Expense category not found', 404);
  if (DEFAULT_CATEGORIES.some((c) => c.key === rows[0].category_key)) {
    // Soft-disable built-in categories instead of removing FK semantics
    await pool.query('UPDATE expense_categories SET is_active = 0 WHERE id = ?', [Number(categoryId)]);
  } else {
    await pool.query('DELETE FROM expense_categories WHERE id = ?', [Number(categoryId)]);
  }
  return listExpenseCategories({ includeInactive: true });
}

async function validateAndResolveCategory(rawCat) {
  const cat = String(rawCat || 'other').trim().toLowerCase();
  const categories = await listExpenseCategories({ includeInactive: true });
  const found = categories.find((c) => c.key === cat);
  if (found) return found.key;
  if (LEGACY_CATEGORY_META[cat]) return cat;
  throw new AppError(`Invalid expense category "${cat}"`, 400);
}

function resolveCategoryMeta(catKey, categoryMap) {
  if (categoryMap[catKey]) return categoryMap[catKey];
  if (LEGACY_CATEGORY_META[catKey]) {
    return {
      key: catKey,
      ...LEGACY_CATEGORY_META[catKey],
    };
  }
  return {
    key: catKey,
    label: catKey,
    summaryGroup: 'other',
    colorHex: '#546E7A',
  };
}

function computeSummaryAndSettlement(items, categoryMap, { estimatedFuelCostInr = null } = {}) {
  let totalExpenses = 0;
  let fuelTotal = 0;
  let foodTotal = 0;
  let hotelTotal = 0;
  let tollParkingTotal = 0;
  let otherTotal = 0;
  const categoryTotals = {};

  const paidByMap = {};
  const owedByMap = {};
  let hasShared = false;

  for (const item of items) {
    const amt = Number(item.amount || 0);
    totalExpenses += amt;
    const meta = resolveCategoryMeta(item.category, categoryMap);
    categoryTotals[item.category] = Number(((categoryTotals[item.category] || 0) + amt).toFixed(2));

    switch (meta.summaryGroup) {
      case 'fuel':
        fuelTotal += amt;
        break;
      case 'food':
        foodTotal += amt;
        break;
      case 'hotel':
        hotelTotal += amt;
        break;
      case 'toll_parking':
        tollParkingTotal += amt;
        break;
      default:
        otherTotal += amt;
        break;
    }

    if (item.isShared && Array.isArray(item.splits) && item.splits.length > 0) {
      hasShared = true;
      const payer = String(item.paidBy || 'You').trim() || 'You';
      paidByMap[payer] = (paidByMap[payer] || 0) + amt;
      for (const s of item.splits) {
        const participant = String(s.participant || '').trim();
        if (!participant) continue;
        owedByMap[participant] = (owedByMap[participant] || 0) + Number(s.amountOwed || 0);
        if (paidByMap[participant] == null) paidByMap[participant] = 0;
      }
    }
  }

  const round2 = (n) => Number(n.toFixed(2));
  const categoryBreakdown = Object.entries(categoryTotals)
    .map(([key, total]) => {
      const meta = resolveCategoryMeta(key, categoryMap);
      return {
        categoryKey: key,
        label: meta.label,
        summaryGroup: meta.summaryGroup,
        colorHex: meta.colorHex || '#546E7A',
        total: round2(total),
        percentage: totalExpenses > 0 ? Number(((total / totalExpenses) * 100).toFixed(1)) : 0,
      };
    })
    .sort((a, b) => b.total - a.total);

  const balances = [];
  const transfers = [];
  if (hasShared) {
    const names = Array.from(new Set([...Object.keys(paidByMap), ...Object.keys(owedByMap)]));
    const debtors = [];
    const creditors = [];
    for (const name of names) {
      const paid = round2(paidByMap[name] || 0);
      const owed = round2(owedByMap[name] || 0);
      const net = round2(paid - owed);
      balances.push({ participant: name, paid, owed, netBalance: net });
      if (net < -0.01) debtors.push({ participant: name, amount: -net });
      if (net > 0.01) creditors.push({ participant: name, amount: net });
    }
    debtors.sort((a, b) => b.amount - a.amount);
    creditors.sort((a, b) => b.amount - a.amount);
    let di = 0;
    let ci = 0;
    while (di < debtors.length && ci < creditors.length) {
      const transferAmt = round2(Math.min(debtors[di].amount, creditors[ci].amount));
      if (transferAmt > 0.01) {
        transfers.push({
          from: debtors[di].participant,
          to: creditors[ci].participant,
          amount: transferAmt,
        });
      }
      debtors[di].amount = round2(debtors[di].amount - transferAmt);
      creditors[ci].amount = round2(creditors[ci].amount - transferAmt);
      if (debtors[di].amount <= 0.01) di += 1;
      if (creditors[ci].amount <= 0.01) ci += 1;
    }
  }

  const nonFuelActual = round2(totalExpenses - fuelTotal);
  const estFuel = estimatedFuelCostInr != null ? round2(Number(estimatedFuelCostInr)) : null;

  return {
    totalExpenses: round2(totalExpenses),
    fuelTotal: round2(fuelTotal),
    foodTotal: round2(foodTotal),
    hotelTotal: round2(hotelTotal),
    tollParkingTotal: round2(tollParkingTotal),
    otherTotal: round2(otherTotal),
    categoryTotals,
    categoryBreakdown,
    settlement: {
      hasSharedExpenses: hasShared,
      balances,
      transfers,
    },
    estimatedVsActual: {
      estimatedFuelCostInr: estFuel,
      actualFuelExpensesInr: round2(fuelTotal),
      actualOtherExpensesInr: nonFuelActual,
      actualTotalSpendingInr: round2(totalExpenses),
      fuelDifferenceInr: estFuel != null ? round2(fuelTotal - estFuel) : null,
      totalDifferenceInr: estFuel != null ? round2(totalExpenses - estFuel) : null,
    },
  };
}

function mapExpenseRow(r, categoryMap) {
  const meta = resolveCategoryMeta(r.category, categoryMap);
  const amount = Number(r.actual_amount ?? r.estimated_amount ?? 0);
  const splitType = r.split_type || 'none';
  return {
    id: Number(r.id),
    tripId: Number(r.trip_id),
    userId: Number(r.user_id),
    category: r.category,
    categoryLabel: meta.label,
    summaryGroup: meta.summaryGroup,
    title: r.title,
    amount,
    estimatedAmount: Number(r.estimated_amount || 0),
    actualAmount: amount,
    currency: r.currency || 'INR',
    paymentMethod: r.payment_method || 'UPI',
    paidBy: r.paid_by || null,
    isShared: Boolean(r.is_shared),
    splitType,
    splits: parseSplitsJson(r.splits_json),
    notes: r.notes || '',
    locationName: r.location_name || null,
    locationLat: r.location_lat != null ? Number(r.location_lat) : null,
    locationLng: r.location_lng != null ? Number(r.location_lng) : null,
    receiptUrl: r.receipt_url || null,
    spentAt: (r.spent_at || r.created_at) ? new Date(r.spent_at || r.created_at).toISOString() : null,
    createdAt: r.created_at ? new Date(r.created_at).toISOString() : null,
    updatedAt: r.updated_at ? new Date(r.updated_at).toISOString() : null,
  };
}

async function listExpenses(tripId, userId, filters = {}) {
  const trip = await verifyTripOwnership(tripId, userId);
  const cats = await listExpenseCategories({ includeInactive: true });
  const categoryMap = Object.fromEntries(cats.map((c) => [c.key, c]));

  const where = ['trip_id = ?', 'deleted_at IS NULL'];
  const params = [trip.id];
  if (filters.category && String(filters.category).trim().toLowerCase() !== 'all') {
    where.push('category = ?');
    params.push(String(filters.category).trim().toLowerCase());
  }
  if (filters.from) {
    where.push('COALESCE(spent_at, created_at) >= ?');
    params.push(new Date(filters.from));
  }
  if (filters.to) {
    where.push('COALESCE(spent_at, created_at) <= ?');
    params.push(new Date(filters.to));
  }

  const [rows] = await pool.query(
    `SELECT id, trip_id, user_id, category, title, estimated_amount, actual_amount,
            currency, payment_method, paid_by, is_shared, split_type, splits_json,
            location_name, location_lat, location_lng, notes, receipt_url,
            spent_at, created_at, updated_at
     FROM trip_expenses
     WHERE ${where.join(' AND ')}
     ORDER BY COALESCE(spent_at, created_at) DESC, id DESC`,
    params,
  );

  const items = rows.map((r) => mapExpenseRow(r, categoryMap));
  const summary = computeSummaryAndSettlement(items, categoryMap);
  const totalEstimated = items.reduce((s, e) => s + e.estimatedAmount, 0);
  const totalActual = summary.totalExpenses;

  return {
    items,
    totalEstimated,
    totalActual,
    summary,
  };
}

async function saveExpenseReceipt(tripId, userId, payload = {}) {
  const trip = await verifyTripOwnership(tripId, userId);
  const rawBase64 = String(payload.dataBase64 || '').trim();
  if (!rawBase64) {
    throw new AppError('Receipt image dataBase64 is required', 400);
  }
  const match = rawBase64.match(/^data:(image\/(png|jpeg|jpg|webp));base64,(.+)$/i);
  if (!match) {
    throw new AppError('Only PNG, JPEG, or WebP images are permitted for receipts', 400);
  }

  const buffer = Buffer.from(match[3], 'base64');
  if (!buffer || buffer.length === 0) {
    throw new AppError('Empty receipt image payload', 400);
  }
  if (buffer.length > 5 * 1024 * 1024) {
    throw new AppError('Receipt image size must be <= 5 MB', 400);
  }

  const verifiedExt = detectImageType(buffer);
  if (!verifiedExt) {
    throw new AppError('Invalid image binary signature; only PNG, JPEG, or WebP allowed', 400);
  }

  fs.mkdirSync(RECEIPTS_DIR, { recursive: true });
  const randomId = crypto.randomBytes(12).toString('hex');
  const filename = `rcpt_t${trip.id}_${randomId}.${verifiedExt}`;
  fs.writeFileSync(path.join(RECEIPTS_DIR, filename), buffer);

  return {
    url: `/uploads/receipts/${filename}`,
    filename,
    sizeBytes: buffer.length,
  };
}

async function addExpense(tripId, userId, payload = {}) {
  const trip = await verifyTripOwnership(tripId, userId);
  const effectiveUserId = Number(userId || trip.user_id);
  const category = await validateAndResolveCategory(payload.category);

  const title = String(payload.title || '').trim();
  if (!title) {
    throw new AppError('Expense title is required', 400);
  }

  const amountVal = Number(payload.amount ?? payload.actualAmount ?? 0);
  if (!Number.isFinite(amountVal) || amountVal < 0) {
    throw new AppError('Expense amount must be a valid non-negative number', 400);
  }
  const estimated = Math.max(0, Number(payload.estimatedAmount || 0));
  const actual = Number(amountVal.toFixed(2));
  const currency = String(payload.currency || 'INR').trim().toUpperCase().slice(0, 3) || 'INR';
  const paymentMethod = normalizePaymentMethod(payload.paymentMethod);

  let receiptUrl = payload.receiptUrl ? String(payload.receiptUrl).trim().slice(0, 500) : null;
  if (!receiptUrl && payload.receiptBase64) {
    const uploaded = await saveExpenseReceipt(trip.id, effectiveUserId, {
      dataBase64: payload.receiptBase64,
      filename: payload.receiptFilename,
    });
    receiptUrl = uploaded.url;
  }

  const isShared = Boolean(payload.isShared);
  const splitType = isShared && ['equal', 'custom'].includes(payload.splitType)
    ? payload.splitType
    : 'none';
  const splits = sanitizeSplits(payload.splits, actual, splitType);
  const paidBy = payload.paidBy ? String(payload.paidBy).trim().slice(0, 120) : null;
  const spentAt = payload.spentAt ? new Date(payload.spentAt) : new Date();
  if (Number.isNaN(spentAt.getTime())) {
    throw new AppError('Invalid expense date/time', 400);
  }

  const locationName = payload.locationName ? String(payload.locationName).trim().slice(0, 200) : null;
  const locationLat = payload.locationLat != null ? Number(payload.locationLat) : null;
  const locationLng = payload.locationLng != null ? Number(payload.locationLng) : null;

  const [res] = await pool.query(
    `INSERT INTO trip_expenses
      (trip_id, user_id, category, title, estimated_amount, actual_amount,
       currency, payment_method, paid_by, is_shared, split_type, splits_json,
       location_name, location_lat, location_lng, notes, receipt_url, spent_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      trip.id,
      effectiveUserId,
      category,
      title.slice(0, 160),
      estimated,
      actual,
      currency,
      paymentMethod,
      paidBy,
      isShared ? 1 : 0,
      splitType,
      splits.length > 0 ? JSON.stringify(splits) : null,
      locationName,
      locationLat,
      locationLng,
      payload.notes ? String(payload.notes).trim().slice(0, 300) : null,
      receiptUrl,
      spentAt,
    ],
  );

  const [createdRows] = await pool.query(
    `SELECT * FROM trip_expenses WHERE id = ? LIMIT 1`,
    [res.insertId],
  );
  const cats = await listExpenseCategories({ includeInactive: true });
  const categoryMap = Object.fromEntries(cats.map((c) => [c.key, c]));
  const item = mapExpenseRow(createdRows[0], categoryMap);
  const full = await listExpenses(trip.id, effectiveUserId);

  return {
    ...item,
    summary: full.summary,
  };
}

async function updateExpense(tripId, expenseId, userId, payload = {}) {
  const trip = await verifyTripOwnership(tripId, userId);
  const [existingRows] = await pool.query(
    'SELECT * FROM trip_expenses WHERE id = ? AND trip_id = ? AND deleted_at IS NULL LIMIT 1',
    [Number(expenseId), trip.id],
  );
  if (existingRows.length === 0) {
    throw new AppError('Expense not found', 404);
  }
  const existing = existingRows[0];

  const category = payload.category != null
    ? await validateAndResolveCategory(payload.category)
    : existing.category;
  const title = payload.title != null ? String(payload.title).trim() : existing.title;
  if (!title) throw new AppError('Expense title cannot be empty', 400);

  const amountInput = payload.amount ?? payload.actualAmount;
  const actual = amountInput != null
    ? Number(Math.max(0, Number(amountInput)).toFixed(2))
    : Number(existing.actual_amount);
  const estimated = payload.estimatedAmount != null
    ? Math.max(0, Number(payload.estimatedAmount))
    : Number(existing.estimated_amount || 0);
  const paymentMethod = payload.paymentMethod != null
    ? normalizePaymentMethod(payload.paymentMethod)
    : (existing.payment_method || 'UPI');
  const paidBy = payload.paidBy !== undefined
    ? (payload.paidBy ? String(payload.paidBy).trim().slice(0, 120) : null)
    : existing.paid_by;
  const isShared = payload.isShared !== undefined
    ? Boolean(payload.isShared)
    : Boolean(existing.is_shared);
  const splitType = isShared
    ? (['equal', 'custom'].includes(payload.splitType || existing.split_type)
        ? (payload.splitType || existing.split_type)
        : 'equal')
    : 'none';
  const splits = payload.splits !== undefined
    ? sanitizeSplits(payload.splits, actual, splitType)
    : sanitizeSplits(parseSplitsJson(existing.splits_json), actual, splitType);
  const spentAt = payload.spentAt != null ? new Date(payload.spentAt) : new Date(existing.spent_at || existing.created_at);
  if (Number.isNaN(spentAt.getTime())) {
    throw new AppError('Invalid expense date/time', 400);
  }
  const locationName = payload.locationName !== undefined
    ? (payload.locationName ? String(payload.locationName).trim().slice(0, 200) : null)
    : existing.location_name;
  const locationLat = payload.locationLat !== undefined
    ? (payload.locationLat != null ? Number(payload.locationLat) : null)
    : existing.location_lat;
  const locationLng = payload.locationLng !== undefined
    ? (payload.locationLng != null ? Number(payload.locationLng) : null)
    : existing.location_lng;
  const notes = payload.notes !== undefined
    ? (payload.notes ? String(payload.notes).trim().slice(0, 300) : null)
    : existing.notes;
  let receiptUrl = payload.receiptUrl !== undefined
    ? (payload.receiptUrl ? String(payload.receiptUrl).trim().slice(0, 500) : null)
    : existing.receipt_url;
  if (payload.receiptBase64) {
    const uploaded = await saveExpenseReceipt(trip.id, userId, {
      dataBase64: payload.receiptBase64,
      filename: payload.receiptFilename,
    });
    receiptUrl = uploaded.url;
  }

  await pool.query(
    `UPDATE trip_expenses
     SET category = ?, title = ?, estimated_amount = ?, actual_amount = ?,
         payment_method = ?, paid_by = ?, is_shared = ?, split_type = ?, splits_json = ?,
         location_name = ?, location_lat = ?, location_lng = ?, notes = ?, receipt_url = ?,
         spent_at = ?
     WHERE id = ? AND trip_id = ?`,
    [
      category,
      title.slice(0, 160),
      estimated,
      actual,
      paymentMethod,
      paidBy,
      isShared ? 1 : 0,
      splitType,
      splits.length > 0 ? JSON.stringify(splits) : null,
      locationName,
      locationLat,
      locationLng,
      notes,
      receiptUrl,
      spentAt,
      Number(expenseId),
      trip.id,
    ],
  );

  const [updatedRows] = await pool.query('SELECT * FROM trip_expenses WHERE id = ? LIMIT 1', [Number(expenseId)]);
  const cats = await listExpenseCategories({ includeInactive: true });
  const categoryMap = Object.fromEntries(cats.map((c) => [c.key, c]));
  const item = mapExpenseRow(updatedRows[0], categoryMap);
  const full = await listExpenses(trip.id, userId);

  return {
    ...item,
    summary: full.summary,
  };
}

async function deleteExpense(tripId, expenseId, userId) {
  const trip = await verifyTripOwnership(tripId, userId);
  const [res] = await pool.query(
    'UPDATE trip_expenses SET deleted_at = NOW() WHERE id = ? AND trip_id = ? AND deleted_at IS NULL',
    [Number(expenseId), trip.id],
  );
  if (res.affectedRows === 0) {
    throw new AppError('Expense not found', 404);
  }
  const full = await listExpenses(trip.id, userId);
  return {
    deleted: true,
    expenseId: Number(expenseId),
    summary: full.summary,
  };
}

async function getTripSummary(tripId, userId) {
  const trip = await verifyTripOwnership(tripId, userId);
  const [stops] = await pool.query(
    `SELECT ts.seq, ts.day_no, ts.custom_name, ts.custom_lat, ts.custom_lng, ts.status,
            ts.distance_from_prev_km, d.name AS destination_name, c.name AS city_name
     FROM trip_stops ts
     LEFT JOIN destinations d ON d.id = ts.destination_id
     LEFT JOIN cities c ON c.id = d.city_id
     WHERE ts.trip_id = ?
     ORDER BY ts.seq ASC`,
    [trip.id],
  );
  const [itinerary] = await pool.query(
    'SELECT * FROM trip_itineraries WHERE trip_id = ? ORDER BY day_no ASC',
    [trip.id],
  );
  const expenses = await listExpenses(tripId, userId);

  return {
    trip: {
      id: Number(trip.id),
      title: trip.title,
      startName: trip.start_name,
      status: trip.status,
      plannedDistanceKm: Number(trip.planned_distance_km || 0),
      actualDistanceKm: Number(trip.actual_distance_km || 0),
      estimatedDurationMin: Number(trip.estimated_duration_min || 0),
      startDate: trip.start_date,
      returnDate: trip.return_date,
      travellersCount: Number(trip.travellers_count || 1),
      travelMode: trip.travel_mode || 'car',
    },
    stops: stops.map((s) => ({
      order: s.seq,
      dayNo: s.day_no || 1,
      name: s.destination_name || s.custom_name,
      city: s.city_name || '',
      status: s.status,
      legDistanceKm: Number(s.distance_from_prev_km || 0),
    })),
    itineraryDays: itinerary.map((d) => ({
      dayNo: d.day_no,
      title: d.title,
      fromName: d.from_name,
      toName: d.to_name,
      distanceKm: Number(d.distance_km || 0),
      estimatedDurationMin: Number(d.estimated_duration_min || 0),
      overnightStopName: d.overnight_stop_name,
    })),
    expenses,
    generatedAt: new Date().toISOString(),
  };
}

module.exports = {
  listExpenseCategories,
  upsertExpenseCategory,
  deleteExpenseCategory,
  listExpenses,
  addExpense,
  updateExpense,
  deleteExpense,
  saveExpenseReceipt,
  getTripSummary,
};
