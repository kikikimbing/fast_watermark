import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show immutable;

import 'watermark_compose.dart';

/// Anchor position for placing a watermark on an image.
enum WatermarkPosition {
  /// Top-left corner inset by horizontal and vertical margins.
  topLeft,

  /// Horizontally centered near the top edge.
  topCenter,

  /// Top-right corner inset by horizontal and vertical margins.
  topRight,

  /// Vertically centered near the left edge.
  centerLeft,

  /// Centered both horizontally and vertically.
  center,

  /// Vertically centered near the right edge.
  centerRight,

  /// Bottom-left corner inset by horizontal and vertical margins.
  bottomLeft,

  /// Horizontally centered near the bottom edge.
  bottomCenter,

  /// Bottom-right corner inset by horizontal and vertical margins.
  bottomRight,
}

/// Output image encoding format after applying a watermark.
enum WatermarkOutputFormat {
  /// Lossy JPEG encoding configured by quality (`0` to `100`).
  jpeg,

  /// Lossless PNG encoding.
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
  const WatermarkCustomPosition.pixels({required this.x, required this.y})
    : unit = WatermarkCoordinateUnit.pixels,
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
  required double rotationDegrees,
  required int quality,
  required int? maxDimension,
  required WatermarkCustomPosition? customPosition,
  required WatermarkBackgroundStyle? background,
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
  if (!rotationDegrees.isFinite) {
    throw ArgumentError.value(
      rotationDegrees,
      'rotationDegrees',
      'Must be a finite number.',
    );
  }
  if (quality < 0 || quality > 100) {
    throw ArgumentError.value(
      quality,
      'quality',
      'Must be between 0 and 100 inclusive.',
    );
  }
  if (maxDimension != null && maxDimension <= 0) {
    throw ArgumentError.value(
      maxDimension,
      'maxDimension',
      'Must be a positive integer when provided.',
    );
  }
  customPosition?.validate();
  background?.validate();
}

/// Configuration options for rendering a text watermark onto an image.
@immutable
class TextWatermarkOptions {
  /// Creates text watermark configuration options.
  const TextWatermarkOptions({
    this.fontSize = 36.0,
    this.fontSizeFraction,
    this.color = const Color(0xCCFFFFFF),
    this.position = WatermarkPosition.bottomRight,
    this.customPosition,
    this.marginX = 24.0,
    this.marginY = 24.0,
    this.bold = false,
    this.textAlign = WatermarkTextAlign.left,
    this.maxWidthFraction,
    this.rotationDegrees = 0.0,
    this.background,
    this.shadow,
    this.stroke,
    this.outputFormat = WatermarkOutputFormat.jpeg,
    this.quality = 90,
    this.maxDimension,
    this.exifPolicy = ExifPolicy.preserve,
    this.runInIsolate = true,
  });

  /// Font size in pixels when [fontSizeFraction] is `null`.
  final double fontSize;

  /// Optional font size as a fraction (`0.0..0.5`) of target image width.
  final double? fontSizeFraction;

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

  /// Horizontal text alignment for multi-line watermarks.
  final WatermarkTextAlign textAlign;

  /// Optional maximum text block width as a fraction (`0.0..1.0`) of image width.
  final double? maxWidthFraction;

  /// Clockwise rotation angle in degrees around the text box center.
  final double rotationDegrees;

  /// Optional rounded translucent backdrop pill behind the text.
  final WatermarkBackgroundStyle? background;

  /// Optional drop shadow behind the text.
  final WatermarkShadow? shadow;

  /// Optional outline stroke around the text glyphs.
  final WatermarkStroke? stroke;

  /// Encoded output format.
  final WatermarkOutputFormat outputFormat;

  /// JPEG compression quality (`0` to `100`). Ignored for PNG output.
  final int quality;

  /// Optional maximum width or height in pixels during native decode.
  final int? maxDimension;

  /// Policy controlling EXIF/GPS metadata preservation or stripping.
  final ExifPolicy exifPolicy;

  /// Whether native processing should run in a background isolate.
  final bool runInIsolate;

  /// Converts these options and [text] into a [TextWatermarkLayer].
  TextWatermarkLayer toLayer(String text) {
    return TextWatermarkLayer(
      text: text,
      fontSize: fontSize,
      fontSizeFraction: fontSizeFraction,
      color: color,
      bold: bold,
      textAlign: textAlign,
      maxWidthFraction: maxWidthFraction,
      position: position,
      customPosition: customPosition,
      marginX: marginX,
      marginY: marginY,
      rotationDegrees: rotationDegrees,
      background: background,
      shadow: shadow,
      stroke: stroke,
    );
  }

