// Makes a LiveKit voice-room token for two people who accepted each other.
// The LiveKit key and secret live only here, as Firebase secrets.
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const admin = require('firebase-admin');
const { AccessToken } = require('livekit-server-sdk');

admin.initializeApp();

const LIVEKIT_API_KEY = defineSecret('LIVEKIT_API_KEY');
const LIVEKIT_API_SECRET = defineSecret('LIVEKIT_API_SECRET');
const LIVEKIT_URL = defineSecret('LIVEKIT_URL');

exports.getRoomToken = onCall(
  {
    region: 'asia-south1',
    memory: '512MiB',
    timeoutSeconds: 30,
    maxInstances: 10,
    secrets: [LIVEKIT_API_KEY, LIVEKIT_API_SECRET, LIVEKIT_URL],
  },
  async (request) => {
    try {
      return await makeToken(request);
    } catch (e) {
      if (e instanceof HttpsError) {
        console.warn('getRoomToken refused:', e.code, e.message);
        throw e;
      }
      console.error('getRoomToken failed:', e && e.stack ? e.stack : String(e));
      throw new HttpsError('internal', 'Token server error: ' + (e && e.message ? e.message : String(e)));
    }
  }
);

async function makeToken(request) {
  {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Please sign in.');
    }
    const uid = request.auth.uid;
    const id = request.data && request.data.connectionId;
    if (typeof id !== 'string' || id.length < 3 || id.length > 200) {
      throw new HttpsError('invalid-argument', 'Missing connection.');
    }

    const snap = await admin.firestore().collection('connections').doc(id).get();
    if (!snap.exists) {
      throw new HttpsError('not-found', 'This connection no longer exists.');
    }
    const data = snap.data();
    if (!Array.isArray(data.members) || !data.members.includes(uid)) {
      throw new HttpsError('permission-denied', 'Not your connection.');
    }
    if (data.status !== 'accepted') {
      throw new HttpsError('failed-precondition', 'The request is not accepted yet.');
    }

    const name = (data.names && data.names[uid]) || 'Friend';
    const token = new AccessToken(
      LIVEKIT_API_KEY.value().trim(),
      LIVEKIT_API_SECRET.value().trim(),
      { identity: uid, name, ttl: '6h' }
    );
    token.addGrant({
      roomJoin: true,
      room: id,
      canPublish: true,
      canSubscribe: true,
      canPublishData: true,
    });
    console.log('getRoomToken ok for', uid, 'room', id);
    return { url: LIVEKIT_URL.value().trim(), token: await token.toJwt() };
  }
}

// ---------------------------------------------------------------------------
// Ringing: a call that rings like a phone call, or a quiet nudge.
// kind: 'call' | 'nudge' | 'cancel' | 'decline'
// ---------------------------------------------------------------------------
const THROTTLE_MS = { call: 20 * 1000, nudge: 2 * 60 * 1000 };

exports.ring = onCall(
  { region: 'asia-south1', memory: '256MiB', timeoutSeconds: 30, maxInstances: 10 },
  async (request) => {
    try {
      return await sendRing(request);
    } catch (e) {
      if (e instanceof HttpsError) throw e;
      console.error('ring failed:', e && e.stack ? e.stack : String(e));
      throw new HttpsError('internal', 'Ring error: ' + (e && e.message ? e.message : String(e)));
    }
  }
);

async function sendRing(request) {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Please sign in.');
  const uid = request.auth.uid;
  const id = request.data && request.data.connectionId;
  const kind = request.data && request.data.kind;
  if (typeof id !== 'string' || id.length < 3 || id.length > 200) {
    throw new HttpsError('invalid-argument', 'Missing connection.');
  }
  if (!['call', 'nudge', 'cancel', 'decline'].includes(kind)) {
    throw new HttpsError('invalid-argument', 'Unknown kind.');
  }

  const db = admin.firestore();
  const ref = db.collection('connections').doc(id);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'This connection no longer exists.');
  const conn = snap.data();
  if (!Array.isArray(conn.members) || !conn.members.includes(uid)) {
    throw new HttpsError('permission-denied', 'Not your connection.');
  }
  if (conn.status !== 'accepted') {
    throw new HttpsError('failed-precondition', 'The request is not accepted yet.');
  }
  const other = conn.members.find((m) => m !== uid);
  const myName = (conn.names && conn.names[uid]) || 'Someone';

  const limit = THROTTLE_MS[kind];
  if (limit) {
    const last = (((conn.lastRing || {})[uid] || {})[kind]) || 0;
    if (Date.now() - last < limit) return { sent: 0, reason: 'throttled' };
    await ref.update({ ['lastRing.' + uid + '.' + kind]: Date.now() });
  }

  const dev = await db.collection('devices').doc(other).get();
  const tokens = dev.exists && Array.isArray(dev.data().tokens) ? dev.data().tokens : [];
  if (tokens.length === 0) return { sent: 0, reason: 'no-device' };

  let message;
  if (kind === 'call') {
    message = {
      data: { type: 'call', connectionId: id, callerName: myName, callId: id + '-' + Date.now() },
      android: { priority: 'high', ttl: 30000 },
    };
  } else if (kind === 'cancel') {
    message = {
      data: { type: 'cancel', connectionId: id },
      android: { priority: 'high', ttl: 30000 },
    };
  } else if (kind === 'decline') {
    message = {
      data: { type: 'declined', connectionId: id, name: myName },
      android: { priority: 'high', ttl: 30000 },
    };
  } else {
    message = {
      notification: { title: myName + ' is waiting for you', body: 'Open PinTalk to talk.' },
      data: { type: 'nudge', connectionId: id },
      android: { priority: 'high', ttl: 600000 },
    };
  }

  const res = await admin.messaging().sendEachForMulticast({ tokens, ...message });
  const dead = [];
  res.responses.forEach((r, i) => {
    if (!r.success) {
      const code = r.error && r.error.code;
      console.warn('ring send failed:', kind, code);
      if (code === 'messaging/registration-token-not-registered' ||
          code === 'messaging/invalid-registration-token') {
        dead.push(tokens[i]);
      }
    }
  });
  if (dead.length) {
    await db.collection('devices').doc(other).update({
      tokens: admin.firestore.FieldValue.arrayRemove(...dead),
    });
  }
  console.log('ring', kind, 'sent', res.successCount, 'of', tokens.length);
  return { sent: res.successCount, reason: res.successCount ? '' : 'delivery-failed' };
}
