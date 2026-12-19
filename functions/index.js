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

// A room is either a two-person connection or a circle (id starts with 'c_').
async function loadRoom(id, uid) {
  const db = admin.firestore();
  if (id.startsWith('c_')) {
    const ref = db.collection('circles').doc(id.slice(2));
    const snap = await ref.get();
    if (!snap.exists) throw new HttpsError('not-found', 'This circle no longer exists.');
    const data = snap.data();
    if (!Array.isArray(data.members) || !data.members.includes(uid)) {
      throw new HttpsError('permission-denied', 'You are not in this circle.');
    }
    return { ref, data, isCircle: true, members: data.members, names: data.names || {}, label: data.name || 'Circle' };
  }
  const ref = db.collection('connections').doc(id);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'This connection no longer exists.');
  const data = snap.data();
  if (!Array.isArray(data.members) || !data.members.includes(uid)) {
    throw new HttpsError('permission-denied', 'Not your connection.');
  }
  if (data.status !== 'accepted') {
    throw new HttpsError('failed-precondition', 'The request is not accepted yet.');
  }
  return { ref, data, isCircle: false, members: data.members, names: data.names || {}, label: '' };
}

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

    const room = await loadRoom(id, uid);
    const name = room.names[uid] || 'Friend';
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
  const room = await loadRoom(id, uid);
  const ref = room.ref;
  const conn = room.data;
  const others = room.members.filter((m) => m !== uid);
  const myName = room.names[uid] || 'Someone';
  if (room.isCircle && (kind === 'nudge' || kind === 'decline')) {
    return { sent: 0, reason: 'not-for-circles' };
  }

  const limit = THROTTLE_MS[kind];
  if (limit) {
    const last = (((conn.lastRing || {})[uid] || {})[kind]) || 0;
    if (Date.now() - last < limit) return { sent: 0, reason: 'throttled' };
    await ref.update({ ['lastRing.' + uid + '.' + kind]: Date.now() });
  }

  let message;
  if (kind === 'call') {
    message = {
      data: { type: 'call', connectionId: id, callerName: room.isCircle ? myName + ' \u00b7 ' + room.label : myName, callId: id + '-' + Date.now() },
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

  let total = 0;
  let sentOk = 0;
  for (const other of others) {
    const dev = await db.collection('devices').doc(other).get();
    const tokens = dev.exists && Array.isArray(dev.data().tokens) ? dev.data().tokens : [];
    if (tokens.length === 0) continue;
    total += tokens.length;
    const res = await admin.messaging().sendEachForMulticast({ tokens, ...message });
    sentOk += res.successCount;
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
  }
  if (total === 0) return { sent: 0, reason: 'no-device' };
  console.log('ring', kind, 'sent', sentOk, 'of', total);
  return { sent: sentOk, reason: sentOk ? '' : 'delivery-failed' };
}

// ---------------------------------------------------------------------------
// Circles: a named group of people you are already connected with (max 8).
// ---------------------------------------------------------------------------
exports.createCircle = onCall(
  { region: 'asia-south1', memory: '256MiB', timeoutSeconds: 30, maxInstances: 10 },
  async (request) => {
    if (!request.auth) throw new HttpsError('unauthenticated', 'Please sign in.');
    const uid = request.auth.uid;
    const name = String((request.data && request.data.name) || '').trim();
    const picked = (request.data && request.data.members) || [];
    if (name.length < 1 || name.length > 30) {
      throw new HttpsError('invalid-argument', 'Give the circle a name (up to 30 letters).');
    }
    if (!Array.isArray(picked)) throw new HttpsError('invalid-argument', 'Pick people.');
    const others = [...new Set(picked.filter((m) => typeof m === 'string' && m !== uid))];
    if (others.length < 1 || others.length > 7) {
      throw new HttpsError('invalid-argument', 'Pick 1 to 7 people.');
    }
    const db = admin.firestore();
    const names = {};
    const me = await db.collection('users').doc(uid).get();
    names[uid] = (me.exists && me.data().displayName) || 'Me';
    for (const other of others) {
      const pair = [uid, other].sort().join('_');
      const snap = await db.collection('connections').doc(pair).get();
      if (!snap.exists || snap.data().status !== 'accepted') {
        throw new HttpsError('failed-precondition', 'You can only add people you are connected with.');
      }
      names[other] = (snap.data().names && snap.data().names[other]) || 'Friend';
    }
    const ref = await db.collection('circles').add({
      name,
      members: [uid, ...others],
      names,
      createdBy: uid,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return { id: ref.id };
  }
);
