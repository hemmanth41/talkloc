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
    secrets: [LIVEKIT_API_KEY, LIVEKIT_API_SECRET, LIVEKIT_URL],
  },
  async (request) => {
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
    return { url: LIVEKIT_URL.value().trim(), token: await token.toJwt() };
  }
);
