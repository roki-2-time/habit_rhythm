'use strict';

const { createHmac, randomInt, randomUUID, timingSafeEqual } = require('node:crypto');

const minute = 60_000;
const hourlyLimit = 5;
const attemptLimit = 5;

function digest(secret, uid, id, code) {
  return createHmac('sha256', secret)
    .update(JSON.stringify([uid, id, code]))
    .digest('hex');
}

function issueChallenge({ previous, account, now, secret }) {
  const inWindow = previous && now - previous.windowStart < 60 * minute;
  if (previous && now - previous.sentAt < minute) return null;
  if (inWindow && previous.sentCount >= hourlyLimit) return null;

  const id = randomUUID();
  const code = String(randomInt(1_000_000)).padStart(6, '0');
  return {
    code,
    record: {
      id,
      email: account.email,
      authTime: account.authTime,
      digest: digest(secret, account.uid, id, code),
      attempts: attemptLimit,
      expiresAt: now + 10 * minute,
      sentAt: now,
      windowStart: inWindow ? previous.windowStart : now,
      sentCount: inWindow ? previous.sentCount + 1 : 1,
      deleteAfter: new Date(now + 24 * 60 * minute),
    },
  };
}

function checkChallenge({ record, account, id, code, now, secret }) {
  if (!record || record.id !== id || record.email !== account.email ||
      record.authTime !== account.authTime || record.expiresAt <= now ||
      !record.digest) {
    return { status: 'expired' };
  }
  const expected = Buffer.from(record.digest, 'hex');
  const provided = Buffer.from(digest(secret, account.uid, id, code), 'hex');
  if (expected.length === provided.length && timingSafeEqual(expected, provided)) {
    return { status: 'verified', update: { digest: null, attempts: 0 } };
  }
  const attempts = record.attempts - 1;
  if (attempts <= 0) {
    return { status: 'exhausted', update: { digest: null, attempts: 0 } };
  }
  return { status: 'incorrect', update: { attempts } };
}

module.exports = { issueChallenge, checkChallenge };
