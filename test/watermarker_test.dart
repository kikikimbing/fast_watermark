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

class _FakeWatermarkerEngine implements WatermarkerEngine {
  _FakeWatermarkerEngine(this.resultBytes);

  final Uint8List resultBytes;
  Uint8List? lastImageBytes;
  String? lastText;
  TextWatermarkOptions? lastTextOptions;
  Uint8List? lastWatermarkBytes;
  ImageWatermarkOptions? lastImageOptions;
  List<WatermarkLayer>? lastLayers;
  WatermarkComposeOptions? lastComposeOptions;
  String? lastInputPath;
  String? lastOutputPath;
  final List<({String inputPath, String outputPath})> recordedComposeFileCalls =
      <({String inputPath, String outputPath})>[];
  int textCallCount = 0;
  int imageCallCount = 0;
  int composeCallCount = 0;
  int composeFileCallCount = 0;

  @override
  Future<Uint8List> addTextWatermark({
    required Uint8List imageBytes,
    required String text,
    required TextWatermarkOptions options,
  }) async {
    textCallCount++;
    lastImageBytes = imageBytes;
    lastText = text;
    lastTextOptions = options;
    return resultBytes;
  }

  @override
  Future<Uint8List> addImageWatermark({
    required Uint8List imageBytes,
    required Uint8List watermarkBytes,
    required ImageWatermarkOptions options,
  }) async {
    imageCallCount++;
    lastImageBytes = imageBytes;
    lastWatermarkBytes = watermarkBytes;
    lastImageOptions = options;
    return resultBytes;
  }

  @override
  Future<Uint8List> compose({
    required Uint8List imageBytes,
    required List<WatermarkLayer> layers,
    required WatermarkComposeOptions options,
  }) async {
    composeCallCount++;
    lastImageBytes = imageBytes;
    lastLayers = List<WatermarkLayer>.unmodifiable(layers);
    lastComposeOptions = options;
    return resultBytes;
  }

  @override
  Future<void> composeFile({
    required String inputPath,
    required String outputPath,
    required List<WatermarkLayer> layers,
    required WatermarkComposeOptions options,
  }) async {
    composeFileCallCount++;
    lastInputPath = inputPath;
    lastOutputPath = outputPath;
    lastLayers = List<WatermarkLayer>.unmodifiable(layers);
    lastComposeOptions = options;
    recordedComposeFileCalls.add((
      inputPath: inputPath,
      outputPath: outputPath,
    ));
    await File(outputPath).writeAsBytes(resultBytes);
  }
}

