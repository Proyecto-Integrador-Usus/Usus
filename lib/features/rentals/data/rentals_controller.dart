import 'package:flutter/foundation.dart';

import '../../cart/data/cart_controller.dart';
import '../../cart/domain/cart_item.dart';
import '../domain/owner_rental_summary.dart';
import '../domain/rental_order.dart';
import '../domain/rental_period.dart';
import 'rest_rentals_repository.dart';

class RentalsController extends ChangeNotifier {
  RentalsController([this.remote]);
  final RestRentalsRepository? remote;
  bool loading = false;
  String? error;
  bool _disposed = false;
  int _generation = 0;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() async {
    final repo = remote;
    if (repo == null) return;
    final generation = ++_generation;
    loading = true;
    error = null;
    _changed();
    try {
      if (_orders.isEmpty) {
        final cached = await repo.cached();
        if (generation != _generation || _disposed) return;
        _orders.addAll(cached);
        _changed();
      }
      final result = await repo.refresh();
      if (generation != _generation || _disposed) return;
      _orders
        ..clear()
        ..addAll(result);
    } catch (e) {
      if (generation == _generation) error = e.toString();
    } finally {
      if (generation == _generation) {
        loading = false;
        _changed();
      }
    }
  }

  final List<RentalOrder> _orders = [];
  final List<OwnerRentalSummary> _ownerRentals = [];
  bool ownerLoading = false;
  String? ownerError;

  List<RentalOrder> get orders => List.unmodifiable(_orders);
  List<OwnerRentalSummary> get ownerRentals => List.unmodifiable(_ownerRentals);

  Future<void> loadOwnerRentals() async {
    final repo = remote;
    if (repo == null) return;
    ownerLoading = true;
    ownerError = null;
    _changed();
    try {
      final items = await repo.fetchOwnerRentals();
      if (_disposed) return;
      _ownerRentals
        ..clear()
        ..addAll(items);
    } catch (e) {
      ownerError = e.toString();
    } finally {
      ownerLoading = false;
      _changed();
    }
  }

  Future<void> transitionOwnerShipment(
    OwnerRentalSummary rental,
    String targetState,
  ) async {
    final repo = remote;
    final shipmentId = rental.idEnvio;
    if (repo == null || shipmentId == null) return;
    await repo.transitionShipmentById(shipmentId, targetState);
    await loadOwnerRentals();
  }

  RentalOrder? byId(String idRenta) {
    for (final order in _orders) {
      if (order.idRenta == idRenta) return order;
    }
    return null;
  }

  Future<RentalOrder> createOrder({
    required List<CartItem> items,
    required DeliveryMethod deliveryMethod,
    required String address,
    required String zonaNodo,
    required String deliveryInstructions,
    required double rentalSubtotal,
    required double shippingCost,
    required double depositTotal,
    required double totalAmount,
    required PaymentMethod paymentMethod,
    required String paymentDetail,
    required String paymentReference,
  }) async {
    final repo = remote;
    if (repo != null) {
      final id = await repo.checkout(
        items,
        deliveryMethod,
        address,
        deliveryInstructions,
        paymentMethod,
        totalAmount,
        zone: zonaNodo.replaceFirst('Zona ', ''),
      );
      await refresh();
      final order = byId(id.toString());
      if (order == null) {
        throw StateError(
          'Pedido registrado. Reintenta para recuperar su comprobante.',
        );
      }
      await repo.finishCheckout();
      return order;
    }
    final now = DateTime.now();
    final suffix = (now.millisecondsSinceEpoch % 100000).toString().padLeft(
      5,
      '0',
    );
    final idRenta = 'RNT-$suffix';

    final payment = RentalPayment(
      idPago: 'PAG-$suffix',
      monto: totalAmount,
      metodoPago: paymentMethod,
      fechaPago: now,
      estado: paymentMethod == PaymentMethod.cash
          ? 'Pendiente de pago'
          : 'Completado',
      detalleResumen: paymentDetail,
      referencia: paymentReference,
    );

    final isPickup = deliveryMethod == DeliveryMethod.pickup;
    final shipment = RentalShipment(
      idEnvio: 'ENV-$suffix',
      deliveryMethod: deliveryMethod,
      direccion: address,
      costo: shippingCost,
      fechaEnvio: now,
      fechaEntregaEstimada: now.add(Duration(hours: isPickup ? 2 : 5)),
      stage: ShipmentStage.preparing,
      codigoSeguimiento: 'USUS-AGS-$suffix',
      zonaNodo: zonaNodo,
      repartidor: isPickup
          ? 'Entrega directa en punto ($zonaNodo)'
          : 'Carlos Mendoza · Camioneta Nissan NP300',
      deliveryInstructions: deliveryInstructions,
      timeline: [
        ShipmentEvent(
          title: 'Pago registrado (${payment.estado})',
          detail: '${paymentMethod.label} · $paymentDetail',
          timestamp: now,
        ),
        ShipmentEvent(
          title: ShipmentStage.preparing.label,
          detail: isPickup
              ? 'El arrendador prepara tu pedido en $zonaNodo.'
              : 'Asignado al nodo $zonaNodo para revisión y carga.',
          timestamp: now,
        ),
      ],
    );

    final order = RentalOrder(
      idRenta: idRenta,
      createdAt: now,
      items: List.unmodifiable(items),
      rentalSubtotal: rentalSubtotal,
      shippingCost: shippingCost,
      depositTotal: depositTotal,
      totalAmount: totalAmount,
      payment: payment,
      shipment: shipment,
    );

    _orders.insert(0, order);
    notifyListeners();
    return order;
  }

