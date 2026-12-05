import 'dart:js_interop';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

Future<String> downloadExportFile(
  String url,
  String filename, {
  Map<String, String>? headers,
}) async {
  final response = await http.get(Uri.parse(url), headers: headers);
  if (response.statusCode != 200) {
    throw Exception('Error ${response.statusCode} al descargar $filename');
  }
  final bytes = Uint8List.fromList(response.bodyBytes);
  final blob = web.Blob([bytes.toJS].toJS);
  final blobUrl = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = blobUrl
    ..download = filename
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(blobUrl);
  return 'Descargado: $filename';
}
