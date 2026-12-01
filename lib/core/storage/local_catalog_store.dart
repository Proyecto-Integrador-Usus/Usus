import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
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
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  Future<Database> _openDatabase() async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'usus_local.db');
    _db = await openDatabase(
      fullPath,
      version: 2,
      onUpgrade: (db, old, _) async {
        if (old < 2) await _createAccountCache(db);
      },
      onCreate: (db, version) async {
        await _createAccountCache(db);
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

  static Future<void> _createAccountCache(Database db) => db.execute(
    'CREATE TABLE account_cache (name TEXT PRIMARY KEY, value TEXT NOT NULL)',
  );

  Future<String?> readAccountData(String key) async {
    if (_supportsSqflite) {
      final rows = await (await _openDatabase()).query(
        'account_cache',
        columns: ['value'],
        where: 'name = ?',
        whereArgs: [key],
      );
      return rows.isEmpty ? null : rows.single['value'] as String;
    }
    return (_prefs ?? await SharedPreferences.getInstance()).getString(key);
  }

  Future<void> writeAccountData(String key, String value) async {
    if (_supportsSqflite) {
      await (await _openDatabase()).insert('account_cache', {
        'name': key,
        'value': value,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } else {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      if (!await prefs.setString(key, value)) {
        throw StateError('No se pudo guardar la información local.');
      }
    }
  }

  Future<void> saveProducts(List<RentalProduct> products) async {
    if (_supportsSqflite) {
      final db = await _openDatabase();
      final now = DateTime.now().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        await txn.delete('cached_products');
        for (final product in products) {
          await txn.insert('cached_products', {
            'id': product.id,
            'payload_json': jsonEncode(product.toJson()),
            'updated_at': now,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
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
      final rows = await db.query(
        'cached_products',
        orderBy: 'updated_at DESC',
      );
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
