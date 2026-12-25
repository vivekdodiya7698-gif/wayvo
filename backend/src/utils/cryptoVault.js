const crypto = require('crypto');
const env = require('../config/environment');

function deriveKey(secretOverride) {
  const material = String(secretOverride || env.apiCredentialsSecret || '');
  return crypto.createHash('sha256').update(material, 'utf8').digest();
}

function encryptSecret(plaintext, secretOverride) {
  if (!plaintext || typeof plaintext !== 'string') {
    throw new Error('Credential value must be a non-empty string');
  }
  const key = deriveKey(secretOverride);
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);
  const encrypted = Buffer.concat([cipher.update(plaintext, 'utf8'), cipher.final()]);
  const tag = cipher.getAuthTag();
  return `${iv.toString('hex')}:${tag.toString('hex')}:${encrypted.toString('hex')}`;
}

function decryptSecret(payload, secretOverride) {
  if (!payload || typeof payload !== 'string') return '';
  const parts = payload.split(':');
  if (parts.length !== 3) {
    throw new Error('Corrupted encrypted credential payload');
  }
  const [ivHex, tagHex, dataHex] = parts;
  const key = deriveKey(secretOverride);
  const decipher = crypto.createDecipheriv(
    'aes-256-gcm',
    key,
    Buffer.from(ivHex, 'hex'),
  );
  decipher.setAuthTag(Buffer.from(tagHex, 'hex'));
  const decrypted = Buffer.concat([
    decipher.update(Buffer.from(dataHex, 'hex')),
    decipher.final(),
  ]);
  return decrypted.toString('utf8');
}

function maskSecret(secret) {
  const clean = String(secret || '').trim();
  if (!clean) return 'Not configured';
  if (clean.length <= 4) return '****';
  if (clean.length <= 8) return `${clean.slice(0, 2)}****${clean.slice(-2)}`;
  return `${clean.slice(0, 4)}********${clean.slice(-4)}`;
}

module.exports = {
  encryptSecret,
  decryptSecret,
  maskSecret,
};
