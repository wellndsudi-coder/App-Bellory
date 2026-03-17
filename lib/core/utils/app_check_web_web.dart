// Implementação web: usa dart:html para ler o host atual.

import 'dart:html' as html;

String get currentWebHost => html.window.location.host;
