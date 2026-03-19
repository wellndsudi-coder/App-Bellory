/**
 * Relay Bellory → OneSignal (substitui Cloud Functions se não tiver billing GCP).
 * Deploy: Render, Railway, Fly.io, VPS…
 */
import express from "express";
import { initializeApp, cert, getApps } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { sendOneSignalToExternalUsers } from "./onesignal.js";

const PORT = process.env.PORT || 8787;
const ONESIGNAL_APP_ID = process.env.ONESIGNAL_APP_ID || "";
const ONESIGNAL_REST_API_KEY = process.env.ONESIGNAL_REST_API_KEY || "";
const CRON_SECRET = process.env.CRON_SECRET || "";
const SA_JSON = process.env.FIREBASE_SERVICE_ACCOUNT_JSON || "";

if (!SA_JSON) {
  console.error("Missing FIREBASE_SERVICE_ACCOUNT_JSON");
  process.exit(1);
}

if (!getApps().length) {
  initializeApp({
    credential: cert(JSON.parse(SA_JSON)),
  });
}

const db = getFirestore();
const auth = getAuth();

function formatPtBr(dt) {
  if (!dt) return "";
  const d = dt?.toDate?.() ? dt.toDate() : new Date(dt);
  if (Number.isNaN(d.getTime())) return "";
  return d.toLocaleString("pt-BR", {
    day: "2-digit",
    month: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
  });
}

function ts(v) {
  if (!v) return null;
  if (v.toDate) return v.toDate();
  return v instanceof Date ? v : new Date(v);
}

function isGuest(id) {
  return !id || String(id).startsWith("guest:");
}

async function osNotify(ids, title, body, data) {
  if (!ONESIGNAL_REST_API_KEY || !ONESIGNAL_APP_ID) return;
  await sendOneSignalToExternalUsers({
    appId: ONESIGNAL_APP_ID,
    restApiKey: ONESIGNAL_REST_API_KEY,
    externalUserIds: ids,
    title,
    body,
    data,
  });
}

async function getAdminUids(tenantId) {
  const snap = await db.collection("users").where("tenantId", "==", tenantId).get();
  const uids = [];
  for (const doc of snap.docs) {
    const r = doc.data();
    const roles = Array.isArray(r.roles) ? r.roles : [];
    const role = r.role || "";
    if (roles.includes("owner") || roles.includes("admin") || role === "owner" || role === "admin") {
      uids.push(doc.id);
    }
  }
  return uids;
}

async function getProfUid(tenantId, professionalId) {
  const d = await db
    .collection("tenants")
    .doc(tenantId)
    .collection("professionals")
    .doc(professionalId)
    .get();
  const u = d.data()?.uid;
  return u ? String(u) : null;
}

async function getClientName(clientId) {
  if (isGuest(clientId)) return "Cliente";
  const u = await db.collection("users").doc(String(clientId)).get();
  return u.data()?.name || u.data()?.displayName || "Cliente";
}

async function notifyStaff(tenantId, professionalId, title, body, data) {
  const profUid = await getProfUid(tenantId, professionalId);
  const admins = await getAdminUids(tenantId);
  const adminOnly = admins.filter((uid) => uid !== profUid);
  for (const uid of adminOnly) {
    await osNotify([uid], title, body, { ...data, screen: "admin" });
  }
  if (profUid) {
    await osNotify([profUid], title, body, { ...data, screen: "professional" });
  }
}

function payload(appointmentId, tenantId, extra) {
  return { appointmentId: appointmentId || "", tenantId: tenantId || "", ...extra };
}

async function assertAuth(uid, tenantId, event, a) {
  const userDoc = await db.collection("users").doc(uid).get();
  if (!userDoc.exists) throw new Error("user_not_found");
  const u = userDoc.data();
  if (u.tenantId !== tenantId) throw new Error("tenant_mismatch");
  const roles = Array.isArray(u.roles) ? u.roles : [];
  const role = u.role || "";
  const isAdmin =
    roles.includes("owner") ||
    roles.includes("admin") ||
    role === "owner" ||
    role === "admin";
  const profUid = await getProfUid(tenantId, a.professionalId);
  const isProf = profUid === uid;
  const isClient = String(a.clientId) === uid && !isGuest(a.clientId);

  const ok = {
    created_pending: isClient || isProf || isAdmin,
    created_approved: isClient || isProf || isAdmin,
    pending_accepted: isProf || isAdmin,
    reschedule_requested: isProf || isAdmin,
    reschedule_accepted: isClient || isAdmin,
    cancelled: isClient || isProf || isAdmin,
    time_changed_approved: isProf || isAdmin,
  };
  if (!(event in ok)) throw new Error("unknown_event");
  if (!ok[event]) throw new Error("forbidden");
}

