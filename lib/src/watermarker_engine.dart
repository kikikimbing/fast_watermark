import 'dart:typed_data';

import 'models/watermark_options.dart';

/// Platform-specific native engine interface for applying watermarks.
abstract interface class WatermarkerEngine {
  /// Applies [text] as a watermark onto [imageBytes] using [options] and returns
  /// the encoded output image bytes.
  Future<Uint8List> addTextWatermark({
    required Uint8List imageBytes,
    required String text,
    required TextWatermarkOptions options,
  });
}
