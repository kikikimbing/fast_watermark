import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'android/android_video_watermarker_engine.dart';
import 'android/android_watermarker_engine.dart';
import 'ios/ios_video_watermarker_engine.dart';
import 'ios/ios_watermarker_engine.dart';
import 'models/video_watermark_options.dart';
import 'models/watermark_compose.dart';
import 'models/watermark_options.dart';
import 'video_watermarker_engine.dart';
import 'watermark_image_format.dart';
import 'watermarker_engine.dart';

/// High-level API for adding text, PNG/WebP image, or multi-layer watermarks
/// to images and videos using direct native interop on Android and iOS.
class Watermarker {
  /// Creates a [Watermarker] instance, optionally overriding the native image
  /// [engine] or [videoEngine] (useful for testing).
  Watermarker({WatermarkerEngine? engine, VideoWatermarkerEngine? videoEngine})
    : _engine = engine,
      _videoEngine = videoEngine;

  final WatermarkerEngine? _engine;
  final VideoWatermarkerEngine? _videoEngine;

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

  VideoWatermarkerEngine _resolveVideoEngine() {
    final override = _videoEngine;
    if (override != null) {
      return override;
    }
    if (Platform.isAndroid) {
      return AndroidVideoWatermarkerEngine();
    }
    if (Platform.isIOS) {
      return IosVideoWatermarkerEngine();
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

  /// Starts an asynchronous hardware-accelerated video watermark export reading
  /// from [inputPath], compositing [layers] onto every frame, and writing to
  /// [outputPath].
  ///
  /// Returns a [VideoWatermarkTask] with a broadcast [VideoWatermarkTask.progress]
  /// stream, completion [VideoWatermarkTask.result], and [VideoWatermarkTask.cancel].
  VideoWatermarkTask startComposeVideo({
    required String inputPath,
    required String outputPath,
    required List<WatermarkLayer> layers,
    VideoWatermarkOptions options = const VideoWatermarkOptions(),
    VideoWatermarkCancelToken? cancelToken,
  }) {
    _validateVideoPaths(inputPath, outputPath);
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

    if (cancelToken?.isCancelled ?? false) {
      return VideoWatermarkTask(
        progress: const Stream<VideoWatermarkProgress>.empty(),
        result: Future<VideoWatermarkResult>.error(
          const VideoWatermarkCancelledException(),
        ),
        onCancel: () async {},
      );
    }

    final engine = _resolveVideoEngine();
    final progressController =
        StreamController<VideoWatermarkProgress>.broadcast();
    final resultCompleter = Completer<VideoWatermarkResult>();
    VideoWatermarkTask? activeTask;
    var cancelled = false;

    Future<void> cancelExport() async {
      if (cancelled) return;
      cancelled = true;
      final task = activeTask;
      if (task != null) {
        await task.cancel();
      } else if (!resultCompleter.isCompleted) {
        resultCompleter.completeError(const VideoWatermarkCancelledException());
        if (!progressController.isClosed) {
          await progressController.close();
        }
      }
    }

    cancelToken?.attach(cancelExport);

    () async {
      StreamSubscription<VideoWatermarkProgress>? progressSub;
      try {
        final inputFile = File(inputPath);
        if (!await inputFile.exists()) {
          throw FileSystemException(
            'Input video file does not exist.',
            inputPath,
          );
        }
        if (cancelled) {
          throw const VideoWatermarkCancelledException();
        }

        final outputFile = File(outputPath);
        await outputFile.parent.create(recursive: true);
        if (cancelled) {
          throw const VideoWatermarkCancelledException();
        }

        final task = engine.startComposeVideo(
          inputPath: inputPath,
          outputPath: outputPath,
          layers: List<WatermarkLayer>.unmodifiable(layers),
          options: options,
        );
        activeTask = task;

        progressSub = task.progress.listen(
          (event) {
            if (!progressController.isClosed) {
              progressController.add(event);
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!progressController.isClosed) {
              progressController.addError(error, stackTrace);
            }
          },
        );

        final res = await task.result;
        if (!resultCompleter.isCompleted) {
          resultCompleter.complete(res);
        }
      } catch (error, stackTrace) {
        if (!resultCompleter.isCompleted) {
          resultCompleter.completeError(error, stackTrace);
        }
      } finally {
        await progressSub?.cancel();
        if (!progressController.isClosed) {
          await progressController.close();
        }
      }
    }();

    return VideoWatermarkTask(
      progress: progressController.stream,
      result: resultCompleter.future,
      onCancel: cancelExport,
    );
  }

  /// Composites one or more [layers] onto the video at [inputPath] and writes
  /// the watermarked video to [outputPath].
  Future<VideoWatermarkResult> composeVideo({
    required String inputPath,
    required String outputPath,
    required List<WatermarkLayer> layers,
    VideoWatermarkOptions options = const VideoWatermarkOptions(),
    void Function(VideoWatermarkProgress progress)? onProgress,
    VideoWatermarkCancelToken? cancelToken,
  }) async {
    final task = startComposeVideo(
      inputPath: inputPath,
      outputPath: outputPath,
      layers: layers,
      options: options,
      cancelToken: cancelToken,
    );
    StreamSubscription<VideoWatermarkProgress>? subscription;
    if (onProgress != null) {
      subscription = task.progress.listen(onProgress);
    }
    try {
      return await task.result;
    } finally {
      await subscription?.cancel();
    }
  }

  /// Adds a text watermark [text] onto the video at [inputPath] and writes the
  /// watermarked video to [outputPath].
  Future<VideoWatermarkResult> addTextWatermarkToVideo({
    required String inputPath,
    required String outputPath,
    required String text,
    TextWatermarkOptions textOptions = const TextWatermarkOptions(),
    VideoWatermarkOptions videoOptions = const VideoWatermarkOptions(),
    void Function(VideoWatermarkProgress progress)? onProgress,
    VideoWatermarkCancelToken? cancelToken,
  }) {
    if (text.trim().isEmpty) {
      throw ArgumentError.value(
        text,
        'text',
        'Watermark text must not be empty or whitespace.',
      );
    }
    textOptions.validate();
    return composeVideo(
      inputPath: inputPath,
      outputPath: outputPath,
      layers: <WatermarkLayer>[textOptions.toLayer(text)],
      options: videoOptions,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  /// Composites a PNG or WebP [watermarkBytes] image onto the video at
  /// [inputPath] and writes the watermarked video to [outputPath].
  Future<VideoWatermarkResult> addImageWatermarkToVideo({
    required String inputPath,
    required String outputPath,
    required Uint8List watermarkBytes,
    ImageWatermarkOptions imageOptions = const ImageWatermarkOptions(),
    VideoWatermarkOptions videoOptions = const VideoWatermarkOptions(),
    void Function(VideoWatermarkProgress progress)? onProgress,
    VideoWatermarkCancelToken? cancelToken,
  }) {
    _validateWatermarkImageBytes(watermarkBytes);
    imageOptions.validate();
    return composeVideo(
      inputPath: inputPath,
      outputPath: outputPath,
      layers: <WatermarkLayer>[imageOptions.toLayer(watermarkBytes)],
      options: videoOptions,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  /// Reads a PNG or WebP watermark from [watermarkFilePath], composites it onto
  /// the video at [inputPath], and writes the result to [outputPath].
  Future<VideoWatermarkResult> addImageWatermarkFileToVideo({
    required String inputPath,
    required String watermarkFilePath,
    required String outputPath,
    ImageWatermarkOptions imageOptions = const ImageWatermarkOptions(),
    VideoWatermarkOptions videoOptions = const VideoWatermarkOptions(),
    void Function(VideoWatermarkProgress progress)? onProgress,
    VideoWatermarkCancelToken? cancelToken,
  }) async {
    _validateVideoPaths(inputPath, outputPath);
    imageOptions.validate();
    videoOptions.validate();
    final watermarkBytes = await _readRequiredFileBytes(
      watermarkFilePath,
      'Watermark image file does not exist.',
    );
    _validateWatermarkImageBytes(watermarkBytes);
    return composeVideo(
      inputPath: inputPath,
      outputPath: outputPath,
      layers: <WatermarkLayer>[imageOptions.toLayer(watermarkBytes)],
      options: videoOptions,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  void _validateVideoPaths(String inputPath, String outputPath) {
    if (inputPath.trim().isEmpty) {
      throw ArgumentError.value(
        inputPath,
        'inputPath',
        'Input video path must not be empty.',
      );
    }
    if (outputPath.trim().isEmpty) {
      throw ArgumentError.value(
        outputPath,
        'outputPath',
        'Output video path must not be empty.',
      );
    }
    if (File(inputPath).absolute.path == File(outputPath).absolute.path) {
      throw ArgumentError.value(
        outputPath,
        'outputPath',
        'Output video path must differ from input video path.',
      );
    }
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
