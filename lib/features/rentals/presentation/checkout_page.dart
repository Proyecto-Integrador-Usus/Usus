import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/validation/form_validators.dart';
import '../../auth/data/auth_repository.dart';
import '../../cart/data/cart_controller.dart';
import '../data/rentals_controller.dart';
import '../domain/rental_order.dart';
import 'interactive_map.dart';
import 'route_map_card.dart';
import 'shipment_tracking_page.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({
    super.key,
    required this.cart,
    required this.rentals,
    required this.account,
  });

  final CartController cart;
  final RentalsController rentals;
  final AccountProfile account;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final _form = GlobalKey<FormState>();

  late final TextEditingController _address = TextEditingController(
    text: widget.account.address,
  );
  final _instructions = TextEditingController();
  String? _zonaNodo;
  PaymentMethod _paymentMethod = PaymentMethod.card;
  late final TextEditingController _cardHolder = TextEditingController(
    text: '${widget.account.firstName} ${widget.account.lastName}'.trim(),
  );
  final _cardNumber = TextEditingController();
  final _cardExpiry = TextEditingController();
  final _cardCvv = TextEditingController();
  String _installments = '1 pago de contado';

  final _speiBank = TextEditingController();
  final _speiReference = TextEditingController();
  String _cashOption = 'Pago en OXXO con referencia';

  bool _acceptedTerms = true;
  bool _submitting = false;
  String? _termsError;
  double _availableDiscount = 0.0;
  bool _applyCoupon = false;
  Map<String, dynamic>? _routeEstimate;
  bool _estimatingRoute = false;

  static const _nodos = ['Zona Centro', 'Zona Norte', 'Zona Sur'];

  @override
  void initState() {
    super.initState();
    _loadCoupon();
  }

  Future<void> _loadCoupon() async {
    final remote = widget.rentals.remote;
    if (remote == null) return;
    try {
      final base = remote.client.baseUrl.replaceFirst(RegExp(r'/+$'), '');
      final data = await remote.client.getJson(Uri.parse('$base/coupons/me'));
      if (!mounted || data is! Map<String, dynamic>) return;
      final discount = (data['discount_mxn'] as num?)?.toDouble() ?? 0.0;
      if (discount > 0) {
        setState(() {
          _availableDiscount = discount;
          _applyCoupon = true;
        });
      }
    } catch (_) {}
  }

  Future<void> _estimateRoute({double? lat, double? lng}) async {
    final addr = _address.text.trim();
    if (lat == null && addr.length < 5) return;
    if (_estimatingRoute) return;
    final remote = widget.rentals.remote;
    if (remote == null) return;
    setState(() => _estimatingRoute = true);
    try {
      final base = remote.client.baseUrl.replaceFirst(RegExp(r'/+$'), '');
      final firstProduct =
          widget.cart.items.isNotEmpty ? widget.cart.items.first.product : null;
      final originAddr = firstProduct == null
          ? ''
          : (firstProduct.pickupAddress.isNotEmpty
                ? firstProduct.pickupAddress
                : firstProduct.location);
      final res = await remote.client.postJson(
        Uri.parse('$base/routing/estimate'),
        {
          if (addr.isNotEmpty) 'address': addr,
          if (originAddr.isNotEmpty) 'origin_address': originAddr,
          'lat': ?lat,
          'lng': ?lng,
        },
      );
      if (!mounted || res is! Map<String, dynamic>) return;
      final label = '${res['zona_label'] ?? ''}';
      setState(() {
        _routeEstimate = res;
        if (_nodos.contains(label)) {
          _zonaNodo = label;
        }
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _estimatingRoute = false);
    }
  }

  @override
  void dispose() {
    for (final c in [
      _address,
      _instructions,
      _cardHolder,
      _cardNumber,
      _cardExpiry,
      _cardCvv,
      _speiBank,
      _speiReference,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final validForm = _form.currentState!.validate();
    if (!_acceptedTerms) {
      setState(() {
        _termsError = 'Acepta los términos de renta y depósito para continuar.';
      });
      return;
    }
    if (!validForm) return;
    final pickup = widget.cart.deliveryMethod == DeliveryMethod.pickup;
    if (!pickup && _zonaNodo == null) {
      if (widget.rentals.remote != null) {
        await _estimateRoute();
      } else {
        _zonaNodo = 'Zona Centro';
      }
      if (!mounted) return;
      if (_zonaNodo == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Toca el mapa o presiona "Detectar en mapa" para ubicar tu zona.'),
          ),
        );
        return;
      }
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _termsError = null;
    });

    final String paymentDetail;
    final String paymentReference;
    switch (_paymentMethod) {
      case PaymentMethod.card:
        final digits = _cardNumber.text.replaceAll(RegExp(r'\D'), '');
        final last4 = digits.length >= 4
            ? digits.substring(digits.length - 4)
            : digits;
        paymentDetail = 'Terminación •••• $last4 ($_installments)';
        paymentReference = 'DEMO-$last4-${DateTime.now().millisecond}';
      case PaymentMethod.transfer:
        paymentDetail = 'SPEI desde ${_speiBank.text.trim()}';
        paymentReference = _speiReference.text.trim();
      case PaymentMethod.cash:
        paymentDetail = _cashOption;
        paymentReference =
            'OXXO-${DateTime.now().millisecondsSinceEpoch % 1000000}';
    }

    final discount = _applyCoupon ? _availableDiscount : 0.0;
    final finalTotal = (widget.cart.total - discount)
        .clamp(1.0, widget.cart.total)
        .toDouble();

    late final RentalOrder order;
    try {
      order = await widget.rentals.createOrder(
        items: widget.cart.items,
        deliveryMethod: widget.cart.deliveryMethod,
        address: pickup
            ? widget.cart.items.first.product.pickupAddress
            : _address.text.trim(),
        zonaNodo: pickup
            ? 'Zona ${widget.cart.items.first.product.zona}'
            : _zonaNodo!,
        deliveryInstructions: _instructions.text.trim(),
        rentalSubtotal: widget.cart.rentalSubtotal,
        shippingCost: widget.cart.shippingCost,
        depositTotal: widget.cart.depositTotal,
        totalAmount: widget.rentals.remote != null
            ? widget.cart.total
            : finalTotal,
        paymentMethod: _paymentMethod,
        paymentDetail: paymentDetail,
        paymentReference: paymentReference,
      );
      if (discount > 0 && widget.rentals.remote != null) {
        try {
          final base = widget.rentals.remote!.client.baseUrl
              .replaceFirst(RegExp(r'/+$'), '');
          await widget.rentals.remote!.client.postJson(
            Uri.parse('$base/coupons/redeem'),
            const {},
          );
        } catch (_) {}
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _termsError = error.toString();
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }
    if (!mounted) return;
    widget.cart.clear();
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 3),
          persist: false,
          content: Text('Renta confirmada · Folio ${order.idRenta}'),
        ),
      );

    await Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute(
        builder: (_) => ShipmentTrackingPage(
          rentals: widget.rentals,
          orderId: order.idRenta,
          account: widget.account,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = widget.cart;
    return Scaffold(
      backgroundColor: context.canvas,
      appBar: AppBar(
        backgroundColor: context.brandPanel,
        surfaceTintColor: context.brandPanel,
        foregroundColor: AppColors.white,
        elevation: 0,
        titleSpacing: 0,
        title: const Text(
          'Finalizar y pagar renta',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
        ),
        actions: [
          IconButton(
            tooltip: 'Volver al inicio',
            onPressed: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
            icon: const Icon(Icons.home_outlined, color: AppColors.mustard),
          ),
        ],
      ),
      body: Form(
        key: _form,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 940;
            final horizontalPadding = wide ? 36.0 : 16.0;

            final leftColumn = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DeliveryInfoCard(
                  deliveryMethod: cart.deliveryMethod,
                  addressController: _address,
                  instructionsController: _instructions,
                  pickupInfo: cart.items
                      .map(
                        (i) =>
                            '${i.product.name} · ${i.product.pickupAddress} (Zona ${i.product.zona})',
                      )
                      .join('\n'),
                  selectedNodo: _zonaNodo,
                  nodos: _nodos,
                  onNodoChanged: (n) => setState(() => _zonaNodo = n),
                  onEstimateRoute:
                      widget.rentals.remote == null ? null : _estimateRoute,
                  onPointSelected: widget.rentals.remote == null
                      ? null
                      : (lat, lng) => _estimateRoute(lat: lat, lng: lng),
                  estimatingRoute: _estimatingRoute,
                  routeEstimate: _routeEstimate,
                  validator: (v) => (v ?? '').trim().length < 8
                      ? 'Escribe calle, número y colonia del domicilio de entrega.'
                      : null,
                ),
                const SizedBox(height: 16),
                _PaymentSectionCard(
                  selectedMethod: _paymentMethod,
                  onMethodChanged: (m) => setState(() => _paymentMethod = m),
                  cardHolder: _cardHolder,
                  cardNumber: _cardNumber,
                  cardExpiry: _cardExpiry,
                  cardCvv: _cardCvv,
                  installments: _installments,
                  totalAmount: cart.total,
                  onInstallmentsChanged: (v) =>
                      setState(() => _installments = v),
                  speiBank: _speiBank,
                  speiReference: _speiReference,
                  cashOption: _cashOption,
                  onCashOptionChanged: (v) => setState(() => _cashOption = v),
                ),
                const SizedBox(height: 14),
                Material(
                  color: context.colors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: context.colors.outlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: CheckboxListTile(
                    value: _acceptedTerms,
                    activeColor: AppColors.mustard,
                    checkColor: AppColors.espresso,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'Acepto los términos de renta, política de cancelación y el depósito en garantía.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: _termsError != null
                        ? Text(
                            _termsError!,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.error,
                            ),
                          )
                        : null,
                    onChanged: (v) => setState(() {
                      _acceptedTerms = v ?? false;
                      if (_acceptedTerms) _termsError = null;
                    }),
                  ),
                ),
              ],
            );

            final summaryCard = _CheckoutSummaryCard(
              cart: cart,
              submitting: _submitting,
              onConfirm: _submit,
              availableDiscount: _availableDiscount,
              applyCoupon: _applyCoupon,
              onCouponChanged: (v) => setState(() => _applyCoupon = v),
            );

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                20,
                horizontalPadding,
                36,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1240),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 7, child: leftColumn),
                            const SizedBox(width: 24),
                            Expanded(flex: 4, child: summaryCard),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            leftColumn,
                            const SizedBox(height: 16),
                            summaryCard,
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DeliveryInfoCard extends StatelessWidget {
  const _DeliveryInfoCard({
    required this.deliveryMethod,
    required this.addressController,
    required this.instructionsController,
    required this.selectedNodo,
    required this.pickupInfo,
    required this.nodos,
    required this.onNodoChanged,
    this.onEstimateRoute,
    this.onPointSelected,
    this.estimatingRoute = false,
    this.routeEstimate,
    required this.validator,
  });

  final DeliveryMethod deliveryMethod;
  final TextEditingController addressController;
  final TextEditingController instructionsController;
  final String? selectedNodo;
  final String pickupInfo;
  final List<String> nodos;
  final ValueChanged<String?> onNodoChanged;
  final VoidCallback? onEstimateRoute;
  final void Function(double lat, double lng)? onPointSelected;
  final bool estimatingRoute;
  final Map<String, dynamic>? routeEstimate;
  final String? Function(String?) validator;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_shipping_outlined, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  deliveryMethod == DeliveryMethod.pickup
                      ? '1. Punto de recolección'
                      : '1. Dirección de envío',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  deliveryMethod == DeliveryMethod.pickup
                      ? 'Gratis'
                      : pesos(deliveryMethod.baseCost),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (deliveryMethod == DeliveryMethod.pickup)
            SelectableText(pickupInfo)
          else ...[
            TextFormField(
              controller: addressController,
              validator: validator,
              onChanged: (_) => onNodoChanged(null),
              decoration: const InputDecoration(
                labelText: 'Domicilio de entrega',
                hintText: 'Calle, número, colonia y código postal',
              ),
            ),
            if (onEstimateRoute != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: estimatingRoute ? null : onEstimateRoute,
                icon: estimatingRoute
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.map_outlined, size: 18),
                label: Text(
                  estimatingRoute
                      ? 'Calculando zona y ruta...'
                      : 'Detectar zona y calcular ruta (Maps)',
                ),
              ),
            ],
            if (routeEstimate != null)
              RouteMapCard(
                routeData: routeEstimate!,
                onPointSelected: onPointSelected,
              )
            else ...[
              const SizedBox(height: 10),
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: context.colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InteractiveAgsMap(
                      points: const [
                        [21.8818, -102.2916],
                      ],
                      activeZone: (selectedNodo ?? 'Zona Centro')
                          .replaceFirst('Zona ', ''),
                      height: 195,
                      onPointSelected: onPointSelected,
                    ),
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text(
                        selectedNodo == null
                            ? 'Toca cualquier punto del mapa de Aguascalientes o presiona "Detectar zona y calcular ruta".'
                            : 'Zona asignada por mapa: $selectedNodo',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: instructionsController,
            decoration: const InputDecoration(
              labelText: 'Indicaciones para entrega o horario (opcional)',
              hintText: 'Ej. Tocar timbre azul, entregar entre 10:00 y 13:00',
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckoutSummaryCard extends StatelessWidget {
  const _CheckoutSummaryCard({
    required this.cart,
    required this.submitting,
    required this.onConfirm,
    this.availableDiscount = 0.0,
    this.applyCoupon = false,
    this.onCouponChanged,
  });

  final CartController cart;
  final bool submitting;
  final VoidCallback onConfirm;
  final double availableDiscount;
  final bool applyCoupon;
  final ValueChanged<bool>? onCouponChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: context.colors.secondary.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: context.brandPanel,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Resumen de pago',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.white,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Pago simulado · Sin cargos',
                  style: TextStyle(fontSize: 12, color: AppColors.mustard),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in cart.items) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${item.quantity}× ${item.product.name} (${item.days}d)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        pesos(item.subtotal),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                Divider(height: 22, color: context.colors.outlineVariant),
                _RowSummary('Renta de artículos', pesos(cart.rentalSubtotal)),
                const SizedBox(height: 8),
                _RowSummary(
                  'Envío',
                  cart.shippingCost == 0 ? 'Gratis' : pesos(cart.shippingCost),
                ),
                const SizedBox(height: 8),
                _RowSummary(
                  'Depósito reembolsable',
                  pesos(cart.depositTotal),
                  muted: true,
                ),
                if (availableDiscount > 0) ...[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Aplicar cupón USUS50',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'Descuento de -${pesos(availableDiscount)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: applyCoupon,
                    onChanged: onCouponChanged,
                  ),
                ],
                Divider(height: 24, color: context.colors.outlineVariant),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Total a pagar',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      pesos(
                        applyCoupon
                            ? (cart.total - availableDiscount)
                                .clamp(1.0, cart.total)
                                .toDouble()
                            : cart.total,
                      ),
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: context.colors.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: submitting ? null : onConfirm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.mustard,
                    foregroundColor: AppColors.espresso,
                    elevation: 0,
                    minimumSize: const Size.fromHeight(50),
                  ),
                  icon: const Icon(Icons.lock_outline_rounded, size: 18),
                  label: Text(
                    submitting ? 'Procesando…' : 'Confirmar renta',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RowSummary extends StatelessWidget {
  const _RowSummary(this.label, this.value, {this.muted = false});
  final String label;
  final String value;
  final bool muted;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
      Text(
        value,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: muted
              ? context.colors.onSurfaceVariant
              : context.colors.onSurface,
        ),
      ),
    ],
  );
}

