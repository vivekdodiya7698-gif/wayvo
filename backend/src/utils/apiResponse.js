function success(res, data, message = 'OK', status = 200) {
  return res.status(status).json({
    success: true,
    message,
    data,
  });
}

function fail(res, message = 'Error', status = 400, details = null) {
  const payload = {
    success: false,
    message,
  };
  if (details !== null) {
    payload.details = details;
  }
  return res.status(status).json(payload);
}

class AppError extends Error {
  constructor(message, status = 400, details = null) {
    super(message);
    this.status = status;
    this.details = details;
  }
}

module.exports = { success, fail, AppError };
