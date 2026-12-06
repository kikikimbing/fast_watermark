import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

import 'models/watermark_options.dart';

/// A 2D coordinate representing a top-left origin in image pixel space.
@immutable
class WatermarkPoint {
  /// Creates a 2D point at ([x], [y]).
  const WatermarkPoint(this.x, this.y);

  /// Horizontal coordinate in pixels.
  final double x;

  /// Vertical coordinate in pixels.
  final double y;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WatermarkPoint && other.x == x && other.y == y;
  }

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'WatermarkPoint(x: $x, y: $y)';
}

/// 2D dimensions representing a watermark size in pixels.
@immutable
class WatermarkSize {
  /// Creates a 2D size with [width] and [height] in pixels.
  const WatermarkSize(this.width, this.height);

  /// Width in pixels.
  final double width;

  /// Height in pixels.
  final double height;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WatermarkSize &&
        other.width == width &&
        other.height == height;
  }

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => 'WatermarkSize(width: $width, height: $height)';
}

/// Target dimensions and power-of-two decode subsampling factor for
/// hardware-downsampled image decoding.
@immutable
class DownsampledDimensions {
  /// Creates downsampled dimensions and subsampling factor.
  const DownsampledDimensions({
    required this.width,
    required this.height,
    required this.sampleSize,
  });

  /// Target output width in pixels.
  final int width;

  /// Target output height in pixels.
  final int height;

  /// Power-of-two subsampling factor (`1`, `2`, `4`, ...) safe to pass to
  /// native decoders without undershooting [width] or [height].
  final int sampleSize;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DownsampledDimensions &&
        other.width == width &&
        other.height == height &&
        other.sampleSize == sampleSize;
  }

  @override
  int get hashCode => Object.hash(width, height, sampleSize);

  @override
  String toString() {
    return 'DownsampledDimensions('
        'width: $width, '
        'height: $height, '
        'sampleSize: $sampleSize'
        ')';
  }
}

/// Computes target dimensions and power-of-two `sampleSize` for a source image
/// constrained to [maxDimension], never upscaling smaller images.
DownsampledDimensions computeDownsampledDimensions({
  required int sourceWidth,
  required int sourceHeight,
  required int maxDimension,
}) {
  if (sourceWidth <= 0) {
    throw ArgumentError.value(sourceWidth, 'sourceWidth', 'Must be positive.');
  }
  if (sourceHeight <= 0) {
    throw ArgumentError.value(
      sourceHeight,
      'sourceHeight',
      'Must be positive.',
    );
  }
  if (maxDimension <= 0) {
    throw ArgumentError.value(
      maxDimension,
      'maxDimension',
      'Must be positive.',
    );
  }

  final longest = math.max(sourceWidth, sourceHeight);
  if (longest <= maxDimension) {
    return DownsampledDimensions(
      width: sourceWidth,
      height: sourceHeight,
      sampleSize: 1,
    );
  }

  final scale = maxDimension / longest;
  final targetWidth = math.max(1, (sourceWidth * scale).round());
  final targetHeight = math.max(1, (sourceHeight * scale).round());

  var sampleSize = 1;
  while ((sourceWidth ~/ (sampleSize * 2)) >= targetWidth &&
      (sourceHeight ~/ (sampleSize * 2)) >= targetHeight) {
    sampleSize *= 2;
  }

  return DownsampledDimensions(
    width: targetWidth,
    height: targetHeight,
    sampleSize: sampleSize,
  );
}

/// Resolves the effective pixel font size for an image of width [imageWidth].
double resolveEffectiveFontSize({
  required double imageWidth,
  required double fontSize,
  double? fontSizeFraction,
}) {
  if (fontSizeFraction != null) {
    return math.max(1.0, imageWidth * fontSizeFraction);
  }
  return fontSize;
}

