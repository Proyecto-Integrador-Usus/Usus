// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

String readRouteHash() {
  final raw = web.window.location.hash;
  if (raw.startsWith('#')) return raw.substring(1);
  return raw;
}

void writeRouteHash(String path) {
  final normalized = path.startsWith('/') ? path : '/$path';
  web.window.history.replaceState(null, '', '#$normalized');
}
