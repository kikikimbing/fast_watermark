import 'dart:io';

import 'package:flutter/foundation.dart' show immutable;

import '../watermarker_exception.dart';

/// Container format for watermarked video output.
enum VideoOutputFormat {
  /// MPEG-4 Part 14 (`.mp4`), supported on both Android and iOS.
  mp4,

  /// QuickTime Movie (`.mov`), supported on iOS.
  mov,
}

/// Hardware video codec for encoding watermarked video output.
enum VideoOutputCodec {
  /// H.264 / AVC (`video/avc`), broadly compatible across devices.
  h264,

  /// H.265 / HEVC (`video/hevc`), higher compression efficiency when supported.
  hevc,
}

/// Encoding quality preset used when an explicit bitrate is not specified.
enum VideoQualityPreset {
  /// Compact file size suitable for fast uploads over cellular networks.
  low,

  /// Balanced file size and visual quality.
  medium,

  /// High visual quality (default).
  high,
}

/// Pipeline options controlling video container, codec, quality, resolution,
/// audio passthrough, and progress polling cadence.
@immutable
class VideoWatermarkOptions {
  /// Creates video watermarking pipeline options.
  const VideoWatermarkOptions({
    this.outputFormat = VideoOutputFormat.mp4,
    this.codec = VideoOutputCodec.h264,
    this.qualityPreset = VideoQualityPreset.high,
    this.bitrateBps,
    this.maxDimension,
    this.includeAudio = true,
    this.optimizeForNetworkUse = true,
    this.progressInterval = const Duration(milliseconds: 100),
  });

  /// Output container format.
  final VideoOutputFormat outputFormat;

  /// Video compression codec.
  final VideoOutputCodec codec;

  /// Quality preset applied when [bitrateBps] is `null`.
  final VideoQualityPreset qualityPreset;

  /// Optional target video bitrate in bits per second.
  final int? bitrateBps;

  /// Optional maximum width or height in pixels; downscales oversized videos
  /// proportionally (rounded to even integers) without upscaling smaller ones.
  final int? maxDimension;

  /// Whether to preserve audio tracks from the source video.
  final bool includeAudio;

  /// Whether to optimize the output container for streaming / fast start.
  final bool optimizeForNetworkUse;

  /// Interval at which native export progress is sampled.
  final Duration progressInterval;

  /// Validates option bounds and throws [ArgumentError] on invalid values.
  void validate() {
    if (bitrateBps != null && bitrateBps! <= 0) {
      throw ArgumentError.value(
        bitrateBps,
        'bitrateBps',
        'Must be a positive integer when provided.',
      );
    }
    if (maxDimension != null && maxDimension! < 2) {
      throw ArgumentError.value(
        maxDimension,
        'maxDimension',
        'Must be at least 2 when provided.',
      );
    }
    if (progressInterval <= Duration.zero) {
      throw ArgumentError.value(
        progressInterval,
        'progressInterval',
        'Must be greater than Duration.zero.',
      );
    }
  }

  /// Returns a copy of these options with the specified fields overridden.
  VideoWatermarkOptions copyWith({
    VideoOutputFormat? outputFormat,
    VideoOutputCodec? codec,
    VideoQualityPreset? qualityPreset,
    int? bitrateBps,
    bool clearBitrateBps = false,
    int? maxDimension,
    bool clearMaxDimension = false,
    bool? includeAudio,
    bool? optimizeForNetworkUse,
    Duration? progressInterval,
  }) {
    return VideoWatermarkOptions(
      outputFormat: outputFormat ?? this.outputFormat,
      codec: codec ?? this.codec,
      qualityPreset: qualityPreset ?? this.qualityPreset,
      bitrateBps: clearBitrateBps ? null : (bitrateBps ?? this.bitrateBps),
      maxDimension: clearMaxDimension
          ? null
          : (maxDimension ?? this.maxDimension),
      includeAudio: includeAudio ?? this.includeAudio,
      optimizeForNetworkUse:
          optimizeForNetworkUse ?? this.optimizeForNetworkUse,
      progressInterval: progressInterval ?? this.progressInterval,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VideoWatermarkOptions &&
        other.outputFormat == outputFormat &&
        other.codec == codec &&
        other.qualityPreset == qualityPreset &&
        other.bitrateBps == bitrateBps &&
        other.maxDimension == maxDimension &&
        other.includeAudio == includeAudio &&
        other.optimizeForNetworkUse == optimizeForNetworkUse &&
        other.progressInterval == progressInterval;
  }

  @override
  int get hashCode => Object.hash(
    outputFormat,
    codec,
    qualityPreset,
    bitrateBps,
    maxDimension,
    includeAudio,
    optimizeForNetworkUse,
    progressInterval,
  );

  @override
  String toString() {
    return 'VideoWatermarkOptions('
        'outputFormat: $outputFormat, '
        'codec: $codec, '
        'qualityPreset: $qualityPreset, '
        'bitrateBps: $bitrateBps, '
        'maxDimension: $maxDimension, '
        'includeAudio: $includeAudio, '
        'optimizeForNetworkUse: $optimizeForNetworkUse, '
        'progressInterval: $progressInterval'
        ')';
  }
}

/// Progress update emitted during native video watermarking.
@immutable
class VideoWatermarkProgress {
  /// Creates a progress snapshot.
  const VideoWatermarkProgress({
    required this.progress,
    required this.elapsed,
    this.isIndeterminate = false,
  });

