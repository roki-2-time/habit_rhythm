const PROJECT_ID = 'treker-94c0d';
const SIGNER = 'habit-otp-signer@' + PROJECT_ID + '.iam.gserviceaccount.com';
const AUTH_URL = 'https://identitytoolkit.googleapis.com/v1';
const FIRESTORE_URL = 'https://firestore.googleapis.com/v1/projects/' +
  PROJECT_ID + '/databases/(default)/documents/';
const MINUTE = 60000;
const IDENTITY = '_habitEmailIdentities';
const CHALLENGE = '_habitEmailOtp';

function doGet() {
  return response_({ result: { service: 'habit-rhythm-email', version: 1 } });
}

function doPost(event) {
  try {
    const content = event && event.postData && event.postData.contents;
    if (!content || content.length > 12000) throw new RouteError_('invalid-argument');
    let data;
    try {
      data = JSON.parse(content);
    } catch (_) {
      throw new RouteError_('invalid-argument');
    }
    if (!data || typeof data !== 'object') throw new RouteError_('invalid-argument');
    switch (data.action) {
      case 'register':
        return response_({ result: register_(data) });
      case 'send':
      case 'verify': {
        const account = passwordAccount_(data.idToken);
        ensureOtpKey_();
        const result = data.action === 'send' ? send_(data, account) : verify_(data, account);
        return response_({ result });
      }
      default:
        throw new RouteError_('invalid-argument');
    }
  } catch (error) {
    if (!(error instanceof RouteError_)) console.error('Habit Rhythm request failed.');
    return response_({ error: error instanceof RouteError_ ? error.code : 'internal' });
  }
}

class RouteError_ extends Error {
  constructor(code) {
    super(code);
    this.code = code;
  }
}

function response_(data) {
  return ContentService.createTextOutput(JSON.stringify(data))
    .setMimeType(ContentService.MimeType.JSON);
}

function request_(url, method, data, authenticated) {
  const headers = authenticated ? {
    Authorization: 'Bearer ' + ScriptApp.getOAuthToken(),
    'x-goog-user-project': PROJECT_ID,
  } : {};
  const options = { method, headers, muteHttpExceptions: true };
  if (data !== undefined) {
    options.contentType = 'application/json';
    options.payload = JSON.stringify(data);
  }
  const response = UrlFetchApp.fetch(url, options);
  return { status: response.getResponseCode(), data: JSON.parse(response.getContentText() || '{}') };
}

function required_(result, stage) {
  if (result.status < 200 || result.status >= 300) {
    console.error(stage + ' failed with HTTP ' + result.status);
    throw new RouteError_('unavailable');
  }
  return result.data;
}

function docUrl_(collection, uid) {
  if (typeof uid !== 'string' || !uid || uid.includes('/')) throw new RouteError_('invalid-argument');
  return FIRESTORE_URL + collection + '/' + encodeURIComponent(uid);
}

function read_(collection, uid) {
  const result = request_(docUrl_(collection, uid), 'get', undefined, true);
  if (result.status === 404) return null;
  return JSON.parse(required_(result, 'Firestore read').fields.json.stringValue);
}

function write_(collection, uid, data, create) {
  const url = docUrl_(collection, uid) + (create ? '?currentDocument.exists=false' : '');
  const result = request_(url, 'patch', { fields: { json: { stringValue: JSON.stringify(data) } } }, true);
  if (create && (result.status === 409 || result.data.error?.status === 'ALREADY_EXISTS')) return false;
  required_(result, 'Firestore write');
  return true;
}

function locked_(action) {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(4000)) throw new RouteError_('unavailable');
  try {
    return action();
  } finally {
    lock.releaseLock();
  }
}

