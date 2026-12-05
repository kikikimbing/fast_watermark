import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show immutable;

/// Anchor position for placing a watermark on an image.
enum WatermarkPosition {
  topLeft,
  topCenter,
  topRight,
  centerLeft,
  center,
  centerRight,
  bottomLeft,
  bottomCenter,
  bottomRight,
}

/// Output image encoding format after applying a watermark.
enum WatermarkOutputFormat {
  jpeg,
  png,
}

/// Configuration options for rendering a text watermark onto an image.
@immutable
class TextWatermarkOptions {
  /// Creates text watermark configuration options.
  const TextWatermarkOptions({
    this.fontSize = 36.0,
    this.color = const Color(0xCCFFFFFF),
    this.position = WatermarkPosition.bottomRight,
    this.marginX = 24.0,
    this.marginY = 24.0,
    this.bold = false,
    this.outputFormat = WatermarkOutputFormat.jpeg,
    this.quality = 90,
  });

  /// Font size in pixels.
  final double fontSize;

  /// Foreground text color including alpha.
  final Color color;

  /// Anchor position on the target image.
  final WatermarkPosition position;

  /// Horizontal inset in pixels from the horizontal edge.
  final double marginX;

  /// Vertical inset in pixels from the vertical edge.
  final double marginY;

  /// Whether to draw the watermark text in bold weight.
  final bool bold;

  /// Encoded output format.
  final WatermarkOutputFormat outputFormat;

  /// JPEG compression quality (`0` to `100`). Ignored for PNG output.
  final int quality;

  /// Validates all numeric bounds and throws [ArgumentError] on invalid values.
  void validate() {
    if (!fontSize.isFinite || fontSize <= 0) {
      throw ArgumentError.value(
        fontSize,
        'fontSize',
        'Must be a finite positive number.',
      );
    }
    if (!marginX.isFinite || marginX < 0) {
      throw ArgumentError.value(
        marginX,
        'marginX',
        'Must be a finite non-negative number.',
      );
    }
    if (!marginY.isFinite || marginY < 0) {
      throw ArgumentError.value(
        marginY,
        'marginY',
        'Must be a finite non-negative number.',
      );
    }
    if (quality < 0 || quality > 100) {
      throw ArgumentError.value(
        quality,
        'quality',
        'Must be between 0 and 100 inclusive.',
      );
    }
  }

  /// Returns a copy of these options with the specified fields overridden.
  TextWatermarkOptions copyWith({
    double? fontSize,
    Color? color,
    WatermarkPosition? position,
    double? marginX,
    double? marginY,
    bool? bold,
    WatermarkOutputFormat? outputFormat,
    int? quality,
  }) {
    return TextWatermarkOptions(
      fontSize: fontSize ?? this.fontSize,
      color: color ?? this.color,
      position: position ?? this.position,
      marginX: marginX ?? this.marginX,
      marginY: marginY ?? this.marginY,
      bold: bold ?? this.bold,
      outputFormat: outputFormat ?? this.outputFormat,
      quality: quality ?? this.quality,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TextWatermarkOptions &&
        other.fontSize == fontSize &&
        other.color == color &&
        other.position == position &&
        other.marginX == marginX &&
        other.marginY == marginY &&
        other.bold == bold &&
        other.outputFormat == outputFormat &&
        other.quality == quality;
  }

  @override
  int get hashCode => Object.hash(
    fontSize,
    color,
    position,
    marginX,
    marginY,
    bold,
    outputFormat,
    quality,
  );

  @override
  String toString() {
    return 'TextWatermarkOptions('
        'fontSize: $fontSize, '
        'color: $color, '
        'position: $position, '
        'marginX: $marginX, '
        'marginY: $marginY, '
        'bold: $bold, '
        'outputFormat: $outputFormat, '
        'quality: $quality'
        ')';
  }
}
