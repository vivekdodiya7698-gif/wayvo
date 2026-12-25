const PLUS_CODE_TOKEN_RE = /^[A-Za-z0-9]{2,8}\+[A-Za-z0-9]{2,4}$/;
const INLINE_PLUS_CODE_RE = /(?:^|(?<=[\s,(·\-|]))([A-Za-z0-9]{2,8}\+[A-Za-z0-9]{2,4})(?=$|[\s,.)·\-|])/g;
const RAW_COORD_RE = /^\s*-?\d{1,3}\.\d{3,}\s*,\s*-?\d{1,3}\.\d{3,}\s*$/;

function isPlusCodeToken(token) {
  const t = String(token || '').trim();
  return t.includes('+') && PLUS_CODE_TOKEN_RE.test(t) && /\d/.test(t);
}

function isRawCoordinateString(value) {
  return RAW_COORD_RE.test(String(value || '').trim());
}

function stripPlusCodes(raw) {
  const input = String(raw || '').trim();
  if (!input) return '';

  const withoutInline = input.replace(INLINE_PLUS_CODE_RE, (match, token) =>
    isPlusCodeToken(token) ? '' : match,
  );

  const parts = withoutInline
    .split(',')
    .map((p) => p.replace(/\s{2,}/g, ' ').trim())
    .map((p) => p.replace(/^[\s\-·|,]+|[\s\-·|,]+$/g, '').trim())
    .filter((p) => p && !isPlusCodeToken(p) && !isRawCoordinateString(p));

  const seen = new Set();
  const deduped = [];
  for (const part of parts) {
    const key = part.toLowerCase();
    if (!seen.has(key)) {
      seen.add(key);
      deduped.push(part);
    }
  }
  return deduped.join(', ').trim();
}

function sanitizeLocationName(raw, fallback = 'Current Location') {
  const input = String(raw || '').trim();
  if (!input || isRawCoordinateString(input)) return fallback;

  const cleaned = stripPlusCodes(input);
  if (!cleaned || isRawCoordinateString(cleaned)) return fallback;

  const lower = cleaned.toLowerCase();
  if (lower === 'unnamed road' || lower === 'unnamed street') {
    return fallback;
  }
  return cleaned;
}

function shortLocationLabel(raw, fallback = 'Current Location') {
  const clean = sanitizeLocationName(raw, fallback);
  if (clean === fallback) return fallback;
  const first = clean.split(',')[0].trim();
  return first || fallback;
}

function sanitizeTripTitle(rawTitle, startNameHint = null, fallbackStart = 'Current Location') {
  const raw = String(rawTitle || '').trim();
  if (!raw) return 'Planned Trip';

  for (const sep of [' to ', ' → ']) {
    const idx = raw.indexOf(sep);
    if (idx >= 0) {
      const left = raw.slice(0, idx).trim();
      const right = raw.slice(idx + sep.length).trim();
      const hint = startNameHint ? shortLocationLabel(startNameHint, fallbackStart) : fallbackStart;
      const cleanLeft = sanitizeLocationName(left, hint);
      const cleanRight = sanitizeLocationName(right, 'Destination');
      return `${cleanLeft}${sep}${cleanRight}`;
    }
  }

  const cleaned = stripPlusCodes(raw);
  return cleaned || fallbackStart;
}

function formatReverseAddress(addr = {}, displayName = '', fallback = 'Current Location') {
  const area = sanitizeLocationName(
    addr.neighbourhood || addr.suburb || addr.road || '',
    '',
  );
  const city = sanitizeLocationName(
    addr.city || addr.town || addr.village || addr.county || '',
    '',
  );
  const state = sanitizeLocationName(addr.state || '', '');

  const parts = [];
  const seen = new Set();
  for (const item of [area, city, state]) {
    if (!item) continue;
    const key = item.toLowerCase();
    if (!seen.has(key)) {
      seen.add(key);
      parts.push(item);
    }
  }

  if (parts.length > 0) {
    return parts.join(', ');
  }
  return sanitizeLocationName(displayName, fallback);
}

module.exports = {
  isPlusCodeToken,
  isRawCoordinateString,
  stripPlusCodes,
  sanitizeLocationName,
  shortLocationLabel,
  sanitizeTripTitle,
  formatReverseAddress,
};
