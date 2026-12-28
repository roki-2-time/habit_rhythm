'use strict';

const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');
const { recordEmailIdentity } = require('../email-identity');

async function backfill(projectId) {
  initializeApp({ projectId });
  const auth = getAuth();
  const db = getFirestore();
  let pageToken;
  let created = 0;
  do {
    const page = await auth.listUsers(200, pageToken);
    for (const user of page.users) {
      if (await recordEmailIdentity(db, user)) created++;
    }
    pageToken = page.pageToken;
  } while (pageToken);
  console.log(`Recorded ${created} email identities for ${projectId}.`);
}

const projectId = process.argv[2];
if (!projectId || process.argv.length !== 3) {
  console.error('Usage: node functions/scripts/backfill-email-identities.js PROJECT_ID');
  process.exitCode = 1;
} else {
  backfill(projectId).catch((error) => {
    console.error('Email identity migration failed:', error.code ?? error.name);
    process.exitCode = 1;
  });
}