async function runNotifyForEvent(tenantId, appointmentId, event, a) {
  const clientName = await getClientName(a.clientId);
  const when = formatPtBr(a.scheduledStart);
  const pay = (x) => payload(appointmentId, tenantId, x);

  switch (event) {
    case "created_pending":
      await notifyStaff(
        tenantId,
        a.professionalId,
        "Agendamento solicitado",
        `${clientName} pediu horário: ${when}.`,
        pay({ eventType: "appointment_solicited" })
      );
      break;
    case "created_approved":
      if (!isGuest(a.clientId)) {
        await osNotify(
          [String(a.clientId)],
          "Agendamento confirmado",
          `Seu horário: ${when}.`,
          pay({ eventType: "appointment_confirmed", screen: "client" })
        );
      }
      await notifyStaff(
        tenantId,
        a.professionalId,
        "Novo agendamento",
        `${clientName} — horário confirmado: ${when}.`,
        pay({ eventType: "appointment_new_confirmed" })
      );
      break;
    case "pending_accepted":
      if (!isGuest(a.clientId)) {
        await osNotify(
          [String(a.clientId)],
          "Agendamento confirmado",
          `Seu horário foi confirmado: ${when}.`,
          pay({ eventType: "appointment_confirmed", screen: "client" })
        );
      }
      break;
    case "reschedule_requested": {
      const proposedWhen = formatPtBr(a.proposedStart) || "novo horário";
      if (!isGuest(a.clientId)) {
        await osNotify(
          [String(a.clientId)],
          "Agendamento remarcado",
          `Foi sugerido novo horário: ${proposedWhen}. Abra o app para aceitar.`,
          pay({ eventType: "appointment_rescheduled", screen: "client" })
        );
      }
      await notifyStaff(
        tenantId,
        a.professionalId,
        "Agendamento remarcado",
        `Pedido de remarcação — ${clientName}: ${proposedWhen}.`,
        pay({ eventType: "appointment_rescheduled" })
      );
      break;
    }
    case "reschedule_accepted": {
      const newWhen = formatPtBr(a.scheduledStart);
      if (!isGuest(a.clientId)) {
        await osNotify(
          [String(a.clientId)],
          "Agendamento remarcado",
          `Novo horário confirmado: ${newWhen}.`,
          pay({ eventType: "appointment_rescheduled", screen: "client" })
        );
      }
      await notifyStaff(
        tenantId,
        a.professionalId,
        "Agendamento remarcado",
        `${clientName} aceitou o horário: ${newWhen}.`,
        pay({ eventType: "appointment_rescheduled" })
      );
      break;
    }
    case "cancelled": {
      const w = when;
      if (!isGuest(a.clientId)) {
        await osNotify(
          [String(a.clientId)],
          "Agendamento cancelado",
          `Seu horário (${w}) foi cancelado.`,
          pay({ eventType: "appointment_cancelled", screen: "client" })
        );
      }
      await notifyStaff(
        tenantId,
        a.professionalId,
        "Agendamento cancelado",
        `${clientName}: cancelado.`,
        pay({ eventType: "appointment_cancelled" })
      );
      break;
    }
    case "time_changed_approved": {
      const nw = formatPtBr(a.scheduledStart);
      if (!isGuest(a.clientId)) {
        await osNotify(
          [String(a.clientId)],
          "Agendamento remarcado",
          `Seu horário foi alterado para ${nw}.`,
          pay({ eventType: "appointment_rescheduled", screen: "client" })
        );
      }
      await notifyStaff(
        tenantId,
        a.professionalId,
        "Agendamento remarcado",
        `${clientName}: horário alterado para ${nw}.`,
        pay({ eventType: "appointment_rescheduled" })
      );
      break;
    }
    default:
      throw new Error("unknown_event");
  }
}

