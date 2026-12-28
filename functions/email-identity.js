'use strict';

function emailIdentity(db, uid) {
  return db.collection('_habitEmailIdentities').doc(uid);
}

async function recordEmailIdentity(db, user) {
  if (!user.email) return false;
  try {
    await emailIdentity(db, user.uid).create({ email: user.email });
    return true;
  } catch (error) {
    if (error.code === 6) return false;
    throw error;
  }
}

module.exports = { emailIdentity, recordEmailIdentity };
