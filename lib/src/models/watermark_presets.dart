import 'dart:typed_data';
import 'dart:ui' show Color;

import 'watermark_compose.dart';
import 'watermark_options.dart';

/// Factory helpers producing ready-to-compose [WatermarkLayer] lists for
/// high-demand production scenarios.
abstract final class WatermarkPresets {
  /// Builds a full-bleed diagonal tiled anti-crop watermark layer for KYC,
  /// legal document verification, or marketplace protection.
  static List<WatermarkLayer> kycTiled({
    required String text,
    Color color = const Color(0x38FFFFFF),
    double angleDegrees = -30.0,
    double fontSizeFraction = 0.038,
    double horizontalSpacing = 120.0,
    double verticalSpacing = 120.0,
    bool stagger = true,
  }) {
    final layer = TiledWatermarkLayer.text(
      text: text,
      color: color,
      angleDegrees: angleDegrees,
      fontSizeFraction: fontSizeFraction,
      horizontalSpacing: horizontalSpacing,
      verticalSpacing: verticalSpacing,
      stagger: stagger,
    );
    layer.validate();
    return <WatermarkLayer>[layer];
  }

  /// Builds a high-legibility multi-line telemetry info card (for example
  /// timestamp, GPS coordinates, address, and job ID) backed by a rounded
  /// translucent scrim, with an optional PNG/WebP [logoBytes] overlay.
  static List<WatermarkLayer> infoCard({
    required List<String> lines,
    Uint8List? logoBytes,
    WatermarkPosition position = WatermarkPosition.bottomLeft,
    WatermarkPosition logoPosition = WatermarkPosition.topRight,
    double marginX = 24.0,
    double marginY = 24.0,
    double fontSizeFraction = 0.028,
    Color textColor = const Color(0xFFFFFFFF),
    Color backgroundColor = const Color(0xAA000000),
    double borderRadius = 12.0,
    double logoWidthFraction = 0.14,
    double logoOpacity = 0.9,
  }) {
    final nonEmptyLines = lines
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    if (nonEmptyLines.isEmpty) {
      throw ArgumentError.value(
        lines,
        'lines',
        'Must contain at least one non-empty line.',
      );
    }

    final textLayer = TextWatermarkLayer(
      text: nonEmptyLines.join('\n'),
      fontSizeFraction: fontSizeFraction,
      color: textColor,
      position: position,
      marginX: marginX,
      marginY: marginY,
      maxWidthFraction: 0.85,
      background: WatermarkBackgroundStyle(
        color: backgroundColor,
        borderRadius: borderRadius,
      ),
    )..validate();

    final layers = <WatermarkLayer>[textLayer];
    if (logoBytes != null) {
      final imageLayer = ImageWatermarkLayer(
        watermarkBytes: logoBytes,
        position: logoPosition,
        marginX: marginX,
        marginY: marginY,
        widthFraction: logoWidthFraction,
        opacity: logoOpacity,
      )..validate();
      layers.add(imageLayer);
    }
    return layers;
  }

  /// Builds a corner brand stamp combining a PNG/WebP [logoBytes] watermark
  /// with an optional shadowed [caption].
  static List<WatermarkLayer> brandStamp({
    required Uint8List logoBytes,
    String? caption,
    WatermarkPosition position = WatermarkPosition.bottomRight,
    double marginX = 24.0,
    double marginY = 24.0,
    double opacity = 0.85,
    double widthFraction = 0.22,
    double captionFontSizeFraction = 0.024,
    Color captionColor = const Color(0xE6FFFFFF),
  }) {
    final imageLayer = ImageWatermarkLayer(
      watermarkBytes: logoBytes,
      position: position,
      marginX: marginX,
      marginY: marginY,
      opacity: opacity,
      widthFraction: widthFraction,
    )..validate();

    final layers = <WatermarkLayer>[imageLayer];
    if (caption != null && caption.trim().isNotEmpty) {
      final captionPosition = switch (position) {
        WatermarkPosition.topLeft ||
        WatermarkPosition.centerLeft ||
        WatermarkPosition.bottomLeft => WatermarkPosition.bottomRight,
        WatermarkPosition.topRight ||
        WatermarkPosition.centerRight ||
        WatermarkPosition.bottomRight ||
        WatermarkPosition.topCenter ||
        WatermarkPosition.center ||
        WatermarkPosition.bottomCenter => WatermarkPosition.bottomLeft,
      };
      final textLayer = TextWatermarkLayer(
        text: caption,
        fontSizeFraction: captionFontSizeFraction,
        color: captionColor,
        position: captionPosition,
        marginX: marginX,
        marginY: marginY,
        shadow: const WatermarkShadow(),
      )..validate();
      layers.add(textLayer);
    }
    return layers;
  }
}
