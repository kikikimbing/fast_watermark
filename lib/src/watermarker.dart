import 'dart:io';
import 'dart:typed_data';

import 'android/android_watermarker_engine.dart';
import 'ios/ios_watermarker_engine.dart';
import 'models/watermark_options.dart';
import 'watermarker_engine.dart';

/// High-level API for adding text watermarks to images using direct native interop.
class Watermarker {
  /// Creates a [Watermarker] instance, optionally overriding the native [engine]
  /// (useful for testing).
  Watermarker({WatermarkerEngine? engine}) : _engine = engine;

  final WatermarkerEngine? _engine;

  WatermarkerEngine _resolveEngine() {
    final override = _engine;
    if (override != null) {
      return override;
    }
    if (Platform.isAndroid) {
      return AndroidWatermarkerEngine();
    }
    if (Platform.isIOS) {
      return IosWatermarkerEngine();
    }
    throw UnsupportedError(
      'Watermarker currently only supports Android and iOS.',
    );
  }

  /// Adds a string watermark [text] onto [imageBytes] and returns the encoded
  /// image bytes.
  Future<Uint8List> addTextWatermark({
    required Uint8List imageBytes,
    required String text,
    TextWatermarkOptions options = const TextWatermarkOptions(),
  }) async {
    if (imageBytes.isEmpty) {
      throw ArgumentError.value(
        imageBytes,
        'imageBytes',
        'Image bytes must not be empty.',
      );
    }
    if (text.trim().isEmpty) {
      throw ArgumentError.value(
        text,
        'text',
        'Watermark text must not be empty or whitespace.',
      );
    }
    options.validate();

    final engine = _resolveEngine();
    return engine.addTextWatermark(
      imageBytes: imageBytes,
      text: text,
      options: options,
    );
  }

  /// Reads an image from [filePath], applies [text] as a watermark, and returns
  /// the encoded image bytes.
  Future<Uint8List> addTextWatermarkFromFile({
    required String filePath,
    required String text,
    TextWatermarkOptions options = const TextWatermarkOptions(),
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException('Input image file does not exist.', filePath);
    }
    final bytes = await file.readAsBytes();
    return addTextWatermark(
      imageBytes: bytes,
      text: text,
      options: options,
    );
  }

  /// Reads an image from [inputPath], applies [text] as a watermark, writes the
  /// result to [outputPath], and returns the output [File].
  Future<File> addTextWatermarkToFile({
    required String inputPath,
    required String outputPath,
    required String text,
    TextWatermarkOptions options = const TextWatermarkOptions(),
  }) async {
    final watermarkedBytes = await addTextWatermarkFromFile(
      filePath: inputPath,
      text: text,
      options: options,
    );
    final outputFile = File(outputPath);
    await outputFile.parent.create(recursive: true);
    return outputFile.writeAsBytes(watermarkedBytes, flush: true);
  }
}
