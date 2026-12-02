import '../../rentals/domain/rental_period.dart';

import 'package:flutter/material.dart';

import '../../../core/format/money.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/data/auth_repository.dart';
import '../../rentals/data/rentals_controller.dart';
import '../../rentals/presentation/checkout_page.dart';
import '../data/cart_controller.dart';
import '../domain/cart_item.dart';
import '../../catalog/presentation/product_photo.dart';

class CartPage extends StatelessWidget {
  const CartPage({
    super.key,
    required this.cart,
    required this.account,
    this.rentals,
  });

  final CartController cart;
  final AccountProfile account;
  final RentalsController? rentals;

  Future<void> _confirmRental(BuildContext context) async {
    final rentalsController = rentals;
    if (rentalsController != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => CheckoutPage(
            cart: cart,
            rentals: rentalsController,
            account: account,
          ),
        ),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: context.colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Resumen preliminar de renta',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'A nombre de ${account.firstName} ${account.lastName}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              '• ${cart.totalUnits} ${cart.totalUnits == 1 ? 'unidad' : 'unidades'} seleccionadas\n'
              '• Modalidad: ${cart.deliveryMethod.label}\n'
              '• Total estimado: ${pesos(cart.total)}',
              style: const TextStyle(height: 1.5),
            ),
            const SizedBox(height: 12),
            Text(
              'El total estimado incluye la renta y la modalidad de entrega seleccionada.',
              style: TextStyle(
                fontSize: 12,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Seguir editando'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Resumen de renta preparado.')),
              );
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.mustard,
              foregroundColor: AppColors.espresso,
            ),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) {
        final items = cart.items;
        return Scaffold(
          backgroundColor: context.canvas,
          appBar: AppBar(
            backgroundColor: context.brandPanel,
            surfaceTintColor: context.brandPanel,
            foregroundColor: AppColors.white,
            elevation: 0,
            titleSpacing: 0,
            title: const Text(
              'Carrito de rentas',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
            ),
            actions: [
              if (items.isNotEmpty)
                TextButton.icon(
                  onPressed: cart.clear,
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: const Text('Vaciar'),
                  style: TextButton.styleFrom(foregroundColor: AppColors.ivory),
                ),
              IconButton(
                tooltip: 'Volver al inicio',
                onPressed: () =>
                    Navigator.of(context).popUntil((route) => route.isFirst),
                icon: const Icon(Icons.home_outlined, color: AppColors.mustard),
              ),
            ],
          ),
          body: items.isEmpty
              ? _EmptyCart(onExplore: () => Navigator.of(context).pop())
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 960;
                    final horizontalPadding = wide ? 36.0 : 16.0;

                    final itemsSection = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _SectionHeader(
                          title: 'Artículos seleccionados',
                          subtitle:
                              '${cart.totalUnits} ${cart.totalUnits == 1 ? 'unidad' : 'unidades'} en ${cart.distinctCount} ${cart.distinctCount == 1 ? 'producto' : 'productos'}',
                        ),
                        const SizedBox(height: 14),
                        for (final item in items) ...[
                          _CartItemCard(
                            item: item,
                            onQuantityChanged: (q) =>
                                cart.updateQuantity(item.lineId, q),
                            onPeriodChanged: (p) =>
                                cart.changePeriod(item.lineId, p),
                            onRemove: () => cart.removeProduct(item.lineId),
                          ),
                          const SizedBox(height: 12),
                        ],
                        const SizedBox(height: 8),
                        _DeliveryCard(
                          selected: cart.deliveryMethod,
                          address: account.address,
                          pickup: cart.pickupAllowed
                              ? cart.items
                                    .map((i) => i.product.pickupAddress)
                                    .toSet()
                                    .join(' · ')
                              : null,
                          onChanged: cart.setDeliveryMethod,
                        ),
                      ],
                    );

                    final summarySection = _OrderSummaryCard(
                      cart: cart,
                      onContinue: () => _confirmRental(context),
                    );

                    return SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        20,
                        horizontalPadding,
                        32,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1240),
                          child: wide
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(flex: 7, child: itemsSection),
                                    const SizedBox(width: 24),
                                    Expanded(flex: 4, child: summarySection),
                                  ],
                                )
                              : Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    itemsSection,
                                    const SizedBox(height: 16),
                                    summarySection,
                                  ],
                                ),
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: context.colors.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CartItemCard extends StatelessWidget {
  const _CartItemCard({
    required this.item,
    required this.onQuantityChanged,
    required this.onPeriodChanged,
    required this.onRemove,
  });

  final CartItem item;
  final ValueChanged<int> onQuantityChanged;
  final ValueChanged<RentalPeriod> onPeriodChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final product = item.product;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: context.colors.secondary.withValues(alpha: 0.45),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 520;
          final thumb = ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              width: compact ? 76 : 96,
              height: compact ? 76 : 96,
              child: ProductPhoto(
                product.imageUrl,
                placeholder: _ThumbPlaceholder(item: item),
              ),
            ),
          );

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.category.label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: context.colors.secondary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          product.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Quitar del carrito',
                    onPressed: onRemove,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: context.colors.onSurfaceVariant,
                      size: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 14,
                    color: context.colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(
                      '${product.location} · ${pesos(product.pricePerDay)} / día',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  _StepperControl(
                    label: 'Cantidad',
                    valueText: '${item.quantity}',
                    onDecrement: () => onQuantityChanged(item.quantity - 1),
                    onIncrement: () => onQuantityChanged(item.quantity + 1),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.calendar_month),
                    label: Text(
                      '${item.period!.label} · ${item.days} ${item.days == 1 ? 'día' : 'días'}',
                    ),
                    onPressed: () async {
                      final today = DateUtils.dateOnly(DateTime.now());
                      final current = item.period!;
                      DateTime local(DateTime d) =>
                          DateTime(d.year, d.month, d.day);
                      final range = await showDateRangePicker(
                        context: context,
                        firstDate: today,
                        lastDate: DateTime(9999, 12, 31),
                        helpText: 'Periodo de renta',
                        saveText: 'Aplicar',
                        confirmText: 'Aplicar',
                        initialDateRange: local(current.start).isBefore(today)
                            ? null
                            : DateTimeRange(
                                start: local(current.start),
                                end: local(current.end),
                              ),
                      );
                      if (range != null) {
                        onPeriodChanged(RentalPeriod(range.start, range.end));
                      }
                    },
                  ),
                  Text(
                    pesos(item.subtotal),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: context.colors.onSurface,
                    ),
                  ),
                ],
              ),
            ],
          );

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              thumb,
              const SizedBox(width: 14),
              Expanded(child: details),
            ],
          );
        },
      ),
    );
  }
}

