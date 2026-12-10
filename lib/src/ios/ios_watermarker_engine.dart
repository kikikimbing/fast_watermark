import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show internal;
import 'package:objective_c/objective_c.dart' as objc;

import '../models/watermark_compose.dart';
import '../models/watermark_options.dart';
import '../watermark_layout.dart';
import '../watermarker_engine.dart';
import '../watermarker_exception.dart';
import 'uikit_bindings.g.dart';

/// iOS Objective-C/FFI direct native interop implementation of [WatermarkerEngine].
class IosWatermarkerEngine implements WatermarkerEngine {
  @override
  Future<Uint8List> addTextWatermark({
    required Uint8List imageBytes,
    required String text,
    required TextWatermarkOptions options,
  }) {
    return compose(
      imageBytes: imageBytes,
      layers: <WatermarkLayer>[options.toLayer(text)],
      options: options.toComposeOptions(),
    );
  }

  @override
  Future<Uint8List> addImageWatermark({
    required Uint8List imageBytes,
    required Uint8List watermarkBytes,
    required ImageWatermarkOptions options,
  }) {
    return compose(
      imageBytes: imageBytes,
      layers: <WatermarkLayer>[options.toLayer(watermarkBytes)],
      options: options.toComposeOptions(),
    );
  }

  @override
  Future<Uint8List> compose({
    required Uint8List imageBytes,
    required List<WatermarkLayer> layers,
    required WatermarkComposeOptions options,
  }) async {
    if (imageBytes.isEmpty) {
      throw const WatermarkerException('Input image bytes must not be empty.');
    }
    if (layers.isEmpty) {
      throw const WatermarkerException(
        'At least one watermark layer is required.',
      );
    }

    final layerDtos = layers.map(_LayerDto.fromLayer).toList(growable: false);
    final optionsDto = _ComposeOptionsDto.fromOptions(options);

    try {
      if (optionsDto.runInIsolate) {
        return await Isolate.run(
          () => _composeBytesSync(imageBytes, layerDtos, optionsDto),
        );
      }
      return _composeBytesSync(imageBytes, layerDtos, optionsDto);
    } on WatermarkerException {
      rethrow;
    } catch (error) {
      throw WatermarkerException(
        'Failed to compose watermarks on iOS.',
        cause: error,
      );
    }
  }

  @override
  Future<void> composeFile({
    required String inputPath,
    required String outputPath,
    required List<WatermarkLayer> layers,
    required WatermarkComposeOptions options,
  }) async {
    if (layers.isEmpty) {
      throw const WatermarkerException(
        'At least one watermark layer is required.',
      );
    }

    final layerDtos = layers.map(_LayerDto.fromLayer).toList(growable: false);
    final optionsDto = _ComposeOptionsDto.fromOptions(options);

    try {
      final parent = File(outputPath).parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }

      if (optionsDto.runInIsolate) {
        await Isolate.run(
          () => _composeFileSync(inputPath, outputPath, layerDtos, optionsDto),
        );
        return;
      }
      _composeFileSync(inputPath, outputPath, layerDtos, optionsDto);
    } on WatermarkerException {
      rethrow;
    } catch (error) {
      throw WatermarkerException(
        'Failed to compose watermarks to file on iOS.',
        cause: error,
      );
    }
  }
}

/// Renders [layers] onto a transparent RGBA `CGImageRef` of size
/// ([width], [height]) off the UI isolate and returns its `+1` retained pointer
/// address.
///
/// The caller owns the returned `CGImageRef` and must release it with
/// `CGImageRelease`.
@internal
Future<int> renderWatermarkOverlayCgImageAddress({
  required int width,
  required int height,
  required List<WatermarkLayer> layers,
  bool runInIsolate = true,
}) async {
  if (layers.isEmpty) {
    throw const WatermarkerException(
      'At least one watermark layer is required.',
    );
  }
  if (width <= 0 || height <= 0) {
    throw const WatermarkerException(
      'Overlay dimensions must be positive on iOS.',
    );
  }

  final layerDtos = layers.map(_LayerDto.fromLayer).toList(growable: false);

  try {
    if (runInIsolate) {
      return await Isolate.run(
        () => _renderOverlayCgImageAddressSync(width, height, layerDtos),
      );
    }
    return _renderOverlayCgImageAddressSync(width, height, layerDtos);
  } on WatermarkerException {
    rethrow;
  } catch (error) {
    throw WatermarkerException(
      'Failed to render watermark overlay on iOS.',
      cause: error,
    );
  }
}

int _renderOverlayCgImageAddressSync(
  int width,
  int height,
  List<_LayerDto> layers,
) {
  return objc.autoReleasePool<int>(() {
    var colorSpace = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
    if (colorSpace == ffi.nullptr) {
      colorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    }
    if (colorSpace == ffi.nullptr) {
      throw const WatermarkerException(
        'Failed to resolve RGB color space for overlay on iOS.',
      );
    }

    ffi.Pointer<CGContext> ctx = ffi.nullptr;
    final clearRectPtr = calloc<objc.CGRect>()
      ..ref.origin.x = 0.0
      ..ref.origin.y = 0.0
      ..ref.size.width = width.toDouble()
      ..ref.size.height = height.toDouble();

    try {
      ctx = CGBitmapContextCreate(
        ffi.nullptr,
        width,
        height,
        8,
        0,
        colorSpace,
        CGImageAlphaInfo.kCGImageAlphaPremultipliedLast.value,
      );
      if (ctx == ffi.nullptr) {
        throw const WatermarkerException(
          'Failed to create overlay bitmap graphics context on iOS.',
        );
      }

      CGContextClearRect(ctx, clearRectPtr.ref);

      final widthDouble = width.toDouble();
      final heightDouble = height.toDouble();
      CGContextTranslateCTM(ctx, 0.0, heightDouble);
      CGContextScaleCTM(ctx, 1.0, -1.0);

      UIGraphicsPushContext(ctx);
      try {
        _drawWatermarkLayers(
          ctx: ctx,
          layers: layers,
          imageWidth: widthDouble,
          imageHeight: heightDouble,
        );
      } finally {
        UIGraphicsPopContext();
      }

      final overlayCgImage = CGBitmapContextCreateImage(ctx);
      if (overlayCgImage == ffi.nullptr) {
        throw const WatermarkerException(
          'Failed to create overlay CGImage on iOS.',
        );
      }
      return overlayCgImage.address;
    } finally {
      calloc.free(clearRectPtr);
      if (ctx != ffi.nullptr) {
        CGContextRelease(ctx);
      }
      CGColorSpaceRelease(colorSpace);
    }
  });
}

