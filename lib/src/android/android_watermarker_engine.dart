import 'dart:math' as math;
import 'dart:typed_data';

import 'package:jni/jni.dart';

import '../models/watermark_options.dart';
import '../watermark_layout.dart';
import '../watermarker_engine.dart';
import '../watermarker_exception.dart';
import 'android_bindings.g.dart';

/// Android JNI direct native interop implementation of [WatermarkerEngine].
class AndroidWatermarkerEngine implements WatermarkerEngine {
  @override
  Future<Uint8List> addTextWatermark({
    required Uint8List imageBytes,
    required String text,
    required TextWatermarkOptions options,
  }) async {
    try {
      return using<Uint8List>((arena) {
        final mutableBitmap = _decodeOrientedMutableBitmap(imageBytes, arena);
        try {
          final paint = Paint()..releasedBy(arena);
          paint.antiAlias = true;
          paint.color = options.color.toARGB32();
          paint.textSize = options.fontSize;
          if (options.bold) {
            final boldTypeface = Typeface.DEFAULT_BOLD;
            if (boldTypeface != null) {
              boldTypeface.releasedBy(arena);
              paint.setTypeface(boldTypeface)?.release();
            } else {
              paint.fakeBoldText = true;
            }
          }

          final jText = text.toJString()..releasedBy(arena);
          final boundsRect = Rect()..releasedBy(arena);
          paint.getTextBounds$2(jText, 0, text.length, boundsRect);

          final measuredWidth = paint.measureText$2(jText);
          final textWidth = math.max(
            measuredWidth,
            boundsRect.width().toDouble(),
          );
          final textHeight = boundsRect.height().toDouble();

          final origin = computeWatermarkOrigin(
            imageWidth: mutableBitmap.width.toDouble(),
            imageHeight: mutableBitmap.height.toDouble(),
            textWidth: textWidth,
            textHeight: textHeight,
            position: options.position,
            marginX: options.marginX,
            marginY: options.marginY,
            customPosition: options.customPosition,
          );

          // boundsRect.top is negative relative to the text baseline.
          final baselineY = origin.y - boundsRect.top;

          final canvas = Canvas.new$1(mutableBitmap)..releasedBy(arena);
          canvas.drawText$2(jText, origin.x, baselineY, paint);

          return _encodeBitmap(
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
      return using<Uint8List>((arena) {
        final mutableBitmap = _decodeOrientedMutableBitmap(imageBytes, arena);
        try {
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

          try {
            final watermarkWidth = watermarkBitmap.width.toDouble();
            final watermarkHeight = watermarkBitmap.height.toDouble();
            if (watermarkWidth <= 0 || watermarkHeight <= 0) {
              throw const WatermarkerException(
                'Decoded watermark image has invalid dimensions on Android.',
              );
            }

            final baseWidth = mutableBitmap.width.toDouble();
            final baseHeight = mutableBitmap.height.toDouble();
            final targetSize = computeWatermarkImageSize(
              imageWidth: baseWidth,
              imageHeight: baseHeight,
              watermarkWidth: watermarkWidth,
              watermarkHeight: watermarkHeight,
              widthFraction: options.widthFraction,
              width: options.width,
              height: options.height,
            );
            final origin = computeWatermarkOrigin(
              imageWidth: baseWidth,
              imageHeight: baseHeight,
              textWidth: targetSize.width,
              textHeight: targetSize.height,
              position: options.position,
              marginX: options.marginX,
              marginY: options.marginY,
              customPosition: options.customPosition,
            );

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
            final destRect = Rect.new$2(left, top, right, bottom)
              ..releasedBy(arena);

            final paint = Paint()..releasedBy(arena);
            paint.antiAlias = true;
            paint.filterBitmap = true;
            paint.alpha = (options.opacity * 255).round().clamp(0, 255);

            final canvas = Canvas.new$1(mutableBitmap)..releasedBy(arena);
            canvas.drawBitmap$1(watermarkBitmap, null, destRect, paint);

            return _encodeBitmap(
              mutableBitmap,
              options.outputFormat,
              options.quality,
              arena,
            );
          } finally {
            if (!watermarkBitmap.isReleased) {
              watermarkBitmap.recycle();
            }
          }
        } finally {
          if (!mutableBitmap.isReleased) {
            mutableBitmap.recycle();
          }
        }
      });
    } on WatermarkerException {
      rethrow;
    } catch (error) {
      throw WatermarkerException(
        'Failed to apply image watermark on Android.',
        cause: error,
      );
    }
  }

  JByteArray _toJByteArray(Uint8List bytes, Arena arena) {
    return JByteArray.of(
      Int8List.view(
        bytes.buffer,
        bytes.offsetInBytes,
        bytes.lengthInBytes,
      ),
    )..releasedBy(arena);
  }

  Bitmap _decodeOrientedMutableBitmap(Uint8List imageBytes, Arena arena) {
    final jInputBytes = _toJByteArray(imageBytes, arena);
    final decodedBitmap = BitmapFactory.decodeByteArray(
      jInputBytes,
      0,
      imageBytes.length,
    );
    if (decodedBitmap == null) {
      throw const WatermarkerException(
        'Failed to decode image bytes on Android.',
      );
    }
    decodedBitmap.releasedBy(arena);

    var currentBitmap = decodedBitmap;
    var transferredToCopy = false;

    try {
      final orientation = _readExifOrientation(jInputBytes);
      final matrix = _orientationMatrix(orientation, arena);
      if (matrix != null) {
        final orientedBitmap = Bitmap.createBitmap$2(
          currentBitmap,
          0,
          0,
          currentBitmap.width,
          currentBitmap.height,
          matrix,
          true,
        );
        if (orientedBitmap != null) {
          orientedBitmap.releasedBy(arena);
          if (orientedBitmap != currentBitmap) {
            currentBitmap.recycle();
            currentBitmap.release();
          }
          currentBitmap = orientedBitmap;
        }
      }

      final argb8888 = Bitmap$Config.ARGB_8888..releasedBy(arena);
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
      transferredToCopy = true;
      return copiedBitmap;
    } finally {
      if (!transferredToCopy && !currentBitmap.isReleased) {
        currentBitmap.recycle();
      }
    }
  }

  Uint8List _encodeBitmap(
    Bitmap bitmap,
    WatermarkOutputFormat format,
    int quality,
    Arena arena,
  ) {
    final (compressFormat, compressQuality) = switch (format) {
      WatermarkOutputFormat.jpeg => (Bitmap$CompressFormat.JPEG, quality),
      WatermarkOutputFormat.png => (Bitmap$CompressFormat.PNG, 100),
    };
    compressFormat.releasedBy(arena);

    final baos = ByteArrayOutputStream()..releasedBy(arena);
    final compressed = bitmap.compress(
      compressFormat,
      compressQuality,
      baos,
    );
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

  int _readExifOrientation(JByteArray jInputBytes) {
    try {
      return using<int>((arena) {
        final inputStream = ByteArrayInputStream(jInputBytes)
          ..releasedBy(arena);
        final exif = ExifInterface.new$2(inputStream)..releasedBy(arena);
        final tagOrientation = ExifInterface.TAG_ORIENTATION;
        if (tagOrientation == null) {
          return ExifInterface.ORIENTATION_NORMAL;
        }
        tagOrientation.releasedBy(arena);
        return exif.getAttributeInt(
          tagOrientation,
          ExifInterface.ORIENTATION_NORMAL,
        );
      });
    } catch (_) {
      // Ignore missing or unsupported EXIF metadata (e.g., PNG images).
      return ExifInterface.ORIENTATION_NORMAL;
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
}
