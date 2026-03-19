# Deploy das notificações (Firebase Blaze + FCM)

Com o plano **Blaze** ativo, as notificações saem pelas **Cloud Functions** via **FCM** (Firebase Cloud Messaging). O app grava o token em `users/{uid}.fcmToken` no login; as Functions leem esse campo e enviam o push.

---

## 1. Deploy das Functions

Não é necessário configurar secrets (OneSignal foi removido). Basta fazer o deploy:

```powershell
cd E:\ProjetosFlutter\Bellory\functions
npm install
cd ..
firebase deploy --only functions
```

Ou em uma linha (PowerShell 5):

```powershell
Set-Location E:\ProjetosFlutter\Bellory\functions; npm install; Set-Location E:\ProjetosFlutter\Bellory; firebase deploy --only functions
```

---

## 2. O que sobe

| Função | Quando dispara |
|--------|-----------------|
| `notifyOnAppointmentCreated` | Novo agendamento (solicitado ou confirmado) |
| `notifyOnAppointmentUpdated` | Confirmado, remarcado, cancelado |
| `sendAppointmentReminders15Min` | A cada 10 min — lembrete ~15 min antes |

Todas usam **FCM**: leem `users/{uid}.fcmToken` no Firestore e enviam via `firebase-admin/messaging`. O app registra o token no login (`FcmTokenService.registerToken(uid)`).

---

## 3. Observações

- **Runtime:** As Functions usam Node.js 20 (`functions/package.json` → `engines.node`). Se no futuro o Firebase avisar sobre descontinuação, altere para `"node": "22"` e faça o deploy de novo.
- **Android/iOS:** Push FCM exige que o app tenha `firebase_messaging` e que o usuário conceda permissão; o token é salvo automaticamente após o login.