final class _RgbaColorDto {
  const _RgbaColorDto(this.r, this.g, this.b, this.a);

  factory _RgbaColorDto.fromColor(Color color) {
    return _RgbaColorDto(color.r, color.g, color.b, color.a);
  }

  final double r;
  final double g;
  final double b;
  final double a;

  objc.ObjCObject toUIColorObj() =>
      UIColor.colorWithRed(r, green: g, blue: b, alpha: a);

  UIColor toUIColor() => UIColor.colorWithRed(r, green: g, blue: b, alpha: a);
}

final class _BackgroundDto {
  const _BackgroundDto({
    required this.color,
    required this.paddingHorizontal,
    required this.paddingVertical,
    required this.borderRadius,
  });

  factory _BackgroundDto.fromStyle(WatermarkBackgroundStyle style) {
    return _BackgroundDto(
      color: _RgbaColorDto.fromColor(style.color),
      paddingHorizontal: style.paddingHorizontal,
      paddingVertical: style.paddingVertical,
      borderRadius: style.borderRadius,
    );
  }

  final _RgbaColorDto color;
  final double paddingHorizontal;
  final double paddingVertical;
  final double borderRadius;
}

final class _ShadowDto {
  const _ShadowDto({
    required this.color,
    required this.offsetX,
    required this.offsetY,
    required this.blurRadius,
  });

  factory _ShadowDto.fromShadow(WatermarkShadow shadow) {
    return _ShadowDto(
      color: _RgbaColorDto.fromColor(shadow.color),
      offsetX: shadow.offsetX,
      offsetY: shadow.offsetY,
      blurRadius: shadow.blurRadius,
    );
  }

  final _RgbaColorDto color;
  final double offsetX;
  final double offsetY;
  final double blurRadius;
}

final class _StrokeDto {
  const _StrokeDto({required this.color, required this.width});

  factory _StrokeDto.fromStroke(WatermarkStroke stroke) {
    return _StrokeDto(
      color: _RgbaColorDto.fromColor(stroke.color),
      width: stroke.width,
    );
  }

  final _RgbaColorDto color;
  final double width;
}

final class _CustomPositionDto {
  const _CustomPositionDto({
    required this.x,
    required this.y,
    required this.unit,
    required this.anchorX,
    required this.anchorY,
  });

  factory _CustomPositionDto.fromCustomPosition(WatermarkCustomPosition pos) {
    return _CustomPositionDto(
      x: pos.x,
      y: pos.y,
      unit: pos.unit,
      anchorX: pos.anchorX,
      anchorY: pos.anchorY,
    );
  }

  final double x;
  final double y;
  final WatermarkCoordinateUnit unit;
  final double anchorX;
  final double anchorY;

  WatermarkCustomPosition toModel() {
    return switch (unit) {
      WatermarkCoordinateUnit.pixels => WatermarkCustomPosition.pixels(
        x: x,
        y: y,
      ),
      WatermarkCoordinateUnit.normalized => WatermarkCustomPosition.normalized(
        x: x,
        y: y,
        anchorX: anchorX,
        anchorY: anchorY,
      ),
    };
  }
}

final class _ComposeOptionsDto {
  const _ComposeOptionsDto({
    required this.outputFormat,
    required this.quality,
    required this.maxDimension,
    required this.exifPolicy,
    required this.runInIsolate,
  });

  factory _ComposeOptionsDto.fromOptions(WatermarkComposeOptions options) {
    return _ComposeOptionsDto(
      outputFormat: options.outputFormat,
      quality: options.quality,
      maxDimension: options.maxDimension,
      exifPolicy: options.exifPolicy,
      runInIsolate: options.runInIsolate,
    );
  }

  final WatermarkOutputFormat outputFormat;
  final int quality;
  final int? maxDimension;
  final ExifPolicy exifPolicy;
  final bool runInIsolate;
}

sealed class _LayerDto {
  const _LayerDto();

