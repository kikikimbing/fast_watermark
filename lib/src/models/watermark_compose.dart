import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../watermark_image_format.dart';
import 'watermark_options.dart';

/// Metadata handling policy for EXIF, GPS, and camera tags when encoding output.
enum ExifPolicy {
  /// Preserves standard EXIF, GPS, and camera tags while resetting orientation
  /// to normal after baking rotation into pixels.
  preserve,

  /// Strips all EXIF, GPS, and camera metadata from the output image.
  strip,
}

/// Horizontal text alignment within a multi-line watermark block.
enum WatermarkTextAlign {
  /// Aligns lines to the left edge.
  left,

  /// Centers lines horizontally.
  center,

  /// Aligns lines to the right edge.
  right,
}

/// Rounded translucent backdrop pill drawn behind a watermark layer.
@immutable
class WatermarkBackgroundStyle {
  /// Creates a backdrop pill style.
  const WatermarkBackgroundStyle({
    this.color = const Color(0x88000000),
    this.paddingHorizontal = 16.0,
    this.paddingVertical = 10.0,
    this.borderRadius = 10.0,
  });

  /// Fill color of the backdrop pill including alpha.
  final Color color;

  /// Horizontal padding in pixels around the watermark content.
  final double paddingHorizontal;

  /// Vertical padding in pixels around the watermark content.
  final double paddingVertical;

  /// Corner radius in pixels for the rounded rectangle backdrop.
  final double borderRadius;

  /// Validates numeric bounds and throws [ArgumentError] on invalid values.
  void validate() {
    if (!paddingHorizontal.isFinite || paddingHorizontal < 0) {
      throw ArgumentError.value(
        paddingHorizontal,
        'paddingHorizontal',
        'Must be a finite non-negative number.',
      );
    }
    if (!paddingVertical.isFinite || paddingVertical < 0) {
      throw ArgumentError.value(
        paddingVertical,
        'paddingVertical',
        'Must be a finite non-negative number.',
      );
    }
    if (!borderRadius.isFinite || borderRadius < 0) {
      throw ArgumentError.value(
        borderRadius,
        'borderRadius',
        'Must be a finite non-negative number.',
      );
    }
  }

  /// Returns a copy of this style with the specified fields overridden.
  WatermarkBackgroundStyle copyWith({
    Color? color,
    double? paddingHorizontal,
    double? paddingVertical,
    double? borderRadius,
  }) {
    return WatermarkBackgroundStyle(
      color: color ?? this.color,
      paddingHorizontal: paddingHorizontal ?? this.paddingHorizontal,
      paddingVertical: paddingVertical ?? this.paddingVertical,
      borderRadius: borderRadius ?? this.borderRadius,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WatermarkBackgroundStyle &&
        other.color == color &&
        other.paddingHorizontal == paddingHorizontal &&
        other.paddingVertical == paddingVertical &&
        other.borderRadius == borderRadius;
  }

  @override
  int get hashCode =>
      Object.hash(color, paddingHorizontal, paddingVertical, borderRadius);

  @override
  String toString() {
    return 'WatermarkBackgroundStyle('
        'color: $color, '
        'paddingHorizontal: $paddingHorizontal, '
        'paddingVertical: $paddingVertical, '
        'borderRadius: $borderRadius'
        ')';
  }
}

/// Drop shadow applied behind watermark text.
@immutable
class WatermarkShadow {
  /// Creates a drop shadow style.
  const WatermarkShadow({
    this.color = const Color(0xB3000000),
    this.offsetX = 0.0,
    this.offsetY = 2.0,
    this.blurRadius = 4.0,
  });

  /// Shadow color including alpha.
  final Color color;

  /// Horizontal shadow offset in pixels.
  final double offsetX;

  /// Vertical shadow offset in pixels.
  final double offsetY;

  /// Shadow blur radius in pixels.
  final double blurRadius;

  /// Validates numeric bounds and throws [ArgumentError] on invalid values.
  void validate() {
    if (!offsetX.isFinite) {
      throw ArgumentError.value(offsetX, 'offsetX', 'Must be a finite number.');
    }
    if (!offsetY.isFinite) {
      throw ArgumentError.value(offsetY, 'offsetY', 'Must be a finite number.');
    }
    if (!blurRadius.isFinite || blurRadius < 0) {
      throw ArgumentError.value(
        blurRadius,
        'blurRadius',
        'Must be a finite non-negative number.',
      );
    }
  }

