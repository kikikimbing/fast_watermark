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

/// Coordinate space used by [WatermarkCustomPosition].
enum WatermarkCoordinateUnit {
  /// Absolute pixel coordinates measured from the top-left of the target image.
  pixels,

  /// Normalized coordinates in `0.0..1.0` relative to the target image size.
  normalized,
}

/// Custom watermark placement coordinates that override preset [WatermarkPosition].
@immutable
class WatermarkCustomPosition {
  /// Places the watermark's top-left corner at exact pixel coordinates ([x], [y]).
  const WatermarkCustomPosition.pixels({
    required this.x,
    required this.y,
  }) : unit = WatermarkCoordinateUnit.pixels,
       anchorX = 0.0,
       anchorY = 0.0;

  /// Places the watermark at normalized coordinates ([x], [y]) in `0.0..1.0`,
  /// aligned by ([anchorX], [anchorY]) within the watermark bounds (`0.5, 0.5`
  /// centers the watermark at `(x * imageWidth, y * imageHeight)`).
  const WatermarkCustomPosition.normalized({
    required this.x,
    required this.y,
    this.anchorX = 0.5,
    this.anchorY = 0.5,
  }) : unit = WatermarkCoordinateUnit.normalized;

  /// Horizontal coordinate in [unit] space.
  final double x;

  /// Vertical coordinate in [unit] space.
  final double y;

  /// Unit interpretation for [x] and [y].
  final WatermarkCoordinateUnit unit;

  /// Horizontal anchor inside the watermark bounds (`0.0` left .. `1.0` right).
  final double anchorX;

  /// Vertical anchor inside the watermark bounds (`0.0` top .. `1.0` bottom).
  final double anchorY;

