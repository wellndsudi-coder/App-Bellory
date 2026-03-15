# Trocar Firebase para o projeto definitivo

O app está hoje no projeto **fox-link-dev**. Para usar o projeto Firebase definitivo (produção):

## Opção 1: FlutterFire CLI (recomendado)

O FlutterFire CLI já está instalado neste PC. Se o comando `flutterfire` não for encontrado, adicione ao PATH do Windows:
- `C:\Users\<SEU_USUARIO>\AppData\Local\Pub\Cache\bin`
(ou `%LOCALAPPDATA%\Pub\Cache\bin`)

1. **Na pasta do projeto**, abra o terminal e rode:
   ```bash
   cd e:\ProjetosFlutter\Bellory
   flutterfire configure
   ```

3. **No assistente:**
   - Faça login no Firebase/Google se pedir.
   - Escolha o **projeto definitivo** (produção) na lista.
   - Confirme as plataformas (Android, iOS, Web, etc.).
   - O comando vai gerar/atualizar o arquivo `lib/firebase_options.dart` com as opções do projeto escolhido.

4. **Android:** o FlutterFire pode pedir para baixar o `google-services.json`. Se não atualizar sozinho:
   - No [Firebase Console](https://console.firebase.google.com) → projeto definitivo → Configurações do projeto → seus apps.
   - No app Android, baixe **google-services.json** e substitua o arquivo em:
     `android/app/google-services.json`

5. **iOS:** se você usa iOS:
   - No Firebase Console → projeto definitivo → app iOS → baixe **GoogleService-Info.plist**.
   - Coloque em: `ios/Runner/GoogleService-Info.plist`
   - No Xcode, adicione o arquivo ao target Runner se ainda não estiver.

6. **Rebuild do app:**
   ```bash
   flutter clean
   flutter pub get
   flutter run
   ```

## Opção 2: Troca manual (sem CLI)

1. **Crie ou abra o projeto definitivo** no [Firebase Console](https://console.firebase.google.com).

2. **Registre o app** (se ainda não tiver):
   - Android: package name do app (ex.: `com.bellory.app` ou o que estiver em `android/app/build.gradle`).
   - iOS: bundle ID (ex.: `com.bellory.app` ou o que estiver no Xcode).

3. **Baixe os arquivos de configuração:**
   - **Android:** Project settings → seu app Android → **google-services.json** → salve em `android/app/google-services.json`.
   - **iOS:** Project settings → seu app iOS → **GoogleService-Info.plist** → salve em `ios/Runner/GoogleService-Info.plist`.

4. **Atualize `lib/firebase_options.dart`:**
   - Copie do Firebase Console os valores de **apiKey**, **appId**, **messagingSenderId**, **projectId**, **storageBucket** (e **authDomain** / **measurementId** para web, **iosClientId** / **iosBundleId** para iOS).
   - Substitua no `firebase_options.dart` as constantes `web`, `android`, `ios`, etc., pelos valores do projeto definitivo.

5. Rode `flutter clean`, `flutter pub get` e abra o app de novo.

---

**Importante:** após trocar para o projeto definitivo, os dados (Firestore, Auth, etc.) serão os desse projeto. Se quiser migrar algo do `fox-link-dev`, faça pelo Console ou por export/import conforme a documentação do Firebase.
