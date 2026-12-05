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
  });
}
