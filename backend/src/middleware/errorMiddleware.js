const { AppError, fail } = require('../utils/apiResponse');

function notFoundHandler(req, res) {
  return fail(res, `Route not found: ${req.method} ${req.originalUrl}`, 404);
}

// eslint-disable-next-line no-unused-vars
function errorHandler(err, req, res, next) {
  if (err instanceof AppError) {
    return fail(res, err.message, err.status, err.details);
  }
  if (err && err.code === 'ER_DUP_ENTRY') {
    return fail(res, 'A record with these details already exists', 409);
  }
  console.error('[ErrorHandler]', err);
  return fail(res, err?.message || 'Internal server error', err?.status || 500);
}

module.exports = { notFoundHandler, errorHandler };
