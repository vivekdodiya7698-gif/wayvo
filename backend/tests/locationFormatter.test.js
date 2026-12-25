const test = require('node:test');
const assert = require('node:assert/strict');
const {
  isPlusCodeToken,
  isRawCoordinateString,
  sanitizeLocationName,
  sanitizeTripTitle,
  formatReverseAddress,
} = require('../src/utils/locationFormatter');

test('locationFormatter removes Google Plus Codes and raw coordinate fallbacks cleanly', () => {
  assert.equal(isPlusCodeToken('Q5M6+CH2'), true);
  assert.equal(isPlusCodeToken('6QX7+ABC'), true);
  assert.equal(isPlusCodeToken('7JVWQ5M6+CH2'), true);
  assert.equal(isPlusCodeToken('Bhavnagar'), false);

  assert.equal(isRawCoordinateString('21.7645, 72.1519'), true);
  assert.equal(isRawCoordinateString('Bhavnagar, Gujarat'), false);

  assert.equal(sanitizeLocationName('Q5M6+CH2, Bhavnagar, Gujarat'), 'Bhavnagar, Gujarat');
  assert.equal(sanitizeLocationName('6QX7+ABC, Surat'), 'Surat');
  assert.equal(sanitizeLocationName('Q5M6+CH2'), 'Current Location');
  assert.equal(sanitizeLocationName('21.7645, 72.1519'), 'Current Location');

  assert.equal(
    sanitizeTripTitle('Q5M6+CH2 to Agra', 'Q5M6+CH2, Bhavnagar, Gujarat'),
    'Bhavnagar to Agra',
  );
  assert.equal(
    sanitizeTripTitle('6QX7+ABC to Somnath'),
    'Current Location to Somnath',
  );

  assert.equal(
    formatReverseAddress(
      { suburb: 'Q5M6+CH2', city: 'Bhavnagar', state: 'Gujarat' },
      'Q5M6+CH2, Bhavnagar, Gujarat, India',
    ),
    'Bhavnagar, Gujarat',
  );
});
