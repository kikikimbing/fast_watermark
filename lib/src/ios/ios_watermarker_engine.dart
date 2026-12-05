import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:objective_c/objective_c.dart';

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
  }) async {
    try {
      return autoReleasePool<Uint8List>(() {
        final image = _decodeUiImage(
          imageBytes,
          decodeError: 'Failed to decode image bytes on iOS.',
          sizeError: 'Decoded image has invalid dimensions on iOS.',
        );
        final imageSize = image.size;
        final width = imageSize.width;
        final height = imageSize.height;

        final font = options.bold
            ? UIFont.boldSystemFontOfSize(options.fontSize)
            : UIFont.systemFontOfSize(options.fontSize);

        final color = UIColor.colorWithRed(
          options.color.r,
          green: options.color.g,
          blue: options.color.b,
          alpha: options.color.a,
        );

        final attributes = NSDictionary.of({
          NSFontAttributeName: font,
          NSForegroundColorAttributeName: color,
        });

        final nsText = text.toNSString();
        final textSize = nsText.sizeWithAttributes(attributes);

        final origin = computeWatermarkOrigin(
          imageWidth: width,
          imageHeight: height,
          textWidth: textSize.width,
          textHeight: textSize.height,
          position: options.position,
          marginX: options.marginX,
          marginY: options.marginY,
          customPosition: options.customPosition,
        );

        final textRectPtr = calloc<CGRect>()
          ..ref.origin.x = origin.x
          ..ref.origin.y = origin.y
          ..ref.size.width = textSize.width
          ..ref.size.height = textSize.height;

        try {
          return _renderAndEncode(
            image: image,
            width: width,
            height: height,
            outputFormat: options.outputFormat,
            quality: options.quality,
            drawOverlay: () {
              nsText.drawInRect(textRectPtr.ref, withAttributes: attributes);
            },
          );
        } finally {
          calloc.free(textRectPtr);
        }
      });
    } on WatermarkerException {
      rethrow;
    } catch (error) {
      throw WatermarkerException(
        'Failed to apply text watermark on iOS.',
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
      return autoReleasePool<Uint8List>(() {
        final image = _decodeUiImage(
          imageBytes,
          decodeError: 'Failed to decode image bytes on iOS.',
          sizeError: 'Decoded image has invalid dimensions on iOS.',
        );
        final watermark = _decodeUiImage(
          watermarkBytes,
          decodeError: 'Failed to decode watermark image bytes on iOS.',
          sizeError: 'Decoded watermark image has invalid dimensions on iOS.',
        );

        final imageSize = image.size;
        final width = imageSize.width;
        final height = imageSize.height;

        final watermarkSize = watermark.size;
        final targetSize = computeWatermarkImageSize(
          imageWidth: width,
          imageHeight: height,
          watermarkWidth: watermarkSize.width,
          watermarkHeight: watermarkSize.height,
          widthFraction: options.widthFraction,
          width: options.width,
          height: options.height,
        );

        final origin = computeWatermarkOrigin(
          imageWidth: width,
          imageHeight: height,
          textWidth: targetSize.width,
          textHeight: targetSize.height,
          position: options.position,
          marginX: options.marginX,
          marginY: options.marginY,
          customPosition: options.customPosition,
        );

        final watermarkRectPtr = calloc<CGRect>()
          ..ref.origin.x = origin.x
          ..ref.origin.y = origin.y
          ..ref.size.width = targetSize.width
          ..ref.size.height = targetSize.height;

        try {
          return _renderAndEncode(
            image: image,
            width: width,
            height: height,
            outputFormat: options.outputFormat,
            quality: options.quality,
            drawOverlay: () {
              watermark.drawInRect$1(
                watermarkRectPtr.ref,
                blendMode: CGBlendMode.kCGBlendModeNormal,
                alpha: options.opacity,
              );
            },
          );
        } finally {
          calloc.free(watermarkRectPtr);
        }
      });
    } on WatermarkerException {
      rethrow;
    } catch (error) {
      throw WatermarkerException(
        'Failed to apply image watermark on iOS.',
        cause: error,
      );
    }
  }

  UIImage _decodeUiImage(
    Uint8List bytes, {
    required String decodeError,
    required String sizeError,
  }) {
    final image = UIImage.imageWithData(bytes.toNSData());
    if (image == null) {
      throw WatermarkerException(decodeError);
    }
    final size = image.size;
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      throw WatermarkerException(sizeError);
    }
    return image;
  }

  Uint8List _renderAndEncode({
    required UIImage image,
    required double width,
    required double height,
    required WatermarkOutputFormat outputFormat,
    required int quality,
    required void Function() drawOverlay,
  }) {
    final rawScale = image.scale;
    final scale = rawScale > 0 ? rawScale : 1.0;

    final contextSizePtr = CGSize.$allocate(
      calloc,
      width: width,
      height: height,
    );
    final imageRectPtr = calloc<CGRect>()
      ..ref.origin.x = 0.0
      ..ref.origin.y = 0.0
      ..ref.size.width = width
      ..ref.size.height = height;

    try {
      // ignore: deprecated_member_use_from_same_package
      UIGraphicsBeginImageContextWithOptions(
        contextSizePtr.ref,
        false,
        scale,
      );
      final UIImage? resultImage;
      try {
        image.drawInRect(imageRectPtr.ref);
        drawOverlay();
        // ignore: deprecated_member_use_from_same_package
        resultImage = UIGraphicsGetImageFromCurrentImageContext();
      } finally {
        // ignore: deprecated_member_use_from_same_package
        UIGraphicsEndImageContext();
      }

      if (resultImage == null) {
        throw const WatermarkerException(
          'Failed to render watermarked image on iOS.',
        );
      }

      final encodedData = switch (outputFormat) {
        WatermarkOutputFormat.jpeg => UIImageJPEGRepresentation(
          resultImage,
          quality / 100.0,
        ),
        WatermarkOutputFormat.png => UIImagePNGRepresentation(resultImage),
      };
      if (encodedData == null) {
        throw const WatermarkerException(
          'Failed to encode watermarked image on iOS.',
        );
      }

      return encodedData.toList();
    } finally {
      calloc.free(contextSizePtr);
      calloc.free(imageRectPtr);
    }
  }
}
