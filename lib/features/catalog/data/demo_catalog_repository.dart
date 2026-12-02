import 'package:flutter/material.dart';

import '../domain/rental_product.dart';
import 'catalog_repository.dart';

class DemoCatalogRepository extends CatalogRepository {
  final List<RentalProduct> _products = List.of(demoProducts);

  @override
  Future<List<RentalProduct>> getProducts() async =>
      List.unmodifiable(_products);

  final _byOwner = <String, List<RentalProduct>>{};

  @override
  Future<List<RentalProduct>> getMyProducts(String accountEmail) async =>
      List.unmodifiable(_byOwner[accountEmail.trim().toLowerCase()] ?? []);

  @override
  Future<RentalProduct> publishFor(String accountEmail, RentalProduct product) async {
    final created = await addProduct(RentalProduct.fromJson({...product.toJson(), 'owner_email':accountEmail.trim().toLowerCase()}));
    (_byOwner[accountEmail.trim().toLowerCase()] ??= []).insert(0, created);
    return created;
  }

  @override
  Future<void> deleteProduct(String accountEmail, String id) async {
    final mine = _byOwner[accountEmail.trim().toLowerCase()];
    if (mine == null || !mine.any((product) => product.id == id)) {
      throw StateError('Publicación no encontrada');
    }
    mine.removeWhere((product) => product.id == id);
    _products.removeWhere((product) => product.id == id);
  }

  @override
  Future<RentalProduct> editProduct(String accountEmail, RentalProduct product) async {
    final mine = _byOwner[accountEmail.trim().toLowerCase()];
    final index = mine?.indexWhere((item) => item.id == product.id) ?? -1;
    if (mine == null || index < 0) throw StateError('Publicación no encontrada');
    product = RentalProduct.fromJson({...product.toJson(),'owner_email':accountEmail.trim().toLowerCase()});
    mine[index] = product;
    _products[_products.indexWhere((item) => item.id == product.id)] = product;
    return product;
  }

  @override
  Future<RentalProduct> addProduct(RentalProduct product) async {
    _products.insert(0, product);
    return product;
  }
}

const demoProducts = <RentalProduct>[
  RentalProduct(
    id: 'p-001',
    pickupAddress: 'Calle de muestra 10, Centro, Aguascalientes',
    name: 'Taladro percutor profesional',
    description: 'Para perforar madera o mampostería. Incluye empuñadura auxiliar y estuche de transporte.',
    category: RentalCategory.construction,
    pricePerDay: 180,
    location: 'Roma Norte, CDMX',
    rating: 4.9,
    imageUrl: 'https://images.unsplash.com/photo-1504148455328-c376907d081c?auto=format&fit=crop&w=900&q=80',
    imageIcon: Icons.handyman_rounded,
    isPopular: true,
  ),
  RentalProduct(
    id: 'p-002',
    name: 'Carpa para evento · 6 × 3 m',
    description: 'Carpa de seis por tres metros para dar sombra en eventos. Incluye estructura, cubierta y bolsa de transporte.',
    category: RentalCategory.party,
    pricePerDay: 850,
    location: 'Del Valle, CDMX',
    rating: 5.0,
    imageUrl: 'https://images.unsplash.com/photo-1519167758481-83f550bb49b3?auto=format&fit=crop&w=900&q=80',
    imageIcon: Icons.celebration_rounded,
    isPopular: true,
  ),
  RentalProduct(
    id: 'p-003',
    name: 'Hidrolavadora de alta presión',
    description: 'Para lavar patios y superficies exteriores. Incluye manguera y pistola de presión.',
    category: RentalCategory.plumbing,
    pricePerDay: 320,
    location: 'Coyoacán, CDMX',
    rating: 4.8,
    imageUrl: 'https://images.unsplash.com/photo-1607400201515-c2c41c07d307?auto=format&fit=crop&w=900&q=80',
    imageIcon: Icons.water_drop_rounded,
  ),
  RentalProduct(
    id: 'p-004',
    name: 'Bocina amplificada con micrófono',
    description: 'Equipo de sonido para reuniones. Incluye micrófono y cable de alimentación.',
    category: RentalCategory.audio,
    pricePerDay: 490,
    location: 'Narvarte, CDMX',
    rating: 4.9,
    imageUrl: 'https://images.unsplash.com/photo-1593078166034-9e3b6b8a7c35?auto=format&fit=crop&w=900&q=80',
    imageIcon: Icons.speaker_rounded,
  ),
  RentalProduct(
    id: 'p-005',
    name: 'Rotomartillo SDS Plus',
    description: 'Rotomartillo para trabajos en concreto. Incluye empuñadura lateral y maletín.',
    category: RentalCategory.construction,
    pricePerDay: 240,
    location: 'Condesa, CDMX',
    rating: 4.7,
    imageUrl: 'https://images.unsplash.com/photo-1581147036324-c1c89c2c8a4d?auto=format&fit=crop&w=900&q=80',
    imageIcon: Icons.construction_rounded,
  ),
  RentalProduct(
    id: 'p-006',
    name: 'Juego de mesas y sillas (10 personas)',
    description: 'Conjunto de mesas y sillas plegables con espacio para diez personas.',
    category: RentalCategory.party,
    pricePerDay: 560,
    location: 'Escandón, CDMX',
    rating: 4.8,
    imageUrl: 'https://images.unsplash.com/photo-1511795409834-ef04bbd61622?auto=format&fit=crop&w=900&q=80',
    imageIcon: Icons.chair_alt_rounded,
  ),
  RentalProduct(
    id: 'p-007',
    name: 'Desbrozadora para jardín',
    description: 'Desbrozadora para recortar pasto y maleza en bordes de jardín. Incluye arnés.',
    category: RentalCategory.gardening,
    pricePerDay: 390,
    location: 'San Ángel, CDMX',
    rating: 4.6,
    imageUrl: 'https://images.unsplash.com/photo-1599685315640-7ec6f22d4a5b?auto=format&fit=crop&w=900&q=80',
    imageIcon: Icons.yard_rounded,
  ),
  RentalProduct(
    id: 'p-008',
    name: 'Escalera de extensión de 7 m',
    description: 'Escalera extensible de dos tramos para trabajos de mantenimiento.',
    category: RentalCategory.tools,
    pricePerDay: 210,
    location: 'Portales, CDMX',
    rating: 4.9,
    imageUrl: 'https://images.unsplash.com/photo-1581578731548-c64695cc6952?auto=format&fit=crop&w=900&q=80',
    imageIcon: Icons.hardware_rounded,
  ),
];