  factory _LayerDto.fromLayer(WatermarkLayer layer) {
    return switch (layer) {
      TextWatermarkLayer() => _TextLayerDto(
        text: layer.text,
        fontSize: layer.fontSize,
        fontSizeFraction: layer.fontSizeFraction,
        color: _RgbaColorDto.fromColor(layer.color),
        bold: layer.bold,
        textAlign: layer.textAlign,
        maxWidthFraction: layer.maxWidthFraction,
        position: layer.position,
        customPosition: layer.customPosition == null
            ? null
            : _CustomPositionDto.fromCustomPosition(layer.customPosition!),
        marginX: layer.marginX,
        marginY: layer.marginY,
        rotationDegrees: layer.rotationDegrees,
        background: layer.background == null
            ? null
            : _BackgroundDto.fromStyle(layer.background!),
        shadow: layer.shadow == null
            ? null
            : _ShadowDto.fromShadow(layer.shadow!),
        stroke: layer.stroke == null
            ? null
            : _StrokeDto.fromStroke(layer.stroke!),
      ),
      ImageWatermarkLayer() => _ImageLayerDto(
        watermarkBytes: layer.watermarkBytes,
        opacity: layer.opacity,
        widthFraction: layer.widthFraction,
        width: layer.width,
        height: layer.height,
        position: layer.position,
        customPosition: layer.customPosition == null
            ? null
            : _CustomPositionDto.fromCustomPosition(layer.customPosition!),
        marginX: layer.marginX,
        marginY: layer.marginY,
        rotationDegrees: layer.rotationDegrees,
        background: layer.background == null
            ? null
            : _BackgroundDto.fromStyle(layer.background!),
      ),
      TiledWatermarkLayer() =>
        layer.isText
            ? _TiledTextLayerDto(
                text: layer.text!,
                fontSize: layer.fontSize,
                fontSizeFraction: layer.fontSizeFraction,
                color: _RgbaColorDto.fromColor(layer.color),
                bold: layer.bold,
                angleDegrees: layer.angleDegrees,
                horizontalSpacing: layer.horizontalSpacing,
                verticalSpacing: layer.verticalSpacing,
                stagger: layer.stagger,
                shadow: layer.shadow == null
                    ? null
                    : _ShadowDto.fromShadow(layer.shadow!),
              )
            : _TiledImageLayerDto(
                watermarkBytes: layer.watermarkBytes!,
                opacity: layer.opacity,
                widthFraction: layer.widthFraction,
                width: layer.width,
                height: layer.height,
                angleDegrees: layer.angleDegrees,
                horizontalSpacing: layer.horizontalSpacing,
                verticalSpacing: layer.verticalSpacing,
                stagger: layer.stagger,
              ),
    };
  }
}

final class _TextLayerDto extends _LayerDto {
  const _TextLayerDto({
    required this.text,
    required this.fontSize,
    required this.fontSizeFraction,
    required this.color,
    required this.bold,
    required this.textAlign,
    required this.maxWidthFraction,
    required this.position,
    required this.customPosition,
    required this.marginX,
    required this.marginY,
    required this.rotationDegrees,
    required this.background,
    required this.shadow,
    required this.stroke,
  });

  final String text;
  final double fontSize;
  final double? fontSizeFraction;
  final _RgbaColorDto color;
  final bool bold;
  final WatermarkTextAlign textAlign;
  final double? maxWidthFraction;
  final WatermarkPosition position;
  final _CustomPositionDto? customPosition;
  final double marginX;
  final double marginY;
  final double rotationDegrees;
  final _BackgroundDto? background;
  final _ShadowDto? shadow;
  final _StrokeDto? stroke;
}

final class _ImageLayerDto extends _LayerDto {
  const _ImageLayerDto({
    required this.watermarkBytes,
    required this.opacity,
    required this.widthFraction,
    required this.width,
    required this.height,
    required this.position,
    required this.customPosition,
    required this.marginX,
    required this.marginY,
    required this.rotationDegrees,
    required this.background,
  });

  final Uint8List watermarkBytes;
  final double opacity;
  final double? widthFraction;
  final double? width;
  final double? height;
  final WatermarkPosition position;
  final _CustomPositionDto? customPosition;
  final double marginX;
  final double marginY;
  final double rotationDegrees;
  final _BackgroundDto? background;
}

final class _TiledTextLayerDto extends _LayerDto {
  const _TiledTextLayerDto({
    required this.text,
    required this.fontSize,
    required this.fontSizeFraction,
    required this.color,
    required this.bold,
    required this.angleDegrees,
    required this.horizontalSpacing,
    required this.verticalSpacing,
    required this.stagger,
    required this.shadow,
  });

  final String text;
  final double fontSize;
  final double? fontSizeFraction;
  final _RgbaColorDto color;
  final bool bold;
  final double angleDegrees;
  final double horizontalSpacing;
  final double verticalSpacing;
  final bool stagger;
  final _ShadowDto? shadow;
}

final class _TiledImageLayerDto extends _LayerDto {
  const _TiledImageLayerDto({
    required this.watermarkBytes,
    required this.opacity,
    required this.widthFraction,
    required this.width,
    required this.height,
    required this.angleDegrees,
    required this.horizontalSpacing,
    required this.verticalSpacing,
    required this.stagger,
  });

  final Uint8List watermarkBytes;
  final double opacity;
  final double? widthFraction;
  final double? width;
  final double? height;
  final double angleDegrees;
  final double horizontalSpacing;
  final double verticalSpacing;
  final bool stagger;
}

const double _unboundedTextExtent = 1000000.0;

Uint8List _composeBytesSync(
  Uint8List imageBytes,
  List<_LayerDto> layers,
  _ComposeOptionsDto options,
) {
  return objc.autoReleasePool<Uint8List>(() {
    final nsData = imageBytes.toNSData();
    final source = CGImageSourceCreateWithData(
      nsData.ref.pointer.cast(),
      ffi.nullptr,
    );
    if (source == ffi.nullptr) {
      throw const WatermarkerException('Failed to decode image bytes on iOS.');
    }

    try {
      return _processImageSource(
        source: source,
        layers: layers,
        options: options,
        outputPath: null,
      )!;
    } finally {
      CFRelease(source.cast());
    }
  });
}

