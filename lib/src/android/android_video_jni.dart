import 'package:jni/jni.dart';

import '../watermarker_exception.dart';
import 'android_bindings.g.dart';

/// Probed source video metadata returned by `FastWatermarkVideoHelper.probeVideo`.
typedef AndroidVideoProbe = ({
  int rawWidth,
  int rawHeight,
  int rotationDegrees,
  int durationMs,
});

/// Direct JNI bindings for `dev.fastwatermark.FastWatermarkVideoHelper`.
abstract final class AndroidVideoJni {
  static const int statusRunning = 0;
  static const int statusCompleted = 1;
  static const int statusFailed = 2;
  static const int statusCancelled = 3;

  static final JClass _class = JClass.forName(
    r'dev/fastwatermark/FastWatermarkVideoHelper',
  );

  static final JStaticMethodId _idProbeVideo = _class.staticMethodId(
    r'probeVideo',
    r'(Ljava/lang/String;)[J',
  );

  static final JStaticMethodId _idStartSession = _class.staticMethodId(
    r'startSession',
    r'(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;Landroid/graphics/Bitmap;Ljava/lang/String;IIZIZI)J',
  );

  static final JStaticMethodId _idGetStatus = _class.staticMethodId(
    r'getStatus',
    r'(J)I',
  );

  static final JStaticMethodId _idGetProgress = _class.staticMethodId(
    r'getProgress',
    r'(J)I',
  );

  static final JStaticMethodId _idGetErrorMessage = _class.staticMethodId(
    r'getErrorMessage',
    r'(J)Ljava/lang/String;',
  );

  static final JStaticMethodId _idCancelSession = _class.staticMethodId(
    r'cancelSession',
    r'(J)V',
  );

  static final JStaticMethodId _idDisposeSession = _class.staticMethodId(
    r'disposeSession',
    r'(J)V',
  );

  /// Probes [inputPath] using Android's `MediaMetadataRetriever`.
  static AndroidVideoProbe probeVideo(String inputPath) {
    return using<AndroidVideoProbe>((arena) {
      final jInputPath = inputPath.toJString()..releasedBy(arena);
      final probeArray = _idProbeVideo.call(_class, JLongArray.type, <dynamic>[
        jInputPath,
      ])..releasedBy(arena);
      if (probeArray.length < 4) {
        throw const WatermarkerException(
          'Unexpected video probe array length on Android.',
        );
      }
      return (
        rawWidth: probeArray[0],
        rawHeight: probeArray[1],
        rotationDegrees: probeArray[2],
        durationMs: probeArray[3],
      );
    });
  }

  /// Starts a Media3 `Transformer` session and returns its native session ID.
  static int startSession({
    required JObject context,
    required String inputPath,
    required String outputPath,
    required Bitmap overlayBitmap,
    required String videoMimeType,
    required int targetWidth,
    required int targetHeight,
    required bool applyPresentationScale,
    required int bitrateBps,
    required bool includeAudio,
    required int pollIntervalMs,
  }) {
    return using<int>((arena) {
      final jInputPath = inputPath.toJString()..releasedBy(arena);
      final jOutputPath = outputPath.toJString()..releasedBy(arena);
      final jVideoMimeType = videoMimeType.toJString()..releasedBy(arena);
      return _idStartSession.call(_class, jlong.type, <dynamic>[
        context,
        jInputPath,
        jOutputPath,
        overlayBitmap,
        jVideoMimeType,
        JValueInt(targetWidth),
        JValueInt(targetHeight),
        applyPresentationScale,
        JValueInt(bitrateBps),
        includeAudio,
        JValueInt(pollIntervalMs),
      ]);
    });
  }

  /// Returns the current session status code.
  static int getStatus(int sessionId) {
    return _idGetStatus.call(_class, jint.type, <dynamic>[sessionId]);
  }

  /// Returns the current percentage `[0, 100]`, or `-1` when indeterminate.
  static int getProgress(int sessionId) {
    return _idGetProgress.call(_class, jint.type, <dynamic>[sessionId]);
  }

  /// Returns the failure message for [sessionId], if any.
  static String? getErrorMessage(int sessionId) {
    final jMessage = _idGetErrorMessage.callNullable(
      _class,
      JString.type,
      <dynamic>[sessionId],
    );
    if (jMessage == null) {
      return null;
    }
    return jMessage.toDartString(releaseOriginal: true);
  }

  /// Requests cancellation of the active session [sessionId].
  static void cancelSession(int sessionId) {
    _idCancelSession.call(_class, jvoid.type, <dynamic>[sessionId]);
  }

  /// Removes [sessionId] from the native registry and triggers cleanup if still
  /// running.
  static void disposeSession(int sessionId) {
    _idDisposeSession.call(_class, jvoid.type, <dynamic>[sessionId]);
  }
}
