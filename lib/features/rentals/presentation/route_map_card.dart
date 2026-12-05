import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import 'interactive_map.dart';

class RouteMapCard extends StatelessWidget {
  const RouteMapCard({
    super.key,
    required this.routeData,
    this.progress = 0.0,
    this.stageLabel,
    this.onPointSelected,
  });

  final Map<String, dynamic> routeData;
  final double progress;
  final String? stageLabel;
  final void Function(double lat, double lng)? onPointSelected;

  @override
  Widget build(BuildContext context) {
    final zonaLabel = '${routeData['zona_label'] ?? 'Zona Centro'}';
    final etaText = '${routeData['eta_text'] ?? ''}';
    final originLabel = '${routeData['origin_label'] ?? 'Centro operativo'}';
    final formatted = '${routeData['formatted_address'] ?? ''}';
    final rawPoly = routeData['polyline'] as List? ?? const [];
    final points = <List<double>>[];
    for (final p in rawPoly) {
      if (p is List && p.length >= 2) {
        final lat = (p[0] as num?)?.toDouble();
        final lng = (p[1] as num?)?.toDouble();
        if (lat != null && lng != null) points.add([lat, lng]);
      }
    }
    final destLat = (routeData['lat'] as num?)?.toDouble();
    final destLng = (routeData['lng'] as num?)?.toDouble();
    final origLat = (routeData['origin_lat'] as num?)?.toDouble();
    final origLng = (routeData['origin_lng'] as num?)?.toDouble();

    final gmapsUrl = (origLat != null &&
            origLng != null &&
            destLat != null &&
            destLng != null)
        ? 'https://www.google.com/maps/dir/?api=1&origin=$origLat,$origLng&destination=$destLat,$destLng&travelmode=driving'
        : null;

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
          InteractiveAgsMap(
            points: points,
            activeZone: '${routeData['zona'] ?? 'Centro'}',
            progress: progress,
            height: 230,
            onPointSelected: onPointSelected,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                Expanded(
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
                if (gmapsUrl != null) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => openGoogleMapsUrl(gmapsUrl),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Google Maps'),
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