void _composeFileSync(
  String inputPath,
  String outputPath,
  List<_LayerDto> layers,
  _ComposeOptionsDto options,
) {
  objc.autoReleasePool<void>(() {
    final nsUrl = objc.NSURL.fileURLWithPath(inputPath.toNSString());
    final source = CGImageSourceCreateWithURL(
      nsUrl.ref.pointer.cast(),
      ffi.nullptr,
    );
    if (source == ffi.nullptr) {
      throw WatermarkerException(
        'Failed to open input image file on iOS: $inputPath',
      );
    }

    try {
      _processImageSource(
        source: source,
        layers: layers,
        options: options,
        outputPath: outputPath,
      );
    } finally {
      CFRelease(source.cast());
    }
  });
}

Uint8List? _processImageSource({
  required ffi.Pointer<CGImageSource> source,
  required List<_LayerDto> layers,
  required _ComposeOptionsDto options,
  required String? outputPath,
}) {
  final sourcePropsPtr = CGImageSourceCopyPropertiesAtIndex(
    source,
    0,
    ffi.nullptr,
  );
  ffi.Pointer<CGImage> cgImage = ffi.nullptr;
  ffi.Pointer<CGColorSpace> createdColorSpace = ffi.nullptr;
  ffi.Pointer<CGContext> ctx = ffi.nullptr;
  ffi.Pointer<CGImage> outputCgImage = ffi.nullptr;

  try {
    final sourceProps = sourcePropsPtr == ffi.nullptr
        ? null
        : objc.NSDictionary.fromPointer(
            sourcePropsPtr.cast(),
            retain: true,
            release: true,
          );
    final exifOrientation = _extractExifOrientation(sourceProps);

    var useThumbnail = false;
    final maxDim = options.maxDimension;
    if (maxDim != null) {
      final sourceDims = _extractOrientedDimensions(
        sourceProps,
        exifOrientation,
      );
      if (sourceDims == null) {
        useThumbnail = true;
      } else {
        final longest = math.max(sourceDims.width, sourceDims.height);
        useThumbnail = longest > maxDim;
      }
    }

    UIImage baseImage;
    int targetWidth;
    int targetHeight;

    if (useThumbnail && maxDim != null) {
      final thumbOpts = objc.NSMutableDictionary();
      final thumbMap = thumbOpts.asDart();
      thumbMap[_nsString(kCGImageSourceCreateThumbnailFromImageAlways)] =
          objc.ObjCObject(kCFBooleanTrue.cast(), retain: true, release: true);
      thumbMap[_nsString(kCGImageSourceCreateThumbnailWithTransform)] =
          objc.ObjCObject(kCFBooleanTrue.cast(), retain: true, release: true);
      thumbMap[_nsString(kCGImageSourceThumbnailMaxPixelSize)] = maxDim
          .toNSNumber();

      cgImage = CGImageSourceCreateThumbnailAtIndex(
        source,
        0,
        thumbOpts.ref.pointer.cast(),
      );
      if (cgImage == ffi.nullptr) {
        throw const WatermarkerException(
          'Failed to decode downsampled image on iOS.',
        );
      }

      targetWidth = CGImageGetWidth(cgImage);
      targetHeight = CGImageGetHeight(cgImage);
      if (targetWidth <= 0 || targetHeight <= 0) {
        throw const WatermarkerException(
          'Decoded image has invalid dimensions on iOS.',
        );
      }

      baseImage = UIImage.imageWithCGImage(
        cgImage,
        scale: 1.0,
        orientation: UIImageOrientation.UIImageOrientationUp,
      );
    } else {
      cgImage = CGImageSourceCreateImageAtIndex(source, 0, ffi.nullptr);
      if (cgImage == ffi.nullptr) {
        throw const WatermarkerException('Failed to decode image on iOS.');
      }

      final rawWidth = CGImageGetWidth(cgImage);
      final rawHeight = CGImageGetHeight(cgImage);
      if (rawWidth <= 0 || rawHeight <= 0) {
        throw const WatermarkerException(
          'Decoded image has invalid dimensions on iOS.',
        );
      }

      final swapsAxes = _swapsWidthAndHeight(exifOrientation);
      targetWidth = swapsAxes ? rawHeight : rawWidth;
      targetHeight = swapsAxes ? rawWidth : rawHeight;

      baseImage = UIImage.imageWithCGImage(
        cgImage,
        scale: 1.0,
        orientation: _uiImageOrientationFromExif(exifOrientation),
      );
    }

    final bitmapInfo = switch (options.outputFormat) {
      WatermarkOutputFormat.jpeg =>
        CGImageAlphaInfo.kCGImageAlphaNoneSkipLast.value,
      WatermarkOutputFormat.png =>
        CGImageAlphaInfo.kCGImageAlphaPremultipliedLast.value,
    };

    final srcColorSpace = CGImageGetColorSpace(cgImage);
    ffi.Pointer<CGColorSpace> activeColorSpace = ffi.nullptr;
    if (srcColorSpace != ffi.nullptr &&
        CGColorSpaceGetModel(srcColorSpace) ==
            CGColorSpaceModel.kCGColorSpaceModelRGB) {
      activeColorSpace = srcColorSpace;
    } else {
      createdColorSpace = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
      if (createdColorSpace == ffi.nullptr) {
        createdColorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
      }
      activeColorSpace = createdColorSpace;
    }

    if (activeColorSpace == ffi.nullptr) {
      throw const WatermarkerException(
        'Failed to resolve RGB color space on iOS.',
      );
    }

    ctx = CGBitmapContextCreate(
      ffi.nullptr,
      targetWidth,
      targetHeight,
      8,
      0,
      activeColorSpace,
      bitmapInfo,
    );
    if (ctx == ffi.nullptr && createdColorSpace == ffi.nullptr) {
      // Source RGB ICC profile may not support 8-bit bitmap rendering; retry in sRGB.
      createdColorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
      if (createdColorSpace != ffi.nullptr) {
        ctx = CGBitmapContextCreate(
          ffi.nullptr,
          targetWidth,
          targetHeight,
          8,
          0,
          createdColorSpace,
          bitmapInfo,
        );
      }
    }
    if (ctx == ffi.nullptr) {
      throw const WatermarkerException(
        'Failed to create bitmap graphics context on iOS.',
      );
    }

    final widthDouble = targetWidth.toDouble();
    final heightDouble = targetHeight.toDouble();

    CGContextTranslateCTM(ctx, 0.0, heightDouble);
    CGContextScaleCTM(ctx, 1.0, -1.0);

    final baseRectPtr = calloc<objc.CGRect>()
      ..ref.origin.x = 0.0
      ..ref.origin.y = 0.0
      ..ref.size.width = widthDouble
      ..ref.size.height = heightDouble;

    UIGraphicsPushContext(ctx);
    try {
      baseImage.drawInRect(baseRectPtr.ref);
      _drawWatermarkLayers(
        ctx: ctx,
        layers: layers,
        imageWidth: widthDouble,
        imageHeight: heightDouble,
      );
    } finally {
      UIGraphicsPopContext();
      calloc.free(baseRectPtr);
    }

    outputCgImage = CGBitmapContextCreateImage(ctx);
    if (outputCgImage == ffi.nullptr) {
      throw const WatermarkerException(
        'Failed to extract rendered CGImage on iOS.',
      );
    }

    final destProps = _buildDestinationProperties(
      sourceProps: sourceProps,
      options: options,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );

    final uti = switch (options.outputFormat) {
      WatermarkOutputFormat.jpeg => 'public.jpeg'.toNSString(),
      WatermarkOutputFormat.png => 'public.png'.toNSString(),
    };

    if (outputPath == null) {
      final outData = objc.NSMutableData();
      final destination = CGImageDestinationCreateWithData(
        outData.ref.pointer.cast(),
        uti.ref.pointer.cast(),
        1,
        ffi.nullptr,
      );
      if (destination == ffi.nullptr) {
        throw const WatermarkerException(
          'Failed to create image destination for bytes on iOS.',
        );
      }
      try {
        CGImageDestinationAddImage(
          destination,
          outputCgImage,
          destProps?.ref.pointer.cast() ?? ffi.nullptr,
        );
        if (!CGImageDestinationFinalize(destination)) {
          throw const WatermarkerException(
            'Failed to finalize encoded image bytes on iOS.',
          );
        }
        return outData.toList();
      } finally {
        CFRelease(destination.cast());
      }
    } else {
      final outUrl = objc.NSURL.fileURLWithPath(outputPath.toNSString());
      final destination = CGImageDestinationCreateWithURL(
        outUrl.ref.pointer.cast(),
        uti.ref.pointer.cast(),
        1,
        ffi.nullptr,
      );
      if (destination == ffi.nullptr) {
        throw WatermarkerException(
          'Failed to create image destination for file on iOS: $outputPath',
        );
      }
      try {
        CGImageDestinationAddImage(
          destination,
          outputCgImage,
          destProps?.ref.pointer.cast() ?? ffi.nullptr,
        );
        if (!CGImageDestinationFinalize(destination)) {
          throw WatermarkerException(
            'Failed to finalize encoded image file on iOS: $outputPath',
          );
        }
        return null;
      } finally {
        CFRelease(destination.cast());
      }
    }
  } finally {
    if (outputCgImage != ffi.nullptr) {
      CGImageRelease(outputCgImage);
    }
    if (ctx != ffi.nullptr) {
      CGContextRelease(ctx);
    }
    if (createdColorSpace != ffi.nullptr) {
      CGColorSpaceRelease(createdColorSpace);
    }
    if (cgImage != ffi.nullptr) {
      CGImageRelease(cgImage);
    }
    if (sourcePropsPtr != ffi.nullptr) {
      CFRelease(sourcePropsPtr.cast());
    }
  }
}