  /// Returns a copy of this shadow with the specified fields overridden.
  WatermarkShadow copyWith({
    Color? color,
    double? offsetX,
    double? offsetY,
    double? blurRadius,
  }) {
    return WatermarkShadow(
      color: color ?? this.color,
      offsetX: offsetX ?? this.offsetX,
      offsetY: offsetY ?? this.offsetY,
      blurRadius: blurRadius ?? this.blurRadius,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WatermarkShadow &&
        other.color == color &&
        other.offsetX == offsetX &&
        other.offsetY == offsetY &&
        other.blurRadius == blurRadius;
  }

  @override
  int get hashCode => Object.hash(color, offsetX, offsetY, blurRadius);

  @override
  String toString() {
    return 'WatermarkShadow('
        'color: $color, '
        'offsetX: $offsetX, '
        'offsetY: $offsetY, '
        'blurRadius: $blurRadius'
        ')';
  }
}

/// Outline stroke drawn around watermark text characters.
@immutable
class WatermarkStroke {
  /// Creates a text stroke style.
  const WatermarkStroke({
    this.color = const Color(0xCC000000),
    this.width = 2.0,
  });

  /// Stroke color including alpha.
  final Color color;

  /// Stroke width in pixels.
  final double width;

  /// Validates numeric bounds and throws [ArgumentError] on invalid values.
  void validate() {
    if (!width.isFinite || width <= 0) {
      throw ArgumentError.value(
        width,
        'width',
        'Must be a finite positive number.',
      );
    }
  }

  /// Returns a copy of this stroke with the specified fields overridden.
  WatermarkStroke copyWith({Color? color, double? width}) {
    return WatermarkStroke(
      color: color ?? this.color,
      width: width ?? this.width,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WatermarkStroke &&
        other.color == color &&
        other.width == width;
  }

  @override
  int get hashCode => Object.hash(color, width);

  @override
  String toString() => 'WatermarkStroke(color: $color, width: $width)';
}

/// Pipeline options controlling output encoding, downsampling, EXIF handling,
/// and isolate offloading for single-pass compositing.
@immutable
class WatermarkComposeOptions {
  /// Creates compositing pipeline options.
  const WatermarkComposeOptions({
    this.outputFormat = WatermarkOutputFormat.jpeg,
    this.quality = 90,
    this.maxDimension,
    this.exifPolicy = ExifPolicy.preserve,
    this.runInIsolate = true,
  });

  /// Encoded output format.
  final WatermarkOutputFormat outputFormat;

  /// JPEG compression quality (`0` to `100`). Ignored for PNG output.
  final int quality;

  /// Optional maximum width or height in pixels; downscales oversized images
  /// proportionally during native decode without upscaling smaller ones.
  final int? maxDimension;

  /// Policy controlling whether EXIF/GPS/camera tags are preserved or stripped.
  final ExifPolicy exifPolicy;

  /// Whether native processing should be offloaded to a background isolate.
  final bool runInIsolate;

  /// Validates option bounds and throws [ArgumentError] on invalid values.
  void validate() {
    if (quality < 0 || quality > 100) {
      throw ArgumentError.value(
        quality,
        'quality',
        'Must be between 0 and 100 inclusive.',
      );
    }
    if (maxDimension != null && maxDimension! <= 0) {
      throw ArgumentError.value(
        maxDimension,
        'maxDimension',
        'Must be a positive integer when provided.',
      );
    }
  }

  /// Returns a copy of these options with the specified fields overridden.
  WatermarkComposeOptions copyWith({
    WatermarkOutputFormat? outputFormat,
    int? quality,
    int? maxDimension,
    bool clearMaxDimension = false,
    ExifPolicy? exifPolicy,
    bool? runInIsolate,
  }) {
    return WatermarkComposeOptions(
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
    return other is WatermarkComposeOptions &&
        other.outputFormat == outputFormat &&
        other.quality == quality &&
        other.maxDimension == maxDimension &&
        other.exifPolicy == exifPolicy &&
        other.runInIsolate == runInIsolate;
  }

  @override
  int get hashCode => Object.hash(
    outputFormat,
    quality,
    maxDimension,
    exifPolicy,
    runInIsolate,
  );

  @override
  String toString() {
    return 'WatermarkComposeOptions('
        'outputFormat: $outputFormat, '
        'quality: $quality, '
        'maxDimension: $maxDimension, '
        'exifPolicy: $exifPolicy, '
        'runInIsolate: $runInIsolate'
        ')';
  }
}

/// A single watermark layer composited onto an image in a single native pass.
sealed class WatermarkLayer {
  /// Base constructor for watermark layers.
  const WatermarkLayer();