class _PaymentSectionCard extends StatelessWidget {
  const _PaymentSectionCard({
    required this.selectedMethod,
    required this.onMethodChanged,
    required this.cardHolder,
    required this.cardNumber,
    required this.cardExpiry,
    required this.cardCvv,
    required this.installments,
    required this.totalAmount,
    required this.onInstallmentsChanged,
    required this.speiBank,
    required this.speiReference,
    required this.cashOption,
    required this.onCashOptionChanged,
  });

  final PaymentMethod selectedMethod;
  final ValueChanged<PaymentMethod> onMethodChanged;
  final TextEditingController cardHolder;
  final TextEditingController cardNumber;
  final TextEditingController cardExpiry;
  final TextEditingController cardCvv;
  final String installments;
  final double totalAmount;
  final ValueChanged<String> onInstallmentsChanged;
  final TextEditingController speiBank;
  final TextEditingController speiReference;
  final String cashOption;
  final ValueChanged<String> onCashOptionChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: context.colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: RadioGroup<PaymentMethod>(
          groupValue: selectedMethod,
          onChanged: (value) {
            if (value != null) onMethodChanged(value);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.payments_outlined, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '2. Forma de pago',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    'Pago simulado',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final method in PaymentMethod.values) ...[
                RadioListTile<PaymentMethod>(
                  value: method,
                  activeColor: AppColors.mustard,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    method.label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    method.subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (selectedMethod == method) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: switch (method) {
                      PaymentMethod.card => _CardFields(
                          cardHolder: cardHolder,
                          cardNumber: cardNumber,
                          cardExpiry: cardExpiry,
                          cardCvv: cardCvv,
                          installments: installments,
                          totalAmount: totalAmount,
                          onInstallmentsChanged: onInstallmentsChanged,
                        ),
                      PaymentMethod.transfer => _SpeiFields(
                          speiBank: speiBank,
                          speiReference: speiReference,
                        ),
                      PaymentMethod.cash => _CashFields(
                          cashOption: cashOption,
                          onChanged: onCashOptionChanged,
                        ),
                    },
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CardFields extends StatelessWidget {
  const _CardFields({
    required this.cardHolder,
    required this.cardNumber,
    required this.cardExpiry,
    required this.cardCvv,
    required this.installments,
    required this.totalAmount,
    required this.onInstallmentsChanged,
  });

  final TextEditingController cardHolder;
  final TextEditingController cardNumber;
  final TextEditingController cardExpiry;
  final TextEditingController cardCvv;
  final String installments;
  final double totalAmount;
  final ValueChanged<String> onInstallmentsChanged;

  @override
  Widget build(BuildContext context) {
    final msi3 = pesos(totalAmount / 3);
    final options = [
      '1 pago de contado',
      if (totalAmount >= 500) '3 meses sin intereses ($msi3 / mes)',
    ];
    final currentInstallment =
        options.contains(installments) ? installments : options.first;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.canvas,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Column(
        children: [
          TextFormField(
            controller: cardHolder,
            textCapitalization: TextCapitalization.words,
            validator: (v) =>
                FormValidators.personName(v, fieldName: 'nombre del titular'),
            decoration: const InputDecoration(
              labelText: 'Nombre como aparece en la tarjeta',
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: cardNumber,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(16),
            ],
            validator: FormValidators.cardNumber,
            decoration: const InputDecoration(
              labelText: 'Número de tarjeta',
              hintText: '16 dígitos',
              prefixIcon: Icon(Icons.credit_card_rounded, size: 19),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: cardExpiry,
                  keyboardType: TextInputType.datetime,
                  inputFormatters: [LengthLimitingTextInputFormatter(5)],
                  validator: FormValidators.cardExpiry,
                  decoration: const InputDecoration(
                    labelText: 'Vencimiento',
                    hintText: 'MM/AA',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: cardCvv,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  validator: FormValidators.cardCvv,
                  decoration: const InputDecoration(
                    labelText: 'CVV',
                    hintText: '3 o 4 dígitos',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: currentInstallment,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Mensualidades'),
            items: [
              for (final option in options)
                DropdownMenuItem(
                  value: option,
                  child: Text(option, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) {
              if (v != null) onInstallmentsChanged(v);
            },
          ),
        ],
      ),
    );
  }
}

class _SpeiFields extends StatelessWidget {
  const _SpeiFields({
    required this.speiBank,
    required this.speiReference,
  });

  final TextEditingController speiBank;
  final TextEditingController speiReference;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.canvas,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CLABE: 6461 8011 0400 0000 18 · STP (USUS Pagos)',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: speiBank,
            validator: FormValidators.speiBank,
            decoration: const InputDecoration(
              labelText: 'Banco de origen',
              hintText: 'Ej. BBVA, Banorte, Nu',
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: speiReference,
            validator: FormValidators.speiReference,
            decoration: const InputDecoration(
              labelText: 'Clave de rastreo o referencia',
              hintText: 'Ej. SPEI-20261202-001',
            ),
          ),
        ],
      ),
    );
  }
}

class _CashFields extends StatelessWidget {
  const _CashFields({
    required this.cashOption,
    required this.onChanged,
  });

  final String cashOption;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    const options = [
      'Pago en OXXO con referencia',
      'Pago contra entrega / al recoger',
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.canvas,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final opt in options)
            ChoiceChip(
              label: Text(opt),
              selected: cashOption == opt,
              selectedColor: AppColors.mustard.withValues(alpha: 0.3),
              backgroundColor: context.colors.surface,
              onSelected: (_) => onChanged(opt),
            ),
        ],
      ),
    );
  }
}
