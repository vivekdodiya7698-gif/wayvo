const { pool, withTransaction } = require('../config/database');
const { AppError } = require('../utils/apiResponse');

const WEEKDAY_NAMES = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

function getLocalClock(timezone = 'Asia/Kolkata', nowDate = new Date()) {
  try {
    const parts = new Intl.DateTimeFormat('en-US', {
      timeZone: timezone || 'Asia/Kolkata',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
      weekday: 'long',
      hour: '2-digit',
      minute: '2-digit',
      hour12: false,
    }).formatToParts(nowDate);

    const get = (type) => parts.find((p) => p.type === type)?.value || '';
    const weekdayName = get('weekday');
    const dayIndex = WEEKDAY_NAMES.findIndex(
      (d) => d.toLowerCase() === weekdayName.toLowerCase(),
    );
    const hour = Number(get('hour')) % 24;
    const minute = Number(get('minute'));
    const dateIso = `${get('year')}-${get('month')}-${get('day')}`;
    return {
      dateIso,
      weekdayName,
      dayOfWeek: dayIndex >= 0 ? dayIndex : nowDate.getDay(),
      minutesSinceMidnight: hour * 60 + minute,
    };
  } catch (_) {
    return {
      dateIso: nowDate.toISOString().slice(0, 10),
      weekdayName: WEEKDAY_NAMES[nowDate.getDay()],
      dayOfWeek: nowDate.getDay(),
      minutesSinceMidnight: nowDate.getHours() * 60 + nowDate.getMinutes(),
    };
  }
}

function parseTimeToMinutes(timeStr) {
  if (!timeStr) return null;
  const parts = String(timeStr).trim().split(':');
  const h = Number(parts[0]);
  const m = Number(parts[1] || 0);
  if (!Number.isFinite(h) || !Number.isFinite(m)) return null;
  return h * 60 + m;
}

function formatTime12h(timeStr) {
  const mins = parseTimeToMinutes(timeStr);
  if (mins == null) return '';
  const h24 = Math.floor(mins / 60) % 24;
  const m = mins % 60;
  const period = h24 >= 12 ? 'PM' : 'AM';
  const h12 = h24 % 12 === 0 ? 12 : h24 % 12;
  return `${h12}:${String(m).padStart(2, '0')} ${period}`;
}

/**
 * Evaluates accurate schedule status (Open Now, Opening Soon, Closed Now, or
 * Timing information not available) in the destination's local timezone or for
 * any selected trip date (`targetDateIso` e.g. '2026-12-25').
 */
