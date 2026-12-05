import 'dart:convert';

import '../domain/rental_product.dart';
import 'catalog_repository.dart';

/// The transport stays injectable so the app can use `http`, Dio, or another
/// platform-aware HTTP client without making the UI depend on that package.
typedef JsonGet = Future<Object?> Function(Uri uri);
typedef JsonPost = Future<Object?> Function(
  Uri uri,
  Map<String, dynamic> body,
);

class RestCatalogRepository extends CatalogRepository {
  RestCatalogRepository({
    required this.baseUrl,
    required this.getJson,
    this.postJson,
    this.deleteJson,
  });

  final String baseUrl;
  final JsonGet getJson;
  final JsonPost? postJson;
  final Future<void> Function(Uri)? deleteJson;

  @override
  Future<void> deleteProduct(String accountEmail, String id) async {
    final send = deleteJson;
    if (send == null) throw StateError('Falta el transporte DELETE');
    final base = baseUrl.replaceFirst(RegExp(r'/+$'), '');
    await send(Uri.parse('$base/products/${Uri.encodeComponent(id)}'));
  }

  @override
  Future<List<RentalProduct>> getProducts() => _list('products');

  @override
  Future<List<RentalProduct>> getMyProducts(String accountEmail) =>
      _list('products/mine');

  Future<List<RentalProduct>> _list(String path) async {
    final normalizedBaseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final response = await getJson(Uri.parse('$normalizedBaseUrl/$path'));
    final decoded = response is String ? jsonDecode(response) : response;
    final items = decoded is List
        ? decoded
        : decoded is Map<String, dynamic>
        ? decoded['items']
        : null;
    if (items is! List) {
      throw const FormatException(
        'La API debe devolver una lista o un objeto con la propiedad "items".',
      );
    }
    return items
        .whereType<Map<String, dynamic>>()
        .map(RentalProduct.fromJson)
        .toList(growable: false);
  }

  @override
  Future<RentalProduct> editProduct(String accountEmail, RentalProduct product) =>
      _save(product, 'products/${product.id}/edit');

  @override
  Future<RentalProduct> addProduct(RentalProduct product) => _save(product, 'products');

  Future<RentalProduct> _save(RentalProduct product, String path) async {
    final post = postJson;
    if (post == null) {
      throw UnimplementedError(
        'Configura postJson para publicar artículos en la API REST.',
      );
    }
    final normalizedBaseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final body = product.toJson();
    // La primera foto de la galería es la portada. Enviar sus bytes una sola vez.
    if (product.imageUrl.startsWith('data:')) body['image_url'] = '';
    final response = await post(
      Uri.parse('$normalizedBaseUrl/$path'),
      body,
    );
    final decoded = response is String ? jsonDecode(response) : response;
    if (decoded is Map<String, dynamic>) {
      return RentalProduct.fromJson(decoded);
    }
    return product;
  }

  @override
  Future<List<Map<String, dynamic>>> getProductReviews(String productId) async {
    final normalizedBaseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');
    final response = await getJson(
      Uri.parse('$normalizedBaseUrl/products/${Uri.encodeComponent(productId)}/reviews'),
    );
    final decoded = response is String ? jsonDecode(response) : response;
    if (decoded is List) {
      return decoded.whereType<Map<String, dynamic>>().toList(growable: false);
    }
    return const [];
  }
}
