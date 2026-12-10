import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fast_watermark/fast_watermark.dart';

final Uint8List _samplePngBytes = Uint8List.fromList(<int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
]);

final Uint8List _sampleWebpBytes = Uint8List.fromList(<int>[
  0x52,
  0x49,
  0x46,
  0x46,
  0x24,
  0x00,
  0x00,
  0x00,
  0x57,
  0x45,
  0x42,
  0x50,
  0x56,
  0x50,
  0x38,
  0x20,
]);

final Uint8List _sampleJpegBytes = Uint8List.fromList(<int>[
  0xFF,
  0xD8,
  0xFF,
  0xE0,
  0x00,
  0x10,
  0x4A,
  0x46,
  0x49,
  0x46,
  0x00,
  0x01,
]);

class _MockVideoWatermarkerEngine implements VideoWatermarkerEngine {
  _MockVideoWatermarkerEngine({this.autoComplete = true});

  final bool autoComplete;
  int startCount = 0;
  int cancelCount = 0;
  String? lastInputPath;
  String? lastOutputPath;
  List<WatermarkLayer>? lastLayers;
  VideoWatermarkOptions? lastOptions;

  StreamController<VideoWatermarkProgress>? _progressController;
  Completer<VideoWatermarkResult>? _resultCompleter;
  final List<VideoWatermarkProgress> scriptedProgress =
      <VideoWatermarkProgress>[];
  VideoWatermarkResult? scriptedResult;

  void emitProgress(VideoWatermarkProgress progress) {
    final controller = _progressController;
    if (controller != null && !controller.isClosed) {
      controller.add(progress);
    }
  }

  void complete([VideoWatermarkResult? result]) {
    final completer = _resultCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete(
        result ??
            scriptedResult ??
            VideoWatermarkResult(
              outputFile: File(lastOutputPath!),
              width: 1280,
              height: 720,
              duration: const Duration(seconds: 5),
              elapsed: const Duration(milliseconds: 250),
            ),
      );
    }
    _progressController?.close();
  }

  @override
  VideoWatermarkTask startComposeVideo({
    required String inputPath,
    required String outputPath,
    required List<WatermarkLayer> layers,
    required VideoWatermarkOptions options,
  }) {
    startCount++;
    lastInputPath = inputPath;
    lastOutputPath = outputPath;
    lastLayers = List<WatermarkLayer>.unmodifiable(layers);
    lastOptions = options;

    final controller = StreamController<VideoWatermarkProgress>.broadcast();
    final completer = Completer<VideoWatermarkResult>();
    _progressController = controller;
    _resultCompleter = completer;

    if (autoComplete) {
      Future<void>.microtask(() async {
        for (final event in scriptedProgress) {
          if (completer.isCompleted) break;
          controller.add(event);
          await Future<void>.delayed(Duration.zero);
        }
        if (!completer.isCompleted) {
          final outFile = File(outputPath);
          await outFile.writeAsBytes(const <int>[1, 2, 3, 4]);
          completer.complete(
            scriptedResult ??
                VideoWatermarkResult(
                  outputFile: outFile,
                  width: 1280,
                  height: 720,
                  duration: const Duration(seconds: 5),
                  elapsed: const Duration(milliseconds: 250),
                ),
          );
        }
        if (!controller.isClosed) {
          await controller.close();
        }
      });
    }

    return VideoWatermarkTask(
      progress: controller.stream,
      result: completer.future,
      onCancel: () async {
        cancelCount++;
        if (!completer.isCompleted) {
          completer.completeError(const VideoWatermarkCancelledException());
        }
        if (!controller.isClosed) {
          await controller.close();
        }
      },
    );
  }
}