  /// Converts encoding, resize, and metadata fields into [WatermarkComposeOptions].
  WatermarkComposeOptions toComposeOptions() {
    return WatermarkComposeOptions(
      outputFormat: outputFormat,
      quality: quality,
      maxDimension: maxDimension,
      exifPolicy: exifPolicy,
      runInIsolate: runInIsolate,
    );
  }

  /// Validates all numeric bounds and throws [ArgumentError] on invalid values.
  void validate() {
    if (!fontSize.isFinite || fontSize <= 0) {
      throw ArgumentError.value(
        fontSize,
        'fontSize',
        'Must be a finite positive number.',
      );
    }
    if (fontSizeFraction != null &&
        (!fontSizeFraction!.isFinite ||
            fontSizeFraction! <= 0.0 ||
            fontSizeFraction! > 0.5)) {
      throw ArgumentError.value(
        fontSizeFraction,
        'fontSizeFraction',
        'Must be a finite number greater than 0.0 and at most 0.5.',
      );
    }
    if (maxWidthFraction != null &&
        (!maxWidthFraction!.isFinite ||
            maxWidthFraction! <= 0.0 ||
            maxWidthFraction! > 1.0)) {
      throw ArgumentError.value(
        maxWidthFraction,
        'maxWidthFraction',
        'Must be a finite number greater than 0.0 and at most 1.0.',
      );
    }
    _validateSharedPlacementAndEncoding(
      marginX: marginX,
      marginY: marginY,
      rotationDegrees: rotationDegrees,
      quality: quality,
      maxDimension: maxDimension,
      customPosition: customPosition,
      background: background,
    );
    shadow?.validate();
    stroke?.validate();
  }

