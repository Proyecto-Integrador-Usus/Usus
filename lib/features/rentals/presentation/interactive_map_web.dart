import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

class InteractiveAgsMap extends StatefulWidget {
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

  @override
  State<InteractiveAgsMap> createState() => _InteractiveAgsMapState();
}

class _InteractiveAgsMapState extends State<InteractiveAgsMap> {
  static int _counter = 0;
  late String _viewId;
  late web.HTMLIFrameElement _iframe;
  late JSFunction _listener;

  @override
  void initState() {
    super.initState();
    _listener = ((web.Event event) {
      final msgEvent = event as web.MessageEvent;
      final raw = msgEvent.data;
      if (raw == null) return;
      final str = raw.dartify();
      if (str is! String) return;
      try {
        final decoded = jsonDecode(str);
        if (decoded is Map && decoded['type'] == 'usus_map_pick') {
          if (decoded['viewId'] != _viewId) return;
          final lat = (decoded['lat'] as num?)?.toDouble();
          final lng = (decoded['lng'] as num?)?.toDouble();
          if (lat != null && lng != null) {
            widget.onPointSelected?.call(lat, lng);
          }
        }
      } catch (_) {}
    }).toJS;
    web.window.addEventListener('message', _listener);
    _registerView();
  }

  void _registerView() {
    _viewId = 'usus-map-${_counter++}';
    _iframe = web.HTMLIFrameElement()
      ..style.border = 'none'
      ..style.width = '100%'
      ..style.height = '100%'
      ..srcdoc = _buildHtml().toJS;
    ui_web.platformViewRegistry.registerViewFactory(
      _viewId,
      (int _) => _iframe,
    );
  }

  @override
  void didUpdateWidget(covariant InteractiveAgsMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.points != widget.points ||
        oldWidget.activeZone != widget.activeZone ||
        oldWidget.progress != widget.progress) {
      _iframe.srcdoc = _buildHtml().toJS;
    }
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  String _buildHtml() {
    final polyJson = jsonEncode(widget.points);
    final interactive = widget.onPointSelected != null;
    final zone = widget.activeZone;
    final progress = widget.progress.clamp(0.0, 1.0);
    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css"/>
<script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>
<style>html,body,#map{margin:0;padding:0;width:100%;height:100%;font-family:sans-serif;}</style>
</head>
<body>
<div id="map"></div>
<script>
const pts = $polyJson;
const center = pts.length ? pts[pts.length - 1] : [21.8818, -102.2916];
const map = L.map('map', { zoomControl: true }).setView(center, pts.length > 1 ? 12 : 13);
L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
  maxZoom: 19,
  attribution: '&copy; OpenStreetMap'
}).addTo(map);

const zoneBands = [
  { name: 'Norte', bounds: [[21.905, -102.37], [21.965, -102.21]], color: '#D4AF37' },
  { name: 'Centro', bounds: [[21.865, -102.37], [21.905, -102.21]], color: '#B08D57' },
  { name: 'Sur', bounds: [[21.805, -102.37], [21.865, -102.21]], color: '#3B2F2F' }
];
zoneBands.forEach(z => {
  const active = z.name.toLowerCase() === '$zone'.toLowerCase();
  L.rectangle(z.bounds, {
    color: z.color,
    weight: active ? 2 : 1,
    fillOpacity: active ? 0.16 : 0.04
  }).addTo(map);
});

let pickedMarker = null;
if (pts.length >= 2) {
  const line = L.polyline(pts, { color: '#3B2F2F', weight: 5, opacity: 0.9 }).addTo(map);
  L.circleMarker(pts[0], { radius: 7, color: '#3B2F2F', fillColor: '#D4AF37', fillOpacity: 1, weight: 2 })
    .bindPopup('Centro operativo').addTo(map);
  pickedMarker = L.circleMarker(pts[pts.length - 1], { radius: 8, color: '#FFFFFF', fillColor: '#2A9D8F', fillOpacity: 1, weight: 2 })
    .bindPopup('Destino').addTo(map);
  const p = $progress;
  if (p > 0) {
    const idx = Math.min(pts.length - 1, Math.max(0, Math.round((pts.length - 1) * p)));
    L.circleMarker(pts[idx], { radius: 9, color: '#3B2F2F', fillColor: '#D4AF37', fillOpacity: 1, weight: 2.5 })
      .bindPopup('Pedido en ruta').addTo(map);
  }
  map.fitBounds(line.getBounds(), { padding: [26, 26] });
} else if (pts.length === 1) {
  pickedMarker = L.marker(pts[0]).addTo(map);
}

if ($interactive) {
  map.on('click', function(e) {
    const { lat, lng } = e.latlng;
    if (pickedMarker) map.removeLayer(pickedMarker);
    pickedMarker = L.marker([lat, lng]).addTo(map);
    window.parent.postMessage(JSON.stringify({
      type: 'usus_map_pick',
      viewId: '$_viewId',
      lat: lat,
      lng: lng
    }), '*');
  });
}
</script>
</body>
</html>
''';
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: HtmlElementView(viewType: _viewId),
    );
  }
}

void openGoogleMapsUrl(String url) {
  web.window.open(url, '_blank');
}
