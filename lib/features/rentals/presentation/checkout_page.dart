import 'package:flutter/material.dart';

import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/data/auth_repository.dart';
import '../../cart/data/cart_controller.dart';
import '../data/rentals_controller.dart';
import '../domain/rental_order.dart';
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

  bool _acceptedTerms = true;
  bool _submitting = false;
  String? _termsError;

  static const _nodos = ['Zona Centro', 'Zona Norte', 'Zona Sur'];

  @override
  void dispose() {
    _address.dispose();
    _instructions.dispose();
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecciona la zona del domicilio de entrega.'),
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _termsError = null;
    });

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
        totalAmount: widget.cart.total,
        paymentMethod: _paymentMethod,
        paymentDetail: 'Pago simulado',
        paymentReference: 'DEMO',
      );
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
                  validator: (v) => (v ?? '').trim().length < 8
                      ? 'Escribe calle, número y colonia del domicilio de entrega.'
                      : null,
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pago de demostración',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const Text(
                          'Elige un método para simular el pago. No se realizará ningún cargo.',
                        ),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final m in PaymentMethod.values)
                              ChoiceChip(
                                label: Text(m.label),
                                selected: _paymentMethod == m,
                                onSelected: (_) =>
                                    setState(() => _paymentMethod = m),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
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
    required this.validator,
  });

  final DeliveryMethod deliveryMethod;
  final TextEditingController addressController;
  final TextEditingController instructionsController;
  final String? selectedNodo;
  final String pickupInfo;
  final List<String> nodos;
  final ValueChanged<String?> onNodoChanged;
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
            const SizedBox(height: 12),
            const Text('Confirma la zona del domicilio en Aguascalientes'),
            Wrap(
              spacing: 8,
              children: [
                for (final nodo in nodos)
                  ChoiceChip(
                    label: Text(nodo),
                    selected: selectedNodo == nodo,
                    onSelected: (_) => onNodoChanged(nodo),
                  ),
              ],
            ),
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
  });

  final CartController cart;
  final bool submitting;
  final VoidCallback onConfirm;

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
                      pesos(cart.total),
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
                    submitting ? 'Procesando…' : 'Confirmar renta demo',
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