  /// Validates layer parameters and throws [ArgumentError] on invalid values.
  void validate();
}

/// Multi-line text watermark layer with optional scrim pill, shadow, stroke,
/// and rotation.
@immutable
final class TextWatermarkLayer extends WatermarkLayer {
  /// Creates a text watermark layer.
  const TextWatermarkLayer({
    required this.text,
    this.fontSize = 36.0,
    this.fontSizeFraction,
    this.color = const Color(0xCCFFFFFF),
    this.bold = false,
    this.textAlign = WatermarkTextAlign.left,
    this.maxWidthFraction,
    this.position = WatermarkPosition.bottomRight,
    this.customPosition,
    this.marginX = 24.0,
    this.marginY = 24.0,
    this.rotationDegrees = 0.0,
    this.background,
    this.shadow,
    this.stroke,
  });

  /// Watermark text content (supports `\n` multi-line breaks).
  final String text;

  /// Fixed font size in pixels used when [fontSizeFraction] is `null`.
  final double fontSize;

  /// Optional font size as a fraction (`0.0 < fontSizeFraction <= 0.5`) of the
  /// target image width.
  final double? fontSizeFraction;

  /// Foreground text color including alpha.
  final Color color;

  /// Whether to render the text in bold weight.
  final bool bold;

  /// Horizontal line alignment for multi-line text.
  final WatermarkTextAlign textAlign;

  /// Optional maximum text block width as a fraction (`0.0..1.0`) of image width.
  final double? maxWidthFraction;

  /// Anchor position on the target image (used when [customPosition] is `null`).
  final WatermarkPosition position;

  /// Optional custom placement overriding [position], [marginX], and [marginY].
  final WatermarkCustomPosition? customPosition;

  /// Horizontal inset in pixels from the horizontal edge.
  final double marginX;

  /// Vertical inset in pixels from the vertical edge.
  final double marginY;

  /// Clockwise rotation angle in degrees around the watermark box center.
  final double rotationDegrees;

  /// Optional rounded translucent backdrop pill drawn behind the text.
  final WatermarkBackgroundStyle? background;

  /// Optional drop shadow behind the text.
  final WatermarkShadow? shadow;

  /// Optional outline stroke around text glyphs.
  final WatermarkStroke? stroke;

  @override
  void validate() {
    if (text.trim().isEmpty) {
      throw ArgumentError.value(
        text,
        'text',
        'Watermark text must not be empty or whitespace.',
      );
    }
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
    customPosition?.validate();
    background?.validate();
    shadow?.validate();
    stroke?.validate();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TextWatermarkLayer &&
        other.text == text &&
        other.fontSize == fontSize &&
        other.fontSizeFraction == fontSizeFraction &&
        other.color == color &&
        other.bold == bold &&
        other.textAlign == textAlign &&
        other.maxWidthFraction == maxWidthFraction &&
        other.position == position &&
        other.customPosition == customPosition &&
        other.marginX == marginX &&
        other.marginY == marginY &&
        other.rotationDegrees == rotationDegrees &&
        other.background == background &&
        other.shadow == shadow &&
        other.stroke == stroke;
  }

  @override
  int get hashCode => Object.hash(
    text,
    fontSize,
    fontSizeFraction,
    color,
    bold,
    textAlign,
    maxWidthFraction,
    position,
    customPosition,
    marginX,
    marginY,
    rotationDegrees,
    background,
    shadow,
    stroke,
  );

