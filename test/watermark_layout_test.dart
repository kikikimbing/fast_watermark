import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:fast_watermark/fast_watermark.dart';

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
        () =>
            const WatermarkCustomPosition.normalized(x: 1.1, y: 0.5).validate(),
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

  group('DownsampledDimensions', () {
    test('supports value equality, hashCode, and toString', () {
      const a = DownsampledDimensions(width: 2048, height: 1536, sampleSize: 2);
      const b = DownsampledDimensions(width: 2048, height: 1536, sampleSize: 2);
      const c = DownsampledDimensions(width: 1024, height: 768, sampleSize: 4);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(
        a.toString(),
        'DownsampledDimensions(width: 2048, height: 1536, sampleSize: 2)',
      );
    });
  });

  group('computeDownsampledDimensions', () {
    test('does not upscale images within or equal to maxDimension', () {
      expect(
        computeDownsampledDimensions(
          sourceWidth: 1200,
          sourceHeight: 800,
          maxDimension: 2048,
        ),
        equals(
          const DownsampledDimensions(width: 1200, height: 800, sampleSize: 1),
        ),
      );

      expect(
        computeDownsampledDimensions(
          sourceWidth: 1280,
          sourceHeight: 2048,
          maxDimension: 2048,
        ),
        equals(
          const DownsampledDimensions(width: 1280, height: 2048, sampleSize: 1),
        ),
      );
    });

    test('computes proportional target size and power-of-two sampleSize', () {
      // 48MP 4:3 (8000x6000) -> 2000x1500 gives exact 4x subsampling.
      expect(
        computeDownsampledDimensions(
          sourceWidth: 8000,
          sourceHeight: 6000,
          maxDimension: 2000,
        ),
        equals(
          const DownsampledDimensions(width: 2000, height: 1500, sampleSize: 4),
        ),
      );

      // 8000x6000 -> 2048x1536: sampleSize 4 would undershoot (2000 < 2048),
      // so sampleSize must stay at 2.
      expect(
        computeDownsampledDimensions(
          sourceWidth: 8000,
          sourceHeight: 6000,
          maxDimension: 2048,
        ),
        equals(
          const DownsampledDimensions(width: 2048, height: 1536, sampleSize: 2),
        ),
      );

      // Portrait oversized image.
      expect(
        computeDownsampledDimensions(
          sourceWidth: 3000,
          sourceHeight: 4000,
          maxDimension: 1000,
        ),
        equals(
          const DownsampledDimensions(width: 750, height: 1000, sampleSize: 4),
        ),
      );
    });

    test('rounds target dimensions and clamps minimum to 1 pixel', () {
      // 1000x333 scaled by 0.5 -> 500x166.5 -> rounds to 500x167.
      expect(
        computeDownsampledDimensions(
          sourceWidth: 1000,
          sourceHeight: 333,
          maxDimension: 500,
        ),
        equals(
          const DownsampledDimensions(width: 500, height: 167, sampleSize: 1),
        ),
      );

      // Extreme panoramic ratio clamps minor dimension to 1 instead of 0.
      expect(
        computeDownsampledDimensions(
          sourceWidth: 10000,
          sourceHeight: 1,
          maxDimension: 100,
        ),
        equals(
          const DownsampledDimensions(width: 100, height: 1, sampleSize: 1),
        ),
      );
    });

    test('throws ArgumentError for non-positive inputs', () {
      expect(
        () => computeDownsampledDimensions(
          sourceWidth: 0,
          sourceHeight: 100,
          maxDimension: 50,
        ),
        throwsArgumentError,
      );
      expect(
        () => computeDownsampledDimensions(
          sourceWidth: 100,
          sourceHeight: -10,
          maxDimension: 50,
        ),
        throwsArgumentError,
      );
      expect(
        () => computeDownsampledDimensions(
          sourceWidth: 100,
          sourceHeight: 100,
          maxDimension: 0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('resolveEffectiveFontSize', () {
    test('returns fixed fontSize when fontSizeFraction is null', () {
      expect(
        resolveEffectiveFontSize(imageWidth: 2000.0, fontSize: 42.0),
        42.0,
      );
    });

    test(
      'computes proportional fontSize from imageWidth and clamps >= 1.0',
      () {
        expect(
          resolveEffectiveFontSize(
            imageWidth: 2000.0,
            fontSize: 36.0,
            fontSizeFraction: 0.04,
          ),
          80.0,
        );
        expect(
          resolveEffectiveFontSize(
            imageWidth: 10.0,
            fontSize: 36.0,
            fontSizeFraction: 0.01,
          ),
          1.0,
        );
      },
    );
  });

  group('computeTiledGridOrigins', () {
    test('covers full corner-to-corner diagonal bounds', () {
      const imageWidth = 1000.0;
      const imageHeight = 800.0;
      const tileWidth = 200.0;
      const tileHeight = 50.0;
      const spacingX = 100.0;
      const spacingY = 80.0;

      final origins = computeTiledGridOrigins(
        imageWidth: imageWidth,
        imageHeight: imageHeight,
        tileWidth: tileWidth,
        tileHeight: tileHeight,
        horizontalSpacing: spacingX,
        verticalSpacing: spacingY,
        stagger: false,
      );

      expect(origins, isNotEmpty);

      final halfDiag =
          math.sqrt(imageWidth * imageWidth + imageHeight * imageHeight) / 2.0;
      final minX = origins.map((p) => p.x).reduce(math.min);
      final maxX = origins.map((p) => p.x).reduce(math.max);
      final minY = origins.map((p) => p.y).reduce(math.min);
      final maxY = origins.map((p) => p.y).reduce(math.max);

      expect(minX, lessThanOrEqualTo(-halfDiag));
      expect(maxX + tileWidth, greaterThanOrEqualTo(halfDiag));
      expect(minY, lessThanOrEqualTo(-halfDiag));
      expect(maxY + tileHeight, greaterThanOrEqualTo(halfDiag));
    });

    test('staggers odd rows by half stepX when stagger is true', () {
      const tileWidth = 100.0;
      const tileHeight = 40.0;
      const spacingX = 60.0;
      const spacingY = 40.0;
      const stepX = tileWidth + spacingX;

      final staggered = computeTiledGridOrigins(
        imageWidth: 400.0,
        imageHeight: 300.0,
        tileWidth: tileWidth,
        tileHeight: tileHeight,
        horizontalSpacing: spacingX,
        verticalSpacing: spacingY,
        stagger: true,
      );
      final unstaggered = computeTiledGridOrigins(
        imageWidth: 400.0,
        imageHeight: 300.0,
        tileWidth: tileWidth,
        tileHeight: tileHeight,
        horizontalSpacing: spacingX,
        verticalSpacing: spacingY,
        stagger: false,
      );

      final staggeredByY = <double, List<double>>{};
      for (final point in staggered) {
        staggeredByY.putIfAbsent(point.y, () => <double>[]).add(point.x);
      }
      final rows = staggeredByY.values.toList();
      expect(rows.length, greaterThanOrEqualTo(2));
      expect(rows[0].first - rows[1].first, closeTo(stepX * 0.5, 1e-6));

      final unstaggeredByY = <double, List<double>>{};
      for (final point in unstaggered) {
        unstaggeredByY.putIfAbsent(point.y, () => <double>[]).add(point.x);
      }
      final flatRows = unstaggeredByY.values.toList();
      expect(flatRows.length, greaterThanOrEqualTo(2));
      expect(flatRows[0].first, equals(flatRows[1].first));
    });
  });

  group('VideoDimensions and computeVideoTargetDimensions', () {
    test('VideoDimensions supports value equality, hashCode, and toString', () {
      const a = VideoDimensions(width: 1280, height: 720);
      const b = VideoDimensions(width: 1280, height: 720);
      const c = VideoDimensions(width: 1920, height: 1080);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), 'VideoDimensions(width: 1280, height: 720)');
    });

    test(
      'does not upscale when maxDimension is null or >= max(w, h) while rounding odd dimensions down to even >= 2',
      () {
        expect(
          computeVideoTargetDimensions(
            orientedWidth: 1920,
            orientedHeight: 1080,
          ),
          equals(const VideoDimensions(width: 1920, height: 1080)),
        );
        expect(
          computeVideoTargetDimensions(
            orientedWidth: 1081,
            orientedHeight: 1921,
          ),
          equals(const VideoDimensions(width: 1080, height: 1920)),
        );
        expect(
          computeVideoTargetDimensions(
            orientedWidth: 1081,
            orientedHeight: 1921,
            maxDimension: 2560,
          ),
          equals(const VideoDimensions(width: 1080, height: 1920)),
        );
        expect(
          computeVideoTargetDimensions(
            orientedWidth: 1280,
            orientedHeight: 720,
            maxDimension: 1280,
          ),
          equals(const VideoDimensions(width: 1280, height: 720)),
        );
        expect(
          computeVideoTargetDimensions(orientedWidth: 3, orientedHeight: 3),
          equals(const VideoDimensions(width: 2, height: 2)),
        );
      },
    );

    test('downscales landscape and portrait videos proportionally', () {
      expect(
        computeVideoTargetDimensions(
          orientedWidth: 1920,
          orientedHeight: 1080,
          maxDimension: 1280,
        ),
        equals(const VideoDimensions(width: 1280, height: 720)),
      );
      expect(
        computeVideoTargetDimensions(
          orientedWidth: 1080,
          orientedHeight: 1920,
          maxDimension: 1280,
        ),
        equals(const VideoDimensions(width: 720, height: 1280)),
      );
    });

    test(
      'clamps odd maxDimension so output long edge never exceeds (maxDimension ~/ 2) * 2',
      () {
        final dims = computeVideoTargetDimensions(
          orientedWidth: 1920,
          orientedHeight: 1080,
          maxDimension: 721,
        );

        expect(dims.width, lessThanOrEqualTo((721 ~/ 2) * 2));
        expect(dims.width, equals(720));
        expect(dims.height, equals(406));
        expect(dims.width.isEven, isTrue);
        expect(dims.height.isEven, isTrue);

        final square = computeVideoTargetDimensions(
          orientedWidth: 1000,
          orientedHeight: 1000,
          maxDimension: 721,
        );
        expect(square, equals(const VideoDimensions(width: 720, height: 720)));
      },
    );

    test('enforces minimum dimension of 2x2 and throws on invalid inputs', () {
      expect(
        computeVideoTargetDimensions(orientedWidth: 1, orientedHeight: 1),
        equals(const VideoDimensions(width: 2, height: 2)),
      );
      expect(
        computeVideoTargetDimensions(
          orientedWidth: 10000,
          orientedHeight: 10,
          maxDimension: 100,
        ),
        equals(const VideoDimensions(width: 100, height: 2)),
      );

      expect(
        () => computeVideoTargetDimensions(
          orientedWidth: 0,
          orientedHeight: 1080,
        ),
        throwsArgumentError,
      );
      expect(
        () => computeVideoTargetDimensions(
          orientedWidth: -1920,
          orientedHeight: 1080,
        ),
        throwsArgumentError,
      );
      expect(
        () => computeVideoTargetDimensions(
          orientedWidth: 1920,
          orientedHeight: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => computeVideoTargetDimensions(
          orientedWidth: 1920,
          orientedHeight: -1080,
        ),
        throwsArgumentError,
      );
      expect(
        () => computeVideoTargetDimensions(
          orientedWidth: 1920,
          orientedHeight: 1080,
          maxDimension: 1,
        ),
        throwsArgumentError,
      );
      expect(
        () => computeVideoTargetDimensions(
          orientedWidth: 1920,
          orientedHeight: 1080,
          maxDimension: 0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('OrientedVideoTransform and computeOrientedVideoTransform', () {
    test('supports value equality, hashCode, and toString', () {
      const a = OrientedVideoTransform(
        width: 1080,
        height: 1920,
        a: 0,
        b: 1,
        c: -1,
        d: 0,
        tx: 1080,
        ty: 0,
      );
      const b = OrientedVideoTransform(
        width: 1080,
        height: 1920,
        a: 0,
        b: 1,
        c: -1,
        d: 0,
        tx: 1080,
        ty: 0,
      );
      const c = OrientedVideoTransform(
        width: 1920,
        height: 1080,
        a: 1,
        b: 0,
        c: 0,
        d: 1,
        tx: 0,
        ty: 0,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.toString(), contains('OrientedVideoTransform(width: 1080'));
    });

    test('handles identity landscape transform', () {
      final transform = computeOrientedVideoTransform(
        naturalWidth: 1920,
        naturalHeight: 1080,
        a: 1,
        b: 0,
        c: 0,
        d: 1,
        tx: 0,
        ty: 0,
      );

      expect(
        transform,
        equals(
          const OrientedVideoTransform(
            width: 1920,
            height: 1080,
            a: 1,
            b: 0,
            c: 0,
            d: 1,
            tx: 0,
            ty: 0,
          ),
        ),
      );
    });

    test('handles 90 deg CW portrait iPhone video', () {
      final transform = computeOrientedVideoTransform(
        naturalWidth: 1920,
        naturalHeight: 1080,
        a: 0,
        b: 1,
        c: -1,
        d: 0,
        tx: 1080,
        ty: 0,
      );

      expect(transform.width, 1080);
      expect(transform.height, 1920);
      expect(transform.a, closeTo(0.0, 1e-6));
      expect(transform.b, closeTo(1.0, 1e-6));
      expect(transform.c, closeTo(-1.0, 1e-6));
      expect(transform.d, closeTo(0.0, 1e-6));
      expect(transform.tx, closeTo(1080.0, 1e-6));
      expect(transform.ty, closeTo(0.0, 1e-6));
    });

    test('translates 90 deg CW with tx=0 into positive viewport', () {
      final transform = computeOrientedVideoTransform(
        naturalWidth: 1920,
        naturalHeight: 1080,
        a: 0,
        b: 1,
        c: -1,
        d: 0,
        tx: 0,
        ty: 0,
      );

      expect(transform.width, 1080);
      expect(transform.height, 1920);
      expect(transform.a, closeTo(0.0, 1e-6));
      expect(transform.b, closeTo(1.0, 1e-6));
      expect(transform.c, closeTo(-1.0, 1e-6));
      expect(transform.d, closeTo(0.0, 1e-6));
      expect(transform.tx, closeTo(1080.0, 1e-6));
      expect(transform.ty, closeTo(0.0, 1e-6));
    });

    test('handles 90 deg CCW portrait video', () {
      final transform = computeOrientedVideoTransform(
        naturalWidth: 1920,
        naturalHeight: 1080,
        a: 0,
        b: -1,
        c: 1,
        d: 0,
        tx: 0,
        ty: 1920,
      );

      expect(transform.width, 1080);
      expect(transform.height, 1920);
      expect(transform.a, closeTo(0.0, 1e-6));
      expect(transform.b, closeTo(-1.0, 1e-6));
      expect(transform.c, closeTo(1.0, 1e-6));
      expect(transform.d, closeTo(0.0, 1e-6));
      expect(transform.tx, closeTo(0.0, 1e-6));
      expect(transform.ty, closeTo(1920.0, 1e-6));
    });

    test('handles 180 deg rotation', () {
      final transform = computeOrientedVideoTransform(
        naturalWidth: 1920,
        naturalHeight: 1080,
        a: -1,
        b: 0,
        c: 0,
        d: -1,
        tx: 1920,
        ty: 1080,
      );

      expect(transform.width, 1920);
      expect(transform.height, 1080);
      expect(transform.a, closeTo(-1.0, 1e-6));
      expect(transform.b, closeTo(0.0, 1e-6));
      expect(transform.c, closeTo(0.0, 1e-6));
      expect(transform.d, closeTo(-1.0, 1e-6));
      expect(transform.tx, closeTo(1920.0, 1e-6));
      expect(transform.ty, closeTo(1080.0, 1e-6));
    });

    test(
      'scales matrix and translations cleanly with rotation and maxDimension',
      () {
        final transform = computeOrientedVideoTransform(
          naturalWidth: 1920,
          naturalHeight: 1080,
          a: 0,
          b: 1,
          c: -1,
          d: 0,
          tx: 1080,
          ty: 0,
          maxDimension: 960,
        );

        expect(transform.width, 540);
        expect(transform.height, 960);
        expect(transform.a, closeTo(0.0, 1e-6));
        expect(transform.b, closeTo(0.5, 1e-6));
        expect(transform.c, closeTo(-0.5, 1e-6));
        expect(transform.d, closeTo(0.0, 1e-6));
        expect(transform.tx, closeTo(540.0, 1e-6));
        expect(transform.ty, closeTo(0.0, 1e-6));
      },
    );

    test('throws ArgumentError on invalid natural dimensions', () {
      expect(
        () => computeOrientedVideoTransform(
          naturalWidth: 0,
          naturalHeight: 1080,
          a: 1,
          b: 0,
          c: 0,
          d: 1,
          tx: 0,
          ty: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => computeOrientedVideoTransform(
          naturalWidth: double.nan,
          naturalHeight: 1080,
          a: 1,
          b: 0,
          c: 0,
          d: 1,
          tx: 0,
          ty: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => computeOrientedVideoTransform(
          naturalWidth: 1920,
          naturalHeight: -10,
          a: 1,
          b: 0,
          c: 0,
          d: 1,
          tx: 0,
          ty: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => computeOrientedVideoTransform(
          naturalWidth: 1920,
          naturalHeight: double.infinity,
          a: 1,
          b: 0,
          c: 0,
          d: 1,
          tx: 0,
          ty: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}
