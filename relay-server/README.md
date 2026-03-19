# Bellory — Relay OneSignal (sem Google Cloud Functions)

Envia os mesmos pushes do `functions/index.js`, mas roda em **qualquer hospedagem** (Render, Railway, Fly.io, VPS).

## Variáveis de ambiente

| Variável | Obrigatório | Descrição |
|----------|-------------|-----------|
| `FIREBASE_SERVICE_ACCOUNT_JSON` | Sim | JSON inteiro da conta de serviço Firebase (Firestore + verificação de token). **Cole numa linha** no painel. |
| `ONESIGNAL_REST_API_KEY` | Sim | OneSignal → Keys & IDs → REST API Key |
| `ONESIGNAL_APP_ID` | Sim | App ID OneSignal |
| `CRON_SECRET` | Para lembretes | Senha forte; usada na URL do cron |
| `PORT` | Não | Padrão 8787 |

### Conta de serviço

1. Firebase Console → Configurações do projeto → Contas de serviço → Gerar nova chave JSON.
2. No JSON, o projeto precisa de **Firebase Authentication** (verificar token) e **Cloud Firestore** (ler agendamentos).
3. No **Google Cloud** do mesmo projeto: a conta de serviço precisa de **Cloud Datastore User** ou **Firebase Admin** (o JSON de admin costuma bastar).

## Deploy no Render (exemplo)

1. Novo **Web Service** → conecte o repo ou faça deploy manual da pasta `relay-server`.
2. **Build:** `npm install`
3. **Start:** `node index.js`
4. Cole as variáveis de ambiente.
5. URL pública: ex. `https://bellory-relay.onrender.com`

## No app Flutter

Em `lib/core/constants/app_constants.dart`:

```dart
static const String notificationRelayBaseUrl = 'https://SEU-RELAY.onrender.com';
```

Deixe **vazio** se usar só Cloud Functions.

## Lembretes 15 min

Sem Cloud Scheduler do Google, use **cron gratuito** (ex. [cron-job.org](https://cron-job.org)) a cada 10 minutos:

```
GET https://SEU-RELAY.onrender.com/v1/cron/reminders?key=SEU_CRON_SECRET
```

## POST /v1/notify

O app chama automaticamente após criar/cancelar/remarcar agendamento. Manual:

```http
POST /v1/notify
Authorization: Bearer <Firebase ID Token>
Content-Type: application/json

{"tenantId":"...","appointmentId":"...","event":"created_pending"}
```

Eventos: `created_pending`, `created_approved`, `pending_accepted`, `reschedule_requested`, `reschedule_accepted`, `cancelled`, `time_changed_approved`.
