import 'dart:typed_data';

import 'models/watermark_compose.dart';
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

  /// Composites a PNG or WebP [watermarkBytes] image onto [imageBytes] using
  /// [options] and returns the encoded output image bytes.
  Future<Uint8List> addImageWatermark({
    required Uint8List imageBytes,
    required Uint8List watermarkBytes,
    required ImageWatermarkOptions options,
  });

  /// Composites one or more [layers] onto [imageBytes] in a single native
  /// decode/draw/encode pass and returns the encoded output image bytes.
  Future<Uint8List> compose({
    required Uint8List imageBytes,
    required List<WatermarkLayer> layers,
    required WatermarkComposeOptions options,
  });

  /// Streams [inputPath] directly to [outputPath] on the native platform,
  /// compositing [layers] in a single pass with [options].
  Future<void> composeFile({
    required String inputPath,
    required String outputPath,
    required List<WatermarkLayer> layers,
    required WatermarkComposeOptions options,
  });
}