  /// Normalized completion fraction between `0.0` and `1.0`.
  final double progress;

  /// Elapsed processing duration since export started.
  final Duration elapsed;

  /// Whether native encoder progress is temporarily unavailable or estimating.
  final bool isIndeterminate;

  /// Rounded percentage between `0` and `100`.
  int get percentage => (progress * 100).round().clamp(0, 100);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VideoWatermarkProgress &&
        other.progress == progress &&
        other.elapsed == elapsed &&
        other.isIndeterminate == isIndeterminate;
  }

  @override
  int get hashCode => Object.hash(progress, elapsed, isIndeterminate);

  @override
  String toString() {
    return 'VideoWatermarkProgress('
        'progress: $progress, '
        'elapsed: $elapsed, '
        'isIndeterminate: $isIndeterminate'
        ')';
  }
}

/// Metadata returned after a video watermark export finishes successfully.
@immutable
class VideoWatermarkResult {
  /// Creates a completed video watermark result.
  const VideoWatermarkResult({
    required this.outputFile,
    required this.width,
    required this.height,
    required this.duration,
    required this.elapsed,
  });

  /// Encoded output video file.
  final File outputFile;

  /// Output video width in pixels.
  final int width;

  /// Output video height in pixels.
  final int height;

  /// Source/output video duration.
  final Duration duration;

  /// Total wall-clock time taken to export the watermarked video.
  final Duration elapsed;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VideoWatermarkResult &&
        other.outputFile.path == outputFile.path &&
        other.width == width &&
        other.height == height &&
        other.duration == duration &&
        other.elapsed == elapsed;
  }

  @override
  int get hashCode =>
      Object.hash(outputFile.path, width, height, duration, elapsed);

  @override
  String toString() {
    return 'VideoWatermarkResult('
        'outputFile: ${outputFile.path}, '
        'width: $width, '
        'height: $height, '
        'duration: $duration, '
        'elapsed: $elapsed'
        ')';
  }
}

/// Exception thrown when an active or queued video watermark export is
/// cancelled.
class VideoWatermarkCancelledException extends WatermarkerException {
  /// Creates a [VideoWatermarkCancelledException].
  const VideoWatermarkCancelledException([
    super.message = 'Video watermarking was cancelled.',
  ]);
}

/// Token allowing callers to cancel a pending or active video watermark export.
class VideoWatermarkCancelToken {
  /// Creates a [VideoWatermarkCancelToken].
  VideoWatermarkCancelToken();

  bool _isCancelled = false;
  Future<void> Function()? _onCancel;

  /// Whether [cancel] has been requested on this token.
  bool get isCancelled => _isCancelled;

  /// Attaches a native cancellation callback when the task starts.
  void attach(Future<void> Function() onCancel) {
    _onCancel = onCancel;
    if (_isCancelled) {
      onCancel();
    }
  }

  /// Requests cancellation of the bound video watermark export.
  Future<void> cancel() async {
    if (_isCancelled) return;
    _isCancelled = true;
    final callback = _onCancel;
    if (callback != null) {
      await callback();
    }
  }
}

/// Handle to a running native video watermark export exposing live [progress],
/// completion [result], and [cancel] control.
class VideoWatermarkTask {
  /// Creates a [VideoWatermarkTask].
  const VideoWatermarkTask({
    required this.progress,
    required this.result,
    required Future<void> Function() onCancel,
  }) : _onCancel = onCancel;

  /// Broadcast stream of progress snapshots during native export.
  final Stream<VideoWatermarkProgress> progress;

  /// Future completing with [VideoWatermarkResult] or failing on error/cancel.
  final Future<VideoWatermarkResult> result;

  final Future<void> Function() _onCancel;

  /// Cancels the active video watermark export.
  Future<void> cancel() => _onCancel();
}
