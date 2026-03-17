# App Check na Web (reCAPTCHA v3) – Configuração definitiva

O App Check protege Auth, Firestore e Storage contra abuso. Na web usamos **reCAPTCHA v3** (invisível para o usuário).

## 1. Criar chaves reCAPTCHA v3

1. Acesse [Google reCAPTCHA Admin](https://www.google.com/recaptcha/admin/create).
2. **Label:** ex. `Bellory Web`.
3. **Tipo:** escolha **reCAPTCHA v3**.
4. **Domínios:** adicione:
   - Seu domínio de produção (ex. `bellory-a9b94.web.app`, `seudominio.com`).
   - Opcional: `localhost` se quiser que o App Check rode ao testar com `flutter run -d chrome` (o app hoje **desativa** App Check em localhost para evitar erro de rede em desenvolvimento).
5. Aceite os termos e clique em **Enviar**.
6. Anote:
   - **Chave do site** (Site key) → usada no app Flutter.
   - **Chave secreta** (Secret key) → usada só no Firebase Console.

## 2. Registrar o app Web no Firebase App Check

1. Abra [Firebase Console](https://console.firebase.google.com) → projeto **bellory-a9b94**.
2. Menu **App Check** (Build > App Check).
3. Na seção **Apps**, localize o app **Web** (ou clique em **Registrar** e selecione a plataforma Web).
4. Provedor: **reCAPTCHA v3**.
5. Cole a **Chave secreta** (Secret key) do reCAPTCHA que você criou no passo 1.
6. Salve. O Firebase vai associar essa chave secreta à chave do site que você vai usar no código.

## 3. Colocar a chave do site no app

A **chave do site** (pública) pode ficar no código ou ser passada no build.

### Opção A – Constante no código (recomendado para começar)

1. Abra `lib/core/constants/app_check_constants.dart`.
2. Substitua o valor de `_defaultRecaptchaSiteKey` pela sua **chave do site**:

```dart
static const String _defaultRecaptchaSiteKey = 'SUA_CHAVE_DO_SITE_AQUI';
```

3. Salve. O App Check na web será ativado automaticamente quando a chave não estiver vazia.

### Opção B – Build com `--dart-define` (CI ou sem commitar a chave)

Não altere `_defaultRecaptchaSiteKey` (deixe vazio). No build ou run:

```bash
flutter build web --dart-define=BELLORY_RECAPTCHA_SITE_KEY=SUA_CHAVE_DO_SITE
flutter run -d chrome --dart-define=BELLORY_RECAPTCHA_SITE_KEY=SUA_CHAVE_DO_SITE
```

## 4. Ativar a aplicação (enforcement)

- No **App Check** do Firebase Console você pode ver métricas antes de exigir o token.
- Quando estiver estável, em cada produto (Authentication, Firestore, Storage) ative **Enforcement** para passar a rejeitar requisições sem App Check válido.

## 5. Resumo de arquivos

| Onde | O quê |
|------|--------|
| `lib/core/constants/app_check_constants.dart` | Chave do site (constante ou via `BELLORY_RECAPTCHA_SITE_KEY`) |
| `lib/main.dart` | Ativa App Check; na web usa a chave acima; se vazia, não ativa (evita erro de rede) |
| Firebase Console > App Check | Chave **secreta** reCAPTCHA v3 e enforcement |

Se a chave do site estiver vazia, o App Check **não** é ativado na web (login e demais chamadas funcionam normalmente). Quando você configurar a chave aqui e no Console, o App Check passa a valer na web.

---

## Erro "network AuthError" no host (produção)

Se o login na web em produção (ex. `bellory-a9b94.web.app`) falhar com "A network AuthError...", confira:

1. **Firebase Console > Authentication > Settings > Authorized domains**  
   Verifique se o domínio do app está na lista (ex. `bellory-a9b94.web.app`). Se não estiver, clique em **Add domain** e adicione.

2. **App Check desativado na web (temporário)**  
   Em `lib/main.dart` a constante `enableAppCheckOnWeb` está em `false`, então o App Check **não** roda na web e o login deve funcionar. Depois de conferir domínios autorizados e a chave secreta no App Check, você pode mudar para `true` para reativar.
