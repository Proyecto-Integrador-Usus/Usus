import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usus/core/network/api_client.dart';
import 'package:usus/core/storage/local_catalog_store.dart';
import 'package:usus/features/cart/data/cart_controller.dart';
import 'package:usus/features/cart/domain/cart_item.dart';
import 'package:usus/features/catalog/domain/rental_product.dart';
import 'package:usus/features/rentals/data/rest_rentals_repository.dart';
import 'package:usus/features/rentals/domain/rental_order.dart';
import 'package:usus/features/rentals/domain/rental_period.dart';

void main() {
  test(
    'Reintento de checkout y lectura sin red separados por cuenta',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      SharedPreferences.setMockInitialValues({});
      final store = LocalCatalogStore(
        preferences: await SharedPreferences.getInstance(),
      );
      final keys = <String>[];
      final client = ApiClient(
        baseUrl: 'http://example.test/api/v1',
        httpClient: MockClient((req) async {
          if (req.method == 'POST') {
            final body = jsonDecode(req.body);
            keys.add(body['solicitud']);
            expect(body['items'].single['zona'], 'Sur');
            if (keys.length == 1) throw http.ClientException('Interrumpido');
            return http.Response('{"rentas":[12]}', 201);
          }
          if (req.url.path.endsWith('/history')) {
            return http.Response(
              jsonEncode([
                {
                  'id_renta': 12,
                  'id_articulo': 4,
                  'zona': 'Sur',
                  'fecha_registro': '2026-12-01T10:00:00Z',
                  'fecha_inicio': '2026-12-01',
                  'fecha_fin': '2026-12-02',
                  'precio_dia_pactado': 25,
                  'monto_total': 50,
                  'estado': 'confirmada',
                  'nombre': 'Mesa',
                },
              ]),
              200,
            );
          }
          return http.Response('[]', 200);
        }),
      );
      final repo = RestRentalsRepository(client, store, 'a@example.test');
      final item = CartItem(
        product: RentalProduct.fromJson({'id': 4, 'zona': 'Sur'}),
        period: RentalPeriod(DateTime(2026, 12, 1), DateTime(2026, 12, 2)),
      );
      Future<int> checkout() => repo.checkout(
        [item],
        DeliveryMethod.pickup,
        'Calle prueba',
        '',
        PaymentMethod.cash,
        50,
      );
      await expectLater(checkout(), throwsA(isA<ApiException>()));
      expect(await checkout(), 12);
      expect(keys.first, keys.last);
      expect((await repo.refresh()).single.totalAmount, 50);
      expect(
        (await RestRentalsRepository(
          client,
          store,
          'a@example.test',
        ).cached()).single.items.single.days,
        2,
      );
      expect(
        await RestRentalsRepository(client, store, 'b@example.test').cached(),
        isEmpty,
      );
    },
  );
}
