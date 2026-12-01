import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usus/core/storage/local_catalog_store.dart';
import 'package:usus/features/catalog/data/offline_first_catalog_repository.dart';
import 'package:usus/features/catalog/data/rest_catalog_repository.dart';

void main() {
  test('OfflineFirstCatalogRepository guarda en local y recupera ante error de red', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final localStore = LocalCatalogStore(preferences: prefs);

    var failNetwork = false;
    final remote = RestCatalogRepository(
      baseUrl: 'http://localhost:8000/api/v1',
      getJson: (_) async {
        if (failNetwork) {
          throw Exception('Sin conexión');
        }
        return [
          {
            'id': '101',
            'name': 'Tablón Plegable 2.4m',
            'category': 'party',
            'price_per_day': 180.0,
            'location': 'Zona Centro, Aguascalientes',
            'rating': 4.8,
            'image_url': '',
          },
        ];
      },
    );

    final repo = OfflineFirstCatalogRepository(
      remote: remote,
      localStore: localStore,
    );

    final onlineProducts = await repo.getProducts();
    expect(onlineProducts, hasLength(1));
    expect(onlineProducts.first.name, 'Tablón Plegable 2.4m');

    failNetwork = true;
    final offlineProducts = await repo.getProducts();
    expect(offlineProducts, hasLength(1));
    expect(offlineProducts.first.id, '101');
  });
}