function evaluateScheduleStatus(schedule, slots = [], targetDateIso = null, nowDate = new Date()) {
  if (!schedule && (!slots || slots.length === 0)) {
    return {
      status: 'unavailable',
      label: 'Timing information not available',
      todayTimings: 'Timing information not available',
      isClosedForDate: false,
      warningMessage: null,
      timezone: 'Asia/Kolkata',
    };
  }

  const tz = schedule?.timezone || 'Asia/Kolkata';
  const localNow = getLocalClock(tz, nowDate);
  const checkDateIso = targetDateIso || localNow.dateIso;
  const isCheckingToday = checkDateIso === localNow.dateIso;

  let checkDayOfWeek = localNow.dayOfWeek;
  let checkWeekdayName = localNow.weekdayName;
  if (targetDateIso) {
    const parsed = new Date(`${targetDateIso}T12:00:00Z`);
    if (!Number.isNaN(parsed.getTime())) {
      checkDayOfWeek = parsed.getUTCDay();
      checkWeekdayName = WEEKDAY_NAMES[checkDayOfWeek];
    }
  }

  if (schedule?.is_temporarily_closed) {
    const reason = schedule.temporary_closure_reason
      ? ` (${schedule.temporary_closure_reason})`
      : '';
    return {
      status: 'closed_now',
      label: 'Temporarily Closed',
      todayTimings: `Temporarily Closed${reason}`,
      isClosedForDate: true,
      warningMessage: `Alert: This destination is temporarily closed${reason}.`,
      timezone: tz,
    };
  }

  // 1. Check special date holiday overrides first
  const specialSlots = slots.filter(
    (s) => s.special_date && String(s.special_date).slice(0, 10) === checkDateIso,
  );
  const daySlots =
    specialSlots.length > 0
      ? specialSlots
      : slots.filter(
          (s) => s.special_date == null && Number(s.day_of_week) === checkDayOfWeek,
        );

  const weeklyClosed = String(schedule?.weekly_closed_day || '')
    .split(',')
    .map((x) => x.trim().toLowerCase())
    .filter(Boolean);

  if (
    weeklyClosed.includes(checkWeekdayName.toLowerCase()) ||
    (daySlots.length > 0 && daySlots.every((s) => s.is_closed))
  ) {
    return {
      status: 'closed_now',
      label: `Closed on ${checkWeekdayName}`,
      todayTimings: `Closed (${checkWeekdayName} Holiday / Maintenance)`,
      isClosedForDate: true,
      warningMessage: `Warning: This destination is closed on ${checkWeekdayName} (${checkDateIso}).`,
      timezone: tz,
    };
  }

  const openSlots = daySlots.filter((s) => !s.is_closed && s.open_time && s.close_time);
  if (openSlots.length === 0) {
    return {
      status: 'unavailable',
      label: 'Timing information not available',
      todayTimings: 'Timing information not available',
      isClosedForDate: false,
      warningMessage: null,
      timezone: tz,
    };
  }

  const timingStr = openSlots
    .map((s) => {
      const span = `${formatTime12h(s.open_time)} – ${formatTime12h(s.close_time)}`;
      return s.slot_label ? `${s.slot_label}: ${span}` : span;
    })
    .join(' | ');

  if (!isCheckingToday) {
    return {
      status: 'open_scheduled',
      label: `Scheduled Open (${checkWeekdayName})`,
      todayTimings: timingStr,
      isClosedForDate: false,
      warningMessage: null,
      timezone: tz,
    };
  }

  const nowMins = localNow.minutesSinceMidnight;
  for (const s of openSlots) {
    const o = parseTimeToMinutes(s.open_time);
    const c = parseTimeToMinutes(s.close_time);
    if (o != null && c != null && nowMins >= o && nowMins <= c) {
      return {
        status: 'open_now',
        label: 'Open Now',
        todayTimings: timingStr,
        isClosedForDate: false,
        warningMessage: null,
        timezone: tz,
      };
    }
  }

  // Check if opening within next 60 minutes
  for (const s of openSlots) {
    const o = parseTimeToMinutes(s.open_time);
    if (o != null && o > nowMins && o - nowMins <= 60) {
      return {
        status: 'opening_soon',
        label: `Opening Soon (${formatTime12h(s.open_time)})`,
        todayTimings: timingStr,
        isClosedForDate: false,
        warningMessage: null,
        timezone: tz,
      };
    }
  }

  return {
    status: 'closed_now',
    label: 'Closed Now',
    todayTimings: timingStr,
    isClosedForDate: false,
    warningMessage: null,
    timezone: tz,
  };
}

function mapSpecialInfoRow(r) {
  if (!r) return null;
  return {
    id: Number(r.id),
    destinationId: Number(r.destination_id),
    languageCode: r.language_code,
    aboutPlace: r.about_place || null,
    whySpecial: r.why_special || null,
    historyBackground: r.history_background || null,
    historicalImportance: r.historical_importance || null,
    culturalReligiousImportance: r.cultural_religious_importance || null,
    famousAttractions: r.famous_attractions || null,
    interestingFacts: r.interesting_facts || null,
    architectureUniqueFeatures: r.architecture_unique_features || null,
    bestTimeToVisit: r.best_time_to_visit || null,
    travelTips: r.travel_tips || null,
    factSource: r.fact_source || 'verified_curated',
    isPublished: Boolean(r.is_published),
    lastVerifiedAt: r.last_verified_at || null,
  };
}

