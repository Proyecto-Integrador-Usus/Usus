import 'package:flutter/foundation.dart' show debugPrint;

import '../../../core/storage/local_catalog_store.dart';
import '../domain/rental_product.dart';
import 'catalog_repository.dart';
import 'demo_catalog_repository.dart';
import 'rest_catalog_repository.dart';

/// Combina API REST remota con caché local (`sqflite` en móvil) y respaldo demo.
class OfflineFirstCatalogRepository extends CatalogRepository {
  OfflineFirstCatalogRepository({
    required this.remote,
    required this.localStore,
    CatalogRepository? fallback,
  }) : _fallback = fallback ?? DemoCatalogRepository();

  final RestCatalogRepository remote;
  final LocalCatalogStore localStore;
  final CatalogRepository _fallback;

  @override
  Future<List<RentalProduct>> getMyProducts(String accountEmail) =>
      remote.getMyProducts(accountEmail);

  @override
  Future<List<RentalProduct>> getProducts() async {
    try {
      final remoteProducts = await remote.getProducts();
      try {
        await localStore.saveProducts(remoteProducts);
      } catch (cacheError) {
        debugPrint('Error guardando caché local: $cacheError');
      }
      return remoteProducts;
    } catch (error) {
      debugPrint('Error cargando catálogo remoto: $error');
      final cached = await localStore.loadProducts();
      if (cached.isNotEmpty) return cached;
      return _fallback.getProducts();
    }
  }

  @override
  Future<RentalProduct> addProduct(RentalProduct product) async {
    try {
      final created = await remote.addProduct(product);
      final current = await localStore.loadProducts();
      await localStore.saveProducts([created, ...current]);
      return created;
    } catch (_) {
      final saved = await _fallback.addProduct(product);
      final current = await localStore.loadProducts();
      await localStore.saveProducts([saved, ...current]);
      return saved;
    }
  }
}
