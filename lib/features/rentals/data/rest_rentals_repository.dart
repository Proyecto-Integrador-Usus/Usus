import 'dart:convert';
import 'dart:math';

import '../../../core/network/api_client.dart';
import '../../../core/storage/local_catalog_store.dart';
import '../../cart/data/cart_controller.dart';
import '../../cart/domain/cart_item.dart';
import '../../catalog/domain/rental_product.dart';
import '../domain/owner_rental_summary.dart';
import '../domain/rental_order.dart';
import '../domain/rental_period.dart';

typedef Json = Map<String, dynamic>;

class RestRentalsRepository {
  RestRentalsRepository(this.client, this.store, this.account);
  final ApiClient client;
  final LocalCatalogStore store;
  final String account;

  String get _cache => 'usus.rentals.v1.${client.baseUrl}.$account';
  Uri _uri(String path) =>
      Uri.parse('${client.baseUrl.replaceFirst(RegExp(r'/+$'), '')}/$path');

  Future<List<RentalOrder>> cached() async {
    final raw = await store.readAccountData(_cache);
    return raw == null ? [] : _decode(jsonDecode(raw) as List);
  }

  Future<List<RentalOrder>> refresh() async {
    final data = await Future.wait([
      for (final path in ['rentals/history', 'payments', 'shipments'])
        client.getJson(_uri(path)),
    ]);
    final payments = {for (final p in data[1] as List) p['id_renta']: p};
    final shipments = {for (final s in data[2] as List) s['id_renta']: s};
    final rows = [
      for (final r in data[0] as List)
        {
          ...r as Json,
          'payment': payments[r['id_renta']],
          'shipment': shipments[r['id_renta']],
        },
    ];
    final orders = _decode(rows);
    await store.writeAccountData(_cache, jsonEncode(rows));
    return orders;
  }

