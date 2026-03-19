/**
 * FCM (Firebase Cloud Messaging) — envia push via tokens em users/{uid}.fcmToken.
 * Usa firebase-admin getMessaging().
 */

import { getMessaging } from "firebase-admin/messaging";

/**
 * Busca FCM tokens dos usuários em users/{uid}.fcmToken.
 * @param {FirebaseFirestore.Firestore} db
 * @param {string[]} uids — Firebase UIDs
 * @returns {Promise<string[]>} tokens válidos (sem duplicatas)
 */
export async function getFcmTokensForUids(db, uids) {
  const ids = [...new Set((uids || []).filter((x) => x && String(x).length > 0 && !String(x).startsWith("guest:")))];
  if (ids.length === 0) return [];

  const tokens = [];
  for (const uid of ids) {
    const doc = await db.collection("users").doc(String(uid)).get();
    const token = doc.data()?.fcmToken;
    if (token && typeof token === "string" && token.length > 0) {
      tokens.push(token);
    }
  }
  const unique = [...new Set(tokens)];
  return unique;
}

/**
 * Converte data para mapa string->string (exigência FCM).
 * @param {Record<string, unknown>} data
 * @returns {Record<string, string>}
 */
function stringifyData(data = {}) {
  const out = {};
  for (const [k, v] of Object.entries(data)) {
    out[k] = v == null ? "" : String(v);
  }
  return out;
}

/**
 * Envia uma notificação FCM para uma lista de tokens.
 * @param {string[]} tokens
 * @param {string} title
 * @param {string} body
 * @param {Record<string, unknown>} [data]
 */
export async function sendFcmToTokens(tokens, title, body, data = {}) {
  if (!tokens || tokens.length === 0) return;

  const messaging = getMessaging();
  const dataStrings = stringifyData(data);

  for (const token of tokens) {
    try {
      console.log("FCM send", {
        tokenPrefix: token.slice(0, 10),
        title,
        body,
        dataKeys: Object.keys(dataStrings),
      });
      await messaging.send({
        token,
        notification: { title, body },
        data: dataStrings,
        android: {
          priority: "high",
          // Importante: se o app não tiver um channel com esse id,
          // algumas versões do Android não exibem a notificação.
          notification: { channelId: "appointments_local" },
        },
        apns: { payload: { aps: { contentAvailable: true } } },
      });
    } catch (e) {
      console.error("FCM send failed for token", token.slice(0, 20) + "...", e);
    }
  }
}
