import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:watermarker/watermarker.dart';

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
  int textCallCount = 0;
  int imageCallCount = 0;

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

      expect(updated.copyWith(clearCustomPosition: true).customPosition, isNull);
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
      final tempDir = await Directory.systemTemp.createTemp('watermarker_test_');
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

    test('addTextWatermarkFromFile throws FileSystemException if missing', () async {
      final tempDir = await Directory.systemTemp.createTemp('watermarker_test_');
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
    });

    test('addTextWatermarkToFile writes output file and creates parent dirs', () async {
      final tempDir = await Directory.systemTemp.createTemp('watermarker_test_');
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
    });
  });

  group('Watermarker image (PNG & WebP)', () {
    test('rejects empty imageBytes, empty watermarkBytes, and non-PNG/WebP watermark', () async {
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
    });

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

    test('addImageWatermarkFromFile and addImageWatermarkToFile read and write files', () async {
      final tempDir = await Directory.systemTemp.createTemp('watermarker_img_');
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
    });

    test('addImageWatermarkFromFile throws FileSystemException if watermark file is missing', () async {
      final tempDir = await Directory.systemTemp.createTemp('watermarker_img_');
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
    });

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
      },
      skip: Platform.isAndroid || Platform.isIOS,
    );
  });
}