async function getDestinationSpecialInfo(destinationId, { includeUnpublished = false } = {}) {
  const where = ['destination_id = ?'];
  if (!includeUnpublished) where.push('is_published = 1');
  const [rows] = await pool.query(
    `SELECT * FROM destination_special_info WHERE ${where.join(' AND ')}`,
    [Number(destinationId)],
  );
  const byLang = {};
  for (const r of rows) {
    byLang[r.language_code] = mapSpecialInfoRow(r);
  }
  return byLang;
}

async function getDestinationScheduleBundle(destinationId, targetDateIso = null) {
  const id = Number(destinationId);
  const [schedRows] = await pool.query(
    'SELECT * FROM destination_schedules WHERE destination_id = ? LIMIT 1',
    [id],
  );
  const [slots] = await pool.query(
    `SELECT * FROM destination_schedule_slots
     WHERE destination_id = ?
     ORDER BY (special_date IS NULL) ASC, special_date ASC, day_of_week ASC, open_time ASC`,
    [id],
  );
  const schedule = schedRows[0] || null;
  const computed = evaluateScheduleStatus(schedule, slots, targetDateIso);

  return {
    timezone: schedule?.timezone || 'Asia/Kolkata',
    weeklyClosedDay: schedule?.weekly_closed_day || null,
    lunchBreakInfo: schedule?.lunch_break_info || null,
    lastEntryTime: schedule?.last_entry_time || null,
    entryFeeVerified: schedule?.entry_fee_verified || null,
    requiredBookingInfo: schedule?.required_booking_info || null,
    festivalSpecialTimings: schedule?.festival_special_timings || null,
    isTemporarilyClosed: Boolean(schedule?.is_temporarily_closed),
    temporaryClosureReason: schedule?.temporary_closure_reason || null,
    verificationSource: schedule?.verification_source || null,
    isVerified: Boolean(schedule?.is_verified),
    lastVerifiedAt: schedule?.last_verified_at || null,
    currentStatus: computed,
    slots: slots.map((s) => ({
      id: Number(s.id),
      dayOfWeek: s.day_of_week != null ? Number(s.day_of_week) : null,
      dayName: s.day_of_week != null ? WEEKDAY_NAMES[Number(s.day_of_week)] : null,
      specialDate: s.special_date ? String(s.special_date).slice(0, 10) : null,
      slotLabel: s.slot_label || null,
      openTime: s.open_time ? String(s.open_time).slice(0, 5) : null,
      closeTime: s.close_time ? String(s.close_time).slice(0, 5) : null,
      isClosed: Boolean(s.is_closed),
      notes: s.notes || null,
    })),
  };
}

async function upsertSpecialInfo(adminId, destinationId, payload = {}) {
  const destId = Number(destinationId);
  const lang = payload.languageCode === 'gu' ? 'gu' : 'en';
  const [exists] = await pool.query('SELECT id FROM destinations WHERE id = ? LIMIT 1', [destId]);
  if (exists.length === 0) throw new AppError('Destination not found', 404);

  const factSource = payload.factSource === 'ai_suggested' ? 'ai_suggested' : 'verified_curated';
  await pool.query(
    `INSERT INTO destination_special_info
      (destination_id, language_code, about_place, why_special, history_background,
       historical_importance, cultural_religious_importance, famous_attractions,
       interesting_facts, architecture_unique_features, best_time_to_visit, travel_tips,
       fact_source, is_published, verified_by_admin_id, last_verified_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW())
     ON DUPLICATE KEY UPDATE
       about_place = VALUES(about_place),
       why_special = VALUES(why_special),
       history_background = VALUES(history_background),
       historical_importance = VALUES(historical_importance),
       cultural_religious_importance = VALUES(cultural_religious_importance),
       famous_attractions = VALUES(famous_attractions),
       interesting_facts = VALUES(interesting_facts),
       architecture_unique_features = VALUES(architecture_unique_features),
       best_time_to_visit = VALUES(best_time_to_visit),
       travel_tips = VALUES(travel_tips),
       fact_source = VALUES(fact_source),
       is_published = VALUES(is_published),
       verified_by_admin_id = VALUES(verified_by_admin_id),
       last_verified_at = NOW()`,
    [
      destId,
      lang,
      payload.aboutPlace || null,
      payload.whySpecial || null,
      payload.historyBackground || null,
      payload.historicalImportance || null,
      payload.culturalReligiousImportance || null,
      payload.famousAttractions || null,
      payload.interestingFacts || null,
      payload.architectureUniqueFeatures || null,
      payload.bestTimeToVisit || null,
      payload.travelTips || null,
      factSource,
      payload.isPublished === false ? 0 : 1,
      adminId ? Number(adminId) : null,
    ],
  );
  return getDestinationSpecialInfo(destId, { includeUnpublished: true });
}

