# Push unificado no OneSignal

As Cloud Functions **não** enviam mais FCM direto. Tudo vai pela **API REST do OneSignal**, usando **External User ID = UID do Firebase** (o mesmo definido com `OneSignal.login(uid)` no app).

## 1. Chave REST (obrigatória)

1. OneSignal → **Settings → Keys & IDs** → copie **REST API Key**.
2. No projeto (PowerShell):

```powershell
Set-Location E:\ProjetosFlutter\Bellory
firebase functions:secrets:set ONESIGNAL_REST_API_KEY
```

Cole a chave quando pedido.

## 2. App ID (opcional)

O padrão no código é `5fa07694-0559-4e99-8591-724747d70056`. Para outro app:

```powershell
firebase functions:config:set onesignal.app_id="SEU_APP_ID"
```

Ou defina o parâmetro **`ONESIGNAL_APP_ID`** no deploy (Firebase Functions v2 `defineString` — ver `functions/index.js`).

## 3. Deploy

```powershell
Set-Location E:\ProjetosFlutter\Bellory\functions; npm install; Set-Location E:\ProjetosFlutter\Bellory; firebase deploy --only functions
```

Plano **Blaze** + billing ativo (Artifact Registry).

## 4. Android no painel OneSignal

Para o **SDK** receber push no Android, o OneSignal ainda usa FCM por baixo: em **Settings → Platforms → Google Android (FCM)** configure o **Firebase Server Key** (isso é só para entrega ao app, não para as Functions).

## 5. Web

Usuário precisa aceitar push no navegador; o login associa o UID. Clique em notificação na web pode não abrir rota interna (foco mobile).

## Functions (nomes atuais)

- `notifyOnAppointmentCreated` — novo documento em `appointments`
- `notifyOnAppointmentUpdated` — mudança de status / horário
- `sendAppointmentReminders15Min` — lembrete ~15 min

## Quem recebe o quê

| Evento | Cliente | Admin (owner/admin) | Profissional da agenda |
|--------|---------|---------------------|-------------------------|
| Pedido pendente (cliente marcou) | — | Agendamento solicitado | Agendamento solicitado |
| Já confirmado na criação | Agendamento confirmado | Novo agendamento (info) | Novo agendamento (info) |
| Profissional aceita pedido | Agendamento confirmado | — | — |
| Pedido de remarcação | Agendamento remarcado | Agendamento remarcado | Agendamento remarcado |
| Cliente aceita remarcação | Agendamento remarcado | Agendamento remarcado | Agendamento remarcado |
| Horário alterado (aprovado) | Agendamento remarcado | Agendamento remarcado | Agendamento remarcado |
| Cancelado | Agendamento cancelado | Agendamento cancelado | Agendamento cancelado |

`data.screen`: `admin` | `professional` | `client` (deep link ao tocar).

## Payload legado

| `type` | Uso |
|--------|-----|
| `appointment_reminder` | lembrete 15 min |