const app = express();
app.use(express.json({ limit: "32kb" }));

app.get("/health", (_, res) => res.json({ ok: true }));

app.post("/v1/notify", async (req, res) => {
  try {
    const authHeader = req.headers.authorization || "";
    const token = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
    if (!token) return res.status(401).json({ error: "missing_token" });

    const { tenantId, appointmentId, event } = req.body || {};
    if (!tenantId || !appointmentId || !event) {
      return res.status(400).json({ error: "tenantId, appointmentId, event required" });
    }

    const allowed = [
      "created_pending",
      "created_approved",
      "pending_accepted",
      "reschedule_requested",
      "reschedule_accepted",
      "cancelled",
      "time_changed_approved",
    ];
    if (!allowed.includes(event)) {
      return res.status(400).json({ error: "invalid_event" });
    }

    const decoded = await auth.verifyIdToken(token);
    const uid = decoded.uid;

    const doc = await db
      .collection("tenants")
      .doc(tenantId)
      .collection("appointments")
      .doc(appointmentId)
      .get();
    if (!doc.exists) return res.status(404).json({ error: "appointment_not_found" });
    const a = doc.data();

    await assertAuth(uid, tenantId, event, a);
    await runNotifyForEvent(tenantId, appointmentId, event, a);

    res.json({ ok: true });
  } catch (e) {
    console.error(e);
    const msg = e.message || "error";
    if (msg === "forbidden" || msg === "tenant_mismatch") return res.status(403).json({ error: msg });
    if (msg === "user_not_found") return res.status(401).json({ error: msg });
    if (msg === "unknown_event") return res.status(400).json({ error: msg });
    res.status(500).json({ error: "internal" });
  }
});

/** Lembretes ~15 min — chame com cron externo (ex.: cron-job.org) a cada 10 min. */
app.get("/v1/cron/reminders", async (req, res) => {
  try {
    if (!CRON_SECRET || req.query.key !== CRON_SECRET) {
      return res.status(403).json({ error: "forbidden" });
    }
    const now = Date.now();
    const winStart = new Date(now + 12 * 60 * 1000);
    const winEnd = new Date(now + 22 * 60 * 1000);
    let n = 0;

    const tenantsSnap = await db.collection("tenants").limit(300).get();
    for (const tenantDoc of tenantsSnap.docs) {
      const tid = tenantDoc.id;
      let qSnap;
      try {
        qSnap = await db
          .collection("tenants")
          .doc(tid)
          .collection("appointments")
          .where("status", "==", "approved")
          .where("scheduledStart", ">=", winStart)
          .where("scheduledStart", "<=", winEnd)
          .limit(50)
          .get();
      } catch (_) {
        continue;
      }

      for (const doc of qSnap.docs) {
        const row = doc.data();
        if (row.reminder15minSent === true) continue;
        const start = ts(row.scheduledStart);
        const timeStr = formatPtBr(row.scheduledStart);
        const clientId = row.clientId;
        const professionalId = row.professionalId;
        const pay = (x) =>
          payload(doc.id, tid, { eventType: "appointment_reminder", ...x });

        try {
          if (!isGuest(clientId)) {
            await osNotify(
              [String(clientId)],
              "Lembrete",
              `Seu atendimento às ${timeStr}.`,
              pay({ screen: "client" })
            );
          }
          const profUid = await getProfUid(tid, professionalId);
          if (profUid) {
            let label = "Cliente";
            if (!isGuest(clientId)) label = await getClientName(clientId);
            await osNotify(
              [profUid],
              "Lembrete",
              `${label} às ${timeStr}.`,
              pay({ screen: "professional" })
            );
          }
          await doc.ref.update({
            reminder15minSent: true,
            reminder15minSentAt: FieldValue.serverTimestamp(),
          });
          n++;
        } catch (_) {}
      }
    }
    res.json({ ok: true, processed: n });
  } catch (e) {
    console.error(e);
    res.status(500).json({ error: "internal" });
  }
});

app.listen(PORT, () => console.log(`Bellory relay listening on ${PORT}`));
