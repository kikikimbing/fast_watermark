import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:watermarker/watermarker.dart';

class _FakeWatermarkerEngine implements WatermarkerEngine {
  _FakeWatermarkerEngine(this.resultBytes);

  final Uint8List resultBytes;
  Uint8List? lastImageBytes;
  String? lastText;
  TextWatermarkOptions? lastOptions;
  int callCount = 0;

  @override
  Future<Uint8List> addTextWatermark({
    required Uint8List imageBytes,
    required String text,
    required TextWatermarkOptions options,
  }) async {
    callCount++;
    lastImageBytes = imageBytes;
    lastText = text;
    lastOptions = options;
    return resultBytes;
  }
}

void main() {
  group('TextWatermarkOptions', () {
    test('has expected default values', () {
      const options = TextWatermarkOptions();

      expect(options.fontSize, 36.0);
      expect(options.color, const Color(0xCCFFFFFF));
      expect(options.position, WatermarkPosition.bottomRight);
      expect(options.marginX, 24.0);
      expect(options.marginY, 24.0);
      expect(options.bold, isFalse);
      expect(options.outputFormat, WatermarkOutputFormat.jpeg);
      expect(options.quality, 90);
    });

    test('supports value equality and hashCode', () {
      const a = TextWatermarkOptions(
        fontSize: 42.0,
        color: Color(0xFFFF0000),
        position: WatermarkPosition.topCenter,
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
    });

    test('copyWith overrides only specified fields', () {
      const base = TextWatermarkOptions();
      final updated = base.copyWith(
        fontSize: 48.0,
        color: const Color(0xFF00FFFF),
        position: WatermarkPosition.center,
        marginX: 8.0,
        marginY: 10.0,
        bold: true,
        outputFormat: WatermarkOutputFormat.png,
        quality: 75,
      );

      expect(updated.fontSize, 48.0);
      expect(updated.color, const Color(0xFF00FFFF));
      expect(updated.position, WatermarkPosition.center);
      expect(updated.marginX, 8.0);
      expect(updated.marginY, 10.0);
      expect(updated.bold, isTrue);
      expect(updated.outputFormat, WatermarkOutputFormat.png);
      expect(updated.quality, 75);

      expect(base.copyWith(), equals(base));
    });

    test('validate accepts valid boundary values', () {
      const minQuality = TextWatermarkOptions(
        fontSize: 1.0,
        marginX: 0.0,
        marginY: 0.0,
        quality: 0,
      );
      const maxQuality = TextWatermarkOptions(quality: 100);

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

  group('Watermarker', () {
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
      expect(engine.callCount, 0);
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
      expect(engine.callCount, 0);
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
      expect(engine.callCount, 0);
    });

    test('delegates addTextWatermark to injected engine', () async {
      final expectedOutput = Uint8List.fromList([9, 8, 7, 6]);
      final engine = _FakeWatermarkerEngine(expectedOutput);
      final watermarker = Watermarker(engine: engine);
      final input = Uint8List.fromList([1, 2, 3, 4]);
      const options = TextWatermarkOptions(
        fontSize: 44.0,
        position: WatermarkPosition.topLeft,
        bold: true,
        outputFormat: WatermarkOutputFormat.png,
      );

      final result = await watermarker.addTextWatermark(
        imageBytes: input,
        text: '© Watermarker',
        options: options,
      );

      expect(result, expectedOutput);
      expect(engine.callCount, 1);
      expect(engine.lastImageBytes, input);
      expect(engine.lastText, '© Watermarker');
      expect(engine.lastOptions, options);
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
      expect(engine.callCount, 1);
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
      },
      skip: Platform.isAndroid || Platform.isIOS,
    );
  });
}
