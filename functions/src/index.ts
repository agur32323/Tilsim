import * as functions from "firebase-functions/v1";
import * as admin from "firebase-admin";

// Workload Identity / default service account ile başlat
admin.initializeApp({
  credential: admin.credential.applicationDefault(),
});

/* -------------------------------------------------------------------------- */
/*  Helpers                                                                    */
/* -------------------------------------------------------------------------- */

const REGION = "europe-west1";

/** Basit idempotency kilidi: aynı lockId için yalnızca ilk çağrı true döner */
async function acquirePushLock(lockId: string): Promise<boolean> {
  try {
    await admin.firestore().collection("push_locks").doc(lockId).create({
      at: admin.firestore.FieldValue.serverTimestamp(),
    });
    return true; // ilk kez oluşturuldu
  } catch {
    return false; // zaten var → daha önce gönderilmiş
  }
}

/** Multicast 500 token limitine karşı güvenli gönderim */
async function sendMulticastChunked(message: admin.messaging.MulticastMessage) {
  const CHUNK = 500;
  const tokens = message.tokens ?? [];
  const chunks: string[][] = [];
  for (let i = 0; i < tokens.length; i += CHUNK) {
    chunks.push(tokens.slice(i, i + CHUNK));
  }

  let success = 0;
  let failure = 0;
  const badTokens = new Set<string>();

  for (const chunk of chunks) {
    const res = await admin.messaging().sendEachForMulticast({
      ...message,
      tokens: chunk,
    });

    success += res.successCount;
    failure += res.failureCount;

    if (res.failureCount) {
      res.responses.forEach((r, i) => {
        if (!r.success) {
          const tok = chunk[i];
          badTokens.add(tok);
          functions.logger.warn("FCM error", {
            token: tok,
            code: r.error?.code,
            message: r.error?.message,
          });
        }
      });
    }
  }

  return { success, failure, badTokens };
}

/** users/{uid}.fcmTokens alanını okur */
async function readUserTokens(uid: string): Promise<string[]> {
  const snap = await admin.firestore().collection("users").doc(uid).get();
  if (!snap.exists) return [];
  const raw = (snap.get("fcmTokens") as unknown) ?? [];
  return Array.isArray(raw)
    ? (raw.filter((t) => typeof t === "string" && t.trim()) as string[])
    : [];
}

/** Kullanıcının tercih ettiği dili döner (yoksa 'tr') */
async function readUserLocale(uid: string): Promise<string> {
  try {
    const snap = await admin.firestore().collection("users").doc(uid).get();
    if (!snap.exists) return "tr";
    const loc = snap.get("locale");
    if (typeof loc === "string" && loc.trim()) return loc;
    return "tr";
  } catch {
    return "tr";
  }
}

/** Kullanıcı görünen adını döner (bulamazsa 'Biri') */
async function readDisplayName(uid: string): Promise<string> {
  try {
    const snap = await admin.firestore().collection("users").doc(uid).get();
    if (!snap.exists) return "Biri";
    const dn = snap.get("displayName");
    if (typeof dn === "string" && dn.trim()) return dn;
    return "Biri";
  } catch {
    return "Biri";
  }
}

/** Verilen kullanıcıların fcmTokens alanından geçersiz token’ları siler */
async function removeTokensFromUsers(uids: string[], tokens: Set<string>) {
  if (!tokens.size || !uids.length) return;
  const arr = Array.from(tokens);
  await Promise.all(
    uids.map((uid) =>
      admin
        .firestore()
        .collection("users")
        .doc(uid)
        .update({
          fcmTokens: admin.firestore.FieldValue.arrayRemove(...arr),
        })
        .catch(() => void 0),
    ),
  );
}

/* -------------------------------------------------------------------------- */
/*  1) Yeni mesaj → karşı tarafa push                                          */
/* -------------------------------------------------------------------------- */

