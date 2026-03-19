# Passo a passo: notificações sem Cloud Functions (Relay)

Siga **na ordem**. Estimativa: 30–45 minutos na primeira vez.

---

## Parte 1 — Conta de serviço do Firebase (JSON)

1. Abra [Console Firebase](https://console.firebase.google.com) e selecione o projeto **Bellory** (bellory-a9b94).
2. Clique na **engrenagem** (canto superior esquerdo) → **Configurações do projeto**.
3. Aba **Contas de serviço**.
4. Em baixo, clique em **Gerar nova chave privada** → confirme **Gerar chave**.
5. Vai baixar um arquivo `.json` (ex.: `bellory-a9b94-xxxxx.json`).
6. **Abra esse arquivo** com o Bloco de Notas.
7. **Selecione tudo** (Ctrl+A) e **copie** (Ctrl+C).  
   Você vai colar isso **inteiro** numa variável de ambiente depois (é uma linha só com `{ "type": "service_account", ... }`).

> **Segurança:** não commite esse JSON no GitHub. Só use no painel do Render/Railway.

---

## Parte 2 — Chaves do OneSignal

1. Abra [OneSignal](https://onesignal.com) → seu app **Bellory**.
2. Menu **Settings** (engrenagem) → **Keys & IDs**.
3. Anote/copie:
   - **OneSignal App ID** (UUID, ex.: `5fa07694-...`)
   - **REST API Key** (começa com algo como `os_v2_app_...` ou similar — é a chave **REST**, não a do cliente).

---

## Parte 3 — Conta no Render (hospedagem gratuita)

1. Acesse [render.com](https://render.com) e crie uma conta (pode usar GitHub ou e-mail).
2. Confirme o e-mail se pedirem.

---

## Parte 4 — Enviar o relay para o GitHub (se o projeto já está no Git)

O Render precisa do código da pasta `relay-server`.

1. No seu PC, confirme que a pasta **`relay-server`** existe dentro do projeto Bellory (já está no repositório).
2. Faça **commit** e **push** do projeto para o GitHub (incluindo `relay-server`).

Se **não** usa GitHub, no Render dá para usar **deploy manual** (mais trabalhoso); o mais fácil é ter o repo no GitHub.

---

## Parte 5 — Criar o serviço Web no Render

1. No painel Render: **New +** → **Web Service**.
2. Conecte o repositório **Bellory** (autorize o GitHub se for a primeira vez).
3. Configure assim:

| Campo | Valor |
|--------|--------|
| **Name** | `bellory-relay` (ou outro nome) |
| **Region** | O mais perto do Brasil (ex.: **Frankfurt** ou **Ohio**) |
| **Branch** | `main` (ou a branch que você usa) |
| **Root Directory** | `relay-server` ← **importante** |
| **Runtime** | **Node** |
| **Build Command** | `npm install` |
| **Start Command** | `node index.js` |
| **Instance type** | **Free** |

4. Clique em **Advanced** (ou **Environment**) e adicione **estas variáveis** (uma por linha):

| Key | Value |
|-----|--------|
| `FIREBASE_SERVICE_ACCOUNT_JSON` | Cole **todo** o conteúdo do JSON da Parte 1 (uma linha só). |
| `ONESIGNAL_APP_ID` | Seu App ID do OneSignal. |
| `ONESIGNAL_REST_API_KEY` | Sua REST API Key do OneSignal. |
| `CRON_SECRET` | Invente uma senha forte, ex.: `MinhaSenhaCron2025!Xy9` (guarde em lugar seguro). |

5. Clique **Create Web Service**.

6. Espere o **deploy** terminar (vários minutos na primeira vez). Se der erro vermelho, leia a mensagem (geralmente JSON mal colado ou chave OneSignal errada).

7. Quando ficar **Live**, copie a URL, algo como:  
   `https://bellory-relay.onrender.com`

8. Teste no navegador: abra  
   `https://SUA-URL.onrender.com/health`  
   Deve aparecer: `{"ok":true}`

---

## Parte 6 — Configurar o app Flutter

1. Abra o arquivo:  
   `lib/core/constants/app_constants.dart`
2. Encontre:
   ```dart
   static const String notificationRelayBaseUrl = '';
   ```
3. Troque para **sua URL do Render**, **sem barra no final**:
   ```dart
   static const String notificationRelayBaseUrl = 'https://bellory-relay.onrender.com';
   ```
4. Salve.
5. Gere de novo o app (**build** Android/iOS) e instale no celular.

---

## Parte 7 — Lembretes 15 minutos antes (opcional)

1. Crie conta em [cron-job.org](https://cron-job.org) (grátis).
2. **Create cronjob**:
   - **URL:**  
     `https://SUA-URL.onrender.com/v1/cron/reminders?key=SUA_CRON_SECRET`  
     (use o **mesmo** `CRON_SECRET` que colocou no Render.)
   - **Schedule:** a cada **10 minutos**.
3. Salve e ative.

> No plano **grátis** do Render o serviço “dorme” após inatividade. O **primeiro** acesso após dormir pode demorar ~1 minuto. Para produção séria, o plano pago evita isso.

---

## Checklist rápido

- [ ] JSON da conta de serviço colado em `FIREBASE_SERVICE_ACCOUNT_JSON`
- [ ] OneSignal App ID + REST API Key corretos
- [ ] `/health` retorna `ok`
- [ ] `notificationRelayBaseUrl` no app = URL do Render
- [ ] Usuário logado no app com **OneSignal** funcionando (`login` com UID)
- [ ] Cron configurado (se quiser lembrete 15 min)

---

## Problemas comuns

| Problema | O que fazer |
|----------|-------------|
| Render: **Build failed** | Veja os logs; confira se **Root Directory** é `relay-server`. |
| Render: **Application failed to respond** | Veja **Logs**; muitas vezes JSON do Firebase com aspas quebradas ao colar — cole de novo o JSON inteiro. |
| App não notifica | URL correta no `app_constants`? Usuário aceitou notificação? OneSignal com FCM no Android configurado? |
| 403 no `/v1/notify` | Token Firebase expirado ou usuário não pertence ao `tenantId` do agendamento. |
| Lembretes não chegam | Cron com URL e `key=` exatamente iguais ao `CRON_SECRET`. |

---

## Resumo em uma frase

Você coloca o **relay** no **Render**, preenche **Firebase JSON + OneSignal + CRON_SECRET**, copia a **URL** para o **`app_constants`**, e o app passa a mandar notificações **sem usar Cloud Functions do Google**.
