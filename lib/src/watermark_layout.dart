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

  return WatermarkSize(
    math.max(1.0, targetWidth),
    math.max(1.0, targetHeight),
  );
}
