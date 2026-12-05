import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

Future<String> downloadExportFile(String url, String filename) async {
  final response = await http.get(Uri.parse(url));
  if (response.statusCode != 200) {
    throw Exception('Error ${response.statusCode} al descargar $filename');
  }
  final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
  final downloads = home != null ? Directory(p.join(home, 'Downloads')) : null;
  final dir = (downloads != null && downloads.existsSync())
      ? downloads
      : Directory.systemTemp;
  final file = File(p.join(dir.path, filename));
  await file.writeAsBytes(response.bodyBytes);
  return 'Guardado en: ${file.path}';
}
