# Assinatura de release (Android) – Bellory

Para publicar o app na Google Play Store, é necessário assinar o AAB com um keystore de release.

## 1. Criar o keystore (uma vez)

No terminal, execute (substitua os valores entre `<>`):

```bash
keytool -genkey -v -keystore bellory-release.keystore -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

- **keystore**: nome do arquivo (ex.: `bellory-release.keystore`). Guarde em local seguro e faça backup.
- **alias**: use `upload` (recomendado pela Play Console) ou outro; anote o nome.
- O keytool pedirá senha do keystore, senha da chave e dados do “proprietário”. Use dados reais ou consistentes.

**Exemplo no Windows (PowerShell):**
```powershell
keytool -genkey -v -keystore $env:USERPROFILE\bellory-release.keystore -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

**Exemplo no macOS/Linux:**
```bash
keytool -genkey -v -keystore ~/bellory-release.keystore -alias upload -keyalg RSA -keysize 2048 -validity 10000
```

## 2. Criar key.properties

Na pasta **android** do projeto (ao lado de `app/`), crie o arquivo `key.properties` (não faça commit):

```properties
storePassword=SUA_SENHA_DO_KEYSTORE
keyPassword=SUA_SENHA_DA_CHAVE
keyAlias=upload
storeFile=CAMINHO_ABSOLUTO_PARA_O_ARQUIVO.keystore
```

- **storeFile**: caminho completo até o arquivo `.keystore`. No Windows use barras duplas ou path normal, ex.: `C:\\Users\\SeuUsuario\\bellory-release.keystore`.

Pode usar como base o arquivo `android/key.properties.example`.

## 3. Gerar o AAB

Na raiz do projeto Flutter:

```bash
flutter build appbundle
```

O AAB assinado estará em: `build/app/outputs/bundle/release/app-release.aab`.

## 4. Importante

- **Backup do keystore**: sem ele você não consegue atualizar o app na Play Store. Guarde o arquivo `.keystore` e as senhas em local seguro.
- **key.properties** já está no `.gitignore` em `android/`. Nunca faça commit desse arquivo nem do `.keystore`.
