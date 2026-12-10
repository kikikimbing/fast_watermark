import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:jni/jni.dart';
import 'package:jni_flutter/jni_flutter.dart';

import '../models/video_watermark_options.dart';
import '../models/watermark_compose.dart';
import '../video_watermarker_engine.dart';
import '../watermark_layout.dart';
import '../watermarker_exception.dart';
import 'android_video_jni.dart';
import 'android_watermarker_engine.dart';

/// Android Media3 + JNI native implementation of [VideoWatermarkerEngine].
class AndroidVideoWatermarkerEngine implements VideoWatermarkerEngine {
  @override
  VideoWatermarkTask startComposeVideo({
    required String inputPath,
    required String outputPath,
    required List<WatermarkLayer> layers,
    required VideoWatermarkOptions options,
  }) {
    if (options.outputFormat == VideoOutputFormat.mov) {
      return VideoWatermarkTask(
        progress: const Stream<VideoWatermarkProgress>.empty(),
        result: Future<VideoWatermarkResult>.error(
          const WatermarkerException(
            'MOV container output is only supported on iOS; use '
            'VideoOutputFormat.mp4 on Android.',
          ),
        ),
        onCancel: () async {},
      );
    }

    final mimeType = switch (options.codec) {
      VideoOutputCodec.h264 => 'video/avc',
      VideoOutputCodec.hevc => 'video/hevc',
    };
    final bitrateBps =
        options.bitrateBps ??
        switch (options.qualityPreset) {
          VideoQualityPreset.high => 0,
          VideoQualityPreset.medium => 4000000,
          VideoQualityPreset.low => 1500000,
        };
    final pollIntervalMs = math.max(
      25,
      options.progressInterval.inMilliseconds,
    );

    final outputFile = File(outputPath);
    final parentPath = outputFile.parent.path;
    final separator = parentPath.endsWith(Platform.pathSeparator)
        ? ''
        : Platform.pathSeparator;
    final tempOutputPath =
        '$parentPath$separator.fast_watermark_${DateTime.now().microsecondsSinceEpoch}.mp4';

    final sendableLayers = SendableWatermarkLayers.fromLayers(layers);
    final stopwatch = Stopwatch()..start();

    final progressController =
        StreamController<VideoWatermarkProgress>.broadcast();
    final resultCompleter = Completer<VideoWatermarkResult>();
    final setupDone = Completer<void>();

    Timer? pollTimer;
    int? sessionId;
    var cancelRequested = false;
    var finished = false;
    var finalProgressEmitted = false;

    void deleteTempFileQuietly() {
      try {
        final tempFile = File(tempOutputPath);
        if (tempFile.existsSync()) {
          tempFile.deleteSync();
        }
      } catch (_) {}
    }

    void finishCancelled(int? activeSessionId) {
      if (finished) return;
      finished = true;
      pollTimer?.cancel();
      pollTimer = null;
      if (activeSessionId != null) {
        try {
          AndroidVideoJni.cancelSession(activeSessionId);
        } catch (_) {}
        try {
          AndroidVideoJni.disposeSession(activeSessionId);
        } catch (_) {}
      }
      deleteTempFileQuietly();
      if (!resultCompleter.isCompleted) {
        resultCompleter.completeError(const VideoWatermarkCancelledException());
      }
      if (!progressController.isClosed) {
        unawaited(progressController.close());
      }
    }

    void finishFailed(
      int? activeSessionId,
      Object error, [
      StackTrace? stackTrace,
    ]) {
      if (finished) return;
      finished = true;
      pollTimer?.cancel();
      pollTimer = null;
      if (activeSessionId != null) {
        try {
          AndroidVideoJni.disposeSession(activeSessionId);
        } catch (_) {}
      }
      deleteTempFileQuietly();
      final wrapped = error is WatermarkerException
          ? error
          : WatermarkerException(
              'Failed to watermark video on Android.',
              cause: error,
            );
      if (!resultCompleter.isCompleted) {
        resultCompleter.completeError(wrapped, stackTrace);
      }
      if (!progressController.isClosed) {
        unawaited(progressController.close());
      }
    }

    Future<void> finishCompleted(
      int activeSessionId,
      int width,
      int height,
      int durationMs,
    ) async {
      if (finished) return;
      finished = true;
      pollTimer?.cancel();
      pollTimer = null;
      try {
        AndroidVideoJni.disposeSession(activeSessionId);
      } catch (_) {}

      try {
        if (!finalProgressEmitted && !progressController.isClosed) {
          finalProgressEmitted = true;
          progressController.add(
            VideoWatermarkProgress(
              progress: 1.0,
              elapsed: stopwatch.elapsed,
              isIndeterminate: false,
            ),
          );
        }
        final tempFile = File(tempOutputPath);
        await outputFile.parent.create(recursive: true);
        if (await outputFile.exists()) {
          await outputFile.delete();
        }
        await tempFile.rename(outputPath);
        if (!resultCompleter.isCompleted) {
          resultCompleter.complete(
            VideoWatermarkResult(
              outputFile: File(outputPath),
              width: width,
              height: height,
              duration: Duration(milliseconds: durationMs),
              elapsed: stopwatch.elapsed,
            ),
          );
        }
      } catch (error, stackTrace) {
        deleteTempFileQuietly();
        if (!resultCompleter.isCompleted) {
          resultCompleter.completeError(
            error is WatermarkerException
                ? error
                : WatermarkerException(
                    'Failed to finalize watermarked video output on Android.',
                    cause: error,
                  ),
            stackTrace,
          );
        }
      } finally {
        if (!progressController.isClosed) {
          await progressController.close();
        }
      }
    }

    Future<void> cancelExport() async {
      if (finished) return;
      cancelRequested = true;
      if (!setupDone.isCompleted) {
        await setupDone.future;
      }
      if (!finished) {
        finishCancelled(sessionId);
      }
    }

    () async {
      try {
        await outputFile.parent.create(recursive: true);
        if (cancelRequested) {
          finishCancelled(null);
          return;
        }

        final setup = await _startAndroidVideoSession(
          inputPath: inputPath,
          tempOutputPath: tempOutputPath,
          sendableLayers: sendableLayers,
          mimeType: mimeType,
          maxDimension: options.maxDimension,
          bitrateBps: bitrateBps,
          includeAudio: options.includeAudio,
          pollIntervalMs: pollIntervalMs,
        );

        sessionId = setup.sessionId;
        if (cancelRequested) {
          finishCancelled(setup.sessionId);
          return;
        }

        pollTimer = Timer.periodic(options.progressInterval, (_) {
          if (finished) return;
          if (cancelRequested) {
            finishCancelled(setup.sessionId);
            return;
          }
          try {
            final status = AndroidVideoJni.getStatus(setup.sessionId);
            switch (status) {
              case AndroidVideoJni.statusRunning:
                final pct = AndroidVideoJni.getProgress(setup.sessionId);
                final isIndeterminate = pct < 0;
                final normalized = isIndeterminate
                    ? 0.0
                    : (pct.clamp(0, 100) / 100.0);
                if (!isIndeterminate && normalized >= 1.0) {
                  finalProgressEmitted = true;
                }
                if (!progressController.isClosed) {
                  progressController.add(
                    VideoWatermarkProgress(
                      progress: normalized,
                      elapsed: stopwatch.elapsed,
                      isIndeterminate: isIndeterminate,
                    ),
                  );
                }
              case AndroidVideoJni.statusCompleted:
                unawaited(
                  finishCompleted(
                    setup.sessionId,
                    setup.width,
                    setup.height,
                    setup.durationMs,
                  ),
                );
              case AndroidVideoJni.statusFailed:
                final message =
                    AndroidVideoJni.getErrorMessage(setup.sessionId) ??
                    'Media3 video export failed on Android.';
                finishFailed(setup.sessionId, WatermarkerException(message));
              case AndroidVideoJni.statusCancelled:
                finishCancelled(setup.sessionId);
              default:
                finishFailed(
                  setup.sessionId,
                  WatermarkerException(
                    'Unknown Android video export status: $status.',
                  ),
                );
            }
          } catch (error, stackTrace) {
            finishFailed(setup.sessionId, error, stackTrace);
          }
        });
      } catch (error, stackTrace) {
        if (cancelRequested) {
          finishCancelled(sessionId);
        } else {
          finishFailed(sessionId, error, stackTrace);
        }
      } finally {
        if (!setupDone.isCompleted) {
          setupDone.complete();
        }
      }
    }();

    return VideoWatermarkTask(
      progress: progressController.stream,
      result: resultCompleter.future,
      onCancel: cancelExport,
    );
  }
}

