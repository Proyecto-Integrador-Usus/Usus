import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

class InteractiveAgsMap extends StatelessWidget {
  const InteractiveAgsMap({
    super.key,
    required this.points,
    required this.activeZone,
    this.progress = 0.0,
    this.height = 240,
    this.onPointSelected,
  });

  final List<List<double>> points;
  final String activeZone;
  final double progress;
  final double height;
  final void Function(double lat, double lng)? onPointSelected;

  static const double _minLat = 21.825;
  static const double _maxLat = 21.950;
  static const double _minLng = -102.345;
  static const double _maxLng = -102.245;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) => GestureDetector(
          onTapDown: onPointSelected == null
              ? null
              : (details) {
                  final fx = (details.localPosition.dx / constraints.maxWidth)
                      .clamp(0.0, 1.0);
                  final fy = (details.localPosition.dy / height).clamp(0.0, 1.0);
                  final lng = _minLng + fx * (_maxLng - _minLng);
                  final lat = _maxLat - fy * (_maxLat - _minLat);
                  onPointSelected!(lat, lng);
                },
          child: CustomPaint(
            painter: _FallbackMapPainter(
              points: points,
              activeZone: activeZone,
              progress: progress.clamp(0.0, 1.0),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

void openGoogleMapsUrl(String url) {}

class _FallbackMapPainter extends CustomPainter {
  _FallbackMapPainter({
    required this.points,
    required this.activeZone,
    required this.progress,
  });

  final List<List<double>> points;
  final String activeZone;
  final double progress;

  static const double _minLat = 21.825;
  static const double _maxLat = 21.950;
  static const double _minLng = -102.345;
  static const double _maxLng = -102.245;

  Offset _project(List<double> pt, Size size) {
    final x = ((pt[1] - _minLng) / (_maxLng - _minLng)).clamp(0.06, 0.94);
    final y =
        1.0 - ((pt[0] - _minLat) / (_maxLat - _minLat)).clamp(0.08, 0.92);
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

    if (points.isEmpty) return;
    final projected = points.map((p) => _project(p, size)).toList();
    if (projected.length >= 2) {
      final path = Path()..moveTo(projected.first.dx, projected.first.dy);
      for (var i = 1; i < projected.length; i++) {
        path.lineTo(projected[i].dx, projected[i].dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.espresso
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawCircle(projected.first, 6.5, Paint()..color = AppColors.espresso);
      canvas.drawCircle(projected.first, 3, Paint()..color = AppColors.mustard);
    }
    canvas.drawCircle(
      projected.last,
      7,
      Paint()..color = const Color(0xFF2A9D8F),
    );
    canvas.drawCircle(projected.last, 3, Paint()..color = AppColors.white);

    if (progress > 0 && projected.length >= 2) {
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
  bool shouldRepaint(covariant _FallbackMapPainter old) =>
      old.activeZone != activeZone ||
      old.progress != progress ||
      old.points != points;
}
