import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

class RouteMapCard extends StatelessWidget {
  const RouteMapCard({
    super.key,
    required this.routeData,
    this.progress = 0.0,
    this.stageLabel,
  });

  final Map<String, dynamic> routeData;
  final double progress;
  final String? stageLabel;

  @override
  Widget build(BuildContext context) {
    final zonaLabel = '${routeData['zona_label'] ?? 'Zona Centro'}';
    final etaText = '${routeData['eta_text'] ?? ''}';
    final originLabel = '${routeData['origin_label'] ?? 'Centro operativo'}';
    final formatted = '${routeData['formatted_address'] ?? ''}';
    final rawPoly = routeData['polyline'] as List? ?? const [];
    final points = <Offset>[];
    for (final p in rawPoly) {
      if (p is List && p.length >= 2) {
        final lat = (p[0] as num?)?.toDouble();
        final lng = (p[1] as num?)?.toDouble();
        if (lat != null && lng != null) points.add(Offset(lng, lat));
      }
    }

    return Container(
      margin: const EdgeInsets.only(top: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: AppColors.espresso,
            child: Row(
              children: [
                const Icon(
                  Icons.route_rounded,
                  color: AppColors.mustard,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    stageLabel != null
                        ? '$stageLabel · $zonaLabel'
                        : 'Ruta calculada · $zonaLabel',
                    style: const TextStyle(
                      color: AppColors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (etaText.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.mustard,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      etaText,
                      style: const TextStyle(
                        color: AppColors.espresso,
                        fontWeight: FontWeight.w900,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 155,
            child: CustomPaint(
              painter: _AgsMapPainter(
                points: points,
                activeZone: '${routeData['zona'] ?? 'Centro'}',
                progress: progress.clamp(0.0, 1.0),
              ),
              child: const SizedBox.expand(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Origen: $originLabel',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                if (formatted.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Destino: $formatted',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AgsMapPainter extends CustomPainter {
  _AgsMapPainter({
    required this.points,
    required this.activeZone,
    required this.progress,
  });

  final List<Offset> points;
  final String activeZone;
  final double progress;

  // Límites aproximados de la zona metropolitana de Aguascalientes
  static const double _minLat = 21.825;
  static const double _maxLat = 21.950;
  static const double _minLng = -102.345;
  static const double _maxLng = -102.245;

  Offset _project(Offset lngLat, Size size) {
    final x = ((lngLat.dx - _minLng) / (_maxLng - _minLng)).clamp(0.06, 0.94);
    final y =
        1.0 - ((lngLat.dy - _minLat) / (_maxLat - _minLat)).clamp(0.08, 0.92);
    return Offset(x * size.width, y * size.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final zones = [
      ('Norte', 0.0, 0.36, const Color(0xFFF5F0E6)),
      ('Centro', 0.36, 0.68, const Color(0xFFFCFAF6)),
      ('Sur', 0.68, 1.0, const Color(0xFFF0E9DC)),
    ];

    for (final (name, topF, botF, baseColor) in zones) {
      final isActive = name.toLowerCase() == activeZone.toLowerCase();
      final rect = Rect.fromLTRB(
        0,
        size.height * topF,
        size.width,
        size.height * botF,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = isActive
              ? AppColors.mustard.withValues(alpha: 0.22)
              : baseColor,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: 'ZONA ${name.toUpperCase()}',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: isActive ? FontWeight.w900 : FontWeight.w700,
            color: AppColors.espresso.withValues(alpha: isActive ? 0.8 : 0.38),
            letterSpacing: 0.8,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(10, rect.top + 6));
    }

    // Líneas divisorias entre Norte / Centro / Sur
    final dividerPaint = Paint()
      ..color = AppColors.tan.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height * 0.36),
      Offset(size.width, size.height * 0.36),
      dividerPaint,
    );
    canvas.drawLine(
      Offset(0, size.height * 0.68),
      Offset(size.width, size.height * 0.68),
      dividerPaint,
    );

    if (points.length < 2) return;
    final projected = points.map((p) => _project(p, size)).toList();

    final routePath = Path()..moveTo(projected.first.dx, projected.first.dy);
    for (var i = 1; i < projected.length; i++) {
      routePath.lineTo(projected[i].dx, projected[i].dy);
    }
    canvas.drawPath(
      routePath,
      Paint()
        ..color = AppColors.espresso
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Origen (nodo)
    canvas.drawCircle(
      projected.first,
      6.5,
      Paint()..color = AppColors.espresso,
    );
    canvas.drawCircle(
      projected.first,
      3,
      Paint()..color = AppColors.mustard,
    );

    // Destino (cliente)
    canvas.drawCircle(
      projected.last,
      7,
      Paint()..color = const Color(0xFF2A9D8F),
    );
    canvas.drawCircle(
      projected.last,
      3,
      Paint()..color = AppColors.white,
    );

    // Marcador móvil de entrega según etapa
    if (progress > 0) {
      final idx = ((projected.length - 1) * progress).round().clamp(
        0,
        projected.length - 1,
      );
      final pos = projected[idx];
      canvas.drawCircle(pos, 8, Paint()..color = AppColors.mustard);
      canvas.drawCircle(
        pos,
        8,
        Paint()
          ..color = AppColors.espresso
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AgsMapPainter old) =>
      old.activeZone != activeZone ||
      old.progress != progress ||
      old.points != points;
}
