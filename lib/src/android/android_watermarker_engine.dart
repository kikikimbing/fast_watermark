import 'dart:io' as io;
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:jni/jni.dart';

import '../models/watermark_compose.dart';
import '../models/watermark_options.dart';
import '../watermark_layout.dart';
import '../watermarker_engine.dart';
import '../watermarker_exception.dart';
import 'android_bindings.g.dart';

/// Standard EXIF/GPS/camera attribute tags copied when [ExifPolicy.preserve]
/// is active for JPEG output. Orientation and output image dimensions are
/// updated separately after rotation/downsampling is baked into pixels.
const List<String> _preservedExifTags = <String>[
  'Artist',
  'Copyright',
  'DateTime',
  'DateTimeDigitized',
  'DateTimeOriginal',
  'ImageDescription',
  'Make',
  'Model',
  'OffsetTime',
  'OffsetTimeDigitized',
  'OffsetTimeOriginal',
  'Software',
  'SubSecTime',
  'SubSecTimeDigitized',
  'SubSecTimeOriginal',
  'UserComment',
  'ApertureValue',
  'BrightnessValue',
  'ColorSpace',
  'Contrast',
  'CustomRendered',
  'DigitalZoomRatio',
  'ExposureBiasValue',
  'ExposureIndex',
  'ExposureMode',
  'ExposureProgram',
  'ExposureTime',
  'FNumber',
  'Flash',
  'FocalLength',
  'FocalLengthIn35mmFilm',
  'GainControl',
  'ISOSpeedRatings',
  'LightSource',
  'MaxApertureValue',
  'MeteringMode',
  'PhotographicSensitivity',
  'Saturation',
  'SceneCaptureType',
  'Sharpness',
  'ShutterSpeedValue',
  'SubjectDistance',
  'SubjectDistanceRange',
  'WhiteBalance',
  'GPSAltitude',
  'GPSAltitudeRef',
  'GPSAreaInformation',
  'GPSDateStamp',
  'GPSDestBearing',
  'GPSDestBearingRef',
  'GPSDestDistance',
  'GPSDestDistanceRef',
  'GPSDestLatitude',
  'GPSDestLatitudeRef',
  'GPSDestLongitude',
  'GPSDestLongitudeRef',
  'GPSDifferential',
  'GPSDOP',
  'GPSImgDirection',
  'GPSImgDirectionRef',
  'GPSLatitude',
  'GPSLatitudeRef',
  'GPSLongitude',
  'GPSLongitudeRef',
  'GPSMapDatum',
  'GPSMeasureMode',
  'GPSProcessingMethod',
  'GPSSatellites',
  'GPSSpeed',
  'GPSSpeedRef',
  'GPSStatus',
  'GPSTimeStamp',
  'GPSTrack',
  'GPSTrackRef',
  'GPSVersionID',
  'XResolution',
  'YResolution',
  'ResolutionUnit',
];

/// Android JNI direct native interop implementation of [WatermarkerEngine].
class AndroidWatermarkerEngine implements WatermarkerEngine {
  @override
  Future<Uint8List> addTextWatermark({
    required Uint8List imageBytes,
    required String text,
    required TextWatermarkOptions options,
  }) async {
    try {
      return await compose(
        imageBytes: imageBytes,
        layers: <WatermarkLayer>[options.toLayer(text)],
        options: options.toComposeOptions(),
      );
    } on WatermarkerException {
      rethrow;
    } catch (error) {
      throw WatermarkerException(
        'Failed to apply text watermark on Android.',
        cause: error,
      );
    }
  }

  @override
  Future<Uint8List> addImageWatermark({
    required Uint8List imageBytes,
    required Uint8List watermarkBytes,
    required ImageWatermarkOptions options,
  }) async {
    try {
      return await compose(
        imageBytes: imageBytes,
        layers: <WatermarkLayer>[options.toLayer(watermarkBytes)],
        options: options.toComposeOptions(),
      );
    } on WatermarkerException {
      rethrow;
    } catch (error) {
      throw WatermarkerException(
        'Failed to apply image watermark on Android.',
        cause: error,
      );
    }
  }