void _drawWatermarkLayers({
  required ffi.Pointer<CGContext> ctx,
  required List<_LayerDto> layers,
  required double imageWidth,
  required double imageHeight,
}) {
  for (final layer in layers) {
    switch (layer) {
      case _TextLayerDto():
        _drawTextLayer(
          ctx: ctx,
          layer: layer,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
        );
      case _ImageLayerDto():
        _drawImageLayer(
          ctx: ctx,
          layer: layer,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
        );
      case _TiledTextLayerDto():
        _drawTiledTextLayer(
          ctx: ctx,
          layer: layer,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
        );
      case _TiledImageLayerDto():
        _drawTiledImageLayer(
          ctx: ctx,
          layer: layer,
          imageWidth: imageWidth,
          imageHeight: imageHeight,
        );
    }
  }
}

void _drawTextLayer({
  required ffi.Pointer<CGContext> ctx,
  required _TextLayerDto layer,
  required double imageWidth,
  required double imageHeight,
}) {
  final effectiveFontSize = resolveEffectiveFontSize(
    imageWidth: imageWidth,
    fontSize: layer.fontSize,
    fontSizeFraction: layer.fontSizeFraction,
  );
  final attributes = _buildTextAttributes(
    fontSize: effectiveFontSize,
    bold: layer.bold,
    color: layer.color,
    textAlign: layer.textAlign,
    shadow: layer.shadow,
    stroke: layer.stroke,
  );

  final nsText = layer.text.toNSString();
  final maxWidth = layer.maxWidthFraction != null
      ? math.max(1.0, imageWidth * layer.maxWidthFraction!)
      : _unboundedTextExtent;

  const drawingOptions =
      NSStringDrawingOptions.NSStringDrawingUsesLineFragmentOrigin |
      NSStringDrawingOptions.NSStringDrawingUsesFontLeading;

  final maxSizePtr = objc.CGSize.$allocate(
    calloc,
    width: maxWidth,
    height: _unboundedTextExtent,
  );
  final objc.CGRect measuredRect;
  try {
    measuredRect = nsText.boundingRectWithSize(
      maxSizePtr.ref,
      options: drawingOptions,
      attributes: attributes,
      context: null,
    );
  } finally {
    calloc.free(maxSizePtr);
  }

  final textWidth = math.max(1.0, measuredRect.size.width.ceilToDouble());
  final textHeight = math.max(1.0, measuredRect.size.height.ceilToDouble());

  final bg = layer.background;
  final padX = bg?.paddingHorizontal ?? 0.0;
  final padY = bg?.paddingVertical ?? 0.0;
  final boxWidth = textWidth + padX * 2.0;
  final boxHeight = textHeight + padY * 2.0;

  final origin = computeWatermarkOrigin(
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    textWidth: boxWidth,
    textHeight: boxHeight,
    position: layer.position,
    marginX: layer.marginX,
    marginY: layer.marginY,
    customPosition: layer.customPosition?.toModel(),
  );

  final boxRectPtr = calloc<objc.CGRect>()
    ..ref.origin.x = origin.x
    ..ref.origin.y = origin.y
    ..ref.size.width = boxWidth
    ..ref.size.height = boxHeight;
  final textRectPtr = calloc<objc.CGRect>()
    ..ref.origin.x = origin.x + padX
    ..ref.origin.y = origin.y + padY
    ..ref.size.width = textWidth
    ..ref.size.height = textHeight;

  try {
    _withOptionalRotation(
      ctx: ctx,
      rotationDegrees: layer.rotationDegrees,
      centerX: origin.x + boxWidth / 2.0,
      centerY: origin.y + boxHeight / 2.0,
      draw: () {
        if (bg != null) {
          _drawBackgroundPill(boxRectPtr.ref, bg);
        }
        nsText.drawWithRect(
          textRectPtr.ref,
          options: drawingOptions,
          attributes: attributes,
          context: null,
        );
      },
    );
  } finally {
    calloc.free(boxRectPtr);
    calloc.free(textRectPtr);
  }
}

