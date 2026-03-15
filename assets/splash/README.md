# Imagem da tela de abertura (splash)

Para usar **outra imagem** na tela que aparece ao abrir o app (e não o ícone do app), substitua os arquivos abaixo.

## Android

- **Arquivo:** `android/app/src/main/res/drawable/splash_logo.png`
- **Tamanho sugerido:** quadrado (512x512 ou 1024x1024 px)
- **Formato:** PNG (fundo transparente ou sólido)

Substitua o arquivo `splash_logo.png` nessa pasta pela sua imagem. A tela de abertura passará a exibi-la centralizada em fundo branco.

## iOS

- **Pasta:** `ios/Runner/Assets.xcassets/LaunchImage.imageset/`
- **Arquivo principal:** `LaunchImage.png`
- **Opcional (retina):** `LaunchImage@2x.png` e `LaunchImage@3x.png`
- **Tamanho sugerido:** 1024x1024 px para o 1x

Substitua o(s) arquivo(s) dentro dessa pasta pela sua imagem. Mantenha os nomes `LaunchImage.png` (e @2x / @3x se usar).

## Resumo

| Plataforma | Onde colocar |
|------------|--------------|
| Android    | `android/app/src/main/res/drawable/splash_logo.png` |
| iOS        | `ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage.png` (e @2x, @3x se quiser) |

O ícone do app (launcher/Home) continua sendo configurado em `assets/icon/`; a splash é independente.