  /// Returns a copy of these options with the specified fields overridden.
  TextWatermarkOptions copyWith({
    double? fontSize,
    double? fontSizeFraction,
    bool clearFontSizeFraction = false,
    Color? color,
    WatermarkPosition? position,
    WatermarkCustomPosition? customPosition,
    bool clearCustomPosition = false,
    double? marginX,
    double? marginY,
    bool? bold,
    WatermarkTextAlign? textAlign,
    double? maxWidthFraction,
    bool clearMaxWidthFraction = false,
    double? rotationDegrees,
    WatermarkBackgroundStyle? background,
    bool clearBackground = false,
    WatermarkShadow? shadow,
    bool clearShadow = false,
    WatermarkStroke? stroke,
    bool clearStroke = false,
    WatermarkOutputFormat? outputFormat,
    int? quality,
    int? maxDimension,
    bool clearMaxDimension = false,
    ExifPolicy? exifPolicy,
    bool? runInIsolate,
  }) {
    return TextWatermarkOptions(
      fontSize: fontSize ?? this.fontSize,
      fontSizeFraction: clearFontSizeFraction
          ? null
          : (fontSizeFraction ?? this.fontSizeFraction),
      color: color ?? this.color,
      position: position ?? this.position,
      customPosition: clearCustomPosition
          ? null
          : (customPosition ?? this.customPosition),
      marginX: marginX ?? this.marginX,
      marginY: marginY ?? this.marginY,
      bold: bold ?? this.bold,
      textAlign: textAlign ?? this.textAlign,
      maxWidthFraction: clearMaxWidthFraction
          ? null
          : (maxWidthFraction ?? this.maxWidthFraction),
      rotationDegrees: rotationDegrees ?? this.rotationDegrees,
      background: clearBackground ? null : (background ?? this.background),
      shadow: clearShadow ? null : (shadow ?? this.shadow),
      stroke: clearStroke ? null : (stroke ?? this.stroke),
      outputFormat: outputFormat ?? this.outputFormat,
      quality: quality ?? this.quality,
      maxDimension: clearMaxDimension
          ? null
          : (maxDimension ?? this.maxDimension),
      exifPolicy: exifPolicy ?? this.exifPolicy,
      runInIsolate: runInIsolate ?? this.runInIsolate,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TextWatermarkOptions &&
        other.fontSize == fontSize &&
        other.fontSizeFraction == fontSizeFraction &&
        other.color == color &&
        other.position == position &&
        other.customPosition == customPosition &&
        other.marginX == marginX &&
        other.marginY == marginY &&
        other.bold == bold &&
        other.textAlign == textAlign &&
        other.maxWidthFraction == maxWidthFraction &&
        other.rotationDegrees == rotationDegrees &&
        other.background == background &&
        other.shadow == shadow &&
        other.stroke == stroke &&
        other.outputFormat == outputFormat &&
        other.quality == quality &&
        other.maxDimension == maxDimension &&
        other.exifPolicy == exifPolicy &&
        other.runInIsolate == runInIsolate;
  }

  @override
  int get hashCode => Object.hash(
    fontSize,
    fontSizeFraction,
    color,
    position,
    customPosition,
    marginX,
    marginY,
    bold,
    textAlign,
    maxWidthFraction,
    rotationDegrees,
    background,
    shadow,
    stroke,
    outputFormat,
    quality,
    maxDimension,
    exifPolicy,
    runInIsolate,
  );

  @override
  String toString() {
    return 'TextWatermarkOptions('
        'fontSize: $fontSize, '
        'fontSizeFraction: $fontSizeFraction, '
        'color: $color, '
        'position: $position, '
        'customPosition: $customPosition, '
        'marginX: $marginX, '
        'marginY: $marginY, '
        'bold: $bold, '
        'textAlign: $textAlign, '
        'maxWidthFraction: $maxWidthFraction, '
        'rotationDegrees: $rotationDegrees, '
        'background: $background, '
        'shadow: $shadow, '
        'stroke: $stroke, '
        'outputFormat: $outputFormat, '
        'quality: $quality, '
        'maxDimension: $maxDimension, '
        'exifPolicy: $exifPolicy, '
        'runInIsolate: $runInIsolate'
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
    this.rotationDegrees = 0.0,
    this.background,
    this.outputFormat = WatermarkOutputFormat.jpeg,
    this.quality = 90,
    this.maxDimension,
    this.exifPolicy = ExifPolicy.preserve,
    this.runInIsolate = true,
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

  /// Clockwise rotation angle in degrees around the watermark box center.
  final double rotationDegrees;

  /// Optional rounded translucent backdrop pill behind the watermark image.
  final WatermarkBackgroundStyle? background;

  /// Encoded output format.
  final WatermarkOutputFormat outputFormat;

  /// JPEG compression quality (`0` to `100`). Ignored for PNG output.
  final int quality;

  /// Optional maximum width or height in pixels during native decode.
  final int? maxDimension;

  /// Policy controlling EXIF/GPS metadata preservation or stripping.
  final ExifPolicy exifPolicy;

  /// Whether native processing should run in a background isolate.
  final bool runInIsolate;

  /// Converts these options and [watermarkBytes] into an [ImageWatermarkLayer].
  ImageWatermarkLayer toLayer(Uint8List watermarkBytes) {
    return ImageWatermarkLayer(
      watermarkBytes: watermarkBytes,
      opacity: opacity,
      widthFraction: widthFraction,
      width: width,
      height: height,
      position: position,
      customPosition: customPosition,
      marginX: marginX,
      marginY: marginY,
      rotationDegrees: rotationDegrees,
      background: background,
    );
  }

  /// Converts encoding, resize, and metadata fields into [WatermarkComposeOptions].
  WatermarkComposeOptions toComposeOptions() {
    return WatermarkComposeOptions(
      outputFormat: outputFormat,
      quality: quality,
      maxDimension: maxDimension,
      exifPolicy: exifPolicy,
      runInIsolate: runInIsolate,
    );
  }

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
      rotationDegrees: rotationDegrees,
      quality: quality,
      maxDimension: maxDimension,
      customPosition: customPosition,
      background: background,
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
    double? rotationDegrees,
    WatermarkBackgroundStyle? background,
    bool clearBackground = false,
    WatermarkOutputFormat? outputFormat,
    int? quality,
    int? maxDimension,
    bool clearMaxDimension = false,
    ExifPolicy? exifPolicy,
    bool? runInIsolate,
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
      rotationDegrees: rotationDegrees ?? this.rotationDegrees,
      background: clearBackground ? null : (background ?? this.background),
      outputFormat: outputFormat ?? this.outputFormat,
      quality: quality ?? this.quality,
      maxDimension: clearMaxDimension
          ? null
          : (maxDimension ?? this.maxDimension),
      exifPolicy: exifPolicy ?? this.exifPolicy,
      runInIsolate: runInIsolate ?? this.runInIsolate,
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
        other.rotationDegrees == rotationDegrees &&
        other.background == background &&
        other.outputFormat == outputFormat &&
        other.quality == quality &&
        other.maxDimension == maxDimension &&
        other.exifPolicy == exifPolicy &&
        other.runInIsolate == runInIsolate;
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
    rotationDegrees,
    background,
    outputFormat,
    quality,
    maxDimension,
    exifPolicy,
    runInIsolate,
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
        'rotationDegrees: $rotationDegrees, '
        'background: $background, '
        'outputFormat: $outputFormat, '
        'quality: $quality, '
        'maxDimension: $maxDimension, '
        'exifPolicy: $exifPolicy, '
        'runInIsolate: $runInIsolate'
        ')';
  }
}