  Future<void> advanceShipment(String idRenta) async {
    final index = _orders.indexWhere((o) => o.idRenta == idRenta);
    if (index == -1) return;
    final order = _orders[index];
    final current = order.shipment.stage;
    final next = switch (current) {
      ShipmentStage.preparing => ShipmentStage.inTransit,
      ShipmentStage.inTransit => ShipmentStage.delivered,
      ShipmentStage.delivered => ShipmentStage.returning,
      ShipmentStage.returning => ShipmentStage.completed,
      ShipmentStage.completed => null,
    };
    if (next == null) return;
    if (remote != null) {
      await remote!.advance(order, next);
      await refresh();
      return;
    }

    final now = DateTime.now();
    final eventDetail = switch (next) {
      ShipmentStage.inTransit =>
        order.shipment.deliveryMethod == DeliveryMethod.pickup
            ? 'Listo para recolección en ${order.shipment.zonaNodo}.'
            : '${order.shipment.repartidor} va rumbo a ${order.shipment.direccion}.',
      ShipmentStage.delivered =>
        'Entregado conforme en ${order.shipment.direccion}.',
      ShipmentStage.returning =>
        'El cliente inició la devolución de los artículos.',
      ShipmentStage.completed =>
        'Artículos devueltos sin novedad. Ya puedes dejar tu reseña.',
      ShipmentStage.preparing => next.description,
    };

    final updatedShipment = order.shipment.copyWith(
      stage: next,
      timeline: [
        ...order.shipment.timeline,
        ShipmentEvent(title: next.label, detail: eventDetail, timestamp: now),
      ],
    );
    _orders[index] = order.copyWith(shipment: updatedShipment);
    notifyListeners();
  }

  Future<void> submitReview({
    required String idRenta,
    required int calificacion,
    required String comentario,
  }) async {
    final index = _orders.indexWhere((o) => o.idRenta == idRenta);
    if (index == -1) return;
    final order = _orders[index];
    if (!order.isFinalized) return;

    final now = DateTime.now();
    if (remote != null) {
      await remote!.review(order, calificacion, comentario);
      await refresh();
      return;
    }
    final review = RentalReview(
      idResena: 'RES-${now.millisecondsSinceEpoch % 100000}',
      calificacion: calificacion.clamp(1, 5),
      comentario: comentario.trim(),
      fecha: now,
    );
    _orders[index] = order.copyWith(review: review);
    notifyListeners();
  }

  Future<void> submitReport({
    required String idRenta,
    required String idUsuario,
    required String tipo,
    required String descripcion,
  }) async {
    final index = _orders.indexWhere((o) => o.idRenta == idRenta);
    if (index == -1) return;
    final order = _orders[index];

    final now = DateTime.now();
    if (remote != null) {
      await remote!.report(order, tipo, descripcion);
      await refresh();
      return;
    }
    final report = RentalReport(
      idReporte: 'REP-${now.millisecondsSinceEpoch % 100000}',
      idUsuario: idUsuario,
      tipo: tipo,
      descripcion: descripcion.trim(),
      fecha: now,
      estado: 'Pendiente',
    );
    _orders[index] = order.copyWith(reports: [report, ...order.reports]);
    notifyListeners();
  }

  Future<void> updateOrderDays(String idRenta, int newDays) async {
    if (newDays < 1) return;
    final index = _orders.indexWhere((o) => o.idRenta == idRenta);
    if (index == -1) return;
    final order = _orders[index];
    if (!order.canModifyDays) return;

    final updatedItems = [
      for (final item in order.items)
        CartItem(
          product: item.product,
          quantity: item.quantity,
          days: newDays,
          period: item.period == null
              ? null
              : RentalPeriod(
                  item.period!.start,
                  DateTime(
                    item.period!.start.year,
                    item.period!.start.month,
                    item.period!.start.day + newDays - 1,
                  ),
                ),
        ),
    ];
    final newSubtotal = updatedItems.fold<double>(
      0,
      (sum, item) => sum + item.subtotal,
    );
    final newTotal = newSubtotal + order.shippingCost;
    final now = DateTime.now();
    final updatedShipment = order.shipment.copyWith(
      timeline: [
        ...order.shipment.timeline,
        ShipmentEvent(
          title: 'Duración actualizada',
          detail:
              'Ajustada a $newDays ${newDays == 1 ? 'día' : 'días'} · Nuevo total ${newTotal.toStringAsFixed(0)} MXN.',
          timestamp: now,
        ),
      ],
    );
    _orders[index] = order.copyWith(
      items: List.unmodifiable(updatedItems),
      rentalSubtotal: newSubtotal,
      totalAmount: newTotal,
      shipment: updatedShipment,
    );
    notifyListeners();
  }

  Future<void> cancelOrder(String idRenta, {String reason = ''}) async {
    final index = _orders.indexWhere((o) => o.idRenta == idRenta);
    if (index == -1) return;
    final order = _orders[index];
    if (!order.canCancel) return;

    final now = DateTime.now();
    final note = reason.trim().isEmpty
        ? 'Cancelada por el arrendatario antes del envío.'
        : 'Motivo: ${reason.trim()}';
    final updatedShipment = order.shipment.copyWith(
      timeline: [
        ...order.shipment.timeline,
        ShipmentEvent(
          title: 'Renta cancelada',
          detail: note,
          timestamp: now,
        ),
      ],
    );
    _orders[index] = order.copyWith(
      isCancelled: true,
      shipment: updatedShipment,
    );
    notifyListeners();
  }

  void clear() {
    if (_orders.isEmpty) return;
    _orders.clear();
    notifyListeners();
  }
}