  static String _uuid() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final s = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
  }

  Future<int> checkout(
    List<CartItem> items,
    DeliveryMethod delivery,
    String address,
    String instructions,
    PaymentMethod method,
    double total, {
    String zone = 'Centro',
  }) async {
    final today = DateTime.now();
    final lines = <Json>[];
    for (final item in items) {
      final id = int.tryParse(item.product.id);
      if (id == null) {
        throw const ApiException(
          'Selecciona un artículo del catálogo en línea.',
        );
      }
      final period =
          item.period ??
          RentalPeriod(
            today,
            DateTime(today.year, today.month, today.day + item.days - 1),
          );
      lines.add({
        'id_articulo': id,
        'zona': item.product.zona,
        'cantidad': item.quantity,
        ...period.toJson(),
      });
    }
    final payload = {
      'items': lines,
      'tipo_envio': delivery == DeliveryMethod.pickup
          ? 'recoleccion_sucursal'
          : 'domicilio',
      'zona_entrega': zone,
      'direccion': address,
      'instrucciones': instructions,
      'metodo_pago': switch (method) {
        PaymentMethod.card => 'tarjeta',
        PaymentMethod.cash => 'efectivo',
        PaymentMethod.transfer => 'spei',
      },
      'total': total.toStringAsFixed(2),
    };
    final key = await _requestKey('$_cache.checkout', payload);
    final response = await client.postJson(_uri('rentals/checkout'), {
      ...payload,
      'solicitud': key,
    }) as Json;
    return (response['rentas'] as List).first as int;
  }

  Future<String> _requestKey(String draftKey, Json payload) async {
    final fingerprint = jsonEncode(payload);
    final pending =
        jsonDecode(await store.readAccountData(draftKey) ?? '{}') as Json;
    final key = pending['payload'] == fingerprint
        ? pending['key'] as String
        : _uuid();
    await store.writeAccountData(
      draftKey,
      jsonEncode({'key': key, 'payload': fingerprint}),
    );
    return key;
  }

  Future<void> finishCheckout() =>
      store.writeAccountData('$_cache.checkout', '{}');

  Future<List<OwnerRentalSummary>> fetchOwnerRentals() async {
    final rows = await client.getJson(_uri('rentals/owner')) as List;
    return rows
        .cast<Json>()
        .map(OwnerRentalSummary.fromJson)
        .toList(growable: false);
  }

  Future<void> transitionShipmentById(
    int shipmentId,
    String targetState, {
    String guiaDevolucion = '',
  }) async {
    await client.postJson(_uri('shipments/$shipmentId/status'), {
      'estado': targetState,
      if (guiaDevolucion.trim().isNotEmpty)
        'guia_devolucion': guiaDevolucion.trim(),
    });
  }

  Future<void> advance(RentalOrder order, ShipmentStage stage) async {
    final state = switch (stage) {
      ShipmentStage.inTransit => 'en_camino',
      ShipmentStage.delivered => 'entregado',
      ShipmentStage.returning => 'devolucion_en_camino',
      ShipmentStage.completed => 'devolucion_recibida',
      ShipmentStage.preparing => throw StateError('Transición inválida'),
    };
    await client.postJson(_uri('shipments/${order.shipment.idEnvio}/status'), {
      'estado': state,
    });
  }

  Future<void> review(RentalOrder order, int rating, String comment) async {
    await client.postJson(_uri('reviews'), {
      ..._rental(order),
      'calificacion': rating,
      'comentario': comment,
    });
  }

  Future<void> report(
    RentalOrder order,
    String type,
    String description,
  ) async {
    final code = switch (type) {
      'Artículo dañado o defectuoso' => 'dano_articulo',
      'Retraso en entrega' => 'retraso_entrega',
      'Problema con el pago' => 'cobro_indebido',
      _ => 'otro',
    };
    final payload = {
      ..._rental(order),
      'tipo': code,
      'descripcion': description,
    };
    final draftKey = '$_cache.report.${order.idRenta}';
    await client.postJson(_uri('reports'), {
      ...payload,
      'solicitud': await _requestKey(draftKey, payload),
    });
    await store.writeAccountData(draftKey, '{}');
  }

  Json _rental(RentalOrder order) => {
    'id_renta': int.parse(order.idRenta),
    'zona': order.items.first.product.zona,
  };

  List<RentalOrder> _decode(List rows) =>
      rows.cast<Json>().map(_order).toList();

  RentalOrder _order(Json r) {
    final p = r['payment'] as Json? ?? {};
    final s = r['shipment'] as Json? ?? {};
    final date = DateTime.parse(r['fecha_registro']).toLocal();
    DateTime time(dynamic value) =>
        value == null ? date : DateTime.parse(value).toLocal();
    double number(dynamic value) => double.tryParse('$value') ?? 0;
    final period = RentalPeriod(
      DateTime.parse(r['fecha_inicio']),
      DateTime.parse(r['fecha_fin']),
    );
    final item = CartItem(
      period: period,
      quantity: r['cantidad'] ?? 1,
      product: RentalProduct.fromJson({
        'id': r['id_articulo'],
        'name': r['nombre'],
        'zona': r['zona'],
        'category': r['category'],
        'location': r['ubicacion'],
        'image_url': r['image_url'],
        'price_per_day': number(r['precio_dia_pactado']),
      }),
    );
    final stage = r['estado'] == 'finalizada'
        ? ShipmentStage.completed
        : switch (s['estado']) {
            'en_camino' || 'listo_para_recoger' => ShipmentStage.inTransit,
            'entregado' || 'recolectado' => ShipmentStage.delivered,
            'devolucion_en_camino' => ShipmentStage.returning,
            'devolucion_recibida' => ShipmentStage.completed,
            _ => r['estado'] == 'en_curso'
                ? ShipmentStage.delivered
                : ShipmentStage.preparing,
          };
    final review = r['review'] as Json?;
    return RentalOrder(
      idRenta: r['id_renta'].toString(),
      createdAt: date,
      items: [item],
      rentalSubtotal: item.subtotal,
      shippingCost: number(s['costo']),
      depositTotal: number(r['deposito_pactado']),
      totalAmount: number(r['monto_total']),
      serverStatus: r['estado'],
      canAdvanceShipment:
          s['id_envio'] != null &&
          r['estado'] != 'cancelada' &&
          (s['es_propietario'] == true ||
              stage == ShipmentStage.inTransit ||
              stage == ShipmentStage.delivered),
      payment: RentalPayment(
        idPago: p['id_pago']?.toString() ?? 'Sin registro',
        monto: number(p['monto']),
        metodoPago: switch (p['metodo_pago']) {
          'spei' => PaymentMethod.transfer,
          'efectivo' || 'oxxo' => PaymentMethod.cash,
          _ => PaymentMethod.card,
        },
        fechaPago: time(p['fecha_pago']),
        estado: p['estado'] ?? 'Sin registro',
        detalleResumen: p['metodo_pago'] ?? '',
      ),
      shipment: RentalShipment(
        idEnvio: s['id_envio']?.toString() ?? 'Sin registro',
        deliveryMethod: s['tipo_envio'] == 'domicilio'
            ? DeliveryMethod.delivery
            : DeliveryMethod.pickup,
        direccion: s['direccion'] ?? '',
        costo: number(s['costo']),
        fechaEnvio: time(s['fecha_envio']),
        fechaEntregaEstimada: s['fecha_entrega'] == null
            ? null
            : time(s['fecha_entrega']),
        stage: stage,
        codigoSeguimiento: s['id_envio']?.toString() ?? 'Sin asignar',
        zonaNodo: s['zona_entrega'] ?? r['zona'],
        repartidor: 'Sin asignar',
        deliveryInstructions: s['instrucciones'] ?? '',
        timeline: [
          ShipmentEvent(
            title: 'Renta registrada',
            detail: 'Folio ${r['id_renta']}',
            timestamp: date,
          ),
        ],
      ),
      review: review == null
          ? null
          : RentalReview(
              idResena: '${review['id_resena']}',
              calificacion: review['calificacion'],
              comentario: review['comentario'],
              fecha: time(review['fecha']),
            ),
      reports: [
        for (final report in r['reports'] ?? [])
          RentalReport(
            idReporte: '${report['id_reporte']}',
            idUsuario: '${report['id_usuario']}',
            tipo: report['tipo'],
            descripcion: report['descripcion'],
            fecha: time(report['fecha']),
            estado: report['estado'],
          ),
      ],
    );
  }
}
