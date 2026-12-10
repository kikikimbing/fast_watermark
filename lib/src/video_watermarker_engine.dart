import 'models/video_watermark_options.dart';
import 'models/watermark_compose.dart';

/// Platform-specific native engine interface for applying watermarks to video
/// files.
abstract interface class VideoWatermarkerEngine {
  /// Starts an asynchronous native video export reading from [inputPath],
  /// compositing [layers] in order, and writing to [outputPath].
  VideoWatermarkTask startComposeVideo({
    required String inputPath,
    required String outputPath,
    required List<WatermarkLayer> layers,
    required VideoWatermarkOptions options,
  });
}
