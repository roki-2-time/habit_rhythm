'use strict';

const assert = require('node:assert/strict');
const test = require('node:test');
const { issueChallenge, checkChallenge } = require('./otp');

const account = { uid: 'test-uid', email: 'test@example.com', authTime: 100 };
const now = 100_000;
const secret = Buffer.alloc(32, 1);
const issue = (previous, at = now) =>
  issueChallenge({ previous, account, now: at, secret });

test('accepts the issued code and invalidates it upon successful use', () => {
  const { record, code } = issue();
  assert.match(code, /^\d{6}$/);
  assert.equal(Object.values(record).includes(code), false);
  const input = { record, account, id: record.id, code, now, secret };
  const result = checkChallenge(input);
  assert.equal(result.status, 'verified');
  assert.equal(checkChallenge({
    ...input,
    record: { ...record, ...result.update },
  }).status, 'expired');
});

test('rejects expired codes, old challenge IDs and another password session', () => {
  const { record, code } = issue();
  const input = { record, account, id: record.id, code, now, secret };
  assert.equal(checkChallenge({ ...input, now: record.expiresAt }).status, 'expired');
  assert.equal(checkChallenge({ ...input, id: 'previous' }).status, 'expired');
  assert.equal(checkChallenge({
    ...input,
    account: { ...account, authTime: account.authTime + 1 },
  }).status, 'expired');
});

test('blocks further verification after five wrong codes', () => {
  const issued = issue();
  const wrong = issued.code === '123456' ? '654321' : '123456';
  let record = issued.record;
  for (let i = 1; i <= 5; i++) {
    const result = checkChallenge({ record, account, id: record.id, code: wrong, now, secret });
    assert.equal(result.status, i === 5 ? 'exhausted' : 'incorrect');
    record = { ...record, ...result.update };
  }
  assert.equal(checkChallenge({
    record, account, id: record.id, code: issued.code, now, secret,
  }).status, 'expired');
});

test('enforces a minute between sends and five sends per hour', () => {
  let { record } = issue();
  assert.equal(issue(record, now + 59_999), null);
  for (let i = 1; i <= 4; i++) {
    const previous = record;
    ({ record } = issue(record, now + i * 60_000));
    assert.notEqual(record.id, previous.id);
  }
  assert.equal(issue(record, now + 5 * 60_000), null);
  assert.equal(issue(record, now + 60 * 60_000).record.sentCount, 1);
});
