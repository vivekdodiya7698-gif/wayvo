const { AppError } = require('../utils/apiResponse');

const ALLOWED_DESTINATION_IDS = [1, 3, 4, 5, 15, 16, 17, 18, 19];
const ALLOWED_DESTINATION_SQL_IN = ALLOWED_DESTINATION_IDS.join(', ');

// Order matters: check more specific names (e.g. "bet dwarka") BEFORE shorter ones (e.g. "dwarka").
const ALLOWED_NAME_MATCHERS = [
  { id: 16, aliases: ['bet dwarka', 'beyt dwarka', 'bet dwarka island', 'shankhodhar'] },
  { id: 17, aliases: ['nageshwar mahadev temple', 'nageshwar jyotirlinga', 'nageshwar mahadev', 'nageshwar', 'nagnath'] },
  { id: 18, aliases: ['shivrajpur beach', 'shivrajpur'] },
  { id: 19, aliases: ['rukmini devi temple', 'rukmini devi mandir', 'rukmini mandir', 'rukmini temple'] },
  { id: 1, aliases: ['statue of unity'] },
  { id: 3, aliases: ['somnath temple', 'somnath'] },
  { id: 4, aliases: ['dwarkadhish temple', 'jagat mandir', 'dwarka'] },
  { id: 5, aliases: ['gir national park', 'sasan gir', 'gir'] },
  { id: 15, aliases: ['taj mahal'] },
];

const APPROVED_LIST_LABEL =
  'Statue of Unity, Somnath Temple, Dwarkadhish Temple, Gir National Park, Taj Mahal, Bet Dwarka, Nageshwar Mahadev Temple, Shivrajpur Beach, Rukmini Mandir';

function isAllowedDestinationId(id) {
  const num = Number(id);
  return Number.isInteger(num) && ALLOWED_DESTINATION_IDS.includes(num);
}

async function resolvePermittedStopDestination(connOrPool, stop = {}) {
  const rawId = stop.destinationId ?? stop.destination_id;
  if (rawId != null && rawId !== '') {
    const num = Number(rawId);
    if (!Number.isInteger(num) || num <= 0) {
      throw new AppError('Valid destination ID is required.', 400);
    }
    const [rows] = await connOrPool.query(
      'SELECT id FROM destinations WHERE id = ? AND is_active = TRUE AND deleted_at IS NULL LIMIT 1',
      [num],
    );
    if (rows.length === 0) {
      throw new AppError('Approved published destination not found', 404);
    }
    return rows[0].id;
  }

  const normalizedName = String(stop.name || '').trim().toLowerCase();
  if (normalizedName) {
    // Try exact match in live MySQL first
    const [exactRows] = await connOrPool.query(
      'SELECT id FROM destinations WHERE LOWER(name) = ? AND is_active = TRUE AND deleted_at IS NULL LIMIT 1',
      [normalizedName],
    );
    if (exactRows.length > 0) return exactRows[0].id;

    // Try specific alias matchers (longest/most specific first)
    const matched = ALLOWED_NAME_MATCHERS.find(({ aliases }) =>
      aliases.some((alias) => normalizedName === alias || normalizedName.includes(alias)),
    );
    if (matched) return matched.id;

    // Fallback LIKE match against active MySQL destinations
    const [likeRows] = await connOrPool.query(
      'SELECT id FROM destinations WHERE name LIKE ? AND is_active = TRUE AND deleted_at IS NULL LIMIT 1',
      [`%${String(stop.name).trim()}%`],
    );
    if (likeRows.length > 0) return likeRows[0].id;
  }

  throw new AppError('Published destination not found.', 404);
}

module.exports = {
  ALLOWED_DESTINATION_IDS,
  ALLOWED_DESTINATION_SQL_IN,
  isAllowedDestinationId,
  resolvePermittedStopDestination,
};
