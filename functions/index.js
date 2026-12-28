'use strict';

const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');
const { defineSecret, defineString } = require('firebase-functions/params');
const { runWith } = require('firebase-functions/v1');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { warn } = require('firebase-functions/logger');
const nodemailer = require('nodemailer');
const { issueChallenge, checkChallenge } = require('./otp');
const { emailIdentity, recordEmailIdentity } = require('./email-identity');

initializeApp();

const gmailSender = defineString('GMAIL_SENDER');
const gmailAppPassword = defineSecret('GMAIL_APP_PASSWORD');
const otpKey = defineSecret('EMAIL_OTP_KEY');
const secondStepClaim = 'habit_email_otp';
const recentPasswordSeconds = 15 * 60;

exports.recordHabitEmailIdentity = runWith({ failurePolicy: true })
  .auth.user().onCreate(async (user) => {
    await recordEmailIdentity(getFirestore(), user);
  });

async function passwordAccount(request) {
  const session = request.auth;
  const authTime = session?.token.auth_time;
  if (session?.token.firebase?.sign_in_provider !== 'password' ||
      !Number.isInteger(authTime) ||
      Math.floor(Date.now() / 1000) - authTime >= recentPasswordSeconds) {
    throw new HttpsError('unauthenticated', 'Sign in with your password again.');
  }
  const user = await getAuth().getUser(session.uid);
  const validAfter = Math.floor(Date.parse(user.tokensValidAfterTime) / 1000);
  if (user.disabled || authTime < validAfter) {
    throw new HttpsError('unauthenticated', 'Sign in with your password again.');
  }
  const identity = await emailIdentity(getFirestore(), user.uid).get();
  const email = identity.get('email');
  if (typeof email !== 'string') {
    throw new HttpsError('failed-precondition', 'Account email is not configured.');
  }
  return { uid: user.uid, email, authTime };
}

function otpSecret() {
  const key = otpKey.value().trim();
  if (!/^[a-f0-9]{64}$/i.test(key)) {
    throw new HttpsError('internal', 'Email verification is unavailable.');
  }
  return Buffer.from(key, 'hex');
}

function mailText(language, code) {
  switch (language) {
    case 'ru':
      return {
        subject: 'Код входа в Habit Rhythm',
        text: `Ваш код: ${code}\nКод действует 10 минут. Если вы не запрашивали код, проигнорируйте это письмо.`,
      };
    case 'kk':
      return {
        subject: 'Habit Rhythm жүйесіне кіру коды',
        text: `Кодыңыз: ${code}\nКод 10 минут жарамды. Код сұрамаған болсаңыз, бұл хатты елемеңіз.`,
      };
    default:
      return {
        subject: 'Your Habit Rhythm sign-in code',
        text: `Your code is ${code}.\nIt expires in 10 minutes. If you did not request it, ignore this email.`,
      };
  }
}

exports.sendHabitEmailCode = onCall(
  { secrets: [gmailAppPassword, otpKey], maxInstances: 5 },
  async (request) => {
    const account = await passwordAccount(request);
    const secret = otpSecret();
    const db = getFirestore();
    const ref = db.collection('_habitEmailOtp').doc(account.uid);
    const challenge = await db.runTransaction(async (transaction) => {
      const snapshot = await transaction.get(ref);
      const next = issueChallenge({
        previous: snapshot.data(),
        account,
        now: Date.now(),
        secret,
      });
      if (!next) {
        throw new HttpsError('resource-exhausted', 'Wait before requesting another code.');
      }
      transaction.set(ref, next.record);
      return next;
    });

    const from = gmailSender.value().trim();
    const smtp = nodemailer.createTransport({
      host: 'smtp.gmail.com',
      port: 465,
      secure: true,
      auth: { user: from, pass: gmailAppPassword.value().replace(/\s/g, '') },
      connectionTimeout: 10_000,
      greetingTimeout: 10_000,
      socketTimeout: 15_000,
    });
    try {
      const mail = await smtp.sendMail({
        from: { name: 'Habit Rhythm', address: from },
        to: account.email,
        ...mailText(request.data?.language, challenge.code),
      });
      if (mail.accepted.length !== 1) {
        throw new Error('SMTP rejected the recipient.');
      }
    } catch (error) {
      warn('Habit Rhythm SMTP delivery failed.', { code: error.code ?? 'unknown' });
      throw new HttpsError('unavailable', 'Email could not be sent.');
    }
    return { challengeId: challenge.record.id };
  },
);

exports.verifyHabitEmailCode = onCall(
  { secrets: [otpKey], maxInstances: 5 },
  async (request) => {
    const account = await passwordAccount(request);
    const { challengeId, code } = request.data ?? {};
    if (typeof challengeId !== 'string' ||
        !/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(challengeId) ||
        typeof code !== 'string' || !/^\d{6}$/.test(code)) {
      throw new HttpsError('invalid-argument', 'Enter the six-digit code.');
    }
    const secret = otpSecret();
    const db = getFirestore();
    const ref = db.collection('_habitEmailOtp').doc(account.uid);
    const status = await db.runTransaction(async (transaction) => {
      const snapshot = await transaction.get(ref);
      const result = checkChallenge({
        record: snapshot.data(),
        account,
        id: challengeId,
        code,
        now: Date.now(),
        secret,
      });
      if (result.update) transaction.update(ref, result.update);
      return result.status;
    });
    if (status === 'incorrect') {
      throw new HttpsError('invalid-argument', 'Incorrect code.');
    }
    if (status === 'exhausted') {
      throw new HttpsError('resource-exhausted', 'Request a new code.');
    }
    if (status === 'expired') {
      throw new HttpsError('failed-precondition', 'Request a new code.');
    }
    const token = await getAuth().createCustomToken(account.uid, { [secondStepClaim]: true });
    return { token };
  },
);
