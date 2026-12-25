const PLUS_CODE_TOKEN_RE = /^[A-Za-z0-9]{2,8}\+[A-Za-z0-9]{2,4}$/;
const INLINE_PLUS_CODE_RE = /(?:^|(?<=[\s,(·\-|]))([A-Za-z0-9]{2,8}\+[A-Za-z0-9]{2,4})(?=$|[\s,.)·\-|])/g;
const RAW_COORD_RE = /^\s*-?\d{1,3}\.\d{3,}\s*,\s*-?\d{1,3}\.\d{3,}\s*$/;

function isPlusCodeToken(token: string): boolean {
  const t = token.trim();
  return t.includes('+') && PLUS_CODE_TOKEN_RE.test(t) && /\d/.test(t);
}

export function sanitizeLocationName(raw: string | null | undefined, fallback = 'Current Location'): string {
  const input = String(raw || '').trim();
  if (!input || RAW_COORD_RE.test(input)) return fallback;

  const withoutInline = input.replace(INLINE_PLUS_CODE_RE, (match, token: string) =>
    isPlusCodeToken(token) ? '' : match,
  );
  const parts = withoutInline
    .split(',')
    .map((p) => p.replace(/\s{2,}/g, ' ').replace(/^[\s\-·|,]+|[\s\-·|,]+$/g, '').trim())
    .filter((p) => p && !isPlusCodeToken(p) && !RAW_COORD_RE.test(p));

  const seen = new Set<string>();
  const deduped: string[] = [];
  for (const part of parts) {
    const key = part.toLowerCase();
    if (!seen.has(key)) {
      seen.add(key);
      deduped.push(part);
    }
  }
  return deduped.join(', ') || fallback;
}

export function sanitizeTripTitle(rawTitle: string | null | undefined, startHint?: string | null): string {
  const raw = String(rawTitle || '').trim();
  if (!raw) return 'Planned Trip';

  for (const sep of [' to ', ' → ']) {
    const idx = raw.indexOf(sep);
    if (idx >= 0) {
      const left = raw.slice(0, idx).trim();
      const right = raw.slice(idx + sep.length).trim();
      const cleanHint = startHint ? sanitizeLocationName(startHint, 'Current Location').split(',')[0].trim() : 'Current Location';
      const cleanLeft = sanitizeLocationName(left, cleanHint);
      const cleanRight = sanitizeLocationName(right, 'Destination');
      return `${cleanLeft}${sep}${cleanRight}`;
    }
  }
  return sanitizeLocationName(raw, 'Planned Trip');
}
