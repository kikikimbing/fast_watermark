import 'dart:io';
import 'dart:typed_data';

import 'android/android_watermarker_engine.dart';
import 'ios/ios_watermarker_engine.dart';
import 'models/watermark_options.dart';
import 'watermark_image_format.dart';
import 'watermarker_engine.dart';

/// High-level API for adding text or image watermarks using direct native interop.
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
    final bytes = await _readRequiredFileBytes(
      filePath,
      'Input image file does not exist.',
    );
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
    return _writeOutputFile(outputPath, watermarkedBytes);
  }

  /// Composites a PNG or WebP [watermarkBytes] image onto [imageBytes] and
  /// returns the encoded image bytes.
  Future<Uint8List> addImageWatermark({
    required Uint8List imageBytes,
    required Uint8List watermarkBytes,
    ImageWatermarkOptions options = const ImageWatermarkOptions(),
  }) async {
    if (imageBytes.isEmpty) {
      throw ArgumentError.value(
        imageBytes,
        'imageBytes',
        'Image bytes must not be empty.',
      );
    }
    if (watermarkBytes.isEmpty) {
      throw ArgumentError.value(
        watermarkBytes,
        'watermarkBytes',
        'Watermark image bytes must not be empty.',
      );
    }
    if (detectWatermarkImageFormat(watermarkBytes) == null) {
      throw ArgumentError.value(
        watermarkBytes,
        'watermarkBytes',
        'Watermark image must be in PNG or WebP format.',
      );
    }
    options.validate();

    final engine = _resolveEngine();
    return engine.addImageWatermark(
      imageBytes: imageBytes,
      watermarkBytes: watermarkBytes,
      options: options,
    );
  }

  /// Reads a base image from [filePath] and a PNG/WebP watermark from
  /// [watermarkFilePath], composites them, and returns the encoded image bytes.
  Future<Uint8List> addImageWatermarkFromFile({
    required String filePath,
    required String watermarkFilePath,
    ImageWatermarkOptions options = const ImageWatermarkOptions(),
  }) async {
    final imageBytes = await _readRequiredFileBytes(
      filePath,
      'Input image file does not exist.',
    );
    final watermarkBytes = await _readRequiredFileBytes(
      watermarkFilePath,
      'Watermark image file does not exist.',
    );
    return addImageWatermark(
      imageBytes: imageBytes,
      watermarkBytes: watermarkBytes,
      options: options,
    );
  }

  /// Reads a base image from [inputPath] and a PNG/WebP watermark from
  /// [watermarkFilePath], composites them, writes the result to [outputPath],
  /// and returns the output [File].
  Future<File> addImageWatermarkToFile({
    required String inputPath,
    required String watermarkFilePath,
    required String outputPath,
    ImageWatermarkOptions options = const ImageWatermarkOptions(),
  }) async {
    final watermarkedBytes = await addImageWatermarkFromFile(
      filePath: inputPath,
      watermarkFilePath: watermarkFilePath,
      options: options,
    );
    return _writeOutputFile(outputPath, watermarkedBytes);
  }

  Future<Uint8List> _readRequiredFileBytes(
    String filePath,
    String missingMessage,
  ) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileSystemException(missingMessage, filePath);
    }
    return file.readAsBytes();
  }

  Future<File> _writeOutputFile(String outputPath, Uint8List bytes) async {
    final outputFile = File(outputPath);
    await outputFile.parent.create(recursive: true);
    return outputFile.writeAsBytes(bytes, flush: true);
  }
}
