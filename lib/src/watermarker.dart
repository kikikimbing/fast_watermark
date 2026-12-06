import 'dart:io';
import 'dart:typed_data';

import 'android/android_watermarker_engine.dart';
import 'ios/ios_watermarker_engine.dart';
import 'models/watermark_compose.dart';
import 'models/watermark_options.dart';
import 'watermark_image_format.dart';
import 'watermarker_engine.dart';

/// High-level API for adding text, PNG/WebP image, or multi-layer watermarks
/// using direct native interop on Android and iOS.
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
    return addTextWatermark(imageBytes: bytes, text: text, options: options);
  }

  /// Reads an image from [inputPath], applies [text] as a watermark, writes the
  /// result to [outputPath], and returns the output [File].
  Future<File> addTextWatermarkToFile({
    required String inputPath,
    required String outputPath,
    required String text,
    TextWatermarkOptions options = const TextWatermarkOptions(),
  }) async {
    if (text.trim().isEmpty) {
      throw ArgumentError.value(
        text,
        'text',
        'Watermark text must not be empty or whitespace.',
      );
    }
    options.validate();
    return composeFile(
      inputPath: inputPath,
      outputPath: outputPath,
      layers: <WatermarkLayer>[options.toLayer(text)],
      options: options.toComposeOptions(),
    );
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
    _validateWatermarkImageBytes(watermarkBytes);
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
    options.validate();
    final watermarkBytes = await _readRequiredFileBytes(
      watermarkFilePath,
      'Watermark image file does not exist.',
    );
    _validateWatermarkImageBytes(watermarkBytes);
    return composeFile(
      inputPath: inputPath,
      outputPath: outputPath,
      layers: <WatermarkLayer>[options.toLayer(watermarkBytes)],
      options: options.toComposeOptions(),
    );
  }

  /// Composites one or more [layers] onto [imageBytes] in a single native pass
  /// and returns the encoded image bytes.
  Future<Uint8List> compose({
    required Uint8List imageBytes,
    required List<WatermarkLayer> layers,
    WatermarkComposeOptions options = const WatermarkComposeOptions(),
  }) async {
    if (imageBytes.isEmpty) {
      throw ArgumentError.value(
        imageBytes,
        'imageBytes',
        'Image bytes must not be empty.',
      );
    }
    _validateLayersAndComposeOptions(layers, options);

    final engine = _resolveEngine();
    return engine.compose(
      imageBytes: imageBytes,
      layers: layers,
      options: options,
    );
  }

  /// Streams [inputPath] through the native compositor with [layers] and writes
  /// the watermarked result directly to [outputPath], returning the output [File].
  Future<File> composeFile({
    required String inputPath,
    required String outputPath,
    required List<WatermarkLayer> layers,
    WatermarkComposeOptions options = const WatermarkComposeOptions(),
  }) async {
    _validateLayersAndComposeOptions(layers, options);

    final inputFile = File(inputPath);
    if (!await inputFile.exists()) {
      throw FileSystemException('Input image file does not exist.', inputPath);
    }

    final engine = _resolveEngine();
    final outputFile = File(outputPath);
    await outputFile.parent.create(recursive: true);

    await engine.composeFile(
      inputPath: inputPath,
      outputPath: outputPath,
      layers: layers,
      options: options,
    );
    return outputFile;
  }

  /// Sequentially processes a batch of `(inputPath, outputPath)` [items] using
  /// [composeFile] to keep peak memory bounded across large photo sets.
  Future<List<File>> composeBatch({
    required List<({String inputPath, String outputPath})> items,
    required List<WatermarkLayer> layers,
    WatermarkComposeOptions options = const WatermarkComposeOptions(),
  }) async {
    _validateLayersAndComposeOptions(layers, options);

    final outputs = <File>[];
    for (final item in items) {
      final file = await composeFile(
        inputPath: item.inputPath,
        outputPath: item.outputPath,
        layers: layers,
        options: options,
      );
      outputs.add(file);
    }
    return outputs;
  }

  void _validateWatermarkImageBytes(Uint8List watermarkBytes) {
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
  }

  void _validateLayersAndComposeOptions(
    List<WatermarkLayer> layers,
    WatermarkComposeOptions options,
  ) {
    if (layers.isEmpty) {
      throw ArgumentError.value(
        layers,
        'layers',
        'At least one watermark layer is required.',
      );
    }
    for (final layer in layers) {
      layer.validate();
    }
    options.validate();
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
}
