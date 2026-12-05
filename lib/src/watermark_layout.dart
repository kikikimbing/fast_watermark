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

/// Computes the clamped top-left `(x, y)` origin for a text bounding box
/// inside an image of ([imageWidth], [imageHeight]).
WatermarkPoint computeWatermarkOrigin({
  required double imageWidth,
  required double imageHeight,
  required double textWidth,
  required double textHeight,
  required WatermarkPosition position,
  required double marginX,
  required double marginY,
}) {
  final rawX = switch (position) {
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

  final rawY = switch (position) {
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

  final maxX = math.max(0.0, imageWidth - textWidth);
  final maxY = math.max(0.0, imageHeight - textHeight);

  return WatermarkPoint(
    rawX.clamp(0.0, maxX).toDouble(),
    rawY.clamp(0.0, maxY).toDouble(),
  );
}