void main() {
  group('detectWatermarkImageFormat', () {
    test('detects PNG and WebP magic bytes', () {
      expect(
        detectWatermarkImageFormat(_samplePngBytes),
        WatermarkImageFormat.png,
      );
      expect(
        detectWatermarkImageFormat(_sampleWebpBytes),
        WatermarkImageFormat.webp,
      );
    });

    test('returns null for JPEG, short, empty, and non-WebP RIFF bytes', () {
      expect(detectWatermarkImageFormat(Uint8List(0)), isNull);
      expect(
        detectWatermarkImageFormat(Uint8List.fromList([0x89, 0x50, 0x4E])),
        isNull,
      );
      expect(detectWatermarkImageFormat(_sampleJpegBytes), isNull);
      // RIFF....WAVE (not WEBP)
      expect(
        detectWatermarkImageFormat(
          Uint8List.fromList([
            0x52,
            0x49,
            0x46,
            0x46,
            0x00,
            0x00,
            0x00,
            0x00,
            0x57,
            0x41,
            0x56,
            0x45,
          ]),
        ),
        isNull,
      );
    });
  });

  group('TextWatermarkOptions', () {
    test('has expected default values', () {
      const options = TextWatermarkOptions();

      expect(options.fontSize, 36.0);
      expect(options.color, const Color(0xCCFFFFFF));
      expect(options.position, WatermarkPosition.bottomRight);
      expect(options.customPosition, isNull);
      expect(options.marginX, 24.0);
      expect(options.marginY, 24.0);
      expect(options.bold, isFalse);
      expect(options.outputFormat, WatermarkOutputFormat.jpeg);
      expect(options.quality, 90);
    });

    test('supports value equality and hashCode', () {
      const custom = WatermarkCustomPosition.normalized(x: 0.25, y: 0.75);
      const a = TextWatermarkOptions(
        fontSize: 42.0,
        color: Color(0xFFFF0000),
        position: WatermarkPosition.topCenter,
        customPosition: custom,
        marginX: 12.0,
        marginY: 16.0,
        bold: true,
        outputFormat: WatermarkOutputFormat.png,
        quality: 80,
      );
      const b = TextWatermarkOptions(
        fontSize: 42.0,
        color: Color(0xFFFF0000),
        position: WatermarkPosition.topCenter,
        customPosition: custom,
        marginX: 12.0,
        marginY: 16.0,
        bold: true,
        outputFormat: WatermarkOutputFormat.png,
        quality: 80,
      );
      const c = TextWatermarkOptions(fontSize: 20.0);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), contains('fontSize: 42.0'));
      expect(a.toString(), contains('customPosition: WatermarkCustomPosition'));
    });

    test('copyWith overrides and clears customPosition', () {
      const base = TextWatermarkOptions();
      const custom = WatermarkCustomPosition.pixels(x: 10, y: 20);
      final updated = base.copyWith(
        fontSize: 48.0,
        color: const Color(0xFF00FFFF),
        position: WatermarkPosition.center,
        customPosition: custom,
        marginX: 8.0,
        marginY: 10.0,
        bold: true,
        outputFormat: WatermarkOutputFormat.png,
        quality: 75,
      );

      expect(updated.fontSize, 48.0);
      expect(updated.color, const Color(0xFF00FFFF));
      expect(updated.position, WatermarkPosition.center);
      expect(updated.customPosition, custom);
      expect(updated.marginX, 8.0);
      expect(updated.marginY, 10.0);
      expect(updated.bold, isTrue);
      expect(updated.outputFormat, WatermarkOutputFormat.png);
      expect(updated.quality, 75);

      expect(
        updated.copyWith(clearCustomPosition: true).customPosition,
        isNull,
      );
      expect(base.copyWith(), equals(base));
    });

    test('validate accepts valid boundary values', () {
      const minQuality = TextWatermarkOptions(
        fontSize: 1.0,
        marginX: 0.0,
        marginY: 0.0,
        quality: 0,
      );
      const maxQuality = TextWatermarkOptions(
        quality: 100,
        customPosition: WatermarkCustomPosition.normalized(x: 0.0, y: 1.0),
      );

      expect(minQuality.validate, returnsNormally);
      expect(maxQuality.validate, returnsNormally);
    });

    test('validate throws ArgumentError for invalid values', () {
      expect(
        () => const TextWatermarkOptions(fontSize: 0).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkOptions(fontSize: -10).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkOptions(fontSize: double.nan).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkOptions(fontSize: double.infinity).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkOptions(marginX: -1).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkOptions(marginY: -0.5).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkOptions(marginX: double.nan).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkOptions(marginY: double.infinity).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkOptions(quality: -1).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkOptions(quality: 101).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkOptions(
          customPosition: WatermarkCustomPosition.normalized(x: 1.5, y: 0.5),
        ).validate(),
        throwsArgumentError,
      );
    });
  });

  group('ImageWatermarkOptions', () {
    test('has expected default values', () {
      const options = ImageWatermarkOptions();

      expect(options.position, WatermarkPosition.bottomRight);
      expect(options.customPosition, isNull);
      expect(options.marginX, 24.0);
      expect(options.marginY, 24.0);
      expect(options.opacity, 1.0);
      expect(options.widthFraction, 0.25);
      expect(options.width, isNull);
      expect(options.height, isNull);
      expect(options.outputFormat, WatermarkOutputFormat.jpeg);
      expect(options.quality, 90);
    });

    test('supports equality, hashCode, and copyWith', () {
      const custom = WatermarkCustomPosition.normalized(x: 0.5, y: 0.5);
      const a = ImageWatermarkOptions(
        position: WatermarkPosition.topLeft,
        customPosition: custom,
        marginX: 10.0,
        marginY: 12.0,
        opacity: 0.6,
        widthFraction: 0.3,
        width: 120.0,
        height: 60.0,
        outputFormat: WatermarkOutputFormat.png,
        quality: 85,
      );
      final b = const ImageWatermarkOptions().copyWith(
        position: WatermarkPosition.topLeft,
        customPosition: custom,
        marginX: 10.0,
        marginY: 12.0,
        opacity: 0.6,
        widthFraction: 0.3,
        width: 120.0,
        height: 60.0,
        outputFormat: WatermarkOutputFormat.png,
        quality: 85,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a.toString(), contains('opacity: 0.6'));

      final cleared = a.copyWith(
        clearCustomPosition: true,
        clearWidthFraction: true,
        clearWidth: true,
        clearHeight: true,
      );
      expect(cleared.customPosition, isNull);
      expect(cleared.widthFraction, isNull);
      expect(cleared.width, isNull);
      expect(cleared.height, isNull);
    });

    test('validate throws ArgumentError for invalid values', () {
      expect(
        () => const ImageWatermarkOptions(opacity: -0.1).validate(),
        throwsArgumentError,
      );
      expect(
        () => const ImageWatermarkOptions(opacity: 1.1).validate(),
        throwsArgumentError,
      );
      expect(
        () => const ImageWatermarkOptions(opacity: double.nan).validate(),
        throwsArgumentError,
      );
      expect(
        () => const ImageWatermarkOptions(widthFraction: 0.0).validate(),
        throwsArgumentError,
      );
      expect(
        () => const ImageWatermarkOptions(widthFraction: 1.2).validate(),
        throwsArgumentError,
      );
      expect(
        () => const ImageWatermarkOptions(width: 0.0).validate(),
        throwsArgumentError,
      );
      expect(
        () => const ImageWatermarkOptions(height: -5.0).validate(),
        throwsArgumentError,
      );
      expect(
        () => const ImageWatermarkOptions(quality: 101).validate(),
        throwsArgumentError,
      );
      expect(
        () => const ImageWatermarkOptions(
          customPosition: WatermarkCustomPosition.pixels(x: -1, y: 0),
        ).validate(),
        throwsArgumentError,
      );
    });
  });

  group('WatermarkerException', () {
    test('formats message with and without cause', () {
      const withoutCause = WatermarkerException('decode failed');
      const withCause = WatermarkerException('encode failed', cause: 'io');

      expect(withoutCause.toString(), 'WatermarkerException: decode failed');
      expect(
        withCause.toString(),
        'WatermarkerException: encode failed (cause: io)',
      );
    });
  });

  group('Watermarker text', () {
    test('rejects empty imageBytes', () async {
      final engine = _FakeWatermarkerEngine(Uint8List.fromList([1, 2, 3]));
      final watermarker = Watermarker(engine: engine);

      await expectLater(
        watermarker.addTextWatermark(
          imageBytes: Uint8List(0),
          text: 'Watermark',
        ),
        throwsArgumentError,
      );
      expect(engine.textCallCount, 0);
    });

    test('rejects empty and whitespace-only text', () async {
      final engine = _FakeWatermarkerEngine(Uint8List.fromList([1, 2, 3]));
      final watermarker = Watermarker(engine: engine);
      final input = Uint8List.fromList([10, 20, 30]);

      await expectLater(
        watermarker.addTextWatermark(imageBytes: input, text: ''),
        throwsArgumentError,
      );
      await expectLater(
        watermarker.addTextWatermark(imageBytes: input, text: '   \n\t '),
        throwsArgumentError,
      );
      expect(engine.textCallCount, 0);
    });

    test('validates options before delegating to engine', () async {
      final engine = _FakeWatermarkerEngine(Uint8List.fromList([1, 2, 3]));
      final watermarker = Watermarker(engine: engine);

      await expectLater(
        watermarker.addTextWatermark(
          imageBytes: Uint8List.fromList([10, 20]),
          text: '© Test',
          options: const TextWatermarkOptions(fontSize: 0),
        ),
        throwsArgumentError,
      );
      expect(engine.textCallCount, 0);
    });

    test('delegates addTextWatermark to injected engine', () async {
      final expectedOutput = Uint8List.fromList([9, 8, 7, 6]);
      final engine = _FakeWatermarkerEngine(expectedOutput);
      final watermarker = Watermarker(engine: engine);
      final input = Uint8List.fromList([1, 2, 3, 4]);
      const options = TextWatermarkOptions(
        fontSize: 44.0,
        position: WatermarkPosition.topLeft,
        customPosition: WatermarkCustomPosition.normalized(x: 0.2, y: 0.8),
        bold: true,
        outputFormat: WatermarkOutputFormat.png,
      );

      final result = await watermarker.addTextWatermark(
        imageBytes: input,
        text: '© Watermarker',
        options: options,
      );

      expect(result, expectedOutput);
      expect(engine.textCallCount, 1);
      expect(engine.lastImageBytes, input);
      expect(engine.lastText, '© Watermarker');
      expect(engine.lastTextOptions, options);
    });

    test('addTextWatermarkFromFile reads input file and delegates', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'watermarker_test_',
      );
      addTearDown(() => tempDir.delete(recursive: true));

      final inputFile = File('${tempDir.path}/input.jpg');
      final inputBytes = Uint8List.fromList([11, 22, 33, 44]);
      await inputFile.writeAsBytes(inputBytes);

      final expectedOutput = Uint8List.fromList([55, 66, 77]);
      final engine = _FakeWatermarkerEngine(expectedOutput);
      final watermarker = Watermarker(engine: engine);

      final result = await watermarker.addTextWatermarkFromFile(
        filePath: inputFile.path,
        text: 'Sample',
      );

      expect(result, expectedOutput);
      expect(engine.textCallCount, 1);
      expect(engine.lastImageBytes, inputBytes);
      expect(engine.lastText, 'Sample');
    });

    test(
      'addTextWatermarkFromFile throws FileSystemException if missing',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'watermarker_test_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final watermarker = Watermarker(
          engine: _FakeWatermarkerEngine(Uint8List.fromList([1])),
        );

        await expectLater(
          watermarker.addTextWatermarkFromFile(
            filePath: '${tempDir.path}/does_not_exist.png',
            text: 'Sample',
          ),
          throwsA(isA<FileSystemException>()),
        );
      },
    );

    test(
      'addTextWatermarkToFile writes output file and creates parent dirs',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'watermarker_test_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final inputFile = File('${tempDir.path}/source.png');
        await inputFile.writeAsBytes([1, 2, 3]);

        final outputPath = '${tempDir.path}/nested/dir/output.png';
        final expectedOutput = Uint8List.fromList([100, 101, 102]);
        final engine = _FakeWatermarkerEngine(expectedOutput);
        final watermarker = Watermarker(engine: engine);

        final outputFile = await watermarker.addTextWatermarkToFile(
          inputPath: inputFile.path,
          outputPath: outputPath,
          text: '© 2026',
          options: const TextWatermarkOptions(
            outputFormat: WatermarkOutputFormat.png,
          ),
        );

        expect(outputFile.path, outputPath);
        expect(await outputFile.exists(), isTrue);
        expect(await outputFile.readAsBytes(), expectedOutput);
        expect(engine.composeFileCallCount, 1);
        expect(engine.textCallCount, 0);
        expect(engine.lastInputPath, inputFile.path);
        expect(engine.lastOutputPath, outputPath);
        expect(engine.lastLayers, <WatermarkLayer>[
          const TextWatermarkLayer(text: '© 2026'),
        ]);
        expect(
          engine.lastComposeOptions,
          const WatermarkComposeOptions(
            outputFormat: WatermarkOutputFormat.png,
          ),
        );
      },
    );
  });

  group('Watermarker image (PNG & WebP)', () {
    test(
      'rejects empty imageBytes, empty watermarkBytes, and non-PNG/WebP watermark',
      () async {
        final engine = _FakeWatermarkerEngine(Uint8List.fromList([1, 2, 3]));
        final watermarker = Watermarker(engine: engine);

        await expectLater(
          watermarker.addImageWatermark(
            imageBytes: Uint8List(0),
            watermarkBytes: _samplePngBytes,
          ),
          throwsArgumentError,
        );
        await expectLater(
          watermarker.addImageWatermark(
            imageBytes: _sampleJpegBytes,
            watermarkBytes: Uint8List(0),
          ),
          throwsArgumentError,
        );
        await expectLater(
          watermarker.addImageWatermark(
            imageBytes: _sampleJpegBytes,
            watermarkBytes: _sampleJpegBytes,
          ),
          throwsArgumentError,
        );
        expect(engine.imageCallCount, 0);
      },
    );

    test('validates ImageWatermarkOptions before delegating', () async {
      final engine = _FakeWatermarkerEngine(Uint8List.fromList([1, 2, 3]));
      final watermarker = Watermarker(engine: engine);

      await expectLater(
        watermarker.addImageWatermark(
          imageBytes: _sampleJpegBytes,
          watermarkBytes: _samplePngBytes,
          options: const ImageWatermarkOptions(opacity: 1.5),
        ),
        throwsArgumentError,
      );
      expect(engine.imageCallCount, 0);
    });

    test('delegates PNG and WebP watermarks to injected engine', () async {
      final expectedOutput = Uint8List.fromList([9, 8, 7, 6]);
      final engine = _FakeWatermarkerEngine(expectedOutput);
      final watermarker = Watermarker(engine: engine);
      const options = ImageWatermarkOptions(
        opacity: 0.75,
        widthFraction: 0.3,
        customPosition: WatermarkCustomPosition.normalized(x: 0.5, y: 0.5),
      );

      final pngResult = await watermarker.addImageWatermark(
        imageBytes: _sampleJpegBytes,
        watermarkBytes: _samplePngBytes,
        options: options,
      );
      expect(pngResult, expectedOutput);
      expect(engine.imageCallCount, 1);
      expect(engine.lastWatermarkBytes, _samplePngBytes);
      expect(engine.lastImageOptions, options);

      final webpResult = await watermarker.addImageWatermark(
        imageBytes: _sampleJpegBytes,
        watermarkBytes: _sampleWebpBytes,
        options: options,
      );
      expect(webpResult, expectedOutput);
      expect(engine.imageCallCount, 2);
      expect(engine.lastWatermarkBytes, _sampleWebpBytes);
    });

    test(
      'addImageWatermarkFromFile and addImageWatermarkToFile read and write files',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'watermarker_img_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final inputFile = File('${tempDir.path}/photo.jpg');
        final watermarkFile = File('${tempDir.path}/logo.webp');
        await inputFile.writeAsBytes(_sampleJpegBytes);
        await watermarkFile.writeAsBytes(_sampleWebpBytes);

        final expectedOutput = Uint8List.fromList([42, 43, 44]);
        final engine = _FakeWatermarkerEngine(expectedOutput);
        final watermarker = Watermarker(engine: engine);

        final bytes = await watermarker.addImageWatermarkFromFile(
          filePath: inputFile.path,
          watermarkFilePath: watermarkFile.path,
        );
        expect(bytes, expectedOutput);
        expect(engine.imageCallCount, 1);

        final outputPath = '${tempDir.path}/out/watermarked.png';
        final outFile = await watermarker.addImageWatermarkToFile(
          inputPath: inputFile.path,
          watermarkFilePath: watermarkFile.path,
          outputPath: outputPath,
          options: const ImageWatermarkOptions(
            outputFormat: WatermarkOutputFormat.png,
          ),
        );
        expect(await outFile.exists(), isTrue);
        expect(await outFile.readAsBytes(), expectedOutput);
        expect(engine.composeFileCallCount, 1);
        expect(engine.imageCallCount, 1);
        expect(engine.lastInputPath, inputFile.path);
        expect(engine.lastOutputPath, outputPath);
        expect(engine.lastLayers, <WatermarkLayer>[
          ImageWatermarkLayer(watermarkBytes: _sampleWebpBytes),
        ]);
        expect(
          engine.lastComposeOptions,
          const WatermarkComposeOptions(
            outputFormat: WatermarkOutputFormat.png,
          ),
        );
      },
    );

    test(
      'addImageWatermarkFromFile throws FileSystemException if watermark file is missing',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'watermarker_img_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final inputFile = File('${tempDir.path}/photo.jpg');
        await inputFile.writeAsBytes(_sampleJpegBytes);

        final watermarker = Watermarker(
          engine: _FakeWatermarkerEngine(Uint8List.fromList([1])),
        );

        await expectLater(
          watermarker.addImageWatermarkFromFile(
            filePath: inputFile.path,
            watermarkFilePath: '${tempDir.path}/missing.png',
          ),
          throwsA(isA<FileSystemException>()),
        );
      },
    );

    test(
      'throws UnsupportedError on non-Android/iOS host without custom engine',
      () async {
        final watermarker = Watermarker();

        await expectLater(
          watermarker.addTextWatermark(
            imageBytes: Uint8List.fromList([1, 2, 3]),
            text: '© Test',
          ),
          throwsUnsupportedError,
        );
        await expectLater(
          watermarker.addImageWatermark(
            imageBytes: _sampleJpegBytes,
            watermarkBytes: _samplePngBytes,
          ),
          throwsUnsupportedError,
        );
        await expectLater(
          watermarker.compose(
            imageBytes: _sampleJpegBytes,
            layers: const <WatermarkLayer>[TextWatermarkLayer(text: '© Test')],
          ),
          throwsUnsupportedError,
        );
      },
      skip: Platform.isAndroid || Platform.isIOS,
    );
  });

  group('WatermarkBackgroundStyle, WatermarkShadow, WatermarkStroke', () {
    test(
      'WatermarkBackgroundStyle supports defaults, equality, copyWith, and validation',
      () {
        const defaults = WatermarkBackgroundStyle();
        expect(defaults.color, const Color(0x88000000));
        expect(defaults.paddingHorizontal, 16.0);
        expect(defaults.paddingVertical, 10.0);
        expect(defaults.borderRadius, 10.0);

        final updated = defaults.copyWith(
          color: const Color(0xAA112233),
          paddingHorizontal: 20.0,
          paddingVertical: 12.0,
          borderRadius: 16.0,
        );
        expect(
          updated,
          equals(
            const WatermarkBackgroundStyle(
              color: Color(0xAA112233),
              paddingHorizontal: 20.0,
              paddingVertical: 12.0,
              borderRadius: 16.0,
            ),
          ),
        );
        expect(updated.hashCode, equals(updated.copyWith().hashCode));
        expect(updated.toString(), contains('WatermarkBackgroundStyle('));

        expect(
          const WatermarkBackgroundStyle(
            paddingHorizontal: 0,
            paddingVertical: 0,
            borderRadius: 0,
          ).validate,
          returnsNormally,
        );
        expect(
          () =>
              const WatermarkBackgroundStyle(paddingHorizontal: -1).validate(),
          throwsArgumentError,
        );
        expect(
          () => const WatermarkBackgroundStyle(
            paddingVertical: double.nan,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => const WatermarkBackgroundStyle(borderRadius: -0.5).validate(),
          throwsArgumentError,
        );
        expect(
          () => const WatermarkBackgroundStyle(
            borderRadius: double.infinity,
          ).validate(),
          throwsArgumentError,
        );
      },
    );

    test(
      'WatermarkShadow supports defaults, equality, copyWith, and validation',
      () {
        const defaults = WatermarkShadow();
        expect(defaults.color, const Color(0xB3000000));
        expect(defaults.offsetX, 0.0);
        expect(defaults.offsetY, 2.0);
        expect(defaults.blurRadius, 4.0);

        final updated = defaults.copyWith(
          color: const Color(0xFF000000),
          offsetX: -2.0,
          offsetY: 3.5,
          blurRadius: 6.0,
        );
        expect(
          updated,
          equals(
            const WatermarkShadow(
              color: Color(0xFF000000),
              offsetX: -2.0,
              offsetY: 3.5,
              blurRadius: 6.0,
            ),
          ),
        );
        expect(updated.hashCode, equals(updated.copyWith().hashCode));
        expect(updated.toString(), contains('WatermarkShadow('));

        expect(
          const WatermarkShadow(
            offsetX: -4,
            offsetY: -4,
            blurRadius: 0,
          ).validate,
          returnsNormally,
        );
        expect(
          () => const WatermarkShadow(offsetX: double.nan).validate(),
          throwsArgumentError,
        );
        expect(
          () => const WatermarkShadow(offsetY: double.infinity).validate(),
          throwsArgumentError,
        );
        expect(
          () => const WatermarkShadow(blurRadius: -1).validate(),
          throwsArgumentError,
        );
        expect(
          () => const WatermarkShadow(blurRadius: double.nan).validate(),
          throwsArgumentError,
        );
      },
    );

    test(
      'WatermarkStroke supports defaults, equality, copyWith, and validation',
      () {
        const defaults = WatermarkStroke();
        expect(defaults.color, const Color(0xCC000000));
        expect(defaults.width, 2.0);

        final updated = defaults.copyWith(
          color: const Color(0xFFFFFFFF),
          width: 3.5,
        );
        expect(
          updated,
          equals(const WatermarkStroke(color: Color(0xFFFFFFFF), width: 3.5)),
        );
        expect(updated.hashCode, equals(updated.copyWith().hashCode));
        expect(updated.toString(), contains('WatermarkStroke('));

        expect(
          () => const WatermarkStroke(width: 0).validate(),
          throwsArgumentError,
        );
        expect(
          () => const WatermarkStroke(width: -1).validate(),
          throwsArgumentError,
        );
        expect(
          () => const WatermarkStroke(width: double.nan).validate(),
          throwsArgumentError,
        );
        expect(
          () => const WatermarkStroke(width: double.infinity).validate(),
          throwsArgumentError,
        );
      },
    );
  });

  group('WatermarkComposeOptions', () {
    test('supports defaults, equality, copyWith, and validation', () {
      const defaults = WatermarkComposeOptions();
      expect(defaults.outputFormat, WatermarkOutputFormat.jpeg);
      expect(defaults.quality, 90);
      expect(defaults.maxDimension, isNull);
      expect(defaults.exifPolicy, ExifPolicy.preserve);
      expect(defaults.runInIsolate, isTrue);

      final updated = defaults.copyWith(
        outputFormat: WatermarkOutputFormat.png,
        quality: 85,
        maxDimension: 2048,
        exifPolicy: ExifPolicy.strip,
        runInIsolate: false,
      );
      expect(
        updated,
        equals(
          const WatermarkComposeOptions(
            outputFormat: WatermarkOutputFormat.png,
            quality: 85,
            maxDimension: 2048,
            exifPolicy: ExifPolicy.strip,
            runInIsolate: false,
          ),
        ),
      );
      expect(updated.hashCode, equals(updated.copyWith().hashCode));
      expect(updated.toString(), contains('maxDimension: 2048'));
      expect(updated.copyWith(clearMaxDimension: true).maxDimension, isNull);

      expect(
        const WatermarkComposeOptions(quality: 0, maxDimension: 1).validate,
        returnsNormally,
      );
      expect(
        () => const WatermarkComposeOptions(quality: -1).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkComposeOptions(quality: 101).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkComposeOptions(maxDimension: 0).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkComposeOptions(maxDimension: -100).validate(),
        throwsArgumentError,
      );
    });
  });

  group('WatermarkLayer models', () {
    test('TextWatermarkLayer supports defaults, equality, and validation', () {
      const layer = TextWatermarkLayer(text: 'Line 1\nLine 2');
      expect(layer.fontSize, 36.0);
      expect(layer.fontSizeFraction, isNull);
      expect(layer.color, const Color(0xCCFFFFFF));
      expect(layer.bold, isFalse);
      expect(layer.textAlign, WatermarkTextAlign.left);
      expect(layer.maxWidthFraction, isNull);
      expect(layer.position, WatermarkPosition.bottomRight);
      expect(layer.rotationDegrees, 0.0);
      expect(layer.background, isNull);
      expect(layer.shadow, isNull);
      expect(layer.stroke, isNull);

      const copy = TextWatermarkLayer(text: 'Line 1\nLine 2');
      expect(layer, equals(copy));
      expect(layer.hashCode, equals(copy.hashCode));
      expect(layer.toString(), contains('TextWatermarkLayer('));

      expect(
        const TextWatermarkLayer(
          text: 'Valid',
          fontSizeFraction: 0.5,
          maxWidthFraction: 1.0,
          background: WatermarkBackgroundStyle(),
          shadow: WatermarkShadow(),
          stroke: WatermarkStroke(),
        ).validate,
        returnsNormally,
      );

      expect(
        () => const TextWatermarkLayer(text: '   ').validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkLayer(text: 'A', fontSize: 0).validate(),
        throwsArgumentError,
      );
      expect(
        () =>
            const TextWatermarkLayer(text: 'A', fontSizeFraction: 0).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkLayer(
          text: 'A',
          fontSizeFraction: 0.51,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () =>
            const TextWatermarkLayer(text: 'A', maxWidthFraction: 0).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkLayer(
          text: 'A',
          maxWidthFraction: 1.1,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkLayer(text: 'A', marginX: -1).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkLayer(text: 'A', marginY: -1).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkLayer(
          text: 'A',
          rotationDegrees: double.nan,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkLayer(
          text: 'A',
          background: WatermarkBackgroundStyle(borderRadius: -1),
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkLayer(
          text: 'A',
          shadow: WatermarkShadow(blurRadius: -1),
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const TextWatermarkLayer(
          text: 'A',
          stroke: WatermarkStroke(width: 0),
        ).validate(),
        throwsArgumentError,
      );
    });

    test('ImageWatermarkLayer supports defaults, equality, and validation', () {
      final layer = ImageWatermarkLayer(watermarkBytes: _samplePngBytes);
      expect(layer.opacity, 1.0);
      expect(layer.widthFraction, 0.25);
      expect(layer.position, WatermarkPosition.bottomRight);
      expect(layer.rotationDegrees, 0.0);

      final copy = ImageWatermarkLayer(
        watermarkBytes: Uint8List.fromList(_samplePngBytes),
      );
      expect(layer, equals(copy));
      expect(layer.hashCode, equals(copy.hashCode));
      expect(layer.toString(), contains('ImageWatermarkLayer('));

      expect(
        () => ImageWatermarkLayer(watermarkBytes: Uint8List(0)).validate(),
        throwsArgumentError,
      );
      expect(
        () => ImageWatermarkLayer(watermarkBytes: _sampleJpegBytes).validate(),
        throwsArgumentError,
      );
      expect(
        () => ImageWatermarkLayer(
          watermarkBytes: _samplePngBytes,
          opacity: -0.1,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => ImageWatermarkLayer(
          watermarkBytes: _samplePngBytes,
          widthFraction: 0.0,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => ImageWatermarkLayer(
          watermarkBytes: _samplePngBytes,
          width: 0.0,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => ImageWatermarkLayer(
          watermarkBytes: _samplePngBytes,
          height: -1.0,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => ImageWatermarkLayer(
          watermarkBytes: _samplePngBytes,
          marginX: -1.0,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => ImageWatermarkLayer(
          watermarkBytes: _samplePngBytes,
          marginY: -1.0,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => ImageWatermarkLayer(
          watermarkBytes: _samplePngBytes,
          rotationDegrees: double.infinity,
        ).validate(),
        throwsArgumentError,
      );
    });

    test(
      'TiledWatermarkLayer.text and .image support defaults, equality, and validation',
      () {
        const textTile = TiledWatermarkLayer.text(text: 'KYC ONLY');
        expect(textTile.isText, isTrue);
        expect(textTile.fontSize, 32.0);
        expect(textTile.color, const Color(0x38FFFFFF));
        expect(textTile.bold, isTrue);
        expect(textTile.angleDegrees, -30.0);
        expect(textTile.horizontalSpacing, 120.0);
        expect(textTile.verticalSpacing, 120.0);
        expect(textTile.stagger, isTrue);
        expect(
          textTile,
          equals(const TiledWatermarkLayer.text(text: 'KYC ONLY')),
        );
        expect(textTile.toString(), contains('isText: true'));

        final imageTile = TiledWatermarkLayer.image(
          watermarkBytes: _sampleWebpBytes,
        );
        expect(imageTile.isText, isFalse);
        expect(imageTile.opacity, 0.2);
        expect(imageTile.widthFraction, 0.15);
        expect(
          imageTile,
          equals(
            TiledWatermarkLayer.image(
              watermarkBytes: Uint8List.fromList(_sampleWebpBytes),
            ),
          ),
        );
        expect(
          imageTile.hashCode,
          equals(
            TiledWatermarkLayer.image(
              watermarkBytes: Uint8List.fromList(_sampleWebpBytes),
            ).hashCode,
          ),
        );
        expect(imageTile.toString(), contains('isText: false'));

        expect(textTile.validate, returnsNormally);
        expect(imageTile.validate, returnsNormally);

        expect(
          () => const TiledWatermarkLayer.text(text: '').validate(),
          throwsArgumentError,
        );
        expect(
          () =>
              const TiledWatermarkLayer.text(text: 'A', fontSize: 0).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TiledWatermarkLayer.text(
            text: 'A',
            fontSizeFraction: 0.6,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TiledWatermarkLayer.text(
            text: 'A',
            angleDegrees: double.nan,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TiledWatermarkLayer.text(
            text: 'A',
            horizontalSpacing: -1,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TiledWatermarkLayer.text(
            text: 'A',
            verticalSpacing: -1,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TiledWatermarkLayer.text(
            text: 'A',
            shadow: WatermarkShadow(blurRadius: -1),
          ).validate(),
          throwsArgumentError,
        );

        expect(
          () => TiledWatermarkLayer.image(
            watermarkBytes: Uint8List(0),
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => TiledWatermarkLayer.image(
            watermarkBytes: _sampleJpegBytes,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => TiledWatermarkLayer.image(
            watermarkBytes: _samplePngBytes,
            opacity: 1.5,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => TiledWatermarkLayer.image(
            watermarkBytes: _samplePngBytes,
            widthFraction: 0,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => TiledWatermarkLayer.image(
            watermarkBytes: _samplePngBytes,
            width: -10,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => TiledWatermarkLayer.image(
            watermarkBytes: _samplePngBytes,
            height: 0,
          ).validate(),
          throwsArgumentError,
        );
      },
    );
  });

  group('Options extensions and conversions', () {
    test(
      'TextWatermarkOptions supports new fields, copyWith clear flags, validation, and conversions',
      () {
        const background = WatermarkBackgroundStyle(borderRadius: 14);
        const shadow = WatermarkShadow(blurRadius: 6);
        const stroke = WatermarkStroke(width: 1.5);
        const options = TextWatermarkOptions(
          fontSize: 40,
          fontSizeFraction: 0.04,
          color: Color(0xFFFFFFFF),
          position: WatermarkPosition.topLeft,
          marginX: 16,
          marginY: 18,
          bold: true,
          textAlign: WatermarkTextAlign.center,
          maxWidthFraction: 0.75,
          rotationDegrees: -15,
          background: background,
          shadow: shadow,
          stroke: stroke,
          outputFormat: WatermarkOutputFormat.png,
          quality: 88,
          maxDimension: 1280,
          exifPolicy: ExifPolicy.strip,
          runInIsolate: false,
        );

        final layer = options.toLayer('Multi\nLine');
        expect(layer, isA<TextWatermarkLayer>());
        expect(layer.text, 'Multi\nLine');
        expect(layer.fontSizeFraction, 0.04);
        expect(layer.textAlign, WatermarkTextAlign.center);
        expect(layer.maxWidthFraction, 0.75);
        expect(layer.rotationDegrees, -15);
        expect(layer.background, background);
        expect(layer.shadow, shadow);
        expect(layer.stroke, stroke);

        final composeOptions = options.toComposeOptions();
        expect(
          composeOptions,
          equals(
            const WatermarkComposeOptions(
              outputFormat: WatermarkOutputFormat.png,
              quality: 88,
              maxDimension: 1280,
              exifPolicy: ExifPolicy.strip,
              runInIsolate: false,
            ),
          ),
        );

        final cleared = options.copyWith(
          clearFontSizeFraction: true,
          clearMaxWidthFraction: true,
          clearBackground: true,
          clearShadow: true,
          clearStroke: true,
          clearMaxDimension: true,
        );
        expect(cleared.fontSizeFraction, isNull);
        expect(cleared.maxWidthFraction, isNull);
        expect(cleared.background, isNull);
        expect(cleared.shadow, isNull);
        expect(cleared.stroke, isNull);
        expect(cleared.maxDimension, isNull);

        expect(
          () => const TextWatermarkOptions(fontSizeFraction: 0.0).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TextWatermarkOptions(fontSizeFraction: 0.6).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TextWatermarkOptions(maxWidthFraction: 0.0).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TextWatermarkOptions(maxWidthFraction: 1.1).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TextWatermarkOptions(
            rotationDegrees: double.nan,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TextWatermarkOptions(maxDimension: 0).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TextWatermarkOptions(
            background: WatermarkBackgroundStyle(borderRadius: -1),
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TextWatermarkOptions(
            shadow: WatermarkShadow(blurRadius: -1),
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => const TextWatermarkOptions(
            stroke: WatermarkStroke(width: 0),
          ).validate(),
          throwsArgumentError,
        );
      },
    );

    test(
      'ImageWatermarkOptions supports new fields, copyWith clear flags, validation, and conversions',
      () {
        const background = WatermarkBackgroundStyle(paddingHorizontal: 8);
        const options = ImageWatermarkOptions(
          position: WatermarkPosition.topRight,
          opacity: 0.8,
          widthFraction: 0.2,
          rotationDegrees: 22.5,
          background: background,
          outputFormat: WatermarkOutputFormat.png,
          quality: 92,
          maxDimension: 2048,
          exifPolicy: ExifPolicy.strip,
          runInIsolate: false,
        );

        final layer = options.toLayer(_samplePngBytes);
        expect(layer, isA<ImageWatermarkLayer>());
        expect(layer.watermarkBytes, _samplePngBytes);
        expect(layer.rotationDegrees, 22.5);
        expect(layer.background, background);

        expect(
          options.toComposeOptions(),
          equals(
            const WatermarkComposeOptions(
              outputFormat: WatermarkOutputFormat.png,
              quality: 92,
              maxDimension: 2048,
              exifPolicy: ExifPolicy.strip,
              runInIsolate: false,
            ),
          ),
        );

        final cleared = options.copyWith(
          clearBackground: true,
          clearMaxDimension: true,
        );
        expect(cleared.background, isNull);
        expect(cleared.maxDimension, isNull);

        expect(
          () => const ImageWatermarkOptions(
            rotationDegrees: double.infinity,
          ).validate(),
          throwsArgumentError,
        );
        expect(
          () => const ImageWatermarkOptions(maxDimension: -1).validate(),
          throwsArgumentError,
        );
        expect(
          () => const ImageWatermarkOptions(
            background: WatermarkBackgroundStyle(paddingVertical: -2),
          ).validate(),
          throwsArgumentError,
        );
      },
    );
  });

  group('WatermarkPresets', () {
    test('kycTiled builds validated single TiledWatermarkLayer.text', () {
      final layers = WatermarkPresets.kycTiled(
        text: 'FOR KYC ONLY',
        angleDegrees: -35,
        horizontalSpacing: 90,
        verticalSpacing: 110,
        stagger: false,
      );

      expect(layers, hasLength(1));
      final tile = layers.single as TiledWatermarkLayer;
      expect(tile.isText, isTrue);
      expect(tile.text, 'FOR KYC ONLY');
      expect(tile.angleDegrees, -35);
      expect(tile.horizontalSpacing, 90);
      expect(tile.verticalSpacing, 110);
      expect(tile.stagger, isFalse);

      expect(() => WatermarkPresets.kycTiled(text: '   '), throwsArgumentError);
    });

    test(
      'infoCard builds multi-line scrim card with optional logo and rejects empty lines',
      () {
        final withoutLogo = WatermarkPresets.infoCard(
          lines: const [' 2026-04-12 ', '', '37.7749 N, 122.4194 W', '   '],
          borderRadius: 16,
        );
        expect(withoutLogo, hasLength(1));
        final textLayer = withoutLogo.single as TextWatermarkLayer;
        expect(textLayer.text, '2026-04-12\n37.7749 N, 122.4194 W');
        expect(textLayer.maxWidthFraction, 0.85);
        expect(textLayer.background?.borderRadius, 16);

        final withLogo = WatermarkPresets.infoCard(
          lines: const ['Job #101'],
          logoBytes: _samplePngBytes,
          logoPosition: WatermarkPosition.topLeft,
        );
        expect(withLogo, hasLength(2));
        expect(withLogo[0], isA<TextWatermarkLayer>());
        final logoLayer = withLogo[1] as ImageWatermarkLayer;
        expect(logoLayer.watermarkBytes, _samplePngBytes);
        expect(logoLayer.position, WatermarkPosition.topLeft);

        expect(
          () => WatermarkPresets.infoCard(lines: const ['', '   ']),
          throwsArgumentError,
        );
      },
    );

    test(
      'brandStamp builds logo layer and optional shadowed caption opposite corner',
      () {
        final withoutCaption = WatermarkPresets.brandStamp(
          logoBytes: _sampleWebpBytes,
        );
        expect(withoutCaption, hasLength(1));
        expect(withoutCaption.single, isA<ImageWatermarkLayer>());

        final rightLogo = WatermarkPresets.brandStamp(
          logoBytes: _samplePngBytes,
          caption: '© Studio',
          position: WatermarkPosition.bottomRight,
        );
        expect(rightLogo, hasLength(2));
        final rightCaption = rightLogo[1] as TextWatermarkLayer;
        expect(rightCaption.position, WatermarkPosition.bottomLeft);
        expect(rightCaption.shadow, const WatermarkShadow());

        final leftLogo = WatermarkPresets.brandStamp(
          logoBytes: _samplePngBytes,
          caption: '© Studio',
          position: WatermarkPosition.topLeft,
        );
        final leftCaption = leftLogo[1] as TextWatermarkLayer;
        expect(leftCaption.position, WatermarkPosition.bottomRight);
      },
    );
  });

  group('Watermarker compose, composeFile, and composeBatch', () {
    test(
      'compose validates imageBytes, layers, and composeOptions before delegating',
      () async {
        final engine = _FakeWatermarkerEngine(Uint8List.fromList([7, 8, 9]));
        final watermarker = Watermarker(engine: engine);

        await expectLater(
          watermarker.compose(
            imageBytes: Uint8List(0),
            layers: const [TextWatermarkLayer(text: 'OK')],
          ),
          throwsArgumentError,
        );
        await expectLater(
          watermarker.compose(imageBytes: _sampleJpegBytes, layers: const []),
          throwsArgumentError,
        );
        await expectLater(
          watermarker.compose(
            imageBytes: _sampleJpegBytes,
            layers: const [TextWatermarkLayer(text: '  ')],
          ),
          throwsArgumentError,
        );
        await expectLater(
          watermarker.compose(
            imageBytes: _sampleJpegBytes,
            layers: const [TextWatermarkLayer(text: 'OK')],
            options: const WatermarkComposeOptions(maxDimension: 0),
          ),
          throwsArgumentError,
        );
        expect(engine.composeCallCount, 0);

        final layers = WatermarkPresets.infoCard(
          lines: const ['Delivery Confirmed'],
          logoBytes: _samplePngBytes,
        );
        const options = WatermarkComposeOptions(
          maxDimension: 1280,
          exifPolicy: ExifPolicy.strip,
        );
        final output = await watermarker.compose(
          imageBytes: _sampleJpegBytes,
          layers: layers,
          options: options,
        );

        expect(output, Uint8List.fromList([7, 8, 9]));
        expect(engine.composeCallCount, 1);
        expect(engine.lastImageBytes, _sampleJpegBytes);
        expect(engine.lastLayers, layers);
        expect(engine.lastComposeOptions, options);
      },
    );

    test(
      'composeFile checks input file existence, creates parent dirs, and delegates',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'watermarker_compose_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final engine = _FakeWatermarkerEngine(Uint8List.fromList([1, 2, 3, 4]));
        final watermarker = Watermarker(engine: engine);

        await expectLater(
          watermarker.composeFile(
            inputPath: '${tempDir.path}/missing.jpg',
            outputPath: '${tempDir.path}/out.jpg',
            layers: const [TextWatermarkLayer(text: 'OK')],
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(engine.composeFileCallCount, 0);

        final inputFile = File('${tempDir.path}/in.jpg');
        await inputFile.writeAsBytes(_sampleJpegBytes);
        final outputPath = '${tempDir.path}/nested/result/out.jpg';

        final outFile = await watermarker.composeFile(
          inputPath: inputFile.path,
          outputPath: outputPath,
          layers: WatermarkPresets.kycTiled(text: 'KYC'),
          options: const WatermarkComposeOptions(maxDimension: 2048),
        );

        expect(outFile.path, outputPath);
        expect(await outFile.exists(), isTrue);
        expect(await outFile.readAsBytes(), Uint8List.fromList([1, 2, 3, 4]));
        expect(engine.composeFileCallCount, 1);
      },
    );

    test(
      'composeBatch validates upfront and processes items sequentially',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'watermarker_batch_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final engine = _FakeWatermarkerEngine(Uint8List.fromList([5, 6, 7]));
        final watermarker = Watermarker(engine: engine);

        await expectLater(
          watermarker.composeBatch(items: const [], layers: const []),
          throwsArgumentError,
        );

        final in1 = File('${tempDir.path}/1.jpg');
        final in2 = File('${tempDir.path}/2.jpg');
        await in1.writeAsBytes(_sampleJpegBytes);
        await in2.writeAsBytes(_sampleJpegBytes);

        final out1 = '${tempDir.path}/out/1.jpg';
        final out2 = '${tempDir.path}/out/2.jpg';

        final outputs = await watermarker.composeBatch(
          items: [
            (inputPath: in1.path, outputPath: out1),
            (inputPath: in2.path, outputPath: out2),
          ],
          layers: const [TextWatermarkLayer(text: 'Batch')],
        );

        expect(outputs.map((f) => f.path).toList(), [out1, out2]);
        expect(engine.composeFileCallCount, 2);
        expect(engine.recordedComposeFileCalls, [
          (inputPath: in1.path, outputPath: out1),
          (inputPath: in2.path, outputPath: out2),
        ]);
        expect(await outputs[0].readAsBytes(), Uint8List.fromList([5, 6, 7]));
        expect(await outputs[1].readAsBytes(), Uint8List.fromList([5, 6, 7]));
      },
    );

    test(
      'composeFile and composeBatch throw UnsupportedError on non-Android/iOS host',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'watermarker_unsupported_',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final inputFile = File('${tempDir.path}/in.jpg');
        await inputFile.writeAsBytes(_sampleJpegBytes);

        final watermarker = Watermarker();
        await expectLater(
          watermarker.composeFile(
            inputPath: inputFile.path,
            outputPath: '${tempDir.path}/out.jpg',
            layers: const [TextWatermarkLayer(text: 'Test')],
          ),
          throwsUnsupportedError,
        );
        await expectLater(
          watermarker.composeBatch(
            items: [
              (
                inputPath: inputFile.path,
                outputPath: '${tempDir.path}/out_batch.jpg',
              ),
            ],
            layers: const [TextWatermarkLayer(text: 'Test')],
          ),
          throwsUnsupportedError,
        );
      },
      skip: Platform.isAndroid || Platform.isIOS,
    );
  });
}
