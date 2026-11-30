import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../features/catalog/domain/rental_product.dart';

/// Persistencia local multiplataforma:
/// - En Android/iOS usa SQLite real (`sqflite`).
/// - En Web y Escritorio usa `SharedPreferences` como respaldo compatible.
class LocalCatalogStore {
  LocalCatalogStore({SharedPreferences? preferences}) : _prefs = preferences;

  static const _prefsKey = 'usus_cached_products_v1';
  final SharedPreferences? _prefs;
  Database? _db;

  bool get _supportsSqflite =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  Future<Database> _openDatabase() async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'usus_local.db');
    _db = await openDatabase(
      fullPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE cached_products (
            id TEXT PRIMARY KEY,
            payload_json TEXT NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  Future<void> saveProducts(List<RentalProduct> products) async {
    if (_supportsSqflite) {
      final db = await _openDatabase();
      final now = DateTime.now().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        await txn.delete('cached_products');
        for (final product in products) {
          await txn.insert(
            'cached_products',
            {
              'id': product.id,
              'payload_json': jsonEncode(product.toJson()),
              'updated_at': now,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      });
      return;
    }

    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final encoded = jsonEncode(products.map((p) => p.toJson()).toList());
    await prefs.setString(_prefsKey, encoded);
  }

  Future<List<RentalProduct>> loadProducts() async {
    if (_supportsSqflite) {
      final db = await _openDatabase();
      final rows = await db.query('cached_products', orderBy: 'updated_at DESC');
      return rows
          .map((r) => jsonDecode(r['payload_json'] as String))
          .whereType<Map<String, dynamic>>()
          .map(RentalProduct.fromJson)
          .toList(growable: false);
    }

    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return const [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(RentalProduct.fromJson)
        .toList(growable: false);
  }
}
