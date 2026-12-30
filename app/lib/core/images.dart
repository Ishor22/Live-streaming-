import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

String? _shrink(({Uint8List bytes, int width}) job) {
  final decoded = img.decodeImage(job.bytes);
  if (decoded == null) return null;
  var image = img.bakeOrientation(decoded);
  if (image.width > job.width) image = img.copyResize(image, width: job.width);
  return base64Encode(img.encodeJpg(image, quality: 75));
}

/// Downscales and re-encodes as JPEG off the UI thread.
Future<String?> toUploadJpeg(Uint8List bytes, {int width = 512}) => compute(_shrink, (bytes: bytes, width: width));
