import '../domain/rental_product.dart';

/// Contrato del catálogo. La implementación de demo se puede sustituir por un
/// cliente REST sin acoplar la interfaz al backend ni a la base de datos.
abstract class CatalogRepository {
  Future<List<RentalProduct>> getProducts();
  Future<List<RentalProduct>> getMyProducts(String accountEmail);
  // El servidor identifica al propietario mediante el JWT. La demo usa su cuenta local.
  Future<RentalProduct> publishFor(String accountEmail, RentalProduct product) =>
      addProduct(product);

  Future<void> deleteProduct(String accountEmail, String id);

  Future<RentalProduct> editProduct(String accountEmail, RentalProduct product);

  Future<RentalProduct> addProduct(RentalProduct product);

  Future<List<Map<String, dynamic>>> getProductReviews(String productId) async =>
      const [];
}
