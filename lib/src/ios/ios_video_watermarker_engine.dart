import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:objective_c/objective_c.dart' as objc;

import '../models/video_watermark_options.dart';
import '../models/watermark_compose.dart';
import '../video_watermarker_engine.dart';
import '../watermark_layout.dart';
import '../watermarker_exception.dart';
import 'ios_watermarker_engine.dart';
import 'uikit_bindings.g.dart';

final _selExportAsynchronously = objc.registerName(
  'exportAsynchronouslyWithCompletionHandler:',
);

final _sendExportAsynchronously = objc.msgSendPointer
    .cast<
      ffi.NativeFunction<
        ffi.Void Function(
          ffi.Pointer<objc.ObjCObjectImpl>,
          ffi.Pointer<objc.ObjCSelector>,
          ffi.Pointer<objc.ObjCBlockImpl>,
        )
      >
    >()
    .asFunction<
      void Function(
        ffi.Pointer<objc.ObjCObjectImpl>,
        ffi.Pointer<objc.ObjCSelector>,
        ffi.Pointer<objc.ObjCBlockImpl>,
      )
    >();

/// iOS AVFoundation + CoreGraphics FFI native implementation of
/// [VideoWatermarkerEngine].
class IosVideoWatermarkerEngine implements VideoWatermarkerEngine {
  @override
  VideoWatermarkTask startComposeVideo({
    required String inputPath,
    required String outputPath,
    required List<WatermarkLayer> layers,
    required VideoWatermarkOptions options,
  }) {
    final progressController =
        StreamController<VideoWatermarkProgress>.broadcast();
    final resultCompleter = Completer<VideoWatermarkResult>();
    final stopwatch = Stopwatch()..start();

    var cancelled = false;
    var finished = false;

    AVAssetExportSession? exportSession;
    Timer? pollTimer;
    Timer? fallbackTimer;
    ffi.NativeCallable<ffi.Void Function(ffi.Pointer<objc.ObjCBlockImpl>)>?
    completionCallable;
    var completionBlockPtr = ffi.nullptr.cast<objc.ObjCBlockImpl>();
    var overlayCgImage = ffi.nullptr.cast<CGImage>();
    File? tempOutputFile;
    OrientedVideoTransform? oriented;
    var videoDuration = Duration.zero;

    Future<void> deleteTempFileQuietly() async {
      final file = tempOutputFile;
      if (file == null) return;
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {
        // Ignore cleanup errors on failed/cancelled exports.
      }
    }

    void releaseNativeResources() {
      pollTimer?.cancel();
      pollTimer = null;
      fallbackTimer?.cancel();
      fallbackTimer = null;

      completionCallable?.close();
      completionCallable = null;

      if (completionBlockPtr != ffi.nullptr) {
        objc.objectRelease(completionBlockPtr.cast());
        completionBlockPtr = ffi.nullptr;
      }
      if (overlayCgImage != ffi.nullptr) {
        CGImageRelease(overlayCgImage);
        overlayCgImage = ffi.nullptr;
      }
    }

    Future<void> finalizeExport() async {
      if (finished) return;
      finished = true;

      final session = exportSession;
      AVAssetExportSessionStatus? status;
      String? errorDescription;
      if (session != null) {
        objc.autoReleasePool(() {
          status = session.status;
          if (status ==
              AVAssetExportSessionStatus.AVAssetExportSessionStatusFailed) {
            errorDescription = session.error?.localizedDescription
                .toDartString();
          }
        });
      }

      releaseNativeResources();

      try {
        if (!cancelled &&
            status ==
                AVAssetExportSessionStatus
                    .AVAssetExportSessionStatusCompleted) {
          final tempFile = tempOutputFile;
          if (tempFile == null || !await tempFile.exists()) {
            throw const WatermarkerException(
              'iOS export reported completion, but temp output file is missing.',
            );
          }
          final outFile = File(outputPath);
          if (await outFile.exists()) {
            await outFile.delete();
          }
          await tempFile.rename(outputPath);

          if (!progressController.isClosed) {
            progressController.add(
              VideoWatermarkProgress(progress: 1.0, elapsed: stopwatch.elapsed),
            );
          }

          if (!resultCompleter.isCompleted) {
            final dims = oriented!;
            resultCompleter.complete(
              VideoWatermarkResult(
                outputFile: File(outputPath),
                width: dims.width,
                height: dims.height,
                duration: videoDuration,
                elapsed: stopwatch.elapsed,
              ),
            );
          }
        } else if (cancelled ||
            status ==
                AVAssetExportSessionStatus
                    .AVAssetExportSessionStatusCancelled) {
          await deleteTempFileQuietly();
          if (!resultCompleter.isCompleted) {
            resultCompleter.completeError(
              const VideoWatermarkCancelledException(),
            );
          }
        } else {
          await deleteTempFileQuietly();
          if (!resultCompleter.isCompleted) {
            final detail = errorDescription;
            resultCompleter.completeError(
              WatermarkerException(
                detail == null || detail.isEmpty
                    ? 'iOS video watermark export failed (status: $status).'
                    : 'iOS video watermark export failed: $detail',
                cause: detail,
              ),
            );
          }
        }
      } catch (error, stackTrace) {
        await deleteTempFileQuietly();
        if (!resultCompleter.isCompleted) {
          resultCompleter.completeError(
            error is WatermarkerException
                ? error
                : WatermarkerException(
                    'Failed to finalize iOS video watermark export.',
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
      if (cancelled || finished) return;
      cancelled = true;
      final session = exportSession;
      if (session != null) {
        objc.autoReleasePool(() {
          session.cancelExport();
        });
      }
    }

    () async {
      try {
        if (layers.isEmpty) {
          throw const WatermarkerException(
            'At least one watermark layer is required.',
          );
        }

        final outParent = File(outputPath).parent;
        if (!await outParent.exists()) {
          await outParent.create(recursive: true);
        }
        final ext = options.outputFormat == VideoOutputFormat.mov
            ? 'mov'
            : 'mp4';
        final tempPath =
            '${outParent.path}/.fast_watermark_${DateTime.now().microsecondsSinceEpoch}.$ext';
        tempOutputFile = File(tempPath);
        if (await tempOutputFile!.exists()) {
          await tempOutputFile!.delete();
        }

        final inspected = objc.autoReleasePool(() {
          final inputUrl = objc.NSURL.fileURLWithPath(inputPath.toNSString());
          final asset = AVURLAsset.URLAssetWithURL(inputUrl, options: null);
          final videoTracks = asset.tracksWithMediaType(AVMediaTypeVideo);
          if (videoTracks.count == 0) {
            throw const WatermarkerException(
              'Input video does not contain a video track.',
            );
          }

          final videoTrack = AVAssetTrack.as(videoTracks.objectAtIndex(0));
          final naturalSize = videoTrack.naturalSize;
          final preferredTransform = videoTrack.preferredTransform;
          final nominalFrameRate = videoTrack.nominalFrameRate;
          final trackDuration = videoTrack.timeRange.duration;
          final assetDuration = asset.duration;

          final effectiveDurationCm = _isValidPositiveCMTime(trackDuration)
              ? trackDuration
              : _isValidPositiveCMTime(assetDuration)
              ? assetDuration
              : throw const WatermarkerException(
                  'Input video has invalid or zero duration.',
                );

          final orientedTransform = computeOrientedVideoTransform(
            naturalWidth: naturalSize.width,
            naturalHeight: naturalSize.height,
            a: preferredTransform.a,
            b: preferredTransform.b,
            c: preferredTransform.c,
            d: preferredTransform.d,
            tx: preferredTransform.tx,
            ty: preferredTransform.ty,
            maxDimension: options.maxDimension,
          );

          return (
            asset: asset,
            videoTrack: videoTrack,
            nominalFrameRate: nominalFrameRate,
            videoDurationCm: effectiveDurationCm,
            oriented: orientedTransform,
          );
        });

        oriented = inspected.oriented;
        videoDuration = _cmTimeToDuration(inspected.videoDurationCm);

        if (cancelled) {
          throw const VideoWatermarkCancelledException();
        }

        final cgImageAddr = await renderWatermarkOverlayCgImageAddress(
          width: inspected.oriented.width,
          height: inspected.oriented.height,
          layers: layers,
        );
        overlayCgImage = ffi.Pointer<CGImage>.fromAddress(cgImageAddr);

        if (cancelled) {
          throw const VideoWatermarkCancelledException();
        }

        final session = objc.autoReleasePool(() {
          final comp = AVMutableComposition.composition();
          final compVideoTrack = comp.addMutableTrackWithMediaType(
            AVMediaTypeVideo,
            preferredTrackID: 0,
          );
          if (compVideoTrack == null) {
            throw const WatermarkerException(
              'Failed to create mutable video track on iOS.',
            );
          }

          final fullRange = CMTimeRangeMake(
            kCMTimeZero,
            inspected.videoDurationCm,
          );
          final videoInserted = _insertTrackSafely(
            targetTrack: compVideoTrack,
            timeRange: fullRange,
            sourceTrack: inspected.videoTrack,
            label: 'video',
          );
          if (!videoInserted) {
            throw const WatermarkerException(
              'Failed to insert source video track into composition.',
            );
          }

          if (options.includeAudio) {
            final audioTracks = inspected.asset.tracksWithMediaType(
              AVMediaTypeAudio,
            );
            for (var i = 0; i < audioTracks.count; i++) {
              final audioTrack = AVAssetTrack.as(audioTracks.objectAtIndex(i));
              final audioDuration = audioTrack.timeRange.duration;
              if (!_isValidPositiveCMTime(audioDuration)) {
                continue;
              }
              final clampedDuration = _minCMTime(
                audioDuration,
                inspected.videoDurationCm,
              );
              final compAudioTrack = comp.addMutableTrackWithMediaType(
                AVMediaTypeAudio,
                preferredTrackID: 0,
              );
              if (compAudioTrack == null) {
                throw const WatermarkerException(
                  'Failed to create mutable audio track on iOS.',
                );
              }
              final audioInserted = _insertTrackSafely(
                targetTrack: compAudioTrack,
                timeRange: CMTimeRangeMake(kCMTimeZero, clampedDuration),
                sourceTrack: audioTrack,
                label: 'audio',
              );
              if (!audioInserted) {
                throw const WatermarkerException(
                  'Failed to insert source audio track into composition.',
                );
              }
            }
          }

          final videoComp = AVMutableVideoComposition.videoComposition();
          final renderWidth = inspected.oriented.width.toDouble();
          final renderHeight = inspected.oriented.height.toDouble();

          final renderSizePtr = objc.CGSize.$allocate(
            calloc,
            width: renderWidth,
            height: renderHeight,
          );
          try {
            videoComp.renderSize$1 = renderSizePtr.ref;
          } finally {
            calloc.free(renderSizePtr);
          }

          final effectiveFps =
              (inspected.nominalFrameRate.isFinite &&
                  inspected.nominalFrameRate > 0)
              ? inspected.nominalFrameRate.clamp(1.0, 240.0)
              : 30.0;
          videoComp.frameDuration$1 = CMTimeMake(
            1000,
            (effectiveFps * 1000).round(),
          );

          final instruction =
              AVMutableVideoCompositionInstruction.videoCompositionInstruction();
          instruction.timeRange$1 = fullRange;

          final layerInstruction =
              AVMutableVideoCompositionLayerInstruction.videoCompositionLayerInstructionWithAssetTrack(
                compVideoTrack,
              );
          final transformPtr = CGAffineTransform.$allocate(
            calloc,
            a: inspected.oriented.a,
            b: inspected.oriented.b,
            c: inspected.oriented.c,
            d: inspected.oriented.d,
            tx: inspected.oriented.tx,
            ty: inspected.oriented.ty,
          );
          try {
            layerInstruction.setTransform(
              transformPtr.ref,
              atTime: kCMTimeZero,
            );
          } finally {
            calloc.free(transformPtr);
          }

          instruction.layerInstructions$1 = objc.NSArray.of(<objc.ObjCObject>[
            layerInstruction,
          ]);
          videoComp.instructions$1 = objc.NSArray.of(<objc.ObjCObject>[
            instruction,
          ]);

          CATransaction.begin();
          CATransaction.setDisableActions(true);
          final parentLayer = CALayer.layer();
          final videoLayer = CALayer.layer();
          final overlayLayer = CALayer.layer();
          try {
            final layerRectPtr = calloc<objc.CGRect>()
              ..ref.origin.x = 0.0
              ..ref.origin.y = 0.0
              ..ref.size.width = renderWidth
              ..ref.size.height = renderHeight;
            try {
              parentLayer.frame = layerRectPtr.ref;
              videoLayer.frame = layerRectPtr.ref;
              overlayLayer.frame = layerRectPtr.ref;
            } finally {
              calloc.free(layerRectPtr);
            }

            parentLayer.isGeometryFlipped = true;
            overlayLayer.contentsScale = 1.0;
            overlayLayer.contents = objc.ObjCObject(
              overlayCgImage.cast(),
              retain: true,
              release: true,
            );
            parentLayer.addSublayer(videoLayer);
            parentLayer.addSublayer(overlayLayer);
          } finally {
            CATransaction.commit();
          }

          videoComp.animationTool$1 =
              AVVideoCompositionCoreAnimationTool.videoCompositionCoreAnimationToolWithPostProcessingAsVideoLayer(
                videoLayer,
                inLayer: parentLayer,
              );

          final createdSession = _createExportSession(comp, options);
          final desiredFileType = _resolveOutputFileType(options.outputFormat);
          final desiredFileTypeStr = desiredFileType.toDartString();
          final supportedTypes = createdSession.supportedFileTypes
              .asDart()
              .map((item) => objc.NSString.as(item).toDartString())
              .toSet();
          if (!supportedTypes.contains(desiredFileTypeStr)) {
            throw WatermarkerException(
              'AVAssetExportSession does not support output format '
              '${options.outputFormat.name} ($desiredFileTypeStr).',
            );
          }

          createdSession.outputURL = objc.NSURL.fileURLWithPath(
            tempPath.toNSString(),
          );
          createdSession.outputFileType = desiredFileType;
          createdSession.shouldOptimizeForNetworkUse =
              options.optimizeForNetworkUse;
          createdSession.videoComposition = videoComp;
          return createdSession;
        });

        exportSession = session;

        if (cancelled) {
          throw const VideoWatermarkCancelledException();
        }

        completionCallable =
            ffi.NativeCallable<
              ffi.Void Function(ffi.Pointer<objc.ObjCBlockImpl>)
            >.listener((ffi.Pointer<objc.ObjCBlockImpl> _) {
              unawaited(finalizeExport());
            });
        completionBlockPtr = objc.newPointerBlock(
          completionCallable!.nativeFunction.cast(),
          ffi.nullptr,
        );

        pollTimer = Timer.periodic(options.progressInterval, (_) {
          if (finished) return;
          final status = objc.autoReleasePool(() => session.status);
          switch (status) {
            case AVAssetExportSessionStatus.AVAssetExportSessionStatusUnknown:
            case AVAssetExportSessionStatus.AVAssetExportSessionStatusWaiting:
              if (!progressController.isClosed) {
                progressController.add(
                  VideoWatermarkProgress(
                    progress: 0.0,
                    elapsed: stopwatch.elapsed,
                    isIndeterminate: true,
                  ),
                );
              }
            case AVAssetExportSessionStatus.AVAssetExportSessionStatusExporting:
              final p = objc.autoReleasePool(
                () => session.progress.clamp(0.0, 1.0).toDouble(),
              );
              if (!progressController.isClosed) {
                progressController.add(
                  VideoWatermarkProgress(
                    progress: p,
                    elapsed: stopwatch.elapsed,
                  ),
                );
              }
            case AVAssetExportSessionStatus.AVAssetExportSessionStatusCompleted:
            case AVAssetExportSessionStatus.AVAssetExportSessionStatusFailed:
            case AVAssetExportSessionStatus.AVAssetExportSessionStatusCancelled:
              pollTimer?.cancel();
              pollTimer = null;
              // Allow the native completion block to run and close safely;
              // fall back only if AVFoundation never delivers the block.
              fallbackTimer ??= Timer(const Duration(seconds: 1), () {
                unawaited(finalizeExport());
              });
          }
        });

        _sendExportAsynchronously(
          session.ref.pointer,
          _selExportAsynchronously,
          completionBlockPtr,
        );
      } catch (error, stackTrace) {
        if (!finished) {
          finished = true;
          releaseNativeResources();
          await deleteTempFileQuietly();
          if (!resultCompleter.isCompleted) {
            if (cancelled && error is! VideoWatermarkCancelledException) {
              resultCompleter.completeError(
                const VideoWatermarkCancelledException(),
              );
            } else if (error is WatermarkerException) {
              resultCompleter.completeError(error, stackTrace);
            } else {
              resultCompleter.completeError(
                WatermarkerException(
                  'Failed to compose video watermark on iOS.',
                  cause: error,
                ),
                stackTrace,
              );
            }
          }
          if (!progressController.isClosed) {
            await progressController.close();
          }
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

bool _insertTrackSafely({
  required AVMutableCompositionTrack targetTrack,
  required CMTimeRange timeRange,
  required AVAssetTrack sourceTrack,
  required String label,
}) {
  try {
    return targetTrack.insertTimeRange(
      timeRange,
      ofTrack: sourceTrack,
      atTime: kCMTimeZero,
    );
  } on objc.NSErrorException catch (error) {
    throw WatermarkerException(
      'Failed to insert $label track into composition: $error',
      cause: error,
    );
  }
}

AVAssetExportSession _createExportSession(
  AVAsset asset,
  VideoWatermarkOptions options,
) {
  final preferredPreset = switch (options.codec) {
    VideoOutputCodec.hevc => AVAssetExportPresetHEVCHighestQuality,
    VideoOutputCodec.h264 => switch (options.qualityPreset) {
      VideoQualityPreset.low => AVAssetExportPresetLowQuality,
      VideoQualityPreset.medium => AVAssetExportPresetMediumQuality,
      VideoQualityPreset.high => AVAssetExportPresetHighestQuality,
    },
  };

  var session = AVAssetExportSession.exportSessionWithAsset(
    asset,
    presetName: preferredPreset,
  );
  if (session == null && options.codec == VideoOutputCodec.hevc) {
    session = AVAssetExportSession.exportSessionWithAsset(
      asset,
      presetName: AVAssetExportPresetHighestQuality,
    );
  }
  if (session == null) {
    throw const WatermarkerException(
      'Failed to create AVAssetExportSession for video watermark export.',
    );
  }
  return session;
}

objc.NSString _resolveOutputFileType(VideoOutputFormat format) {
  return switch (format) {
    VideoOutputFormat.mp4 => AVFileTypeMPEG4,
    VideoOutputFormat.mov => AVFileTypeQuickTimeMovie,
  };
}

bool _isValidPositiveCMTime(CMTime time) {
  const validFlag = CMTimeFlags.kCMTimeFlags_Valid;
  const nonFiniteMask =
      CMTimeFlags.kCMTimeFlags_Indefinite |
      CMTimeFlags.kCMTimeFlags_PositiveInfinity |
      CMTimeFlags.kCMTimeFlags_NegativeInfinity;
  return (time.flags & validFlag) != 0 &&
      (time.flags & nonFiniteMask) == 0 &&
      time.timescale > 0 &&
      time.value > 0;
}

CMTime _minCMTime(CMTime a, CMTime b) {
  final lhs = BigInt.from(a.value) * BigInt.from(b.timescale);
  final rhs = BigInt.from(b.value) * BigInt.from(a.timescale);
  return lhs <= rhs ? a : b;
}

Duration _cmTimeToDuration(CMTime time) {
  if (!_isValidPositiveCMTime(time)) {
    return Duration.zero;
  }
  final micros =
      ((BigInt.from(time.value) * BigInt.from(1000000)) ~/
              BigInt.from(time.timescale))
          .toInt();
  return Duration(microseconds: micros);
}