function validEmail_(email) {
  return typeof email === 'string' && email.length <= 254 &&
    /^[^\s@,<>;:\\"]+@[^\s@,<>;:\\".]+(?:\.[^\s@,<>;:\\".]+)+$/.test(email);
}

function register_(data) {
  const email = typeof data.email === 'string' ? data.email.trim() : '';
  const password = data.password;
  if (!validEmail_(email) || typeof password !== 'string' || password.length < 6 || password.length > 4096) {
    throw new RouteError_('invalid-argument');
  }
  locked_(() => {
    const properties = PropertiesService.getScriptProperties();
    const hour = String(Math.floor(Date.now() / (60 * MINUTE)));
    const current = JSON.parse(properties.getProperty('SIGNUP_WINDOW') || '{}');
    const count = current.hour === hour ? current.count : 0;
    if (count >= 20) throw new RouteError_('resource-exhausted');
    properties.setProperty('SIGNUP_WINDOW', JSON.stringify({ hour, count: count + 1 }));
  });
  const uid = Utilities.getUuid();
  if (!write_(IDENTITY, uid, { email }, true)) throw new RouteError_('unavailable');
  const created = request_(AUTH_URL + '/projects/' + PROJECT_ID + '/accounts', 'post', {
    email, password, localId: uid,
  }, true);
  if (created.status === 400) {
    request_(docUrl_(IDENTITY, uid), 'delete', undefined, true);
    const reason = created.data.error?.message;
    if (reason === 'EMAIL_EXISTS') throw new RouteError_('email-already-in-use');
    if (reason?.startsWith('WEAK_PASSWORD') || reason?.startsWith('PASSWORD_DOES_NOT_MEET')) {
      throw new RouteError_('weak-password');
    }
  }
  const result = required_(created, 'Firebase account creation');
  if (result.localId !== uid) throw new RouteError_('unavailable');
  return { registered: true };
}

function passwordAccount_(token) {
  if (typeof token !== 'string' || token.length > 8192) throw new RouteError_('unauthenticated');
  let claims;
  try {
    claims = JSON.parse(Utilities.newBlob(Utilities.base64DecodeWebSafe(token.split('.')[1])).getDataAsString());
  } catch (_) {
    throw new RouteError_('unauthenticated');
  }
  const now = Math.floor(Date.now() / 1000);
  if (claims.aud !== PROJECT_ID || claims.iss !== 'https://securetoken.google.com/' + PROJECT_ID ||
      claims.firebase?.sign_in_provider !== 'password' || !Number.isInteger(claims.auth_time) ||
      claims.auth_time > now + 30 || now - claims.auth_time >= 15 * 60 ||
      !Number.isInteger(claims.exp) || claims.exp <= now) {
    throw new RouteError_('unauthenticated');
  }
  const validation = request_(AUTH_URL + '/accounts:lookup?key=' + encodeURIComponent(FIREBASE_API_KEY),
    'post', { idToken: token }, false);
  if (validation.status === 400 || validation.status === 401) throw new RouteError_('unauthenticated');
  const user = required_(validation, 'Firebase ID token validation').users?.[0];
  if (!user || user.localId !== claims.sub || user.disabled || claims.auth_time < Number(user.validSince || 0)) {
    throw new RouteError_('unauthenticated');
  }
  const email = read_(IDENTITY, user.localId)?.email;
  if (!validEmail_(email)) throw new RouteError_('failed-precondition');
  return { uid: user.localId, email, authTime: claims.auth_time };
}

function ensureOtpKey_() {
  const properties = PropertiesService.getScriptProperties();
  if (properties.getProperty('OTP_KEY')) return;
  locked_(() => {
    if (!properties.getProperty('OTP_KEY')) {
      properties.setProperty('OTP_KEY', Utilities.getUuid() + Utilities.getUuid() + Utilities.getUuid());
    }
  });
}

function hash_(parts) {
  const key = PropertiesService.getScriptProperties().getProperty('OTP_KEY');
  if (!key) throw new RouteError_('unavailable');
  return Utilities.computeHmacSha256Signature(JSON.stringify(parts), key);
}

function generateCode_() {
  for (;;) {
    const bytes = hash_(['new code', Utilities.getUuid()]);
    const number = bytes.slice(0, 4).reduce((value, byte) => value * 256 + (byte & 255), 0);
    if (number < 4294000000) return String(number % 1000000).padStart(6, '0');
  }
}

function digest_(uid, id, code) {
  return Utilities.base64EncodeWebSafe(hash_(['otp', uid, id, code]));
}

function matches_(left, right) {
  if (left.length !== right.length) return false;
  let difference = 0;
  for (let i = 0; i < left.length; i++) difference |= left.charCodeAt(i) ^ right.charCodeAt(i);
  return difference === 0;
}

function send_(data, account) {
  const code = generateCode_();
  const id = Utilities.getUuid();
  locked_(() => {
    const previous = read_(CHALLENGE, account.uid);
    const now = Date.now();
    const sameHour = previous && now - previous.window < 60 * MINUTE;
    if (previous && now - previous.sent < MINUTE || sameHour && previous.count >= 5 ||
        MailApp.getRemainingDailyQuota() < 1) throw new RouteError_('resource-exhausted');
    write_(CHALLENGE, account.uid, {
      id, email: account.email, authTime: account.authTime, sent: now,
      window: sameHour ? previous.window : now, count: sameHour ? previous.count + 1 : 1,
      expires: now + 10 * MINUTE, attempts: 5, digest: digest_(account.uid, id, code),
    });
  });
  const language = data.language;
  const messages = {
    ru: ['Код входа в Habit Rhythm', 'Ваш код: ' + code + '\nКод действует 10 минут. Если вы его не запрашивали, проигнорируйте письмо.'],
    kk: ['Habit Rhythm жүйесіне кіру коды', 'Кодыңыз: ' + code + '\nКод 10 минут жарамды.'],
    en: ['Your Habit Rhythm sign-in code', 'Your code is ' + code + '.\nIt expires in 10 minutes.'],
  };
  const [subject, body] = messages[language === 'ru' || language === 'kk' ? language : 'en'];
  try {
    MailApp.sendEmail({ to: account.email, subject, body, name: 'Habit Rhythm' });
  } catch (_) {
    throw new RouteError_('unavailable');
  }
  return { challengeId: id };
}

function verify_(data, account) {
  if (typeof data.challengeId !== 'string' || typeof data.code !== 'string' || !/^\d{6}$/.test(data.code)) {
    throw new RouteError_('invalid-argument');
  }
  return locked_(() => {
    const record = read_(CHALLENGE, account.uid);
    if (!record || !record.digest || record.id !== data.challengeId ||
        record.email !== account.email || record.authTime !== account.authTime || record.expires <= Date.now()) {
      throw new RouteError_('failed-precondition');
    }
    if (!matches_(record.digest, digest_(account.uid, record.id, data.code))) {
      record.attempts--;
      if (record.attempts === 0) record.digest = null;
      write_(CHALLENGE, account.uid, record);
      throw new RouteError_(record.attempts === 0 ? 'resource-exhausted' : 'invalid-argument');
    }
    const token = mint_(account.uid);
    record.digest = null;
    write_(CHALLENGE, account.uid, record);
    return { token };
  });
}

function mint_(uid) {
  const now = Math.floor(Date.now() / 1000);
  const url = 'https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/' +
    encodeURIComponent(SIGNER) + ':signJwt';
  const result = required_(request_(url, 'post', { payload: JSON.stringify({
    iss: SIGNER, sub: SIGNER, aud: 'https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit',
    iat: now, exp: now + 300, uid, claims: { habit_email_otp: true },
  }) }, true), 'Firebase token signing');
  if (typeof result.signedJwt !== 'string') throw new RouteError_('unavailable');
  return result.signedJwt;
}

// Run in the Apps Script editor as the project owner. This sends no mail.
function setupHabitRhythm() {
  ensureOtpKey_();
  let pageToken = '';
  let added = 0;
  do {
    const url = AUTH_URL + '/projects/' + PROJECT_ID + '/accounts:batchGet?maxResults=100' +
      (pageToken ? '&nextPageToken=' + encodeURIComponent(pageToken) : '');
    const page = required_(request_(url, 'get', undefined, true), 'Firebase account migration');
    for (const user of page.users || []) {
      if (validEmail_(user.email) && write_(IDENTITY, user.localId, { email: user.email }, true)) added++;
    }
    pageToken = page.nextPageToken;
  } while (pageToken);
  mint_('habit-rhythm-setup-probe');
  console.log('Bound ' + added + ' account addresses. Available mail recipients: ' + MailApp.getRemainingDailyQuota());
}