void main() {
  group('VideoWatermarkOptions', () {
    test('has expected default values', () {
      const options = VideoWatermarkOptions();

      expect(options.outputFormat, VideoOutputFormat.mp4);
      expect(options.codec, VideoOutputCodec.h264);
      expect(options.qualityPreset, VideoQualityPreset.high);
      expect(options.bitrateBps, isNull);
      expect(options.maxDimension, isNull);
      expect(options.includeAudio, isTrue);
      expect(options.optimizeForNetworkUse, isTrue);
      expect(options.progressInterval, const Duration(milliseconds: 100));
    });

    test('validate accepts valid bounds and rejects invalid values', () {
      expect(const VideoWatermarkOptions().validate, returnsNormally);
      expect(
        const VideoWatermarkOptions(
          bitrateBps: 1,
          maxDimension: 2,
          progressInterval: Duration(milliseconds: 1),
        ).validate,
        returnsNormally,
      );

      expect(
        () => const VideoWatermarkOptions(bitrateBps: 0).validate(),
        throwsArgumentError,
      );
      expect(
        () => const VideoWatermarkOptions(bitrateBps: -500000).validate(),
        throwsArgumentError,
      );
      expect(
        () => const VideoWatermarkOptions(maxDimension: 1).validate(),
        throwsArgumentError,
      );
      expect(
        () => const VideoWatermarkOptions(maxDimension: 0).validate(),
        throwsArgumentError,
      );
      expect(
        () => const VideoWatermarkOptions(maxDimension: -1080).validate(),
        throwsArgumentError,
      );
      expect(
        () => const VideoWatermarkOptions(
          progressInterval: Duration.zero,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const VideoWatermarkOptions(
          progressInterval: Duration(milliseconds: -10),
        ).validate(),
        throwsArgumentError,
      );
    });

    test(
      'supports copyWith including clearBitrateBps and clearMaxDimension',
      () {
        const original = VideoWatermarkOptions(
          outputFormat: VideoOutputFormat.mp4,
          codec: VideoOutputCodec.h264,
          qualityPreset: VideoQualityPreset.high,
          bitrateBps: 4000000,
          maxDimension: 1280,
          includeAudio: true,
          optimizeForNetworkUse: true,
          progressInterval: Duration(milliseconds: 100),
        );

        final modified = original.copyWith(
          outputFormat: VideoOutputFormat.mov,
          codec: VideoOutputCodec.hevc,
          qualityPreset: VideoQualityPreset.low,
          bitrateBps: 2000000,
          maxDimension: 720,
          includeAudio: false,
          optimizeForNetworkUse: false,
          progressInterval: const Duration(milliseconds: 250),
        );

        expect(modified.outputFormat, VideoOutputFormat.mov);
        expect(modified.codec, VideoOutputCodec.hevc);
        expect(modified.qualityPreset, VideoQualityPreset.low);
        expect(modified.bitrateBps, 2000000);
        expect(modified.maxDimension, 720);
        expect(modified.includeAudio, isFalse);
        expect(modified.optimizeForNetworkUse, isFalse);
        expect(modified.progressInterval, const Duration(milliseconds: 250));

        final cleared = modified.copyWith(
          clearBitrateBps: true,
          clearMaxDimension: true,
        );
        expect(cleared.bitrateBps, isNull);
        expect(cleared.maxDimension, isNull);
        expect(cleared.codec, VideoOutputCodec.hevc);
      },
    );

    test('supports value equality, hashCode, and toString', () {
      const a = VideoWatermarkOptions(
        codec: VideoOutputCodec.hevc,
        maxDimension: 1280,
        includeAudio: false,
      );
      const b = VideoWatermarkOptions(
        codec: VideoOutputCodec.hevc,
        maxDimension: 1280,
        includeAudio: false,
      );
      const c = VideoWatermarkOptions(
        codec: VideoOutputCodec.h264,
        maxDimension: 1280,
        includeAudio: false,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), contains('VideoWatermarkOptions('));
      expect(a.toString(), contains('codec: VideoOutputCodec.hevc'));
    });
  });

  group('VideoWatermarkProgress', () {
    test('clamps percentage to 0..100 and tracks isIndeterminate', () {
      const below = VideoWatermarkProgress(
        progress: -0.25,
        elapsed: Duration(milliseconds: 100),
      );
      const mid = VideoWatermarkProgress(
        progress: 0.456,
        elapsed: Duration(milliseconds: 500),
      );
      const above = VideoWatermarkProgress(
        progress: 1.5,
        elapsed: Duration(seconds: 2),
        isIndeterminate: true,
      );

      expect(below.percentage, 0);
      expect(below.isIndeterminate, isFalse);
      expect(mid.percentage, 46);
      expect(above.percentage, 100);
      expect(above.isIndeterminate, isTrue);
    });

    test('supports value equality, hashCode, and toString', () {
      const a = VideoWatermarkProgress(
        progress: 0.5,
        elapsed: Duration(seconds: 1),
        isIndeterminate: true,
      );
      const b = VideoWatermarkProgress(
        progress: 0.5,
        elapsed: Duration(seconds: 1),
        isIndeterminate: true,
      );
      const c = VideoWatermarkProgress(
        progress: 0.8,
        elapsed: Duration(seconds: 1),
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), contains('VideoWatermarkProgress('));
      expect(a.toString(), contains('isIndeterminate: true'));
    });
  });

  group('VideoWatermarkResult', () {
    test('supports value equality, hashCode, and toString', () {
      final a = VideoWatermarkResult(
        outputFile: File('/tmp/out.mp4'),
        width: 1920,
        height: 1080,
        duration: const Duration(seconds: 12),
        elapsed: const Duration(milliseconds: 840),
      );
      final b = VideoWatermarkResult(
        outputFile: File('/tmp/out.mp4'),
        width: 1920,
        height: 1080,
        duration: const Duration(seconds: 12),
        elapsed: const Duration(milliseconds: 840),
      );
      final c = VideoWatermarkResult(
        outputFile: File('/tmp/other.mp4'),
        width: 1920,
        height: 1080,
        duration: const Duration(seconds: 12),
        elapsed: const Duration(milliseconds: 840),
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), contains('VideoWatermarkResult('));
      expect(a.toString(), contains('width: 1920, height: 1080'));
    });
  });

  group('VideoWatermarkCancelToken', () {
    test('starts uncancelled and cancels idempotently', () async {
      final token = VideoWatermarkCancelToken();
      expect(token.isCancelled, isFalse);

      var callbackCount = 0;
      token.attach(() async {
        callbackCount++;
      });

      await token.cancel();
      expect(token.isCancelled, isTrue);
      expect(callbackCount, 1);

      await token.cancel();
      expect(token.isCancelled, isTrue);
      expect(callbackCount, 1);
    });

    test(
      'late attach invokes callback immediately when already cancelled',
      () async {
        final token = VideoWatermarkCancelToken();
        await token.cancel();
        expect(token.isCancelled, isTrue);

        var callbackCount = 0;
        token.attach(() async {
          callbackCount++;
        });

        expect(callbackCount, 1);
      },
    );
  });

  group('Watermarker video APIs', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'video_watermarker_test_',
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<File> createDummyVideoFile([String name = 'input.mp4']) async {
      final file = File('${tempDir.path}/$name');
      await file.writeAsBytes(const <int>[0, 1, 2, 3]);
      return file;
    }

    test(
      'startComposeVideo and composeVideo validate paths, layers, and options',
      () async {
        final engine = _MockVideoWatermarkerEngine();
        final watermarker = Watermarker(videoEngine: engine);
        final inputFile = await createDummyVideoFile();
        final outputPath = '${tempDir.path}/output.mp4';
        const validLayer = TextWatermarkLayer(text: '© Test');

        expect(
          () => watermarker.startComposeVideo(
            inputPath: '   ',
            outputPath: outputPath,
            layers: const <WatermarkLayer>[validLayer],
          ),
          throwsArgumentError,
        );
        expect(
          () => watermarker.startComposeVideo(
            inputPath: inputFile.path,
            outputPath: '',
            layers: const <WatermarkLayer>[validLayer],
          ),
          throwsArgumentError,
        );
        expect(
          () => watermarker.startComposeVideo(
            inputPath: inputFile.path,
            outputPath: inputFile.path,
            layers: const <WatermarkLayer>[validLayer],
          ),
          throwsArgumentError,
        );
        expect(
          () => watermarker.startComposeVideo(
            inputPath: inputFile.path,
            outputPath: outputPath,
            layers: const <WatermarkLayer>[],
          ),
          throwsArgumentError,
        );
        expect(
          () => watermarker.startComposeVideo(
            inputPath: inputFile.path,
            outputPath: outputPath,
            layers: const <WatermarkLayer>[TextWatermarkLayer(text: '  ')],
          ),
          throwsArgumentError,
        );
        expect(
          () => watermarker.startComposeVideo(
            inputPath: inputFile.path,
            outputPath: outputPath,
            layers: const <WatermarkLayer>[validLayer],
            options: const VideoWatermarkOptions(maxDimension: 1),
          ),
          throwsArgumentError,
        );

        await expectLater(
          () => watermarker.composeVideo(
            inputPath: inputFile.path,
            outputPath: inputFile.path,
            layers: const <WatermarkLayer>[validLayer],
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => watermarker.composeVideo(
            inputPath: inputFile.path,
            outputPath: outputPath,
            layers: const <WatermarkLayer>[],
          ),
          throwsArgumentError,
        );
        expect(engine.startCount, 0);
      },
    );

    test(
      'startComposeVideo and composeVideo throw FileSystemException when input file is missing',
      () async {
        final engine = _MockVideoWatermarkerEngine();
        final watermarker = Watermarker(videoEngine: engine);
        final missingPath = '${tempDir.path}/does_not_exist.mp4';
        final outputPath = '${tempDir.path}/output.mp4';
        const layers = <WatermarkLayer>[TextWatermarkLayer(text: '© Test')];

        final task = watermarker.startComposeVideo(
          inputPath: missingPath,
          outputPath: outputPath,
          layers: layers,
        );
        await expectLater(task.result, throwsA(isA<FileSystemException>()));

        await expectLater(
          watermarker.composeVideo(
            inputPath: missingPath,
            outputPath: outputPath,
            layers: layers,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(engine.startCount, 0);
      },
    );

    test(
      'startComposeVideo streams ordered progress events and resolves result',
      () async {
        final engine = _MockVideoWatermarkerEngine();
        engine.scriptedProgress.addAll(const <VideoWatermarkProgress>[
          VideoWatermarkProgress(
            progress: 0.25,
            elapsed: Duration(milliseconds: 100),
          ),
          VideoWatermarkProgress(
            progress: 0.65,
            elapsed: Duration(milliseconds: 200),
          ),
          VideoWatermarkProgress(
            progress: 1.0,
            elapsed: Duration(milliseconds: 300),
          ),
        ]);

        final watermarker = Watermarker(videoEngine: engine);
        final inputFile = await createDummyVideoFile();
        final outputPath = '${tempDir.path}/nested/dir/output.mp4';

        final task = watermarker.startComposeVideo(
          inputPath: inputFile.path,
          outputPath: outputPath,
          layers: const <WatermarkLayer>[TextWatermarkLayer(text: '© Stream')],
          options: const VideoWatermarkOptions(
            codec: VideoOutputCodec.hevc,
            maxDimension: 1280,
            includeAudio: false,
          ),
        );

        final received = <VideoWatermarkProgress>[];
        final sub = task.progress.listen(received.add);
        final result = await task.result;
        await sub.cancel();

        expect(engine.startCount, 1);
        expect(engine.lastInputPath, inputFile.path);
        expect(engine.lastOutputPath, outputPath);
        expect(engine.lastOptions?.codec, VideoOutputCodec.hevc);
        expect(engine.lastOptions?.maxDimension, 1280);
        expect(engine.lastOptions?.includeAudio, isFalse);
        expect(File(outputPath).parent.existsSync(), isTrue);
        expect(received.map((e) => e.percentage).toList(), <int>[25, 65, 100]);
        expect(result.outputFile.path, outputPath);
        expect(result.width, 1280);
        expect(result.height, 720);
      },
    );

    test(
      'composeVideo forwards onProgress callbacks and returns result',
      () async {
        final engine = _MockVideoWatermarkerEngine();
        engine.scriptedProgress.addAll(const <VideoWatermarkProgress>[
          VideoWatermarkProgress(
            progress: 0.1,
            elapsed: Duration(milliseconds: 50),
          ),
          VideoWatermarkProgress(
            progress: 0.9,
            elapsed: Duration(milliseconds: 180),
          ),
        ]);

        final watermarker = Watermarker(videoEngine: engine);
        final inputFile = await createDummyVideoFile();
        final outputPath = '${tempDir.path}/compose_out.mp4';
        final observed = <int>[];

        final result = await watermarker.composeVideo(
          inputPath: inputFile.path,
          outputPath: outputPath,
          layers: const <WatermarkLayer>[TextWatermarkLayer(text: '© Video')],
          onProgress: (progress) => observed.add(progress.percentage),
        );

        expect(observed, <int>[10, 90]);
        expect(result.outputFile.path, outputPath);
      },
    );

    test(
      'pre-cancelled VideoWatermarkCancelToken fails without calling engine',
      () async {
        final engine = _MockVideoWatermarkerEngine();
        final watermarker = Watermarker(videoEngine: engine);
        final inputFile = await createDummyVideoFile();
        final outputPath = '${tempDir.path}/cancelled.mp4';
        final cancelToken = VideoWatermarkCancelToken();
        await cancelToken.cancel();

        final task = watermarker.startComposeVideo(
          inputPath: inputFile.path,
          outputPath: outputPath,
          layers: const <WatermarkLayer>[TextWatermarkLayer(text: '© Test')],
          cancelToken: cancelToken,
        );

        await expectLater(
          task.result,
          throwsA(isA<VideoWatermarkCancelledException>()),
        );
        await expectLater(
          watermarker.composeVideo(
            inputPath: inputFile.path,
            outputPath: outputPath,
            layers: const <WatermarkLayer>[TextWatermarkLayer(text: '© Test')],
            cancelToken: cancelToken,
          ),
          throwsA(isA<VideoWatermarkCancelledException>()),
        );
        expect(engine.startCount, 0);
      },
    );

    test(
      'live cancellation via cancelToken.cancel() cancels engine and throws VideoWatermarkCancelledException',
      () async {
        final engine = _MockVideoWatermarkerEngine(autoComplete: false);
        final watermarker = Watermarker(videoEngine: engine);
        final inputFile = await createDummyVideoFile();
        final outputPath = '${tempDir.path}/live_cancel_token.mp4';
        final cancelToken = VideoWatermarkCancelToken();

        final task = watermarker.startComposeVideo(
          inputPath: inputFile.path,
          outputPath: outputPath,
          layers: const <WatermarkLayer>[TextWatermarkLayer(text: '© Live')],
          cancelToken: cancelToken,
        );

        // Let async file existence check complete and engine.startComposeVideo start.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(engine.startCount, 1);

        final resultExpectation = expectLater(
          task.result,
          throwsA(isA<VideoWatermarkCancelledException>()),
        );

        engine.emitProgress(
          const VideoWatermarkProgress(
            progress: 0.4,
            elapsed: Duration(milliseconds: 100),
          ),
        );
        await cancelToken.cancel();

        await resultExpectation;
        expect(engine.cancelCount, 1);
      },
    );

    test(
      'live cancellation via task.cancel() cancels engine and throws VideoWatermarkCancelledException',
      () async {
        final engine = _MockVideoWatermarkerEngine(autoComplete: false);
        final watermarker = Watermarker(videoEngine: engine);
        final inputFile = await createDummyVideoFile();
        final outputPath = '${tempDir.path}/live_cancel_task.mp4';

        final task = watermarker.startComposeVideo(
          inputPath: inputFile.path,
          outputPath: outputPath,
          layers: const <WatermarkLayer>[TextWatermarkLayer(text: '© Task')],
        );

        final resultExpectation = expectLater(
          task.result,
          throwsA(isA<VideoWatermarkCancelledException>()),
        );

        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(engine.startCount, 1);

        await task.cancel();

        await resultExpectation;
        expect(engine.cancelCount, 1);
      },
    );

    test(
      'addTextWatermarkToVideo validates text and delegates single TextWatermarkLayer',
      () async {
        final engine = _MockVideoWatermarkerEngine();
        final watermarker = Watermarker(videoEngine: engine);
        final inputFile = await createDummyVideoFile();
        final outputPath = '${tempDir.path}/text_video.mp4';

        expect(
          () => watermarker.addTextWatermarkToVideo(
            inputPath: inputFile.path,
            outputPath: outputPath,
            text: '   ',
          ),
          throwsArgumentError,
        );
        expect(engine.startCount, 0);

        const textOptions = TextWatermarkOptions(
          fontSize: 42.0,
          bold: true,
          position: WatermarkPosition.topLeft,
        );
        const videoOptions = VideoWatermarkOptions(
          codec: VideoOutputCodec.hevc,
          qualityPreset: VideoQualityPreset.medium,
        );

        final result = await watermarker.addTextWatermarkToVideo(
          inputPath: inputFile.path,
          outputPath: outputPath,
          text: '© Video Stamp',
          textOptions: textOptions,
          videoOptions: videoOptions,
        );

        expect(result.outputFile.path, outputPath);
        expect(engine.startCount, 1);
        expect(engine.lastOptions, equals(videoOptions));
        expect(engine.lastLayers, hasLength(1));
        expect(
          engine.lastLayers!.single,
          equals(textOptions.toLayer('© Video Stamp')),
        );
      },
    );

    test(
      'addImageWatermarkToVideo validates bytes and delegates single ImageWatermarkLayer',
      () async {
        final engine = _MockVideoWatermarkerEngine();
        final watermarker = Watermarker(videoEngine: engine);
        final inputFile = await createDummyVideoFile();
        final outputPath = '${tempDir.path}/image_video.mp4';

        expect(
          () => watermarker.addImageWatermarkToVideo(
            inputPath: inputFile.path,
            outputPath: outputPath,
            watermarkBytes: Uint8List(0),
          ),
          throwsArgumentError,
        );
        expect(
          () => watermarker.addImageWatermarkToVideo(
            inputPath: inputFile.path,
            outputPath: outputPath,
            watermarkBytes: _sampleJpegBytes,
          ),
          throwsArgumentError,
        );
        expect(engine.startCount, 0);

        const imageOptions = ImageWatermarkOptions(
          widthFraction: 0.2,
          opacity: 0.85,
        );
        await watermarker.addImageWatermarkToVideo(
          inputPath: inputFile.path,
          outputPath: outputPath,
          watermarkBytes: _samplePngBytes,
          imageOptions: imageOptions,
        );
        expect(engine.startCount, 1);
        expect(engine.lastLayers, hasLength(1));
        expect(
          engine.lastLayers!.single,
          equals(imageOptions.toLayer(_samplePngBytes)),
        );

        await watermarker.addImageWatermarkToVideo(
          inputPath: inputFile.path,
          outputPath: '${tempDir.path}/webp_video.mp4',
          watermarkBytes: _sampleWebpBytes,
          imageOptions: imageOptions,
        );
        expect(engine.startCount, 2);
        expect(
          engine.lastLayers!.single,
          equals(imageOptions.toLayer(_sampleWebpBytes)),
        );
      },
    );

    test(
      'addImageWatermarkFileToVideo validates watermark file and delegates single ImageWatermarkLayer',
      () async {
        final engine = _MockVideoWatermarkerEngine();
        final watermarker = Watermarker(videoEngine: engine);
        final inputFile = await createDummyVideoFile();
        final outputPath = '${tempDir.path}/image_file_video.mp4';

        await expectLater(
          watermarker.addImageWatermarkFileToVideo(
            inputPath: inputFile.path,
            watermarkFilePath: '${tempDir.path}/missing_logo.png',
            outputPath: outputPath,
          ),
          throwsA(isA<FileSystemException>()),
        );

        final invalidWatermark = File('${tempDir.path}/bad_logo.jpg');
        await invalidWatermark.writeAsBytes(_sampleJpegBytes);
        await expectLater(
          watermarker.addImageWatermarkFileToVideo(
            inputPath: inputFile.path,
            watermarkFilePath: invalidWatermark.path,
            outputPath: outputPath,
          ),
          throwsArgumentError,
        );
        expect(engine.startCount, 0);

        final validWatermark = File('${tempDir.path}/logo.png');
        await validWatermark.writeAsBytes(_samplePngBytes);
        const imageOptions = ImageWatermarkOptions(opacity: 0.75);

        final result = await watermarker.addImageWatermarkFileToVideo(
          inputPath: inputFile.path,
          watermarkFilePath: validWatermark.path,
          outputPath: outputPath,
          imageOptions: imageOptions,
        );

        expect(result.outputFile.path, outputPath);
        expect(engine.startCount, 1);
        expect(engine.lastLayers, hasLength(1));
        expect(
          engine.lastLayers!.single,
          equals(imageOptions.toLayer(_samplePngBytes)),
        );
      },
    );

    test(
      'throws UnsupportedError on non-Android/iOS host without custom videoEngine',
      () async {
        if (Platform.isAndroid || Platform.isIOS) {
          return;
        }
        final watermarker = Watermarker();
        final inputFile = await createDummyVideoFile();
        final outputPath = '${tempDir.path}/unsupported.mp4';

        expect(
          () => watermarker.startComposeVideo(
            inputPath: inputFile.path,
            outputPath: outputPath,
            layers: const <WatermarkLayer>[TextWatermarkLayer(text: '© Test')],
          ),
          throwsUnsupportedError,
        );
      },
    );
  });
}