void _drawImageLayer({
  required ffi.Pointer<CGContext> ctx,
  required _ImageLayerDto layer,
  required double imageWidth,
  required double imageHeight,
}) {
  final watermark = _decodeWatermarkUiImage(layer.watermarkBytes);
  final wmSize = watermark.size;
  final targetSize = computeWatermarkImageSize(
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    watermarkWidth: wmSize.width,
    watermarkHeight: wmSize.height,
    widthFraction: layer.widthFraction,
    width: layer.width,
    height: layer.height,
  );

  final bg = layer.background;
  final padX = bg?.paddingHorizontal ?? 0.0;
  final padY = bg?.paddingVertical ?? 0.0;
  final boxWidth = targetSize.width + padX * 2.0;
  final boxHeight = targetSize.height + padY * 2.0;

  final origin = computeWatermarkOrigin(
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    textWidth: boxWidth,
    textHeight: boxHeight,
    position: layer.position,
    marginX: layer.marginX,
    marginY: layer.marginY,
    customPosition: layer.customPosition?.toModel(),
  );

  final boxRectPtr = calloc<objc.CGRect>()
    ..ref.origin.x = origin.x
    ..ref.origin.y = origin.y
    ..ref.size.width = boxWidth
    ..ref.size.height = boxHeight;
  final wmRectPtr = calloc<objc.CGRect>()
    ..ref.origin.x = origin.x + padX
    ..ref.origin.y = origin.y + padY
    ..ref.size.width = targetSize.width
    ..ref.size.height = targetSize.height;

  try {
    _withOptionalRotation(
      ctx: ctx,
      rotationDegrees: layer.rotationDegrees,
      centerX: origin.x + boxWidth / 2.0,
      centerY: origin.y + boxHeight / 2.0,
      draw: () {
        if (bg != null) {
          _drawBackgroundPill(boxRectPtr.ref, bg);
        }
        watermark.drawInRect$1(
          wmRectPtr.ref,
          blendMode: CGBlendMode.kCGBlendModeNormal,
          alpha: layer.opacity,
        );
      },
    );
  } finally {
    calloc.free(boxRectPtr);
    calloc.free(wmRectPtr);
  }
}