  /// Validates coordinate bounds and throws [ArgumentError] on invalid values.
  void validate() {
    if (!x.isFinite) {
      throw ArgumentError.value(x, 'x', 'Must be a finite number.');
    }
    if (!y.isFinite) {
      throw ArgumentError.value(y, 'y', 'Must be a finite number.');
    }
    switch (unit) {
      case WatermarkCoordinateUnit.pixels:
        if (x < 0) {
          throw ArgumentError.value(x, 'x', 'Must be non-negative for pixels.');
        }
        if (y < 0) {
          throw ArgumentError.value(y, 'y', 'Must be non-negative for pixels.');
        }
      case WatermarkCoordinateUnit.normalized:
        if (x < 0.0 || x > 1.0) {
          throw ArgumentError.value(
            x,
            'x',
            'Must be between 0.0 and 1.0 inclusive for normalized coordinates.',
          );
        }
        if (y < 0.0 || y > 1.0) {
          throw ArgumentError.value(
            y,
            'y',
            'Must be between 0.0 and 1.0 inclusive for normalized coordinates.',
          );
        }
        if (!anchorX.isFinite || anchorX < 0.0 || anchorX > 1.0) {
          throw ArgumentError.value(
            anchorX,
            'anchorX',
            'Must be a finite number between 0.0 and 1.0 inclusive.',
          );
        }
        if (!anchorY.isFinite || anchorY < 0.0 || anchorY > 1.0) {
          throw ArgumentError.value(
            anchorY,
            'anchorY',
            'Must be a finite number between 0.0 and 1.0 inclusive.',
          );
        }
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WatermarkCustomPosition &&
        other.x == x &&
        other.y == y &&
        other.unit == unit &&
        other.anchorX == anchorX &&
        other.anchorY == anchorY;
  }

  @override
  int get hashCode => Object.hash(x, y, unit, anchorX, anchorY);

  @override
  String toString() {
    return 'WatermarkCustomPosition('
        'x: $x, '
        'y: $y, '
        'unit: $unit, '
        'anchorX: $anchorX, '
        'anchorY: $anchorY'
        ')';
  }
}

void _validateSharedPlacementAndEncoding({
  required double marginX,
  required double marginY,
  required int quality,
  required WatermarkCustomPosition? customPosition,
}) {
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
  customPosition?.validate();
}

/// Configuration options for rendering a text watermark onto an image.
@immutable
class TextWatermarkOptions {
  /// Creates text watermark configuration options.
  const TextWatermarkOptions({
    this.fontSize = 36.0,
    this.color = const Color(0xCCFFFFFF),
    this.position = WatermarkPosition.bottomRight,
    this.customPosition,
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

  /// Anchor position on the target image (used when [customPosition] is `null`).
  final WatermarkPosition position;

  /// Optional custom placement overriding [position], [marginX], and [marginY].
  final WatermarkCustomPosition? customPosition;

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
    _validateSharedPlacementAndEncoding(
      marginX: marginX,
      marginY: marginY,
      quality: quality,
      customPosition: customPosition,
    );
  }

  /// Returns a copy of these options with the specified fields overridden.
  TextWatermarkOptions copyWith({
    double? fontSize,
    Color? color,
    WatermarkPosition? position,
    WatermarkCustomPosition? customPosition,
    bool clearCustomPosition = false,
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
      customPosition: clearCustomPosition
          ? null
          : (customPosition ?? this.customPosition),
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
        other.customPosition == customPosition &&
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
    customPosition,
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
        'customPosition: $customPosition, '
        'marginX: $marginX, '
        'marginY: $marginY, '
        'bold: $bold, '
        'outputFormat: $outputFormat, '
        'quality: $quality'
        ')';
  }
}

/// Configuration options for compositing a PNG or WebP image watermark onto an image.
@immutable
class ImageWatermarkOptions {
  /// Creates image watermark configuration options.
  const ImageWatermarkOptions({
    this.position = WatermarkPosition.bottomRight,
    this.customPosition,
    this.marginX = 24.0,
    this.marginY = 24.0,
    this.opacity = 1.0,
    this.widthFraction = 0.25,
    this.width,
    this.height,
    this.outputFormat = WatermarkOutputFormat.jpeg,
    this.quality = 90,
  });

  /// Anchor position on the target image (used when [customPosition] is `null`).
  final WatermarkPosition position;

  /// Optional custom placement overriding [position], [marginX], and [marginY].
  final WatermarkCustomPosition? customPosition;

  /// Horizontal inset in pixels from the horizontal edge.
  final double marginX;

  /// Vertical inset in pixels from the vertical edge.
  final double marginY;

  /// Opacity multiplier for the watermark image (`0.0` transparent .. `1.0` opaque).
  final double opacity;

  /// Target watermark width as a fraction (`0.0 < widthFraction <= 1.0`) of the
  /// base image width when [width] and [height] are both `null`.
  final double? widthFraction;

  /// Explicit watermark width in pixels. Preserves aspect ratio if [height] is `null`.
  final double? width;

  /// Explicit watermark height in pixels. Preserves aspect ratio if [width] is `null`.
  final double? height;

  /// Encoded output format.
  final WatermarkOutputFormat outputFormat;

  /// JPEG compression quality (`0` to `100`). Ignored for PNG output.
  final int quality;

  /// Validates all numeric bounds and throws [ArgumentError] on invalid values.
  void validate() {
    if (!opacity.isFinite || opacity < 0.0 || opacity > 1.0) {
      throw ArgumentError.value(
        opacity,
        'opacity',
        'Must be a finite number between 0.0 and 1.0 inclusive.',
      );
    }
    if (widthFraction != null &&
        (!widthFraction!.isFinite ||
            widthFraction! <= 0.0 ||
            widthFraction! > 1.0)) {
      throw ArgumentError.value(
        widthFraction,
        'widthFraction',
        'Must be a finite number greater than 0.0 and at most 1.0.',
      );
    }
    if (width != null && (!width!.isFinite || width! <= 0.0)) {
      throw ArgumentError.value(
        width,
        'width',
        'Must be a finite positive number.',
      );
    }
    if (height != null && (!height!.isFinite || height! <= 0.0)) {
      throw ArgumentError.value(
        height,
        'height',
        'Must be a finite positive number.',
      );
    }
    _validateSharedPlacementAndEncoding(
      marginX: marginX,
      marginY: marginY,
      quality: quality,
      customPosition: customPosition,
    );
  }

  /// Returns a copy of these options with the specified fields overridden.
  ImageWatermarkOptions copyWith({
    WatermarkPosition? position,
    WatermarkCustomPosition? customPosition,
    bool clearCustomPosition = false,
    double? marginX,
    double? marginY,
    double? opacity,
    double? widthFraction,
    bool clearWidthFraction = false,
    double? width,
    bool clearWidth = false,
    double? height,
    bool clearHeight = false,
    WatermarkOutputFormat? outputFormat,
    int? quality,
  }) {
    return ImageWatermarkOptions(
      position: position ?? this.position,
      customPosition: clearCustomPosition
          ? null
          : (customPosition ?? this.customPosition),
      marginX: marginX ?? this.marginX,
      marginY: marginY ?? this.marginY,
      opacity: opacity ?? this.opacity,
      widthFraction: clearWidthFraction
          ? null
          : (widthFraction ?? this.widthFraction),
      width: clearWidth ? null : (width ?? this.width),
      height: clearHeight ? null : (height ?? this.height),
      outputFormat: outputFormat ?? this.outputFormat,
      quality: quality ?? this.quality,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ImageWatermarkOptions &&
        other.position == position &&
        other.customPosition == customPosition &&
        other.marginX == marginX &&
        other.marginY == marginY &&
        other.opacity == opacity &&
        other.widthFraction == widthFraction &&
        other.width == width &&
        other.height == height &&
        other.outputFormat == outputFormat &&
        other.quality == quality;
  }

  @override
  int get hashCode => Object.hash(
    position,
    customPosition,
    marginX,
    marginY,
    opacity,
    widthFraction,
    width,
    height,
    outputFormat,
    quality,
  );

  @override
  String toString() {
    return 'ImageWatermarkOptions('
        'position: $position, '
        'customPosition: $customPosition, '
        'marginX: $marginX, '
        'marginY: $marginY, '
        'opacity: $opacity, '
        'widthFraction: $widthFraction, '
        'width: $width, '
        'height: $height, '
        'outputFormat: $outputFormat, '
        'quality: $quality'
        ')';
  }
}
