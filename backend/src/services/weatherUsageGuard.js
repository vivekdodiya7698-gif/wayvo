const env = require('../config/environment');
const { pool } = require('../config/database');

function getUtcDateKey(date = new Date()) {
  return date.toISOString().slice(0, 10);
}

function getNextUtcResetIso(date = new Date()) {
  const next = new Date(
    Date.UTC(
      date.getUTCFullYear(),
      date.getUTCMonth(),
      date.getUTCDate() + 1,
      0,
      0,
      0,
    ),
  );
  return next.toISOString();
}

/**
 * Concurrency-safe UTC daily OpenWeatherMap API quota guard.
 * Uses an async mutex queue + atomic SQL conditional increment so
 * simultaneous requests can never bypass the configured daily limit.
 */
class WeatherUsageGuard {
  constructor({
    dailyLimit = env.openWeatherDailyLimit,
    useDatabase = true,
    clock = () => new Date(),
  } = {}) {
    this.dailyLimit = Math.max(1, Number(dailyLimit || 1000));
    this.useDatabase = useDatabase;
    this.clock = clock;

    this._memDate = getUtcDateKey(this.clock());
    this._memCount = 0;
    this._mutex = Promise.resolve();
  }

  setDailyLimit(limit) {
    this.dailyLimit = Math.max(1, Number(limit || 1000));
  }

  _rollMemoryIfNeeded(utcDate) {
    if (this._memDate !== utcDate) {
      this._memDate = utcDate;
      this._memCount = 0;
    }
  }

  _enqueue(fn) {
    const next = this._mutex.then(fn, fn);
    this._mutex = next.catch(() => {});
    return next;
  }

  async _syncFromDb(utcDate) {
    await pool.query(
      'INSERT IGNORE INTO weather_api_usage (usage_date, calls_count, daily_limit) VALUES (?, 0, ?)',
      [utcDate, this.dailyLimit],
    );
    const [rows] = await pool.query(
      'SELECT calls_count FROM weather_api_usage WHERE usage_date = ? LIMIT 1',
      [utcDate],
    );
    return Number(rows[0]?.calls_count || 0);
  }

  async getUsageStatus() {
    return this._enqueue(async () => {
      const now = this.clock();
      const utcDate = getUtcDateKey(now);
      this._rollMemoryIfNeeded(utcDate);

      let callsUsed = this._memCount;
      if (this.useDatabase) {
        try {
          callsUsed = await this._syncFromDb(utcDate);
          this._memCount = callsUsed;
        } catch (_) {
          // Fall back to synchronized in-memory counter if DB is unavailable.
        }
      }

      const remaining = Math.max(0, this.dailyLimit - callsUsed);
      return {
        utcDate,
        callsUsed,
        dailyLimit: this.dailyLimit,
        remaining,
        limitReached: callsUsed >= this.dailyLimit,
        resetAtUtc: getNextUtcResetIso(now),
      };
    });
  }

  async tryConsumeQuota() {
    return this._enqueue(async () => {
      const now = this.clock();
      const utcDate = getUtcDateKey(now);
      this._rollMemoryIfNeeded(utcDate);

      if (this.useDatabase) {
        try {
          await pool.query(
            'INSERT IGNORE INTO weather_api_usage (usage_date, calls_count, daily_limit) VALUES (?, 0, ?)',
            [utcDate, this.dailyLimit],
          );
          const [res] = await pool.query(
            `UPDATE weather_api_usage
             SET calls_count = calls_count + 1,
                 daily_limit = ?,
                 last_call_at = NOW()
             WHERE usage_date = ? AND calls_count < ?`,
            [this.dailyLimit, utcDate, this.dailyLimit],
          );
          const [rows] = await pool.query(
            'SELECT calls_count FROM weather_api_usage WHERE usage_date = ? LIMIT 1',
            [utcDate],
          );
          const callsUsed = Number(rows[0]?.calls_count || 0);
          this._memCount = callsUsed;

          const allowed = res.affectedRows === 1;
          return {
            allowed,
            utcDate,
            callsUsed,
            dailyLimit: this.dailyLimit,
            remaining: Math.max(0, this.dailyLimit - callsUsed),
            resetAtUtc: getNextUtcResetIso(now),
          };
        } catch (_) {
          // Fallback to serialized memory counter below.
        }
      }

      if (this._memCount >= this.dailyLimit) {
        return {
          allowed: false,
          utcDate,
          callsUsed: this._memCount,
          dailyLimit: this.dailyLimit,
          remaining: 0,
          resetAtUtc: getNextUtcResetIso(now),
        };
      }

      this._memCount += 1;
      return {
        allowed: true,
        utcDate,
        callsUsed: this._memCount,
        dailyLimit: this.dailyLimit,
        remaining: Math.max(0, this.dailyLimit - this._memCount),
        resetAtUtc: getNextUtcResetIso(now),
      };
    });
  }

  /** Test helper for verifying daily limits & UTC date rollovers cleanly. */
  async resetForTesting({ callsUsed = 0, utcDate = null } = {}) {
    return this._enqueue(async () => {
      const dateKey = utcDate || getUtcDateKey(this.clock());
      this._memDate = dateKey;
      this._memCount = Math.max(0, Number(callsUsed || 0));
      if (this.useDatabase) {
        try {
          await pool.query(
            `INSERT INTO weather_api_usage (usage_date, calls_count, daily_limit)
             VALUES (?, ?, ?)
             ON DUPLICATE KEY UPDATE calls_count = VALUES(calls_count), daily_limit = VALUES(daily_limit)`,
            [dateKey, this._memCount, this.dailyLimit],
          );
        } catch (_) {}
      }
    });
  }
}

module.exports = {
  WeatherUsageGuard,
  getUtcDateKey,
  getNextUtcResetIso,
};