class _ThumbPlaceholder extends StatelessWidget {
  const _ThumbPlaceholder({required this.item});
  final CartItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: context.colors.surfaceContainerLow,
      alignment: Alignment.center,
      child: Icon(
        item.product.imageIcon,
        size: 34,
        color: context.colors.secondary,
      ),
    );
  }
}

class _StepperControl extends StatelessWidget {
  const _StepperControl({
    required this.label,
    required this.valueText,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String label;
  final String valueText;
  final VoidCallback? onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label:',
          style: TextStyle(
            fontSize: 12,
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 6),
        Container(
          decoration: BoxDecoration(
            color: context.colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: context.colors.secondary.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Disminuir $label',
                onPressed: onDecrement,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.remove_rounded, size: 16),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  valueText,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Aumentar $label',
                onPressed: onIncrement,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.add_rounded, size: 16),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DeliveryCard extends StatelessWidget {
  const _DeliveryCard({
    required this.selected,
    required this.pickup,
    required this.address,
    required this.onChanged,
  });

  final DeliveryMethod selected;
  final String? pickup;
  final String address;
  final ValueChanged<DeliveryMethod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: context.colors.secondary.withValues(alpha: 0.5),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: context.colors.secondary.withValues(alpha: 0.2),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              'Entrega y recolección',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: context.colors.onSurface,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: RadioGroup<DeliveryMethod>(
              groupValue: selected,
              onChanged: (value) {
                if (value != null) onChanged(value);
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final method in DeliveryMethod.values.where(
                    (m) => m == DeliveryMethod.delivery || pickup != null,
                  ))
                    RadioListTile<DeliveryMethod>(
                      value: method,
                      activeColor: context.colors.onSurface,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        method.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: context.colors.onSurface,
                        ),
                      ),
                      subtitle: method == DeliveryMethod.delivery
                          ? Text(
                              address.isEmpty
                                  ? 'Dirección registrada en tu cuenta'
                                  : address,
                              style: TextStyle(
                                fontSize: 12,
                                color: context.colors.onSurfaceVariant,
                              ),
                            )
                          : Text(
                              pickup ?? '',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.colors.onSurfaceVariant,
                              ),
                            ),
                      secondary: Text(
                        method.baseCost == 0
                            ? 'Gratis'
                            : pesos(method.baseCost),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: context.colors.onSurface,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderSummaryCard extends StatelessWidget {
  const _OrderSummaryCard({required this.cart, required this.onContinue});

  final CartController cart;
  final VoidCallback onContinue;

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
                  'Resumen de renta',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.white,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Revisa montos antes de confirmar',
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
                _SummaryRow(
                  label:
                      'Artículos (${cart.totalUnits} ${cart.totalUnits == 1 ? 'unidad' : 'unidades'})',
                  value: pesos(cart.rentalSubtotal),
                ),
                const SizedBox(height: 10),
                _SummaryRow(
                  label: 'Envío',
                  value: cart.shippingCost == 0
                      ? 'Gratis'
                      : pesos(cart.shippingCost),
                ),
                const SizedBox(height: 10),
                _SummaryRow(
                  label: 'Depósito (por separado)',
                  value: pesos(cart.depositTotal),
                  mutedValue: true,
                ),
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Divider(
                    color: context.colors.outlineVariant,
                    height: 1,
                  ),
                ),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Total estimado',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          pesos(cart.total),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: context.colors.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: onContinue,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.mustard,
                    foregroundColor: AppColors.espresso,
                    elevation: 0,
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child: const Text('Continuar renta'),
                ),
                const SizedBox(height: 12),
                Text(
                  'El depósito en garantía se consulta en los detalles de cada artículo.',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.45,
                    color: context.colors.onSurfaceVariant,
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

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.mutedValue = false,
  });

  final String label;
  final String value;
  final bool mutedValue;

  @override
  Widget build(BuildContext context) {
    return Row(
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
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: mutedValue
                ? context.colors.onSurfaceVariant
                : context.colors.onSurface,
          ),
        ),
      ],
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart({required this.onExplore});
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: context.colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(
                Icons.shopping_bag_outlined,
                size: 38,
                color: context.colors.secondary,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Tu carrito de rentas está vacío',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Agrega herramientas, mobiliario o equipo desde el catálogo para armar tu renta.',
              style: TextStyle(
                color: context.colors.onSurfaceVariant,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onExplore,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.mustard,
                foregroundColor: AppColors.espresso,
                elevation: 0,
              ),
              child: const Text('Explorar catálogo'),
            ),
          ],
        ),
      ),
    );
  }
}
