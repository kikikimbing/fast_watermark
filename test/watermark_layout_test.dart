import 'package:flutter_test/flutter_test.dart';
import 'package:watermarker/watermarker.dart';

void main() {
  group('WatermarkPoint', () {
    test('supports value equality, hashCode, and toString', () {
      const a = WatermarkPoint(12.5, 24.0);
      const b = WatermarkPoint(12.5, 24.0);
      const c = WatermarkPoint(10.0, 24.0);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), 'WatermarkPoint(x: 12.5, y: 24.0)');
    });
  });

  group('WatermarkSize', () {
    test('supports value equality, hashCode, and toString', () {
      const a = WatermarkSize(200.0, 100.0);
      const b = WatermarkSize(200.0, 100.0);
      const c = WatermarkSize(150.0, 100.0);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), 'WatermarkSize(width: 200.0, height: 100.0)');
    });
  });

  group('WatermarkCustomPosition', () {
    test('supports pixels and normalized constructors with equality', () {
      const p1 = WatermarkCustomPosition.pixels(x: 120.0, y: 80.0);
      const p2 = WatermarkCustomPosition.pixels(x: 120.0, y: 80.0);
      const n1 = WatermarkCustomPosition.normalized(x: 0.25, y: 0.75);
      const n2 = WatermarkCustomPosition.normalized(
        x: 0.25,
        y: 0.75,
        anchorX: 0.0,
        anchorY: 1.0,
      );

      expect(p1, equals(p2));
      expect(p1.hashCode, equals(p2.hashCode));
      expect(p1.unit, WatermarkCoordinateUnit.pixels);
      expect(n1.unit, WatermarkCoordinateUnit.normalized);
      expect(n1.anchorX, 0.5);
      expect(n1.anchorY, 0.5);
      expect(n1, isNot(equals(n2)));
      expect(n1.toString(), contains('WatermarkCustomPosition'));
    });

    test('validate accepts boundary values and rejects invalid values', () {
      expect(
        const WatermarkCustomPosition.pixels(x: 0.0, y: 0.0).validate,
        returnsNormally,
      );
      expect(
        const WatermarkCustomPosition.normalized(
          x: 0.0,
          y: 1.0,
          anchorX: 0.0,
          anchorY: 1.0,
        ).validate,
        returnsNormally,
      );

      expect(
        () => const WatermarkCustomPosition.pixels(x: -1, y: 0).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkCustomPosition.pixels(x: 0, y: -0.5).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkCustomPosition.pixels(
          x: double.nan,
          y: 0,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkCustomPosition.pixels(
          x: 0,
          y: double.infinity,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkCustomPosition.normalized(
          x: -0.1,
          y: 0.5,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkCustomPosition.normalized(
          x: 1.1,
          y: 0.5,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkCustomPosition.normalized(
          x: 0.5,
          y: -0.01,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkCustomPosition.normalized(
          x: 0.5,
          y: 1.01,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkCustomPosition.normalized(
          x: 0.5,
          y: 0.5,
          anchorX: -0.1,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => const WatermarkCustomPosition.normalized(
          x: 0.5,
          y: 0.5,
          anchorY: 1.1,
        ).validate(),
        throwsArgumentError,
      );
    });
  });

  group('computeWatermarkOrigin', () {
    const imageWidth = 1000.0;
    const imageHeight = 800.0;
    const textWidth = 200.0;
    const textHeight = 50.0;

    final expectedWithDefaultMargins = <WatermarkPosition, WatermarkPoint>{
      WatermarkPosition.topLeft: const WatermarkPoint(24.0, 24.0),
      WatermarkPosition.topCenter: const WatermarkPoint(400.0, 24.0),
      WatermarkPosition.topRight: const WatermarkPoint(776.0, 24.0),
      WatermarkPosition.centerLeft: const WatermarkPoint(24.0, 375.0),
      WatermarkPosition.center: const WatermarkPoint(400.0, 375.0),
      WatermarkPosition.centerRight: const WatermarkPoint(776.0, 375.0),
      WatermarkPosition.bottomLeft: const WatermarkPoint(24.0, 726.0),
      WatermarkPosition.bottomCenter: const WatermarkPoint(400.0, 726.0),
      WatermarkPosition.bottomRight: const WatermarkPoint(776.0, 726.0),
    };

    for (final entry in expectedWithDefaultMargins.entries) {
      test('computes origin for ${entry.key.name}', () {
        final origin = computeWatermarkOrigin(
          imageWidth: imageWidth,
          imageHeight: imageHeight,
          textWidth: textWidth,
          textHeight: textHeight,
          position: entry.key,
          marginX: 24.0,
          marginY: 24.0,
        );

        expect(origin, equals(entry.value));
      });
    }

    test('applies custom horizontal and vertical margins', () {
      expect(
        computeWatermarkOrigin(
          imageWidth: 500.0,
          imageHeight: 400.0,
          textWidth: 100.0,
          textHeight: 40.0,
          position: WatermarkPosition.topLeft,
          marginX: 60.0,
          marginY: 15.0,
        ),
        equals(const WatermarkPoint(60.0, 15.0)),
      );

      expect(
        computeWatermarkOrigin(
          imageWidth: 500.0,
          imageHeight: 400.0,
          textWidth: 100.0,
          textHeight: 40.0,
          position: WatermarkPosition.bottomRight,
          marginX: 60.0,
          marginY: 15.0,
        ),
        equals(const WatermarkPoint(340.0, 345.0)),
      );
    });

    test('clamps to zero when text exceeds image dimensions', () {
      for (final position in WatermarkPosition.values) {
        final origin = computeWatermarkOrigin(
          imageWidth: 100.0,
          imageHeight: 80.0,
          textWidth: 250.0,
          textHeight: 120.0,
          position: position,
          marginX: 24.0,
          marginY: 24.0,
        );

        expect(origin, equals(const WatermarkPoint(0.0, 0.0)));
      }
    });

    test('clamps when margins push origin outside image bounds', () {
      expect(
        computeWatermarkOrigin(
          imageWidth: 200.0,
          imageHeight: 100.0,
          textWidth: 50.0,
          textHeight: 20.0,
          position: WatermarkPosition.topLeft,
          marginX: 300.0,
          marginY: 200.0,
        ),
        equals(const WatermarkPoint(150.0, 80.0)),
      );

      expect(
        computeWatermarkOrigin(
          imageWidth: 200.0,
          imageHeight: 100.0,
          textWidth: 50.0,
          textHeight: 20.0,
          position: WatermarkPosition.bottomRight,
          marginX: 300.0,
          marginY: 200.0,
        ),
        equals(const WatermarkPoint(0.0, 0.0)),
      );
    });

    test('uses customPosition pixels and clamps to image bounds', () {
      expect(
        computeWatermarkOrigin(
          imageWidth: 1000.0,
          imageHeight: 800.0,
          textWidth: 200.0,
          textHeight: 50.0,
          position: WatermarkPosition.bottomRight,
          marginX: 24.0,
          marginY: 24.0,
          customPosition: const WatermarkCustomPosition.pixels(
            x: 150.0,
            y: 250.0,
          ),
        ),
        equals(const WatermarkPoint(150.0, 250.0)),
      );

      expect(
        computeWatermarkOrigin(
          imageWidth: 1000.0,
          imageHeight: 800.0,
          textWidth: 200.0,
          textHeight: 50.0,
          position: WatermarkPosition.topLeft,
          marginX: 24.0,
          marginY: 24.0,
          customPosition: const WatermarkCustomPosition.pixels(
            x: 950.0,
            y: 780.0,
          ),
        ),
        equals(const WatermarkPoint(800.0, 750.0)),
      );
    });

    test('uses customPosition normalized with default and custom anchors', () {
      expect(
        computeWatermarkOrigin(
          imageWidth: 1000.0,
          imageHeight: 800.0,
          textWidth: 200.0,
          textHeight: 100.0,
          position: WatermarkPosition.bottomRight,
          marginX: 24.0,
          marginY: 24.0,
          customPosition: const WatermarkCustomPosition.normalized(
            x: 0.5,
            y: 0.5,
          ),
        ),
        equals(const WatermarkPoint(400.0, 350.0)),
      );

      expect(
        computeWatermarkOrigin(
          imageWidth: 1000.0,
          imageHeight: 800.0,
          textWidth: 200.0,
          textHeight: 100.0,
          position: WatermarkPosition.bottomRight,
          marginX: 24.0,
          marginY: 24.0,
          customPosition: const WatermarkCustomPosition.normalized(
            x: 1.0,
            y: 1.0,
            anchorX: 1.0,
            anchorY: 1.0,
          ),
        ),
        equals(const WatermarkPoint(800.0, 700.0)),
      );

      expect(
        computeWatermarkOrigin(
          imageWidth: 1000.0,
          imageHeight: 800.0,
          textWidth: 200.0,
          textHeight: 100.0,
          position: WatermarkPosition.bottomRight,
          marginX: 24.0,
          marginY: 24.0,
          customPosition: const WatermarkCustomPosition.normalized(
            x: 0.0,
            y: 0.0,
          ),
        ),
        equals(const WatermarkPoint(0.0, 0.0)),
      );
    });
  });

  group('computeWatermarkImageSize', () {
    test('scales using widthFraction while preserving aspect ratio', () {
      final size = computeWatermarkImageSize(
        imageWidth: 1000.0,
        imageHeight: 800.0,
        watermarkWidth: 400.0,
        watermarkHeight: 200.0,
        widthFraction: 0.25,
      );

      expect(size, equals(const WatermarkSize(250.0, 125.0)));
    });

    test('scales proportionally when explicit width or height is given', () {
      expect(
        computeWatermarkImageSize(
          imageWidth: 1000.0,
          imageHeight: 800.0,
          watermarkWidth: 400.0,
          watermarkHeight: 200.0,
          width: 300.0,
        ),
        equals(const WatermarkSize(300.0, 150.0)),
      );

      expect(
        computeWatermarkImageSize(
          imageWidth: 1000.0,
          imageHeight: 800.0,
          watermarkWidth: 400.0,
          watermarkHeight: 200.0,
          height: 100.0,
        ),
        equals(const WatermarkSize(200.0, 100.0)),
      );
    });

    test('uses exact width and height when both are specified', () {
      final size = computeWatermarkImageSize(
        imageWidth: 1000.0,
        imageHeight: 800.0,
        watermarkWidth: 400.0,
        watermarkHeight: 200.0,
        width: 180.0,
        height: 180.0,
      );

      expect(size, equals(const WatermarkSize(180.0, 180.0)));
    });

    test('uses native watermark dimensions when widthFraction is null', () {
      final fits = computeWatermarkImageSize(
        imageWidth: 1000.0,
        imageHeight: 800.0,
        watermarkWidth: 120.0,
        watermarkHeight: 60.0,
      );
      expect(fits, equals(const WatermarkSize(120.0, 60.0)));

      final oversized = computeWatermarkImageSize(
        imageWidth: 400.0,
        imageHeight: 200.0,
        watermarkWidth: 800.0,
        watermarkHeight: 800.0,
      );
      expect(oversized, equals(const WatermarkSize(200.0, 200.0)));
    });

    test('clamps tall widthFraction watermarks to fit inside image height', () {
      final size = computeWatermarkImageSize(
        imageWidth: 1000.0,
        imageHeight: 200.0,
        watermarkWidth: 100.0,
        watermarkHeight: 200.0,
        widthFraction: 0.5,
      );

      // 0.5 * 1000 = 500 width -> 1000 height -> scaled down to fit 200 height.
      expect(size, equals(const WatermarkSize(100.0, 200.0)));
    });
  });
}