  @override
  String toString() {
    return 'TextWatermarkLayer('
        'text: $text, '
        'fontSize: $fontSize, '
        'fontSizeFraction: $fontSizeFraction, '
        'position: $position, '
        'customPosition: $customPosition'
        ')';
  }
}

/// PNG or WebP image watermark layer with opacity, scaling, rotation, and
/// optional backdrop pill.
@immutable
final class ImageWatermarkLayer extends WatermarkLayer {
  /// Creates an image watermark layer from PNG or WebP [watermarkBytes].
  const ImageWatermarkLayer({
    required this.watermarkBytes,
    this.opacity = 1.0,
    this.widthFraction = 0.25,
    this.width,
    this.height,
    this.position = WatermarkPosition.bottomRight,
    this.customPosition,
    this.marginX = 24.0,
    this.marginY = 24.0,
    this.rotationDegrees = 0.0,
    this.background,
  });

  /// Encoded PNG or WebP watermark bytes.
  final Uint8List watermarkBytes;

  /// Opacity multiplier (`0.0` transparent .. `1.0` opaque).
  final double opacity;

  /// Target watermark width as a fraction (`0.0..1.0`) of base image width.
  final double? widthFraction;

  /// Explicit watermark width in pixels.
  final double? width;

  /// Explicit watermark height in pixels.
  final double? height;

  /// Anchor position on the target image (used when [customPosition] is `null`).
  final WatermarkPosition position;

  /// Optional custom placement overriding [position], [marginX], and [marginY].
  final WatermarkCustomPosition? customPosition;

  /// Horizontal inset in pixels from the horizontal edge.
  final double marginX;

  /// Vertical inset in pixels from the vertical edge.
  final double marginY;

  /// Clockwise rotation angle in degrees around the watermark box center.
  final double rotationDegrees;

  /// Optional rounded translucent backdrop pill behind the watermark image.
  final WatermarkBackgroundStyle? background;

  @override
  void validate() {
    if (watermarkBytes.isEmpty) {
      throw ArgumentError.value(
        watermarkBytes,
        'watermarkBytes',
        'Watermark image bytes must not be empty.',
      );
    }
    if (detectWatermarkImageFormat(watermarkBytes) == null) {
      throw ArgumentError.value(
        watermarkBytes,
        'watermarkBytes',
        'Watermark image must be in PNG or WebP format.',
      );
    }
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
    customPosition?.validate();
    background?.validate();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ImageWatermarkLayer &&
        listEquals(other.watermarkBytes, watermarkBytes) &&
        other.opacity == opacity &&
        other.widthFraction == widthFraction &&
        other.width == width &&
        other.height == height &&
        other.position == position &&
        other.customPosition == customPosition &&
        other.marginX == marginX &&
        other.marginY == marginY &&
        other.rotationDegrees == rotationDegrees &&
        other.background == background;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(watermarkBytes),
    opacity,
    widthFraction,
    width,
    height,
    position,
    customPosition,
    marginX,
    marginY,
    rotationDegrees,
    background,
  );

  @override
  String toString() {
    return 'ImageWatermarkLayer('
        'bytes: ${watermarkBytes.length}, '
        'opacity: $opacity, '
        'position: $position, '
        'customPosition: $customPosition'
        ')';
  }
}

/// Repeating full-bleed rotated grid watermark layer for KYC, legal, and
/// anti-crop protection.
@immutable
final class TiledWatermarkLayer extends WatermarkLayer {
  /// Creates a repeating diagonal or angled text watermark layer.
  const TiledWatermarkLayer.text({
    required String this.text,
    this.fontSize = 32.0,
    this.fontSizeFraction,
    this.color = const Color(0x38FFFFFF),
    this.bold = true,
    this.angleDegrees = -30.0,
    this.horizontalSpacing = 120.0,
    this.verticalSpacing = 120.0,
    this.stagger = true,
    this.shadow,
  }) : watermarkBytes = null,
       opacity = 1.0,
       widthFraction = null,
       width = null,
       height = null;

  /// Creates a repeating diagonal or angled PNG/WebP image watermark layer.
  const TiledWatermarkLayer.image({
    required Uint8List this.watermarkBytes,
    this.opacity = 0.2,
    this.widthFraction = 0.15,
    this.width,
    this.height,
    this.angleDegrees = -30.0,
    this.horizontalSpacing = 120.0,
    this.verticalSpacing = 120.0,
    this.stagger = true,
  }) : text = null,
       fontSize = 32.0,
       fontSizeFraction = null,
       color = const Color(0x38FFFFFF),
       bold = false,
       shadow = null;