typedef _AndroidVideoSessionSetup = ({
  int sessionId,
  int width,
  int height,
  int durationMs,
});

/// Runs video probing, overlay bitmap rendering, and Media3 session startup in
/// a background isolate without capturing any non-sendable state such as
/// `StreamController`, `Completer`, or `Timer`.
Future<_AndroidVideoSessionSetup> _startAndroidVideoSession({
  required String inputPath,
  required String tempOutputPath,
  required SendableWatermarkLayers sendableLayers,
  required String mimeType,
  required int? maxDimension,
  required int bitrateBps,
  required bool includeAudio,
  required int pollIntervalMs,
}) {
  return Isolate.run(() {
    return using<_AndroidVideoSessionSetup>((arena) {
      final probe = AndroidVideoJni.probeVideo(inputPath);
      final swapDimensions = probe.rotationDegrees % 180 != 0;
      final orientedWidth = swapDimensions ? probe.rawHeight : probe.rawWidth;
      final orientedHeight = swapDimensions ? probe.rawWidth : probe.rawHeight;

      final target = computeVideoTargetDimensions(
        orientedWidth: orientedWidth,
        orientedHeight: orientedHeight,
        maxDimension: maxDimension,
      );

      final overlayBitmap = renderSendableWatermarkOverlayBitmap(
        width: target.width,
        height: target.height,
        layers: sendableLayers,
        arena: arena,
      );

      final applyPresentationScale =
          target.width != orientedWidth || target.height != orientedHeight;

      final appContext = androidApplicationContext..releasedBy(arena);
      final id = AndroidVideoJni.startSession(
        context: appContext,
        inputPath: inputPath,
        outputPath: tempOutputPath,
        overlayBitmap: overlayBitmap,
        videoMimeType: mimeType,
        targetWidth: target.width,
        targetHeight: target.height,
        applyPresentationScale: applyPresentationScale,
        bitrateBps: bitrateBps,
        includeAudio: includeAudio,
        pollIntervalMs: pollIntervalMs,
      );

      return (
        sessionId: id,
        width: target.width,
        height: target.height,
        durationMs: probe.durationMs,
      );
    });
  });
}
