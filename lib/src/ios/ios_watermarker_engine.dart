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
        final inputData = imageBytes.toNSData();
        final image = UIImage.imageWithData(inputData);
        if (image == null) {
          throw const WatermarkerException(
            'Failed to decode image bytes on iOS.',
          );
        }

        final imageSize = image.size;
        final width = imageSize.width;
        final height = imageSize.height;
        if (!width.isFinite || !height.isFinite || width <= 0 || height <= 0) {
          throw const WatermarkerException(
            'Decoded image has invalid dimensions on iOS.',
          );
        }

        final rawScale = image.scale;
        final scale = rawScale > 0 ? rawScale : 1.0;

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
        );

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
        final textRectPtr = calloc<CGRect>()
          ..ref.origin.x = origin.x
          ..ref.origin.y = origin.y
          ..ref.size.width = textSize.width
          ..ref.size.height = textSize.height;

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
            nsText.drawInRect(textRectPtr.ref, withAttributes: attributes);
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

          final encodedData = switch (options.outputFormat) {
            WatermarkOutputFormat.jpeg => UIImageJPEGRepresentation(
              resultImage,
              options.quality / 100.0,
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
}
