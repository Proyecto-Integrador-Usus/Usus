import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../catalog/domain/rental_product.dart';

/// The cart icon also anchors the animation to its actual position in the app.
class CartFlightTarget extends StatefulWidget {
  const CartFlightTarget({super.key, required this.child});

  final Widget child;

  static Offset? centerOf(BuildContext? context) {
    final box = context?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  @override
  State<CartFlightTarget> createState() => CartFlightTargetState();
}

class CartFlightTargetState extends State<CartFlightTarget> {
  final _portal = OverlayPortalController();
  final _flights = <Key, ({Offset start, RentalProduct product})>{};

  void flyFrom(Offset? globalStart, RentalProduct product) {
    if (globalStart == null ||
        MediaQuery.disableAnimationsOf(context) ||
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .reduceMotion ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final start = overlay.globalToLocal(globalStart);
    setState(() => _flights[UniqueKey()] = (start: start, product: product));
    _portal.show();
  }

  void _finish(Key key) {
    setState(() => _flights.remove(key));
    if (_flights.isEmpty) _portal.hide();
  }

  @override
  Widget build(BuildContext context) => OverlayPortal.overlayChildLayoutBuilder(
    controller: _portal,
    child: widget.child,
    overlayChildBuilder: (context, layout) {
      final end = MatrixUtils.transformPoint(
        layout.childPaintTransform,
        layout.childSize.center(Offset.zero),
      );
      return ExcludeSemantics(
        child: IgnorePointer(
          child: Stack(
            fit: StackFit.expand,
            children: [
              for (final entry in _flights.entries)
                TweenAnimationBuilder<double>(
                  key: entry.key,
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 540),
                  curve: Curves.easeInOutCubic,
                  onEnd: () => _finish(entry.key),
                  child: _Thumbnail(product: entry.value.product),
                  builder: (_, t, thumbnail) {
                    final start = entry.value.start;
                    final control = Offset(start.dx, end.dy);
                    final center = Offset.lerp(
                      Offset.lerp(start, control, t)!,
                      Offset.lerp(control, end, t)!,
                      t,
                    )!;
                    final diameter = 52 - 40 * t;
                    return Positioned.fromRect(
                      rect: Rect.fromCenter(
                        center: center,
                        width: diameter,
                        height: diameter,
                      ),
                      child: FittedBox(child: thumbnail),
                    );
                  },
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.product});
  final RentalProduct product;

  @override
  Widget build(BuildContext context) {
    final url = product.imageUrl;
    final fallback = Icon(product.imageIcon, color: context.colors.onSurface);
    final ImageProvider? photo = url.isEmpty
        ? null
        : url.startsWith('assets/')
        ? AssetImage(url)
        : NetworkImage(url);
    return Container(
      width: 52,
      height: 52,
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        color: AppColors.mustard,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: ClipOval(
        child: ColoredBox(
          color: context.colors.surface,
          child: photo == null
              ? fallback
              : Image(
                  image: photo,
                  fit: BoxFit.cover,
                  frameBuilder: (_, child, frame, _) =>
                      frame == null ? fallback : child,
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}
