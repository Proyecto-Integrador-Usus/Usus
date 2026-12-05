// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

Future<String> downloadExportFile(String url, String filename) async {
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  return 'Descarga iniciada: $filename';
}