void _drawTiledTextLayer({
  required ffi.Pointer<CGContext> ctx,
  required _TiledTextLayerDto layer,
  required double imageWidth,
  required double imageHeight,
}) {
  final effectiveFontSize = resolveEffectiveFontSize(
    imageWidth: imageWidth,
    fontSize: layer.fontSize,
    fontSizeFraction: layer.fontSizeFraction,
  );
  final attributes = _buildTextAttributes(
    fontSize: effectiveFontSize,
    bold: layer.bold,
    color: layer.color,
    textAlign: WatermarkTextAlign.center,
    shadow: layer.shadow,
    stroke: null,
  );

  final nsText = layer.text.toNSString();
  const drawingOptions =
      NSStringDrawingOptions.NSStringDrawingUsesLineFragmentOrigin |
      NSStringDrawingOptions.NSStringDrawingUsesFontLeading;

  final maxSizePtr = objc.CGSize.$allocate(
    calloc,
    width: _unboundedTextExtent,
    height: _unboundedTextExtent,
  );
  final objc.CGRect measuredRect;
  try {
    measuredRect = nsText.boundingRectWithSize(
      maxSizePtr.ref,
      options: drawingOptions,
      attributes: attributes,
      context: null,
    );
  } finally {
    calloc.free(maxSizePtr);
  }

  final tileWidth = math.max(1.0, measuredRect.size.width.ceilToDouble());
  final tileHeight = math.max(1.0, measuredRect.size.height.ceilToDouble());

  final origins = computeTiledGridOrigins(
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    tileWidth: tileWidth,
    tileHeight: tileHeight,
    horizontalSpacing: layer.horizontalSpacing,
    verticalSpacing: layer.verticalSpacing,
    stagger: layer.stagger,
  );

  final tileRectPtr = calloc<objc.CGRect>()
    ..ref.size.width = tileWidth
    ..ref.size.height = tileHeight;

  CGContextSaveGState(ctx);
  try {
    CGContextTranslateCTM(ctx, imageWidth / 2.0, imageHeight / 2.0);
    if (layer.angleDegrees != 0.0) {
      CGContextRotateCTM(ctx, layer.angleDegrees * math.pi / 180.0);
    }

    for (final point in origins) {
      tileRectPtr.ref.origin.x = point.x;
      tileRectPtr.ref.origin.y = point.y;
      nsText.drawWithRect(
        tileRectPtr.ref,
        options: drawingOptions,
        attributes: attributes,
        context: null,
      );
    }
  } finally {
    CGContextRestoreGState(ctx);
    calloc.free(tileRectPtr);
  }
}

void _drawTiledImageLayer({
  required ffi.Pointer<CGContext> ctx,
  required _TiledImageLayerDto layer,
  required double imageWidth,
  required double imageHeight,
}) {
  final watermark = _decodeWatermarkUiImage(layer.watermarkBytes);
  final wmSize = watermark.size;
  final targetSize = computeWatermarkImageSize(
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    watermarkWidth: wmSize.width,
    watermarkHeight: wmSize.height,
    widthFraction: layer.widthFraction,
    width: layer.width,
    height: layer.height,
  );

  final origins = computeTiledGridOrigins(
    imageWidth: imageWidth,
    imageHeight: imageHeight,
    tileWidth: targetSize.width,
    tileHeight: targetSize.height,
    horizontalSpacing: layer.horizontalSpacing,
    verticalSpacing: layer.verticalSpacing,
    stagger: layer.stagger,
  );

  final tileRectPtr = calloc<objc.CGRect>()
    ..ref.size.width = targetSize.width
    ..ref.size.height = targetSize.height;

  CGContextSaveGState(ctx);
  try {
    CGContextTranslateCTM(ctx, imageWidth / 2.0, imageHeight / 2.0);
    if (layer.angleDegrees != 0.0) {
      CGContextRotateCTM(ctx, layer.angleDegrees * math.pi / 180.0);
    }

    for (final point in origins) {
      tileRectPtr.ref.origin.x = point.x;
      tileRectPtr.ref.origin.y = point.y;
      watermark.drawInRect$1(
        tileRectPtr.ref,
        blendMode: CGBlendMode.kCGBlendModeNormal,
        alpha: layer.opacity,
      );
    }
  } finally {
    CGContextRestoreGState(ctx);
    calloc.free(tileRectPtr);
  }
}

objc.NSDictionary _buildTextAttributes({
  required double fontSize,
  required bool bold,
  required _RgbaColorDto color,
  required WatermarkTextAlign textAlign,
  required _ShadowDto? shadow,
  required _StrokeDto? stroke,
}) {
  final font = bold
      ? UIFont.boldSystemFontOfSize(fontSize)
      : UIFont.systemFontOfSize(fontSize);

  final paragraphStyle = NSMutableParagraphStyle.alloc().init();
  paragraphStyle.alignment$1 = switch (textAlign) {
    WatermarkTextAlign.left => NSTextAlignment.NSTextAlignmentLeft,
    WatermarkTextAlign.center => NSTextAlignment.NSTextAlignmentCenter,
    WatermarkTextAlign.right => NSTextAlignment.NSTextAlignmentRight,
  };
  paragraphStyle.lineBreakMode$1 = NSLineBreakMode.NSLineBreakByWordWrapping;

  final attrs = objc.NSMutableDictionary();
  final attrMap = attrs.asDart();
  attrMap[NSFontAttributeName] = font;
  attrMap[NSForegroundColorAttributeName] = color.toUIColorObj();
  attrMap[NSParagraphStyleAttributeName] = paragraphStyle;

  if (shadow != null) {
    final nsShadow = NSShadow.alloc().init();
    final offsetPtr = objc.CGSize.$allocate(
      calloc,
      width: shadow.offsetX,
      height: shadow.offsetY,
    );
    try {
      nsShadow.shadowOffset = offsetPtr.ref;
    } finally {
      calloc.free(offsetPtr);
    }
    nsShadow.shadowBlurRadius = shadow.blurRadius;
    nsShadow.shadowColor = shadow.color.toUIColorObj();
    attrMap[NSShadowAttributeName] = nsShadow;
  }

  if (stroke != null) {
    attrMap[NSStrokeColorAttributeName] = stroke.color.toUIColorObj();
    attrMap[NSStrokeWidthAttributeName] = (-stroke.width).toNSNumber();
  }

  return attrs;
}

void _drawBackgroundPill(objc.CGRect rect, _BackgroundDto bg) {
  bg.color.toUIColor().setFill();
  final pillPath = UIBezierPath.bezierPathWithRoundedRect(
    rect,
    cornerRadius: bg.borderRadius,
  );
  pillPath.fill();
}