export const onNewMessageSendPush = functions
  .region(REGION)
  .firestore.document("conversations/{cid}/messages/{mid}")
  .onCreate(async (snap, ctx) => {
    const msg = snap.data();
    if (!msg) return;

    const { cid, mid } = ctx.params as { cid: string; mid: string };
    const senderUid: string = (msg.senderId as string) || "";
    const text: string = (msg.text ?? "").toString();
    if (!senderUid) return;

    // Konuşmayı ve alıcıları bul
    const convRef = admin.firestore().collection("conversations").doc(cid);
    const convSnap = await convRef.get();
    if (!convSnap.exists) return;

    const participants: string[] =
      (convSnap.get("participants") as string[]) || [];
    const recipients = participants.filter((u) => u !== senderUid);
    if (!recipients.length) return;

    // Idempotent kilit – her alıcı için aynı mesaj ikinci kez push atmasın
    const locks = await Promise.all(
      recipients.map((r) => acquirePushLock(`msg_${cid}_${mid}_${r}`)),
    );
    if (locks.every((ok) => !ok)) {
      functions.logger.info("⏩ Message push skipped (locked)", { cid, mid });
      return;
    }

    // Tokenlar
    const tokenSet = new Set<string>();
    for (const uid of recipients) {
      (await readUserTokens(uid)).forEach((t) => tokenSet.add(t));
    }
    const tokens = Array.from(tokenSet);
    if (!tokens.length) return;

    // Gönderen adı
    const senderName = await readDisplayName(senderUid);

    // Mesaj önizlemesi
    const textPreview =
      text.length > 0 ? (text.length > 80 ? text.slice(0, 80) + "…" : text) : "";

    // Basit: ilk alıcının diline göre fallback metin
    const primaryRecipient = recipients[0];
    const locale = await readUserLocale(primaryRecipient);
    const body =
      textPreview ||
      (locale === "en" ? "You have a new message" : "Yeni bir mesajın var");

    // Gruplama / çakışma azaltma
    const collapseId = `msg-${cid}`;
    const threadId = `msg-${cid}`;

    const multicast: admin.messaging.MulticastMessage = {
      tokens,
      notification: { title: senderName, body },
      data: {
        type: "message",
        conversationId: cid,
        messageId: mid,
        senderUid,
        click_action: "FLUTTER_NOTIFICATION_CLICK",
      },
      android: {
        priority: "high",
        notification: { channelId: "fisilti_default", tag: collapseId },
      },
      apns: {
        headers: {
          "apns-collapse-id": collapseId,
          "apns-push-type": "alert",
        },
        payload: {
          aps: { sound: "default", "thread-id": threadId },
        },
      },
    };

    try {
      const { success, failure, badTokens } =
        await sendMulticastChunked(multicast);
      if (badTokens.size) await removeTokensFromUsers(recipients, badTokens);

      functions.logger.info("✅ Mesaj push gönderildi", {
        cid,
        mid,
        successCount: success,
        failureCount: failure,
        tokenCount: tokens.length,
      });
    } catch (e) {
      functions.logger.error("❌ FCM gönderim hatası", e as any);
    }
  });

/* -------------------------------------------------------------------------- */
/*  2) Genel bildirim push (users/{uid}/notifications/{notifId})               */
/* -------------------------------------------------------------------------- */

