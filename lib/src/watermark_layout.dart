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

/// Even integer dimensions for hardware-encoded video output.
@immutable
class VideoDimensions {
  /// Creates video dimensions with even [width] and [height] in pixels.
  const VideoDimensions({required this.width, required this.height});

  /// Output video width in pixels.
  final int width;

  /// Output video height in pixels.
  final int height;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VideoDimensions &&
        other.width == width &&
        other.height == height;
  }

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => 'VideoDimensions(width: $width, height: $height)';
}

int _roundDownEvenAtLeastTwo(num value) =>
    math.max(2, (value.round() ~/ 2) * 2);

/// Computes even target dimensions (`>= 2`) for a video whose oriented display
/// size is ([orientedWidth], [orientedHeight]), optionally constraining the
/// longer edge to [maxDimension] without upscaling smaller videos.
VideoDimensions computeVideoTargetDimensions({
  required int orientedWidth,
  required int orientedHeight,
  int? maxDimension,
}) {
  if (orientedWidth <= 0) {
    throw ArgumentError.value(
      orientedWidth,
      'orientedWidth',
      'Must be positive.',
    );
  }
  if (orientedHeight <= 0) {
    throw ArgumentError.value(
      orientedHeight,
      'orientedHeight',
      'Must be positive.',
    );
  }
  if (maxDimension != null && maxDimension < 2) {
    throw ArgumentError.value(
      maxDimension,
      'maxDimension',
      'Must be at least 2 when provided.',
    );
  }

  final longest = math.max(orientedWidth, orientedHeight);
  if (maxDimension == null || longest <= maxDimension) {
    return VideoDimensions(
      width: _roundDownEvenAtLeastTwo(orientedWidth),
      height: _roundDownEvenAtLeastTwo(orientedHeight),
    );
  }

  final maxEven = _roundDownEvenAtLeastTwo(maxDimension);
  final scale = maxDimension / longest;
  var width = _roundDownEvenAtLeastTwo(orientedWidth * scale);
  var height = _roundDownEvenAtLeastTwo(orientedHeight * scale);
  if (width > maxEven) {
    width = maxEven;
  }
  if (height > maxEven) {
    height = maxEven;
  }

  return VideoDimensions(width: width, height: height);
}

/// Target canvas size and CoreGraphics affine transform for rendering a video
/// track upright at the desired output dimensions.
@immutable
class OrientedVideoTransform {
  /// Creates an oriented video transform with target [width], [height], and
  /// CoreGraphics affine components ([a], [b], [c], [d], [tx], [ty]).
  const OrientedVideoTransform({
    required this.width,
    required this.height,
    required this.a,
    required this.b,
    required this.c,
    required this.d,
    required this.tx,
    required this.ty,
  });

  /// Target render width in pixels (always even and `>= 2`).
  final int width;

  /// Target render height in pixels (always even and `>= 2`).
  final int height;

  /// Affine matrix element `a` (row 1, col 1 in CoreGraphics row-vector form).
  final double a;

  /// Affine matrix element `b` (row 1, col 2 in CoreGraphics row-vector form).
  final double b;

  /// Affine matrix element `c` (row 2, col 1 in CoreGraphics row-vector form).
  final double c;

  /// Affine matrix element `d` (row 2, col 2 in CoreGraphics row-vector form).
  final double d;

  /// Affine matrix translation along X.
  final double tx;

  /// Affine matrix translation along Y.
  final double ty;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OrientedVideoTransform &&
        other.width == width &&
        other.height == height &&
        other.a == a &&
        other.b == b &&
        other.c == c &&
        other.d == d &&
        other.tx == tx &&
        other.ty == ty;
  }

  @override
  int get hashCode => Object.hash(width, height, a, b, c, d, tx, ty);

  @override
  String toString() {
    return 'OrientedVideoTransform('
        'width: $width, height: $height, '
        'a: $a, b: $b, c: $c, d: $d, tx: $tx, ty: $ty'
        ')';
  }
}

/// Computes the upright [OrientedVideoTransform] for a source track with
/// [naturalWidth], [naturalHeight], and CoreGraphics `preferredTransform`
/// components ([a], [b], [c], [d], [tx], [ty]), optionally constrained to
/// [maxDimension].
OrientedVideoTransform computeOrientedVideoTransform({
  required double naturalWidth,
  required double naturalHeight,
  required double a,
  required double b,
  required double c,
  required double d,
  required double tx,
  required double ty,
  int? maxDimension,
}) {
  if (!naturalWidth.isFinite || naturalWidth <= 0) {
    throw ArgumentError.value(
      naturalWidth,
      'naturalWidth',
      'Must be a finite positive number.',
    );
  }
  if (!naturalHeight.isFinite || naturalHeight <= 0) {
    throw ArgumentError.value(
      naturalHeight,
      'naturalHeight',
      'Must be a finite positive number.',
    );
  }

  final corners = <(double, double)>[
    (0.0, 0.0),
    (naturalWidth, 0.0),
    (0.0, naturalHeight),
    (naturalWidth, naturalHeight),
  ];

  var minX = double.infinity;
  var maxX = double.negativeInfinity;
  var minY = double.infinity;
  var maxY = double.negativeInfinity;

  for (final (x, y) in corners) {
    final xp = a * x + c * y + tx;
    final yp = b * x + d * y + ty;
    if (xp < minX) minX = xp;
    if (xp > maxX) maxX = xp;
    if (yp < minY) minY = yp;
    if (yp > maxY) maxY = yp;
  }

  final extentX = maxX - minX;
  final extentY = maxY - minY;
  final orientedW = math.max(1, extentX.round());
  final orientedH = math.max(1, extentY.round());

  final target = computeVideoTargetDimensions(
    orientedWidth: orientedW,
    orientedHeight: orientedH,
    maxDimension: maxDimension,
  );

  final scaleX = extentX > 0 ? target.width / extentX : 1.0;
  final scaleY = extentY > 0 ? target.height / extentY : 1.0;

  return OrientedVideoTransform(
    width: target.width,
    height: target.height,
    a: a * scaleX,
    b: b * scaleY,
    c: c * scaleX,
    d: d * scaleY,
    tx: (tx - minX) * scaleX,
    ty: (ty - minY) * scaleY,
  );
}
