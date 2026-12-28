'use strict';

const assert = require('node:assert/strict');
const test = require('node:test');
const { recordEmailIdentity } = require('./email-identity');

test('a repeated registration event cannot change the bound email', async () => {
  const records = new Map();
  const db = {
    collection(name) {
      assert.equal(name, '_habitEmailIdentities');
      return {
        doc: (uid) => ({
          create: async (data) => {
            if (records.has(uid)) throw Object.assign(new Error(), { code: 6 });
            records.set(uid, data);
          },
        }),
      };
    },
  };
  const uid = 'user';
  assert.equal(await recordEmailIdentity(db, { uid, email: 'first@example.com' }), true);
  assert.equal(await recordEmailIdentity(db, { uid, email: 'later@example.com' }), false);
  assert.equal(records.get(uid).email, 'first@example.com');
});