export const onNotificationCreate = functions
  .region(REGION)
  .firestore.document("users/{userId}/notifications/{notifId}")
  .onCreate(async (snap, ctx) => {
    const uid = ctx.params.userId as string;
    const notifId = ctx.params.notifId as string;
    const data = snap.data() ?? {};

    const type: string = (data.type || "").toString();

    // ❗ Mesaj tipini burada PUSH ETME (çift bildirimi engelle)
    if (type === "message") {
      functions.logger.info("ℹ️ message type skipped in onNotificationCreate", {
        uid,
        notifId,
      });
      return;
    }

    // Idempotency – aynı notif ikinci kez çalışırsa atla
    const locked = await acquirePushLock(`notif_${uid}_${notifId}`);
    if (!locked) {
      functions.logger.info("⏩ Notification push skipped (locked)", {
        uid,
        notifId,
      });
      return;
    }

    const tokens = await readUserTokens(uid);
    if (!tokens.length) return;

    const locale = await readUserLocale(uid);

    const actorUid: string = (data.actorUid as string) || "";
    const actorDisplayNameRaw: string = (data.actorDisplayName as string) || "";
    const actorName =
      actorDisplayNameRaw.trim() ||
      (actorUid ? await readDisplayName(actorUid) : "Biri");

    // Başlık & gövde
    let title: string;
    let body: string;

    switch (type) {
      case "follow":
        title =
          locale === "en"
            ? `${actorName} started following you`
            : `${actorName} seni takip etti`;
        body =
          locale === "en"
            ? "Do you want to follow back?"
            : "Geri takip etmek ister misin?";
        break;
      case "follow_accept":
        title =
          locale === "en"
            ? `${actorName} accepted your request`
            : `${actorName} takip isteğini kabul etti`;
        body =
          locale === "en"
            ? "You're now following each other."
            : "Artık birbirinizi takip ediyorsunuz.";
        break;
      case "like":
        title =
          locale === "en"
            ? `${actorName} liked your story`
            : `${actorName} hikayeni beğendi`;
        body = locale === "en" ? "Left a heart 💚" : "Kalp bıraktı 💚";
        break;
      case "comment":
        title =
          locale === "en"
            ? `${actorName} commented on your story`
            : `${actorName} hikayene yorum yaptı`;
        body = locale === "en" ? "New comment 💬" : "Yeni bir yorum var 💬";
        break;
      default:
        title = actorName || (locale === "en" ? "Notification" : "Bildirim");
        body = locale === "en" ? "New activity" : "Yeni bir bildirim";
        break;
    }

    const collapseId = `${type || "notif"}-${uid}`;
    const threadId = type || "notif";

    const multicast: admin.messaging.MulticastMessage = {
      tokens,
      notification: { title, body },
      data: {
        click_action: "FLUTTER_NOTIFICATION_CLICK",
        type,
        actorUid,
        actorDisplayName: actorName,
        storyId: (data.storyId as string) || "",
        notifId,
      },
      android: {
        priority: "high",
        notification: { channelId: "fisilti_default", tag: collapseId },
      },
      apns: {
        headers: {
          "apns-collapse-id": collapseId,
          "apns-push-type": "alert",
        },
        payload: { aps: { sound: "default", "thread-id": threadId } },
      },
    };

    const { success, failure, badTokens } = await sendMulticastChunked(multicast);
    if (badTokens.size) await removeTokensFromUsers([uid], badTokens);

    functions.logger.info("✅ Notification push işlendi", {
      uid,
      notifId,
      type,
      successCount: success,
      failureCount: failure,
      tokenCount: tokens.length,
    });
  });

/* -------------------------------------------------------------------------- */
/*  3) Manuel ping (test)                                                      */
/* -------------------------------------------------------------------------- */
export const ping = functions
  .region(REGION)
  .https.onRequest(async (req, res): Promise<void> => {
    try {
      const uid = (req.query.uid as string) || "";
      const title = (req.query.title as string) || "Test";
      const body = (req.query.body as string) || "Merhaba 👋";
      if (!uid) return void res.status(400).send("uid gerekli");

      const tokens = await readUserTokens(uid);
      if (!tokens.length) return void res.status(200).send("Token yok");

      const collapseId = `ping-${uid}`;

      const resp = await admin.messaging().sendEachForMulticast({
        tokens,
        notification: { title, body },
        data: { click_action: "FLUTTER_NOTIFICATION_CLICK" },
        apns: {
          headers: { "apns-collapse-id": collapseId, "apns-push-type": "alert" },
          payload: { aps: { sound: "default", "thread-id": "ping" } },
        },
        android: {
          priority: "high",
          notification: { channelId: "fisilti_default", tag: collapseId },
        },
      });

      if (resp.failureCount) {
        const bad = resp.responses
          .map((r, i) => (!r.success ? tokens[i] : null))
          .filter(Boolean) as string[];
        if (bad.length) {
          await admin.firestore().collection("users").doc(uid).update({
            fcmTokens: admin.firestore.FieldValue.arrayRemove(...bad),
          });
        }
      }

      res.send(`OK sent=${resp.successCount} fail=${resp.failureCount}`);
    } catch (error) {
      functions.logger.error("ping error", error as any);
      res.status(500).send("Internal Server Error");
    }
  });