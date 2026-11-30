import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:usus/features/catalog/data/catalog_api_config.dart';
import 'package:usus/features/catalog/data/rest_catalog_repository.dart';
import 'package:usus/features/catalog/domain/rental_product.dart';
import 'package:usus/features/catalog/presentation/product_photo.dart';

void main() {
  test(
    'La selección usa los bytes y conserva el orden de portada y galería',
    () async {
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jGZkAAAAASUVORK5CYII=',
      );
      final picked = XFile.fromData(bytes, name: 'foto.png');
      final source = await readPickedPhoto(picked);
      expect((productPhotoProvider(source) as MemoryImage).bytes, bytes);
      final ref = '/api/v1/product-images/${'a' * 64}';
      const external = 'https://example.org/otro.jpg';
      final repo = RestCatalogRepository(
        baseUrl: CatalogApiConfig.baseUrl,
        getJson: (_) async => [],
        postJson: (_, body) async {
          expect(body['image_urls'], [source, external]);
          expect(body['image_url'], '');
          return {
            ...body,
            'image_url': ref,
            'image_urls': [ref, external],
          };
        },
      );
      final product = await repo.addProduct(
        RentalProduct.fromJson({
          'id': '1',
          'image_url': source,
          'image_urls': [source, external],
        }),
      );
      expect(product.gallery, [ref, external]);
      final cover = productPhotoProvider(product.imageUrl) as NetworkImage;
      expect(
        cover.url,
        '${CatalogApiConfig.baseUrl}/product-images/${'a' * 64}',
      );
      expect(productPhotoProvider(external), isA<NetworkImage>());
      expect(productPhotoProvider('assets/foto.png'), isA<AssetImage>());
      expect(productPhotoProvider('/tmp/foto.png'), isNull);
    },
  );
}
