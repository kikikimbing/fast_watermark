/// Watermark text and PNG/WebP images on Android and iOS using direct native interop.
///
/// Uses JNI (`package:jni` / `package:jni_flutter`) on Android and Objective-C/FFI
/// (`package:objective_c`) on iOS, without platform channels.
library;

export 'dart:ui' show Color;

export 'src/models/video_watermark_options.dart';
export 'src/models/watermark_compose.dart';
export 'src/models/watermark_options.dart';
export 'src/models/watermark_presets.dart';
export 'src/video_watermarker_engine.dart';
export 'src/watermark_image_format.dart';
export 'src/watermark_layout.dart';
export 'src/watermarker.dart';
export 'src/watermarker_engine.dart';
export 'src/watermarker_exception.dart';