  /// Text repeated across the tile grid when using [TiledWatermarkLayer.text].
  final String? text;

  /// Fixed font size in pixels when [fontSizeFraction] is `null`.
  final double fontSize;

  /// Optional font size as a fraction (`0.0..0.5`) of target image width.
  final double? fontSizeFraction;

  /// Text foreground color including alpha.
  final Color color;

  /// Whether tiled text is rendered in bold weight.
  final bool bold;

  /// Optional drop shadow on tiled text.
  final WatermarkShadow? shadow;

  /// PNG/WebP bytes repeated across the grid when using [TiledWatermarkLayer.image].
  final Uint8List? watermarkBytes;

  /// Opacity multiplier (`0.0..1.0`) for tiled image watermarks.
  final double opacity;

  /// Tile image width as a fraction (`0.0..1.0`) of base image width.
  final double? widthFraction;

  /// Explicit tile image width in pixels.
  final double? width;

  /// Explicit tile image height in pixels.
  final double? height;

  /// Rotation angle in degrees applied around the target image center.
  final double angleDegrees;

  /// Horizontal gap in pixels between adjacent tile boxes.
  final double horizontalSpacing;

  /// Vertical gap in pixels between adjacent tile rows.
  final double verticalSpacing;

  /// Whether odd tile rows are offset horizontally by half a tile period.
  final bool stagger;

  /// Whether this tiled layer renders text (`true`) or an image (`false`).
  bool get isText => text != null;

  @override
  void validate() {
    if (!angleDegrees.isFinite) {
      throw ArgumentError.value(
        angleDegrees,
        'angleDegrees',
        'Must be a finite number.',
      );
    }
    if (!horizontalSpacing.isFinite || horizontalSpacing < 0) {
      throw ArgumentError.value(
        horizontalSpacing,
        'horizontalSpacing',
        'Must be a finite non-negative number.',
      );
    }
    if (!verticalSpacing.isFinite || verticalSpacing < 0) {
      throw ArgumentError.value(
        verticalSpacing,
        'verticalSpacing',
        'Must be a finite non-negative number.',
      );
    }

    if (text != null) {
      if (text!.trim().isEmpty) {
        throw ArgumentError.value(
          text,
          'text',
          'Tiled watermark text must not be empty or whitespace.',
        );
      }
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
      shadow?.validate();
    } else if (watermarkBytes != null) {
      final bytes = watermarkBytes!;
      if (bytes.isEmpty) {
        throw ArgumentError.value(
          watermarkBytes,
          'watermarkBytes',
          'Watermark image bytes must not be empty.',
        );
      }
      if (detectWatermarkImageFormat(bytes) == null) {
        throw ArgumentError.value(
          watermarkBytes,
          'watermarkBytes',
          'Watermark image must be in PNG or WebP format.',
        );
      }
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
    } else {
      throw ArgumentError(
        'TiledWatermarkLayer must specify text or watermarkBytes.',
      );
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TiledWatermarkLayer &&
        other.text == text &&
        other.fontSize == fontSize &&
        other.fontSizeFraction == fontSizeFraction &&
        other.color == color &&
        other.bold == bold &&
        other.shadow == shadow &&
        listEquals(other.watermarkBytes, watermarkBytes) &&
        other.opacity == opacity &&
        other.widthFraction == widthFraction &&
        other.width == width &&
        other.height == height &&
        other.angleDegrees == angleDegrees &&
        other.horizontalSpacing == horizontalSpacing &&
        other.verticalSpacing == verticalSpacing &&
        other.stagger == stagger;
  }

  @override
  int get hashCode => Object.hash(
    text,
    fontSize,
    fontSizeFraction,
    color,
    bold,
    shadow,
    watermarkBytes == null ? null : Object.hashAll(watermarkBytes!),
    opacity,
    widthFraction,
    width,
    height,
    angleDegrees,
    horizontalSpacing,
    verticalSpacing,
    stagger,
  );

  @override
  String toString() {
    return 'TiledWatermarkLayer('
        'isText: $isText, '
        'angleDegrees: $angleDegrees, '
        'horizontalSpacing: $horizontalSpacing, '
        'verticalSpacing: $verticalSpacing, '
        'stagger: $stagger'
        ')';
  }
}
