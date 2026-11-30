import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../data/catalog_api_config.dart';

const pickedPhotoPrefix = 'data:application/octet-stream;base64,';
const maxPhotoBytes = 3 * 1024 * 1024;

Future<String> readPickedPhoto(XFile file) async {
  if (await file.length() > maxPhotoBytes) {
    throw const FormatException('Elige una foto de hasta 3 MiB.');
  }
  final bytes = await file.readAsBytes();
  final jpeg =
      bytes.length >= 3 &&
      bytes[0] == 255 &&
      bytes[1] == 216 &&
      bytes[2] == 255;
  final png =
      bytes.length >= 8 &&
      bytes[0] == 137 &&
      ascii.decode(bytes.sublist(1, 4), allowInvalid: true) == 'PNG';
  final webp =
      bytes.length >= 12 &&
      ascii.decode(bytes.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
      ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP';
  if (!jpeg && !png && !webp) {
    throw const FormatException('Elige una imagen JPEG, PNG o WebP.');
  }
  return '$pickedPhotoPrefix${base64Encode(bytes)}';
}

ImageProvider? productPhotoProvider(String source) {
  if (source.startsWith(pickedPhotoPrefix)) {
    try {
      return MemoryImage(
        base64Decode(source.substring(pickedPhotoPrefix.length)),
      );
    } on FormatException {
      return null;
    }
  }
  if (source.startsWith('assets/')) return AssetImage(source);
  if (RegExp(r'^/api/v1/product-images/[0-9a-f]{64}$').hasMatch(source)) {
    final base = CatalogApiConfig.baseUrl.replaceFirst(RegExp(r'/+$'), '');
    return NetworkImage('$base/product-images/${source.split('/').last}');
  }
  final uri = Uri.tryParse(source);
  return uri != null &&
          uri.host.isNotEmpty &&
          (uri.scheme == 'http' || uri.scheme == 'https')
      ? NetworkImage(source)
      : null;
}

class ProductPhoto extends StatefulWidget {
  const ProductPhoto(
    this.source, {
    super.key,
    required this.placeholder,
    this.semanticLabel,
  });

  final String source;
  final Widget placeholder;
  final String? semanticLabel;

  @override
  State<ProductPhoto> createState() => _ProductPhotoState();
}

class _ProductPhotoState extends State<ProductPhoto> {
  late ImageProvider? provider = productPhotoProvider(widget.source);

  @override
  void didUpdateWidget(ProductPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.source != oldWidget.source) {
      provider = productPhotoProvider(widget.source);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = provider;
    if (photo == null) return widget.placeholder;
    return Image(
      image: photo,
      fit: BoxFit.cover,
      semanticLabel: widget.semanticLabel,
      frameBuilder: (_, child, frame, _) =>
          frame == null ? widget.placeholder : child,
      errorBuilder: (_, _, _) => widget.placeholder,
    );
  }
}
