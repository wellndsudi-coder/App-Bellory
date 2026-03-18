# Verificação automática de atualização

O app verifica automaticamente no Firestore se há uma versão mais nova. A checagem roda após a primeira tela carregar (web, Android e iOS).

## Configuração no Firestore

Crie (ou edite) o documento na coleção **platform_config** com ID **app_version**:

| Campo            | Tipo   | Obrigatório | Descrição |
|------------------|--------|-------------|-----------|
| minVersion       | string | Não         | Versão mínima obrigatória (ex: `"1.0.1"`). Se o app estiver abaixo, o usuário vê "Atualização obrigatória" e precisa atualizar. |
| latestVersion    | string | Não         | Última versão disponível (ex: `"1.0.1"`). Se o app estiver abaixo, o usuário vê "Nova versão disponível" (pode ignorar). |
| androidStoreUrl  | string | Não         | Link da Play Store (ex: `https://play.google.com/store/apps/details?id=com.bellory.app`). |
| iosStoreUrl      | string | Não         | Link da App Store. |

**Exemplo (Firestore Console):**

- Coleção: `platform_config`
- Documento: `app_version`
- Campos:
  - `minVersion` = `"1.0.0"`
  - `latestVersion` = `"1.0.1"`
  - `androidStoreUrl` = `"https://play.google.com/store/apps/details?id=SEU_PACOTE"`
  - `iosStoreUrl` = `"https://apps.apple.com/app/idSEU_ID"`

## Comportamento

- **Web:** se houver versão nova, o diálogo oferece "Recarregar página" para buscar a nova versão.
- **Android / iOS:** o diálogo oferece "Atualizar" e abre o link da loja (androidStoreUrl ou iosStoreUrl).
- Se o documento `app_version` não existir ou estiver vazio, nenhum aviso é exibido.
- A comparação de versão é semântica (ex: `1.0.0` < `1.0.1`).

## Regras do Firestore

A coleção `platform_config` na raiz do banco deve permitir **leitura para todos** (para a checagem funcionar antes do login) e **escrita apenas para autenticados**. As regras em `firestore.rules` já incluem isso.