/// Computes the clamped top-left `(x, y)` origin for a watermark bounding box
/// inside an image of ([imageWidth], [imageHeight]).
///
/// When [customPosition] is provided, it overrides [position], [marginX], and
/// [marginY].
WatermarkPoint computeWatermarkOrigin({
  required double imageWidth,
  required double imageHeight,
  required double textWidth,
  required double textHeight,
  required WatermarkPosition position,
  required double marginX,
  required double marginY,
  WatermarkCustomPosition? customPosition,
}) {
  final double rawX;
  final double rawY;

  if (customPosition != null) {
    switch (customPosition.unit) {
      case WatermarkCoordinateUnit.pixels:
        rawX = customPosition.x;
        rawY = customPosition.y;
      case WatermarkCoordinateUnit.normalized:
        rawX =
            customPosition.x * imageWidth - customPosition.anchorX * textWidth;
        rawY =
            customPosition.y * imageHeight -
            customPosition.anchorY * textHeight;
    }
  } else {
    rawX = switch (position) {
      WatermarkPosition.topLeft ||
      WatermarkPosition.centerLeft ||
      WatermarkPosition.bottomLeft => marginX,
      WatermarkPosition.topCenter ||
      WatermarkPosition.center ||
      WatermarkPosition.bottomCenter => (imageWidth - textWidth) / 2,
      WatermarkPosition.topRight ||
      WatermarkPosition.centerRight ||
      WatermarkPosition.bottomRight => imageWidth - textWidth - marginX,
    };

    rawY = switch (position) {
      WatermarkPosition.topLeft ||
      WatermarkPosition.topCenter ||
      WatermarkPosition.topRight => marginY,
      WatermarkPosition.centerLeft ||
      WatermarkPosition.center ||
      WatermarkPosition.centerRight => (imageHeight - textHeight) / 2,
      WatermarkPosition.bottomLeft ||
      WatermarkPosition.bottomCenter ||
      WatermarkPosition.bottomRight => imageHeight - textHeight - marginY,
    };
  }

  final maxX = math.max(0.0, imageWidth - textWidth);
  final maxY = math.max(0.0, imageHeight - textHeight);

  return WatermarkPoint(
    rawX.clamp(0.0, maxX).toDouble(),
    rawY.clamp(0.0, maxY).toDouble(),
  );
}

/// Computes the target pixel dimensions for an image watermark of native size
/// ([watermarkWidth], [watermarkHeight]) placed onto an image of size
/// ([imageWidth], [imageHeight]).
WatermarkSize computeWatermarkImageSize({
  required double imageWidth,
  required double imageHeight,
  required double watermarkWidth,
  required double watermarkHeight,
  double? widthFraction,
  double? width,
  double? height,
}) {
  var targetWidth = watermarkWidth;
  var targetHeight = watermarkHeight;

  if (width != null && height != null) {
    targetWidth = width;
    targetHeight = height;
  } else if (width != null) {
    targetWidth = width;
    targetHeight = width * (watermarkHeight / watermarkWidth);
  } else if (height != null) {
    targetHeight = height;
    targetWidth = height * (watermarkWidth / watermarkHeight);
  } else if (widthFraction != null) {
    targetWidth = imageWidth * widthFraction;
    targetHeight = targetWidth * (watermarkHeight / watermarkWidth);
    if (targetWidth > imageWidth || targetHeight > imageHeight) {
      final scaleDown = math.min(
        imageWidth / targetWidth,
        imageHeight / targetHeight,
      );
      targetWidth *= scaleDown;
      targetHeight *= scaleDown;
    }
  } else if (targetWidth > imageWidth || targetHeight > imageHeight) {
    final scaleDown = math.min(
      imageWidth / targetWidth,
      imageHeight / targetHeight,
    );
    targetWidth *= scaleDown;
    targetHeight *= scaleDown;
  }

  return WatermarkSize(math.max(1.0, targetWidth), math.max(1.0, targetHeight));
}

/// Computes top-left tile origins in image-centered coordinates
/// `[-halfDiag, +halfDiag]` so rotating around the image center covers the
/// entire canvas including all corners.
List<WatermarkPoint> computeTiledGridOrigins({
  required double imageWidth,
  required double imageHeight,
  required double tileWidth,
  required double tileHeight,
  required double horizontalSpacing,
  required double verticalSpacing,
  required bool stagger,
}) {
  final safeTileWidth = math.max(1.0, tileWidth);
  final safeTileHeight = math.max(1.0, tileHeight);
  final stepX = safeTileWidth + math.max(0.0, horizontalSpacing);
  final stepY = safeTileHeight + math.max(0.0, verticalSpacing);

  final halfDiag =
      math.sqrt(imageWidth * imageWidth + imageHeight * imageHeight) / 2.0;
  final startX = -halfDiag - safeTileWidth;
  final endX = halfDiag + safeTileWidth;
  final startY = -halfDiag - safeTileHeight;
  final endY = halfDiag + safeTileHeight;

  final origins = <WatermarkPoint>[];
  var row = 0;
  for (var y = startY; y <= endY; y += stepY) {
    final rowOffset = stagger && row.isOdd ? stepX * 0.5 : 0.0;
    for (var x = startX - rowOffset; x <= endX; x += stepX) {
      origins.add(WatermarkPoint(x, y));
    }
    row++;
  }
  return origins;
}