void _withOptionalRotation({
  required ffi.Pointer<CGContext> ctx,
  required double rotationDegrees,
  required double centerX,
  required double centerY,
  required void Function() draw,
}) {
  if (rotationDegrees == 0.0) {
    draw();
    return;
  }

  CGContextSaveGState(ctx);
  try {
    CGContextTranslateCTM(ctx, centerX, centerY);
    CGContextRotateCTM(ctx, rotationDegrees * math.pi / 180.0);
    CGContextTranslateCTM(ctx, -centerX, -centerY);
    draw();
  } finally {
    CGContextRestoreGState(ctx);
  }
}

UIImage _decodeWatermarkUiImage(Uint8List watermarkBytes) {
  final watermark = UIImage.imageWithData(watermarkBytes.toNSData());
  if (watermark == null) {
    throw const WatermarkerException(
      'Failed to decode watermark image bytes on iOS.',
    );
  }
  final size = watermark.size;
  if (!size.width.isFinite ||
      !size.height.isFinite ||
      size.width <= 0 ||
      size.height <= 0) {
    throw const WatermarkerException(
      'Decoded watermark image has invalid dimensions on iOS.',
    );
  }
  return watermark;
}

objc.NSMutableDictionary? _buildDestinationProperties({
  required objc.NSDictionary? sourceProps,
  required _ComposeOptionsDto options,
  required int targetWidth,
  required int targetHeight,
}) {
  if (options.exifPolicy == ExifPolicy.preserve && sourceProps != null) {
    final destProps = objc.NSMutableDictionary.dictionaryWithDictionary(
      sourceProps,
    );
    final destMap = destProps.asDart();
    destMap[_nsString(kCGImagePropertyOrientation)] = 1.toNSNumber();
    destMap[_nsString(kCGImagePropertyPixelWidth)] = targetWidth.toNSNumber();
    destMap[_nsString(kCGImagePropertyPixelHeight)] = targetHeight.toNSNumber();

    final tiffKey = _nsString(kCGImagePropertyTIFFDictionary);
    final existingTiff = destMap[tiffKey];
    if (existingTiff != null && objc.NSDictionary.isA(existingTiff)) {
      final tiffMutable = objc.NSMutableDictionary.dictionaryWithDictionary(
        objc.NSDictionary.as(existingTiff),
      );
      tiffMutable.asDart()[_nsString(kCGImagePropertyTIFFOrientation)] = 1
          .toNSNumber();
      destMap[tiffKey] = tiffMutable;
    }

    if (options.outputFormat == WatermarkOutputFormat.jpeg) {
      destMap[_nsString(kCGImageDestinationLossyCompressionQuality)] =
          (options.quality / 100.0).toNSNumber();
    }
    return destProps;
  }

  if (options.outputFormat == WatermarkOutputFormat.jpeg) {
    final destProps = objc.NSMutableDictionary();
    destProps.asDart()[_nsString(kCGImageDestinationLossyCompressionQuality)] =
        (options.quality / 100.0).toNSNumber();
    return destProps;
  }

  return null;
}

int _extractExifOrientation(objc.NSDictionary? sourceProps) {
  if (sourceProps == null) {
    return 1;
  }
  final propMap = sourceProps.asDart();
  final orientationVal = propMap[_nsString(kCGImagePropertyOrientation)];
  if (orientationVal != null && objc.NSNumber.isA(orientationVal)) {
    return objc.NSNumber.as(orientationVal).longLongValue;
  }

  final tiffVal = propMap[_nsString(kCGImagePropertyTIFFDictionary)];
  if (tiffVal != null && objc.NSDictionary.isA(tiffVal)) {
    final tiffOrientation = objc.NSDictionary.as(
      tiffVal,
    ).asDart()[_nsString(kCGImagePropertyTIFFOrientation)];
    if (tiffOrientation != null && objc.NSNumber.isA(tiffOrientation)) {
      return objc.NSNumber.as(tiffOrientation).longLongValue;
    }
  }
  return 1;
}

({int width, int height})? _extractOrientedDimensions(
  objc.NSDictionary? sourceProps,
  int exifOrientation,
) {
  if (sourceProps == null) {
    return null;
  }
  final propMap = sourceProps.asDart();
  final widthVal = propMap[_nsString(kCGImagePropertyPixelWidth)];
  final heightVal = propMap[_nsString(kCGImagePropertyPixelHeight)];
  if (widthVal == null ||
      heightVal == null ||
      !objc.NSNumber.isA(widthVal) ||
      !objc.NSNumber.isA(heightVal)) {
    return null;
  }

  final rawWidth = objc.NSNumber.as(widthVal).longLongValue;
  final rawHeight = objc.NSNumber.as(heightVal).longLongValue;
  if (rawWidth <= 0 || rawHeight <= 0) {
    return null;
  }

  if (_swapsWidthAndHeight(exifOrientation)) {
    return (width: rawHeight, height: rawWidth);
  }
  return (width: rawWidth, height: rawHeight);
}

bool _swapsWidthAndHeight(int exifOrientation) =>
    exifOrientation >= 5 && exifOrientation <= 8;

UIImageOrientation _uiImageOrientationFromExif(int exifOrientation) {
  return switch (exifOrientation) {
    2 => UIImageOrientation.UIImageOrientationUpMirrored,
    3 => UIImageOrientation.UIImageOrientationDown,
    4 => UIImageOrientation.UIImageOrientationDownMirrored,
    5 => UIImageOrientation.UIImageOrientationLeftMirrored,
    6 => UIImageOrientation.UIImageOrientationRight,
    7 => UIImageOrientation.UIImageOrientationRightMirrored,
    8 => UIImageOrientation.UIImageOrientationLeft,
    _ => UIImageOrientation.UIImageOrientationUp,
  };
}

objc.NSString _nsString(ffi.Pointer<objc.CFString> cfString) =>
    objc.NSString.fromPointer(cfString.cast(), retain: true, release: true);
