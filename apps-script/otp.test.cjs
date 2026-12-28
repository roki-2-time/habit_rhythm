'use strict';

const assert = require('node:assert/strict');
const { createHmac, randomUUID } = require('node:crypto');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

function service() {
  const messages = [];
  const stored = new Map();
  const context = vm.createContext({
    Utilities: {
      getUuid: randomUUID,
      computeHmacSha256Signature: (data, key) => [...createHmac('sha256', key).update(data).digest()],
      base64EncodeWebSafe: (bytes) => Buffer.from(bytes).toString('base64url'),
    },
    PropertiesService: { getScriptProperties: () => ({ getProperty: () => 'local-test-key' }) },
    LockService: { getScriptLock: () => ({ tryLock: () => true, releaseLock: () => {} }) },
    MailApp: { sendEmail: (email) => messages.push(email), getRemainingDailyQuota: () => 100 },
  });
  vm.runInContext(readFileSync(join(__dirname, 'Code.gs'), 'utf8'), context);
  context.read_ = (collection, uid) => stored.get(collection + uid);
  context.write_ = (collection, uid, fields) => stored.set(collection + uid, structuredClone(fields));
  context.mint_ = (uid) => 'verified:' + uid;
  return { context, messages, stored };
}

const account = { uid: 'person', email: 'bound@example.com', authTime: 120 };

test('mail goes to the bound address and the code is accepted only once', () => {
  const { context, messages, stored } = service();
  const { challengeId } = context.send_({ language: 'ru', email: 'other@example.com' }, account);
  assert.equal(messages[0].to, account.email);
  const code = messages[0].body.match(/\b\d{6}\b/)[0];
  assert.equal(Object.values(stored.get('_habitEmailOtp' + account.uid)).includes(code), false);
  assert.equal(context.verify_({ challengeId, code }, account).token, 'verified:person');
  assert.throws(() => context.verify_({ challengeId, code }, account), { code: 'failed-precondition' });
});

test('resends, other password sessions and repeated incorrect codes are restricted', () => {
  const { context, messages } = service();
  const { challengeId } = context.send_({ language: 'en' }, account);
  assert.throws(() => context.send_({}, account), { code: 'resource-exhausted' });
  const code = messages[0].body.match(/\b\d{6}\b/)[0];
  const wrong = code === '123456' ? '987654' : '123456';
  assert.throws(() => context.verify_({ challengeId, code }, { ...account, authTime: 121 }), {
    code: 'failed-precondition',
  });
  for (let attempt = 0; attempt < 5; attempt++) {
    assert.throws(() => context.verify_({ challengeId, code: wrong }, account), {
      code: attempt === 4 ? 'resource-exhausted' : 'invalid-argument',
    });
  }
  assert.throws(() => context.verify_({ challengeId, code }, account), { code: 'failed-precondition' });
});
