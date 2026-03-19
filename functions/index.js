import { onDocumentCreated, onDocumentUpdated } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { initializeApp } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { getFcmTokensForUids, sendFcmToTokens } from "./fcm.js";

initializeApp();

function formatPtBr(dt) {
  if (!dt) return "";
  const d = dt instanceof Date ? dt : new Date(dt);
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

function isGuestClient(id) {
  return !id || String(id).startsWith("guest:");
}

async function fcmNotify(db, uids, title, body, data) {
  const tokens = await getFcmTokensForUids(db, uids);
  if (tokens.length === 0) {
    console.log("FCM notify skipped (no tokens)", { uids, title });
    return;
  }
  console.log("FCM notify sending", { uidsCount: (uids || []).length, tokensCount: tokens.length, title });
  await sendFcmToTokens(tokens, title, body, data);
}

async function getAdminUids(db, tenantId) {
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

async function getProfessionalUid(db, tenantId, professionalId) {
  if (!professionalId) return null;
  const d = await db
    .collection("tenants")
    .doc(tenantId)
    .collection("professionals")
    .doc(professionalId)
    .get();
  const u = d.data()?.uid;
  return u ? String(u) : null;
}

async function getClientName(db, clientId) {
  if (isGuestClient(clientId)) return "Cliente";
  const u = await db.collection("users").doc(String(clientId)).get();
  return u.data()?.name || u.data()?.displayName || "Cliente";
}

/** Admins (owner/admin) → deep link admin; profissional da agenda → deep link professional */
async function notifyStaff(db, tenantId, professionalId, title, body, data) {
  const profUid = await getProfessionalUid(db, tenantId, professionalId);
  const adminUids = await getAdminUids(db, tenantId);
  const adminOnly = adminUids.filter((uid) => uid !== profUid);

  for (const uid of adminOnly) {
    await fcmNotify(db, [uid], title, body, { ...data, screen: "admin" });
  }
  if (profUid) {
    await fcmNotify(db, [profUid], title, body, { ...data, screen: "professional" });
  }
}

function basePayload(appointmentId, tenantId, extra = {}) {
  return {
    appointmentId: appointmentId ?? "",
    tenantId: tenantId ?? "",
    ...extra,
  };
}

/**
 * Novo documento: pendente → só admin+prof (solicitado). Aprovado → cliente confirmado + staff (novo horário).
 */
export const notifyOnAppointmentCreated = onDocumentCreated(
  { document: "tenants/{tenantId}/appointments/{appointmentId}" },
  async (event) => {
    const db = getFirestore();

    const snap = event.data;
    if (!snap?.exists) return;
    const a = snap.data();
    if (!a) return;

    const tenantId = event.params.tenantId;
    const appointmentId = event.params.appointmentId ?? "";
    const clientId = a.clientId;
    const professionalId = a.professionalId;
    const status = a.status || "pending";

    if (!tenantId) return;
    console.log("notifyOnAppointmentCreated fired", {
      tenantId,
      appointmentId,
      status,
      clientId,
      professionalId,
    });

    const start = ts(a.scheduledStart);
    const when = formatPtBr(start);
    const clientName = await getClientName(db, clientId);
    const pay = (extra) => basePayload(appointmentId, tenantId, extra);

    if (status === "pending") {
      await notifyStaff(
        db,
        tenantId,
        professionalId,
        "Solicitação de agendamento",
        `${clientName} solicitou um horário para ${when}.`,
        pay({ eventType: "appointment_solicited" })
      );
      return;
    }

    if (status === "approved") {
      if (!isGuestClient(clientId)) {
        await fcmNotify(
          db,
          [String(clientId)],
          "Agendamento confirmado",
          `Seu atendimento está confirmado para ${when}.`,
          pay({ eventType: "appointment_confirmed", screen: "client" })
        );
      }
      await notifyStaff(
        db,
        tenantId,
        professionalId,
        "Agendamento confirmado",
        `${clientName} confirmou o horário de ${when}.`,
        pay({ eventType: "appointment_new_confirmed" })
      );
    }
  }
);

/**
 * Mudanças: confirmado (pending→approved), remarcado, cancelado.
 */
export const notifyOnAppointmentUpdated = onDocumentUpdated(
  { document: "tenants/{tenantId}/appointments/{appointmentId}" },
  async (event) => {
    const db = getFirestore();

    const before = event.data?.before?.data();
    const after = event.data?.after?.data();
    if (!before || !after) return;

    const tenantId = event.params.tenantId;
    const appointmentId = event.params.appointmentId ?? "";
    const clientId = after.clientId;
    const professionalId = after.professionalId;
    const clientName = await getClientName(db, clientId);
    const pay = (extra) => basePayload(appointmentId, tenantId, extra);

    const whenBefore = formatPtBr(ts(before.scheduledStart));
    const whenAfter = formatPtBr(ts(after.scheduledStart));

    console.log("notifyOnAppointmentUpdated fired", {
      tenantId,
      appointmentId,
      beforeStatus: before.status,
      afterStatus: after.status,
      clientId,
      professionalId,
    });

    if (before.status !== "cancelled" && after.status === "cancelled") {
      if (!isGuestClient(clientId)) {
        await fcmNotify(
          db,
          [String(clientId)],
          "Agendamento cancelado",
          `Seu atendimento para ${whenAfter || whenBefore} foi cancelado.`,
          pay({ eventType: "appointment_cancelled", screen: "client" })
        );
      }
      await notifyStaff(
        db,
        tenantId,
        professionalId,
        "Agendamento cancelado",
        `${clientName} teve o atendimento cancelado.`,
        pay({ eventType: "appointment_cancelled" })
      );
      return;
    }

    if (before.status !== "rescheduleRequested" && after.status === "rescheduleRequested") {
      const proposedWhen = formatPtBr(ts(after.proposedStart)) || "novo horário";
      if (!isGuestClient(clientId)) {
        await fcmNotify(
          db,
          [String(clientId)],
          "Novo horário disponível",
          `Seu atendimento pode ser remarcado para ${proposedWhen}. Por favor, abra o aplicativo para confirmar.`,
          pay({ eventType: "appointment_rescheduled", screen: "client" })
        );
      }
      await notifyStaff(
        db,
        tenantId,
        professionalId,
        "Solicitação de remarcação",
        `${clientName} solicitou um novo horário. Proposta: ${proposedWhen}.`,
        pay({ eventType: "appointment_rescheduled" })
      );
      return;
    }

    if (before.status === "pending" && after.status === "approved") {
      if (!isGuestClient(clientId)) {
        await fcmNotify(
          db,
          [String(clientId)],
          "Agendamento confirmado",
          `Seu horário foi confirmado: ${whenAfter}.`,
          pay({ eventType: "appointment_confirmed", screen: "client" })
        );
      }
      return;
    }

    if (before.status === "rescheduleRequested" && after.status === "approved") {
      if (!isGuestClient(clientId)) {
        await fcmNotify(
          db,
          [String(clientId)],
          "Horário remarcado",
          `Seu atendimento foi remarcado para ${whenAfter}.`,
          pay({ eventType: "appointment_rescheduled", screen: "client" })
        );
      }
      await notifyStaff(
        db,
        tenantId,
        professionalId,
        "Remarcação confirmada",
        `${clientName} confirmou o novo horário: ${whenAfter}.`,
        pay({ eventType: "appointment_rescheduled" })
      );
      return;
    }

    if (before.status === "approved" && after.status === "approved") {
      const t1 = ts(before.scheduledStart)?.getTime?.() ?? 0;
      const t2 = ts(after.scheduledStart)?.getTime?.() ?? 0;
      if (t1 && t2 && t1 !== t2) {
        if (!isGuestClient(clientId)) {
          await fcmNotify(
            db,
            [String(clientId)],
            "Horário remarcado",
            `Seu atendimento teve o horário alterado para ${whenAfter}.`,
            pay({ eventType: "appointment_rescheduled", screen: "client" })
          );
        }
        await notifyStaff(
          db,
          tenantId,
          professionalId,
          "Remarcação confirmada",
          `${clientName} teve o atendimento alterado para ${whenAfter}.`,
          pay({ eventType: "appointment_rescheduled" })
        );
      }
    }
  }
);

/** Lembrete ~15 min (cliente + profissional) */
export const sendAppointmentReminders15Min = onSchedule(
  {
    schedule: "every 10 minutes",
    timeZone: "America/Sao_Paulo",
  },
  async () => {
    const db = getFirestore();
    const now = Date.now();
    const winStart = new Date(now + 12 * 60 * 1000);
    const winEnd = new Date(now + 22 * 60 * 1000);

    const tenantsSnap = await db.collection("tenants").limit(300).get();
    console.log("sendAppointmentReminders15Min tick", { winStart: winStart.toISOString(), winEnd: winEnd.toISOString(), tenants: tenantsSnap.size });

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
        const a = doc.data();
        if (a.reminder15minSent === true) continue;

        const start = ts(a.scheduledStart);
        const timeStr = formatPtBr(start);
        const clientId = a.clientId;
        const professionalId = a.professionalId;

        const updates = {
          reminder15minSent: true,
          reminder15minSentAt: FieldValue.serverTimestamp(),
        };

        const pay = (extra) =>
          basePayload(doc.id, tid, {
            eventType: "appointment_reminder",
            ...extra,
          });

        try {
          if (!isGuestClient(clientId)) {
            await fcmNotify(
              db,
              [String(clientId)],
              "Lembrete",
              `Seu atendimento às ${timeStr} está próximo. Faltam 15 minutos.`,
              pay({ screen: "client" })
            );
          }

          const profUid = await getProfessionalUid(db, tid, professionalId);
          if (profUid) {
            let clientLabel = "Cliente";
            if (!isGuestClient(clientId)) {
              clientLabel = await getClientName(db, clientId);
            }
            await fcmNotify(
              db,
              [profUid],
              "Lembrete",
              `${clientLabel}: seu atendimento às ${timeStr} está próximo. Faltam 15 minutos.`,
              pay({ screen: "professional" })
            );
          }

          await doc.ref.update(updates);
        } catch (_) {}
      }
    }
  }
);