  @override
  Future<Uint8List> compose({
    required Uint8List imageBytes,
    required List<WatermarkLayer> layers,
    required WatermarkComposeOptions options,
  }) async {
    final sendableOptions = _SendableComposeOptions.fromOptions(options);
    final sendableLayers = _toSendableLayers(layers);

    try {
      if (options.runInIsolate) {
        return await Isolate.run(
          () => _composeBytesSync(imageBytes, sendableLayers, sendableOptions),
        );
      }
      return _composeBytesSync(imageBytes, sendableLayers, sendableOptions);
    } on WatermarkerException {
      rethrow;
    } catch (error) {
      throw WatermarkerException(
        'Failed to compose watermark on Android.',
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
    final sendableOptions = _SendableComposeOptions.fromOptions(options);
    final sendableLayers = _toSendableLayers(layers);

    try {
      if (options.runInIsolate) {
        await Isolate.run(
          () => _composeFileSync(
            inputPath,
            outputPath,
            sendableLayers,
            sendableOptions,
          ),
        );
        return;
      }
      _composeFileSync(inputPath, outputPath, sendableLayers, sendableOptions);
    } on WatermarkerException {
      rethrow;
    } catch (error) {
      throw WatermarkerException(
        'Failed to compose watermark file on Android.',
        cause: error,
      );
    }
  }
}

/// Isolate-sendable snapshot of [WatermarkLayer] entries for Android native
/// bitmap rendering.
final class SendableWatermarkLayers {
  const SendableWatermarkLayers._(this._layers);

  /// Converts [layers] (which may reference non-sendable `dart:ui` colors) into
  /// an isolate-safe snapshot.
  factory SendableWatermarkLayers.fromLayers(List<WatermarkLayer> layers) =>
      SendableWatermarkLayers._(_toSendableLayers(layers));

  final List<_SendableLayer> _layers;
}

/// Renders [layers] onto a transparent `ARGB_8888` [Bitmap] of size
/// ([width], [height]), registering JNI allocations with [arena].
///
/// The returned [Bitmap] is also registered with [arena] for JNI reference
/// cleanup, while pixel ownership/recycling remains with the caller.
Bitmap renderWatermarkOverlayBitmap({
  required int width,
  required int height,
  required List<WatermarkLayer> layers,
  required Arena arena,
}) {
  return renderSendableWatermarkOverlayBitmap(
    width: width,
    height: height,
    layers: SendableWatermarkLayers.fromLayers(layers),
    arena: arena,
  );
}

/// Renders pre-converted isolate-sendable [layers] onto a transparent
/// `ARGB_8888` [Bitmap] of size ([width], [height]), registering JNI
/// allocations with [arena].
Bitmap renderSendableWatermarkOverlayBitmap({
  required int width,
  required int height,
  required SendableWatermarkLayers layers,
  required Arena arena,
}) {
  if (width <= 0 || height <= 0) {
    throw const WatermarkerException(
      'Overlay bitmap dimensions must be positive on Android.',
    );
  }
  final argb8888 = Bitmap$Config.ARGB_8888..releasedBy(arena);
  final overlayBitmap = Bitmap.createBitmap$10(width, height, argb8888);
  if (overlayBitmap == null) {
    throw const WatermarkerException(
      'Failed to allocate watermark overlay bitmap on Android.',
    );
  }
  overlayBitmap.releasedBy(arena);
  try {
    overlayBitmap.eraseColor(0);
    _composeLayersOntoBitmap(overlayBitmap, layers._layers, arena);
    return overlayBitmap;
  } catch (error) {
    if (!overlayBitmap.isReleased) {
      overlayBitmap.recycle();
    }
    if (error is WatermarkerException) {
      rethrow;
    }
    throw WatermarkerException(
      'Failed to render watermark overlay bitmap on Android.',
      cause: error,
    );
  }
}

List<_SendableLayer> _toSendableLayers(List<WatermarkLayer> layers) {
  return List<_SendableLayer>.unmodifiable(
    layers.map(
      (layer) => switch (layer) {
        TextWatermarkLayer() => _SendableTextLayer.fromLayer(layer),
        ImageWatermarkLayer() => _SendableImageLayer.fromLayer(layer),
        TiledWatermarkLayer() => _SendableTiledLayer.fromLayer(layer),
      },
    ),
  );
}

final class _SendableComposeOptions {
  const _SendableComposeOptions({
    required this.outputFormat,
    required this.quality,
    required this.maxDimension,
    required this.exifPolicy,
  });

  factory _SendableComposeOptions.fromOptions(WatermarkComposeOptions options) {
    return _SendableComposeOptions(
      outputFormat: options.outputFormat,
      quality: options.quality,
      maxDimension: options.maxDimension,
      exifPolicy: options.exifPolicy,
    );
  }

  final WatermarkOutputFormat outputFormat;
  final int quality;
  final int? maxDimension;
  final ExifPolicy exifPolicy;
}

final class _SendableBackgroundStyle {
  const _SendableBackgroundStyle({
    required this.colorArgb,
    required this.paddingHorizontal,
    required this.paddingVertical,
    required this.borderRadius,
  });

  static _SendableBackgroundStyle? fromNullable(
    WatermarkBackgroundStyle? style,
  ) {
    if (style == null) return null;
    return _SendableBackgroundStyle(
      colorArgb: style.color.toARGB32(),
      paddingHorizontal: style.paddingHorizontal,
      paddingVertical: style.paddingVertical,
      borderRadius: style.borderRadius,
    );
  }

  final int colorArgb;
  final double paddingHorizontal;
  final double paddingVertical;
  final double borderRadius;
}

final class _SendableShadow {
  const _SendableShadow({
    required this.colorArgb,
    required this.offsetX,
    required this.offsetY,
    required this.blurRadius,
  });

  static _SendableShadow? fromNullable(WatermarkShadow? shadow) {
    if (shadow == null) return null;
    return _SendableShadow(
      colorArgb: shadow.color.toARGB32(),
      offsetX: shadow.offsetX,
      offsetY: shadow.offsetY,
      blurRadius: shadow.blurRadius,
    );
  }

  final int colorArgb;
  final double offsetX;
  final double offsetY;
  final double blurRadius;
}

final class _SendableStroke {
  const _SendableStroke({required this.colorArgb, required this.width});

  static _SendableStroke? fromNullable(WatermarkStroke? stroke) {
    if (stroke == null) return null;
    return _SendableStroke(
      colorArgb: stroke.color.toARGB32(),
      width: stroke.width,
    );
  }

  final int colorArgb;
  final double width;
}

sealed class _SendableLayer {
  const _SendableLayer();
}

final class _SendableTextLayer extends _SendableLayer {
  const _SendableTextLayer({
    required this.text,
    required this.fontSize,
    required this.fontSizeFraction,
    required this.colorArgb,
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

  factory _SendableTextLayer.fromLayer(TextWatermarkLayer layer) {
    return _SendableTextLayer(
      text: layer.text,
      fontSize: layer.fontSize,
      fontSizeFraction: layer.fontSizeFraction,
      colorArgb: layer.color.toARGB32(),
      bold: layer.bold,
      textAlign: layer.textAlign,
      maxWidthFraction: layer.maxWidthFraction,
      position: layer.position,
      customPosition: layer.customPosition,
      marginX: layer.marginX,
      marginY: layer.marginY,
      rotationDegrees: layer.rotationDegrees,
      background: _SendableBackgroundStyle.fromNullable(layer.background),
      shadow: _SendableShadow.fromNullable(layer.shadow),
      stroke: _SendableStroke.fromNullable(layer.stroke),
    );
  }

  final String text;
  final double fontSize;
  final double? fontSizeFraction;
  final int colorArgb;
  final bool bold;
  final WatermarkTextAlign textAlign;
  final double? maxWidthFraction;
  final WatermarkPosition position;
  final WatermarkCustomPosition? customPosition;
  final double marginX;
  final double marginY;
  final double rotationDegrees;
  final _SendableBackgroundStyle? background;
  final _SendableShadow? shadow;
  final _SendableStroke? stroke;
}

final class _SendableImageLayer extends _SendableLayer {
  const _SendableImageLayer({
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

  factory _SendableImageLayer.fromLayer(ImageWatermarkLayer layer) {
    return _SendableImageLayer(
      watermarkBytes: layer.watermarkBytes,
      opacity: layer.opacity,
      widthFraction: layer.widthFraction,
      width: layer.width,
      height: layer.height,
      position: layer.position,
      customPosition: layer.customPosition,
      marginX: layer.marginX,
      marginY: layer.marginY,
      rotationDegrees: layer.rotationDegrees,
      background: _SendableBackgroundStyle.fromNullable(layer.background),
    );
  }

  final Uint8List watermarkBytes;
  final double opacity;
  final double? widthFraction;
  final double? width;
  final double? height;
  final WatermarkPosition position;
  final WatermarkCustomPosition? customPosition;
  final double marginX;
  final double marginY;
  final double rotationDegrees;
  final _SendableBackgroundStyle? background;
}

final class _SendableTiledLayer extends _SendableLayer {
  const _SendableTiledLayer({
    required this.text,
    required this.fontSize,
    required this.fontSizeFraction,
    required this.colorArgb,
    required this.bold,
    required this.shadow,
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

  factory _SendableTiledLayer.fromLayer(TiledWatermarkLayer layer) {
    return _SendableTiledLayer(
      text: layer.text,
      fontSize: layer.fontSize,
      fontSizeFraction: layer.fontSizeFraction,
      colorArgb: layer.color.toARGB32(),
      bold: layer.bold,
      shadow: _SendableShadow.fromNullable(layer.shadow),
      watermarkBytes: layer.watermarkBytes,
      opacity: layer.opacity,
      widthFraction: layer.widthFraction,
      width: layer.width,
      height: layer.height,
      angleDegrees: layer.angleDegrees,
      horizontalSpacing: layer.horizontalSpacing,
      verticalSpacing: layer.verticalSpacing,
      stagger: layer.stagger,
    );
  }

  final String? text;
  final double fontSize;
  final double? fontSizeFraction;
  final int colorArgb;
  final bool bold;
  final _SendableShadow? shadow;
  final Uint8List? watermarkBytes;
  final double opacity;
  final double? widthFraction;
  final double? width;
  final double? height;
  final double angleDegrees;
  final double horizontalSpacing;
  final double verticalSpacing;
  final bool stagger;
}

final class _SourceExifData {
  const _SourceExifData({
    required this.orientation,
    required this.attributes,
    required this.hasExifHeader,
    required this.hasPixelXDimension,
    required this.hasPixelYDimension,
  });

  final int orientation;
  final Map<String, String> attributes;
  final bool hasExifHeader;
  final bool hasPixelXDimension;
  final bool hasPixelYDimension;
}

Uint8List _composeBytesSync(
  Uint8List imageBytes,
  List<_SendableLayer> layers,
  _SendableComposeOptions options,
) {
  return using<Uint8List>((arena) {
    final jInputBytes = _toJByteArray(imageBytes, arena);
    final preserveExif =
        options.exifPolicy == ExifPolicy.preserve &&
        options.outputFormat == WatermarkOutputFormat.jpeg;
    final sourceExif = _readExifFromBytes(
      jInputBytes,
      collectTags: preserveExif,
    );

    final mutableBitmap = _decodeDownsampledOrientedMutableBitmap(
      decodeWithOptions: (decodeOptions) => BitmapFactory.decodeByteArray$1(
        jInputBytes,
        0,
        imageBytes.length,
        decodeOptions,
      ),
      orientation: sourceExif.orientation,
      maxDimension: options.maxDimension,
      arena: arena,
    );

    try {
      _composeLayersOntoBitmap(mutableBitmap, layers, arena);

      final finalWidth = mutableBitmap.width;
      final finalHeight = mutableBitmap.height;

      if (preserveExif && sourceExif.hasExifHeader) {
        return _encodeBitmapWithExifBytes(
          bitmap: mutableBitmap,
          quality: options.quality,
          sourceExif: sourceExif,
          finalWidth: finalWidth,
          finalHeight: finalHeight,
          arena: arena,
        );
      }

      return _encodeBitmapToBytes(
        mutableBitmap,
        options.outputFormat,
        options.quality,
        arena,
      );
    } finally {
      if (!mutableBitmap.isReleased) {
        mutableBitmap.recycle();
      }
    }
  });
}

void _composeFileSync(
  String inputPath,
  String outputPath,
  List<_SendableLayer> layers,
  _SendableComposeOptions options,
) {
  using<void>((arena) {
    final jInputPath = inputPath.toJString()..releasedBy(arena);
    final preserveExif =
        options.exifPolicy == ExifPolicy.preserve &&
        options.outputFormat == WatermarkOutputFormat.jpeg;
    final sourceExif = _readExifFromFile(jInputPath, collectTags: preserveExif);

    final mutableBitmap = _decodeDownsampledOrientedMutableBitmap(
      decodeWithOptions: (decodeOptions) =>
          BitmapFactory.decodeFile$1(jInputPath, decodeOptions),
      orientation: sourceExif.orientation,
      maxDimension: options.maxDimension,
      arena: arena,
    );

    try {
      _composeLayersOntoBitmap(mutableBitmap, layers, arena);

      final finalWidth = mutableBitmap.width;
      final finalHeight = mutableBitmap.height;

      io.File(outputPath).parent.createSync(recursive: true);
      _encodeBitmapToFile(
        mutableBitmap,
        outputPath,
        options.outputFormat,
        options.quality,
        arena,
      );

      if (preserveExif && sourceExif.hasExifHeader) {
        _writeExifToFile(
          outputPath: outputPath,
          sourceExif: sourceExif,
          finalWidth: finalWidth,
          finalHeight: finalHeight,
          arena: arena,
        );
      }
    } finally {
      if (!mutableBitmap.isReleased) {
        mutableBitmap.recycle();
      }
    }
  });
}

JByteArray _toJByteArray(Uint8List bytes, Arena arena) {
  return JByteArray.of(
    Int8List.view(bytes.buffer, bytes.offsetInBytes, bytes.lengthInBytes),
  )..releasedBy(arena);
}

_SourceExifData _readExifFromBytes(
  JByteArray jInputBytes, {
  required bool collectTags,
}) {
  try {
    return using<_SourceExifData>((arena) {
      final inputStream = ByteArrayInputStream(jInputBytes)..releasedBy(arena);
      final exif = ExifInterface.new$2(inputStream)..releasedBy(arena);
      return _extractSourceExifData(
        exif,
        collectTags: collectTags,
        arena: arena,
      );
    });
  } catch (_) {
    return const _SourceExifData(
      orientation: ExifInterface.ORIENTATION_NORMAL,
      attributes: <String, String>{},
      hasExifHeader: false,
      hasPixelXDimension: false,
      hasPixelYDimension: false,
    );
  }
}

_SourceExifData _readExifFromFile(
  JString jInputPath, {
  required bool collectTags,
}) {
  try {
    return using<_SourceExifData>((arena) {
      final exif = ExifInterface.new$4(jInputPath)..releasedBy(arena);
      return _extractSourceExifData(
        exif,
        collectTags: collectTags,
        arena: arena,
      );
    });
  } catch (_) {
    return const _SourceExifData(
      orientation: ExifInterface.ORIENTATION_NORMAL,
      attributes: <String, String>{},
      hasExifHeader: false,
      hasPixelXDimension: false,
      hasPixelYDimension: false,
    );
  }
}

_SourceExifData _extractSourceExifData(
  ExifInterface exif, {
  required bool collectTags,
  required Arena arena,
}) {
  final tagOrientation = ExifInterface.TAG_ORIENTATION;
  var orientation = ExifInterface.ORIENTATION_NORMAL;
  var hasOrientationAttr = false;
  if (tagOrientation != null) {
    tagOrientation.releasedBy(arena);
    orientation = exif.getAttributeInt(
      tagOrientation,
      ExifInterface.ORIENTATION_NORMAL,
    );
    hasOrientationAttr = exif.hasAttribute(tagOrientation);
  }

  if (!collectTags) {
    return _SourceExifData(
      orientation: orientation,
      attributes: const <String, String>{},
      hasExifHeader: hasOrientationAttr,
      hasPixelXDimension: false,
      hasPixelYDimension: false,
    );
  }

  final attributes = <String, String>{};
  for (final tag in _preservedExifTags) {
    using<void>((tagArena) {
      final jTag = tag.toJString()..releasedBy(tagArena);
      final jValue = exif.getAttribute(jTag);
      if (jValue != null) {
        jValue.releasedBy(tagArena);
        attributes[tag] = jValue.toDartString();
      }
    });
  }

  var hasPixelX = false;
  var hasPixelY = false;
  using<void>((tagArena) {
    final jPixelX = 'PixelXDimension'.toJString()..releasedBy(tagArena);
    hasPixelX = exif.hasAttribute(jPixelX);
    final jPixelY = 'PixelYDimension'.toJString()..releasedBy(tagArena);
    hasPixelY = exif.hasAttribute(jPixelY);
  });

  return _SourceExifData(
    orientation: orientation,
    attributes: attributes,
    hasExifHeader:
        hasOrientationAttr || attributes.isNotEmpty || hasPixelX || hasPixelY,
    hasPixelXDimension: hasPixelX,
    hasPixelYDimension: hasPixelY,
  );
}

bool _isOrientationSwapped(int orientation) {
  return orientation == ExifInterface.ORIENTATION_TRANSPOSE ||
      orientation == ExifInterface.ORIENTATION_ROTATE_90 ||
      orientation == ExifInterface.ORIENTATION_TRANSVERSE ||
      orientation == ExifInterface.ORIENTATION_ROTATE_270;
}

Bitmap _decodeDownsampledOrientedMutableBitmap({
  required Bitmap? Function(BitmapFactory$Options options) decodeWithOptions,
  required int orientation,
  required int? maxDimension,
  required Arena arena,
}) {
  final boundsOptions = BitmapFactory$Options()..releasedBy(arena);
  boundsOptions.inJustDecodeBounds = true;
  decodeWithOptions(boundsOptions)?.release();

  final rawWidth = boundsOptions.outWidth;
  final rawHeight = boundsOptions.outHeight;
  if (rawWidth <= 0 || rawHeight <= 0) {
    throw const WatermarkerException(
      'Failed to decode image bounds on Android.',
    );
  }

  final isSwapped = _isOrientationSwapped(orientation);
  final orientedSourceWidth = isSwapped ? rawHeight : rawWidth;
  final orientedSourceHeight = isSwapped ? rawWidth : rawHeight;

  var targetWidth = orientedSourceWidth;
  var targetHeight = orientedSourceHeight;
  var sampleSize = 1;

  if (maxDimension != null) {
    final downsampled = computeDownsampledDimensions(
      sourceWidth: orientedSourceWidth,
      sourceHeight: orientedSourceHeight,
      maxDimension: maxDimension,
    );
    targetWidth = downsampled.width;
    targetHeight = downsampled.height;
    sampleSize = downsampled.sampleSize;
  }

  final decodeOptions = BitmapFactory$Options()..releasedBy(arena);
  decodeOptions.inJustDecodeBounds = false;
  decodeOptions.inMutable = true;
  final argb8888 = Bitmap$Config.ARGB_8888..releasedBy(arena);
  decodeOptions.inPreferredConfig = argb8888;
  decodeOptions.inSampleSize = sampleSize;

  final decodedBitmap = decodeWithOptions(decodeOptions);
  if (decodedBitmap == null) {
    throw const WatermarkerException('Failed to decode image on Android.');
  }
  decodedBitmap.releasedBy(arena);

  var currentBitmap = decodedBitmap;
  var transferredToCaller = false;

  try {
    final decodedWidth = currentBitmap.width;
    final decodedHeight = currentBitmap.height;
    if (decodedWidth <= 0 || decodedHeight <= 0) {
      throw const WatermarkerException(
        'Decoded image has invalid dimensions on Android.',
      );
    }

    final orientedDecodedWidth = isSwapped ? decodedHeight : decodedWidth;
    final orientedDecodedHeight = isSwapped ? decodedWidth : decodedHeight;
    final needsScale =
        maxDimension != null &&
        (orientedDecodedWidth != targetWidth ||
            orientedDecodedHeight != targetHeight);

    Matrix? transformMatrix = _orientationMatrix(orientation, arena);
    if (needsScale) {
      transformMatrix ??= Matrix()..releasedBy(arena);
      transformMatrix.postScale(
        targetWidth / orientedDecodedWidth,
        targetHeight / orientedDecodedHeight,
      );
    }

    if (transformMatrix != null) {
      final transformedBitmap = Bitmap.createBitmap$2(
        currentBitmap,
        0,
        0,
        decodedWidth,
        decodedHeight,
        transformMatrix,
        true,
      );
      if (transformedBitmap == null) {
        throw const WatermarkerException(
          'Failed to orient or scale decoded bitmap on Android.',
        );
      }
      transformedBitmap.releasedBy(arena);
      if (transformedBitmap != currentBitmap) {
        currentBitmap.recycle();
        currentBitmap.release();
      }
      currentBitmap = transformedBitmap;
    }

    if (!currentBitmap.isMutable) {
      final copiedBitmap = currentBitmap.copy(argb8888, true);
      if (copiedBitmap == null) {
        throw const WatermarkerException(
          'Failed to create mutable ARGB_8888 bitmap on Android.',
        );
      }
      copiedBitmap.releasedBy(arena);
      if (copiedBitmap != currentBitmap) {
        currentBitmap.recycle();
        currentBitmap.release();
      }
      currentBitmap = copiedBitmap;
    }

    transferredToCaller = true;
    return currentBitmap;
  } finally {
    if (!transferredToCaller && !currentBitmap.isReleased) {
      currentBitmap.recycle();
    }
  }
}

Matrix? _orientationMatrix(int orientation, Arena arena) {
  switch (orientation) {
    case ExifInterface.ORIENTATION_FLIP_HORIZONTAL:
      return (Matrix()..releasedBy(arena))..postScale(-1, 1);
    case ExifInterface.ORIENTATION_ROTATE_180:
      return (Matrix()..releasedBy(arena))..postRotate(180);
    case ExifInterface.ORIENTATION_FLIP_VERTICAL:
      return (Matrix()..releasedBy(arena))..postScale(1, -1);
    case ExifInterface.ORIENTATION_TRANSPOSE:
      return (Matrix()..releasedBy(arena))
        ..postRotate(90)
        ..postScale(-1, 1);
    case ExifInterface.ORIENTATION_ROTATE_90:
      return (Matrix()..releasedBy(arena))..postRotate(90);
    case ExifInterface.ORIENTATION_TRANSVERSE:
      return (Matrix()..releasedBy(arena))
        ..postRotate(270)
        ..postScale(-1, 1);
    case ExifInterface.ORIENTATION_ROTATE_270:
      return (Matrix()..releasedBy(arena))..postRotate(270);
    default:
      return null;
  }
}

void _composeLayersOntoBitmap(
  Bitmap mutableBitmap,
  List<_SendableLayer> layers,
  Arena arena,
) {
  final baseWidth = mutableBitmap.width.toDouble();
  final baseHeight = mutableBitmap.height.toDouble();
  final canvas = Canvas.new$1(mutableBitmap)..releasedBy(arena);

  for (final layer in layers) {
    switch (layer) {
      case _SendableTextLayer():
        _drawTextLayer(
          canvas: canvas,
          baseWidth: baseWidth,
          baseHeight: baseHeight,
          layer: layer,
          arena: arena,
        );
      case _SendableImageLayer():
        _drawImageLayer(
          canvas: canvas,
          baseWidth: baseWidth,
          baseHeight: baseHeight,
          layer: layer,
          arena: arena,
        );
      case _SendableTiledLayer():
        _drawTiledLayer(
          canvas: canvas,
          baseWidth: baseWidth,
          baseHeight: baseHeight,
          layer: layer,
          arena: arena,
        );
    }
  }
}

TextPaint _createConfiguredTextPaint({
  required double fontSize,
  required int colorArgb,
  required bool bold,
  required Arena arena,
}) {
  final textPaint = TextPaint()..releasedBy(arena);
  textPaint.antiAlias = true;
  textPaint.color = colorArgb;
  textPaint.textSize = fontSize;
  if (bold) {
    final boldTypeface = Typeface.DEFAULT_BOLD;
    if (boldTypeface != null) {
      boldTypeface.releasedBy(arena);
      textPaint.setTypeface(boldTypeface)?.release();
    } else {
      textPaint.fakeBoldText = true;
    }
  }
  return textPaint;
}

({StaticLayout layout, double tightWidth, double height, double minLineLeft})
_buildStaticTextLayout({
  required String text,
  required TextPaint textPaint,
  required WatermarkTextAlign textAlign,
  required int? maxLayoutWidth,
  required Arena arena,
}) {
  final jText = text.toJString()..releasedBy(arena);
  final charSeq = jText.as(CharSequence.type)..releasedBy(arena);

  final layoutWidth =
      maxLayoutWidth ??
      math.max(1, Layout.getDesiredWidth(charSeq, textPaint).ceil() + 2);

  final alignment = switch (textAlign) {
    WatermarkTextAlign.left => Layout$Alignment.ALIGN_NORMAL,
    WatermarkTextAlign.center => Layout$Alignment.ALIGN_CENTER,
    WatermarkTextAlign.right => Layout$Alignment.ALIGN_OPPOSITE,
  }..releasedBy(arena);

  final builder = StaticLayout$Builder.obtain(
    charSeq,
    0,
    text.length,
    textPaint,
    layoutWidth,
  );
  if (builder == null) {
    throw const WatermarkerException(
      'Failed to create StaticLayout.Builder on Android.',
    );
  }
  builder.releasedBy(arena);
  builder.setAlignment(alignment)?.release();

  final layout = builder.build();
  if (layout == null) {
    throw const WatermarkerException(
      'Failed to build StaticLayout on Android.',
    );
  }
  layout.releasedBy(arena);

  final lineCount = layout.lineCount;
  var minLineLeft = double.infinity;
  var maxLineRight = 0.0;
  var maxLineWidth = 0.0;

  for (var i = 0; i < lineCount; i++) {
    final lw = layout.getLineWidth(i);
    if (lw > maxLineWidth) {
      maxLineWidth = lw;
    }
    final ll = layout.getLineLeft(i);
    final lr = layout.getLineRight(i);
    if (ll < minLineLeft) {
      minLineLeft = ll;
    }
    if (lr > maxLineRight) {
      maxLineRight = lr;
    }
  }

  if (!minLineLeft.isFinite) {
    minLineLeft = 0.0;
  }

  final tightWidth = math.max(
    1.0,
    math.max(maxLineWidth, maxLineRight - minLineLeft),
  );
  final height = math.max(1.0, layout.height.toDouble());

  return (
    layout: layout,
    tightWidth: tightWidth,
    height: height,
    minLineLeft: minLineLeft,
  );
}

void _applyShadowLayer(Paint paint, _SendableShadow shadow) {
  final blur = shadow.blurRadius > 0.0
      ? shadow.blurRadius
      : (shadow.offsetX != 0.0 || shadow.offsetY != 0.0 ? 0.1 : 0.0);
  if (blur > 0.0) {
    paint.setShadowLayer(
      blur,
      shadow.offsetX,
      shadow.offsetY,
      shadow.colorArgb,
    );
  }
}

void _drawBackdropPill({
  required Canvas canvas,
  required double left,
  required double top,
  required double width,
  required double height,
  required _SendableBackgroundStyle background,
  required Arena arena,
}) {
  final bgPaint = Paint()..releasedBy(arena);
  bgPaint.antiAlias = true;
  bgPaint.color = background.colorArgb;
  final fillStyle = Paint$Style.FILL..releasedBy(arena);
  bgPaint.style = fillStyle;

  final rectF = RectF.new$3(left, top, left + width, top + height)
    ..releasedBy(arena);
  canvas.drawRoundRect(
    rectF,
    background.borderRadius,
    background.borderRadius,
    bgPaint,
  );
}

void _drawTextLayer({
  required Canvas canvas,
  required double baseWidth,
  required double baseHeight,
  required _SendableTextLayer layer,
  required Arena arena,
}) {
  final effectiveFontSize = resolveEffectiveFontSize(
    imageWidth: baseWidth,
    fontSize: layer.fontSize,
    fontSizeFraction: layer.fontSizeFraction,
  );
  final textPaint = _createConfiguredTextPaint(
    fontSize: effectiveFontSize,
    colorArgb: layer.colorArgb,
    bold: layer.bold,
    arena: arena,
  );

  final maxLayoutWidth = layer.maxWidthFraction == null
      ? null
      : math.max(1, (baseWidth * layer.maxWidthFraction!).round());

  final measured = _buildStaticTextLayout(
    text: layer.text,
    textPaint: textPaint,
    textAlign: layer.textAlign,
    maxLayoutWidth: maxLayoutWidth,
    arena: arena,
  );

  final padH = layer.background?.paddingHorizontal ?? 0.0;
  final padV = layer.background?.paddingVertical ?? 0.0;
  final boxWidth = measured.tightWidth + padH * 2.0;
  final boxHeight = measured.height + padV * 2.0;

  final origin = computeWatermarkOrigin(
    imageWidth: baseWidth,
    imageHeight: baseHeight,
    textWidth: boxWidth,
    textHeight: boxHeight,
    position: layer.position,
    marginX: layer.marginX,
    marginY: layer.marginY,
    customPosition: layer.customPosition,
  );

  final hasRotation = layer.rotationDegrees != 0.0;
  if (hasRotation) {
    final centerX = origin.x + boxWidth / 2.0;
    final centerY = origin.y + boxHeight / 2.0;
    canvas.save();
    canvas.translate(centerX, centerY);
    canvas.rotate(layer.rotationDegrees);
    canvas.translate(-centerX, -centerY);
  }

  if (layer.background case final background?) {
    _drawBackdropPill(
      canvas: canvas,
      left: origin.x,
      top: origin.y,
      width: boxWidth,
      height: boxHeight,
      background: background,
      arena: arena,
    );
  }

  canvas.save();
  canvas.translate(origin.x + padH - measured.minLineLeft, origin.y + padV);

  if (layer.stroke case final stroke?) {
    final strokeStyle = Paint$Style.STROKE..releasedBy(arena);
    textPaint.style = strokeStyle;
    textPaint.color = stroke.colorArgb;
    textPaint.strokeWidth = stroke.width;
    if (layer.shadow case final shadow?) {
      _applyShadowLayer(textPaint, shadow);
    }
    measured.layout.draw(canvas);
  }

  final fillStyle = Paint$Style.FILL..releasedBy(arena);
  textPaint.style = fillStyle;
  textPaint.color = layer.colorArgb;
  textPaint.strokeWidth = 0.0;
  if (layer.shadow case final shadow?) {
    if (layer.stroke == null) {
      _applyShadowLayer(textPaint, shadow);
    } else {
      textPaint.clearShadowLayer();
    }
  }
  measured.layout.draw(canvas);
  canvas.restore();

  if (hasRotation) {
    canvas.restore();
  }
}

Bitmap _decodeWatermarkBitmap(Uint8List watermarkBytes, Arena arena) {
  final jWatermarkBytes = _toJByteArray(watermarkBytes, arena);
  final watermarkBitmap = BitmapFactory.decodeByteArray(
    jWatermarkBytes,
    0,
    watermarkBytes.length,
  );
  if (watermarkBitmap == null) {
    throw const WatermarkerException(
      'Failed to decode watermark image bytes on Android.',
    );
  }
  watermarkBitmap.releasedBy(arena);

  if (watermarkBitmap.width <= 0 || watermarkBitmap.height <= 0) {
    watermarkBitmap.recycle();
    throw const WatermarkerException(
      'Decoded watermark image has invalid dimensions on Android.',
    );
  }
  return watermarkBitmap;
}

void _drawImageLayer({
  required Canvas canvas,
  required double baseWidth,
  required double baseHeight,
  required _SendableImageLayer layer,
  required Arena arena,
}) {
  final watermarkBitmap = _decodeWatermarkBitmap(layer.watermarkBytes, arena);
  try {
    final targetSize = computeWatermarkImageSize(
      imageWidth: baseWidth,
      imageHeight: baseHeight,
      watermarkWidth: watermarkBitmap.width.toDouble(),
      watermarkHeight: watermarkBitmap.height.toDouble(),
      widthFraction: layer.widthFraction,
      width: layer.width,
      height: layer.height,
    );

    final padH = layer.background?.paddingHorizontal ?? 0.0;
    final padV = layer.background?.paddingVertical ?? 0.0;
    final boxWidth = targetSize.width + padH * 2.0;
    final boxHeight = targetSize.height + padV * 2.0;

    final origin = computeWatermarkOrigin(
      imageWidth: baseWidth,
      imageHeight: baseHeight,
      textWidth: boxWidth,
      textHeight: boxHeight,
      position: layer.position,
      marginX: layer.marginX,
      marginY: layer.marginY,
      customPosition: layer.customPosition,
    );

    final hasRotation = layer.rotationDegrees != 0.0;
    if (hasRotation) {
      final centerX = origin.x + boxWidth / 2.0;
      final centerY = origin.y + boxHeight / 2.0;
      canvas.save();
      canvas.translate(centerX, centerY);
      canvas.rotate(layer.rotationDegrees);
      canvas.translate(-centerX, -centerY);
    }

    if (layer.background case final background?) {
      _drawBackdropPill(
        canvas: canvas,
        left: origin.x,
        top: origin.y,
        width: boxWidth,
        height: boxHeight,
        background: background,
        arena: arena,
      );
    }

    final left = (origin.x + padH).round();
    final top = (origin.y + padV).round();
    final right = math.max(
      left + 1,
      (origin.x + padH + targetSize.width).round(),
    );
    final bottom = math.max(
      top + 1,
      (origin.y + padV + targetSize.height).round(),
    );
    final destRect = Rect.new$2(left, top, right, bottom)..releasedBy(arena);

    final paint = Paint()..releasedBy(arena);
    paint.antiAlias = true;
    paint.filterBitmap = true;
    paint.alpha = (layer.opacity * 255).round().clamp(0, 255);

    canvas.drawBitmap$1(watermarkBitmap, null, destRect, paint);

    if (hasRotation) {
      canvas.restore();
    }
  } finally {
    if (!watermarkBitmap.isReleased) {
      watermarkBitmap.recycle();
    }
  }
}

void _drawTiledLayer({
  required Canvas canvas,
  required double baseWidth,
  required double baseHeight,
  required _SendableTiledLayer layer,
  required Arena arena,
}) {
  canvas.save();
  canvas.translate(baseWidth / 2.0, baseHeight / 2.0);
  canvas.rotate(layer.angleDegrees);

  try {
    if (layer.text case final text?) {
      final effectiveFontSize = resolveEffectiveFontSize(
        imageWidth: baseWidth,
        fontSize: layer.fontSize,
        fontSizeFraction: layer.fontSizeFraction,
      );
      final textPaint = _createConfiguredTextPaint(
        fontSize: effectiveFontSize,
        colorArgb: layer.colorArgb,
        bold: layer.bold,
        arena: arena,
      );
      if (layer.shadow case final shadow?) {
        _applyShadowLayer(textPaint, shadow);
      }

      final measured = _buildStaticTextLayout(
        text: text,
        textPaint: textPaint,
        textAlign: WatermarkTextAlign.left,
        maxLayoutWidth: null,
        arena: arena,
      );

      final origins = computeTiledGridOrigins(
        imageWidth: baseWidth,
        imageHeight: baseHeight,
        tileWidth: measured.tightWidth,
        tileHeight: measured.height,
        horizontalSpacing: layer.horizontalSpacing,
        verticalSpacing: layer.verticalSpacing,
        stagger: layer.stagger,
      );

      for (final origin in origins) {
        canvas.save();
        canvas.translate(origin.x - measured.minLineLeft, origin.y);
        measured.layout.draw(canvas);
        canvas.restore();
      }
      return;
    }

    if (layer.watermarkBytes case final watermarkBytes?) {
      final watermarkBitmap = _decodeWatermarkBitmap(watermarkBytes, arena);
      try {
        final targetSize = computeWatermarkImageSize(
          imageWidth: baseWidth,
          imageHeight: baseHeight,
          watermarkWidth: watermarkBitmap.width.toDouble(),
          watermarkHeight: watermarkBitmap.height.toDouble(),
          widthFraction: layer.widthFraction,
          width: layer.width,
          height: layer.height,
        );

        final origins = computeTiledGridOrigins(
          imageWidth: baseWidth,
          imageHeight: baseHeight,
          tileWidth: targetSize.width,
          tileHeight: targetSize.height,
          horizontalSpacing: layer.horizontalSpacing,
          verticalSpacing: layer.verticalSpacing,
          stagger: layer.stagger,
        );

        final paint = Paint()..releasedBy(arena);
        paint.antiAlias = true;
        paint.filterBitmap = true;
        paint.alpha = (layer.opacity * 255).round().clamp(0, 255);

        final destRect = Rect()..releasedBy(arena);
        for (final origin in origins) {
          final left = origin.x.round();
          final top = origin.y.round();
          final right = math.max(
            left + 1,
            (origin.x + targetSize.width).round(),
          );
          final bottom = math.max(
            top + 1,
            (origin.y + targetSize.height).round(),
          );
          destRect.set$1(left, top, right, bottom);
          canvas.drawBitmap$1(watermarkBitmap, null, destRect, paint);
        }
      } finally {
        if (!watermarkBitmap.isReleased) {
          watermarkBitmap.recycle();
        }
      }
    }
  } finally {
    canvas.restore();
  }
}

(Bitmap$CompressFormat, int) _resolveCompression(
  WatermarkOutputFormat format,
  int quality,
  Arena arena,
) {
  final (compressFormat, compressQuality) = switch (format) {
    WatermarkOutputFormat.jpeg => (Bitmap$CompressFormat.JPEG, quality),
    WatermarkOutputFormat.png => (Bitmap$CompressFormat.PNG, 100),
  };
  compressFormat.releasedBy(arena);
  return (compressFormat, compressQuality);
}

Uint8List _encodeBitmapToBytes(
  Bitmap bitmap,
  WatermarkOutputFormat format,
  int quality,
  Arena arena,
) {
  final (compressFormat, compressQuality) = _resolveCompression(
    format,
    quality,
    arena,
  );

  final baos = ByteArrayOutputStream()..releasedBy(arena);
  final compressed = bitmap.compress(compressFormat, compressQuality, baos);
  if (!compressed) {
    throw const WatermarkerException(
      'Failed to compress watermarked bitmap on Android.',
    );
  }

  final jOutputBytes = baos.toByteArray();
  if (jOutputBytes == null) {
    throw const WatermarkerException(
      'Failed to read encoded watermark bytes on Android.',
    );
  }
  jOutputBytes.releasedBy(arena);

  final length = jOutputBytes.length;
  if (length == 0) {
    return Uint8List(0);
  }
  final int8Output = jOutputBytes.getRange(0, length, allocator: arena);
  return Uint8List.fromList(
    Uint8List.view(
      int8Output.buffer,
      int8Output.offsetInBytes,
      int8Output.lengthInBytes,
    ),
  );
}

void _encodeBitmapToFile(
  Bitmap bitmap,
  String outputPath,
  WatermarkOutputFormat format,
  int quality,
  Arena arena,
) {
  final (compressFormat, compressQuality) = _resolveCompression(
    format,
    quality,
    arena,
  );
  final jOutputPath = outputPath.toJString()..releasedBy(arena);
  final fos = FileOutputStream.new$3(jOutputPath)..releasedBy(arena);
  var closed = false;
  try {
    final compressed = bitmap.compress(compressFormat, compressQuality, fos);
    if (!compressed) {
      throw const WatermarkerException(
        'Failed to compress watermarked bitmap to file on Android.',
      );
    }
    fos.close();
    closed = true;
  } finally {
    if (!closed && !fos.isReleased) {
      try {
        fos.close();
      } catch (_) {}
    }
  }
}

Uint8List _encodeBitmapWithExifBytes({
  required Bitmap bitmap,
  required int quality,
  required _SourceExifData sourceExif,
  required int finalWidth,
  required int finalHeight,
  required Arena arena,
}) {
  final tempDir = io.Directory.systemTemp.createTempSync('watermarker_exif_');
  try {
    final tempPath = '${tempDir.path}/output.jpg';
    _encodeBitmapToFile(
      bitmap,
      tempPath,
      WatermarkOutputFormat.jpeg,
      quality,
      arena,
    );
    _writeExifToFile(
      outputPath: tempPath,
      sourceExif: sourceExif,
      finalWidth: finalWidth,
      finalHeight: finalHeight,
      arena: arena,
    );
    return io.File(tempPath).readAsBytesSync();
  } finally {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  }
}

void _writeExifToFile({
  required String outputPath,
  required _SourceExifData sourceExif,
  required int finalWidth,
  required int finalHeight,
  required Arena arena,
}) {
  final jOutputPath = outputPath.toJString()..releasedBy(arena);
  final destExif = ExifInterface.new$4(jOutputPath)..releasedBy(arena);

  for (final entry in sourceExif.attributes.entries) {
    using<void>((tagArena) {
      final jTag = entry.key.toJString()..releasedBy(tagArena);
      final jVal = entry.value.toJString()..releasedBy(tagArena);
      destExif.setAttribute(jTag, jVal);
    });
  }

  final tagOrientation = ExifInterface.TAG_ORIENTATION;
  if (tagOrientation != null) {
    tagOrientation.releasedBy(arena);
    final jNormal = ExifInterface.ORIENTATION_NORMAL.toString().toJString()
      ..releasedBy(arena);
    destExif.setAttribute(tagOrientation, jNormal);
  }

  final tagWidth = ExifInterface.TAG_IMAGE_WIDTH;
  if (tagWidth != null) {
    tagWidth.releasedBy(arena);
    final jWidth = finalWidth.toString().toJString()..releasedBy(arena);
    destExif.setAttribute(tagWidth, jWidth);
  }

  final tagLength = ExifInterface.TAG_IMAGE_LENGTH;
  if (tagLength != null) {
    tagLength.releasedBy(arena);
    final jHeight = finalHeight.toString().toJString()..releasedBy(arena);
    destExif.setAttribute(tagLength, jHeight);
  }

  if (sourceExif.hasPixelXDimension) {
    final jTag = 'PixelXDimension'.toJString()..releasedBy(arena);
    final jVal = finalWidth.toString().toJString()..releasedBy(arena);
    destExif.setAttribute(jTag, jVal);
  }
  if (sourceExif.hasPixelYDimension) {
    final jTag = 'PixelYDimension'.toJString()..releasedBy(arena);
    final jVal = finalHeight.toString().toJString()..releasedBy(arena);
    destExif.setAttribute(jTag, jVal);
  }

  destExif.saveAttributes();
}