async function upsertScheduleBundle(adminId, destinationId, payload = {}) {
  const destId = Number(destinationId);
  const [exists] = await pool.query('SELECT id FROM destinations WHERE id = ? LIMIT 1', [destId]);
  if (exists.length === 0) throw new AppError('Destination not found', 404);

  return withTransaction(async (conn) => {
    await conn.query(
      `INSERT INTO destination_schedules
        (destination_id, timezone, weekly_closed_day, lunch_break_info, last_entry_time,
         entry_fee_verified, required_booking_info, festival_special_timings,
         is_temporarily_closed, temporary_closure_reason, verification_source,
         is_verified, last_verified_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, COALESCE(?, CURDATE()))
       ON DUPLICATE KEY UPDATE
         timezone = VALUES(timezone),
         weekly_closed_day = VALUES(weekly_closed_day),
         lunch_break_info = VALUES(lunch_break_info),
         last_entry_time = VALUES(last_entry_time),
         entry_fee_verified = VALUES(entry_fee_verified),
         required_booking_info = VALUES(required_booking_info),
         festival_special_timings = VALUES(festival_special_timings),
         is_temporarily_closed = VALUES(is_temporarily_closed),
         temporary_closure_reason = VALUES(temporary_closure_reason),
         verification_source = VALUES(verification_source),
         is_verified = VALUES(is_verified),
         last_verified_at = VALUES(last_verified_at)`,
      [
        destId,
        payload.timezone || 'Asia/Kolkata',
        payload.weeklyClosedDay || null,
        payload.lunchBreakInfo || null,
        payload.lastEntryTime || null,
        payload.entryFeeVerified || null,
        payload.requiredBookingInfo || null,
        payload.festivalSpecialTimings || null,
        payload.isTemporarilyClosed ? 1 : 0,
        payload.temporaryClosureReason || null,
        payload.verificationSource || null,
        payload.isVerified ? 1 : 0,
        payload.lastVerifiedAt || null,
      ],
    );

    if (Array.isArray(payload.slots)) {
      await conn.query('DELETE FROM destination_schedule_slots WHERE destination_id = ?', [
        destId,
      ]);
      for (const s of payload.slots) {
        await conn.query(
          `INSERT INTO destination_schedule_slots
            (destination_id, day_of_week, special_date, slot_label, open_time, close_time, is_closed, notes)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            destId,
            s.specialDate ? null : (s.dayOfWeek != null ? Number(s.dayOfWeek) : null),
            s.specialDate || null,
            s.slotLabel || null,
            s.isClosed ? null : (s.openTime || null),
            s.isClosed ? null : (s.closeTime || null),
            s.isClosed ? 1 : 0,
            s.notes || null,
          ],
        );
      }
    }
    return getDestinationScheduleBundle(destId);
  });
}

module.exports = {
  WEEKDAY_NAMES,
  evaluateScheduleStatus,
  getDestinationSpecialInfo,
  getDestinationScheduleBundle,
  upsertSpecialInfo,
  upsertScheduleBundle,
};
