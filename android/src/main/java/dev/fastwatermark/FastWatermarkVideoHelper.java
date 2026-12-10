package dev.fastwatermark;

import android.content.Context;
import android.graphics.Bitmap;
import android.media.MediaMetadataRetriever;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import androidx.annotation.OptIn;
import androidx.media3.common.Effect;
import androidx.media3.common.MediaItem;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.effect.BitmapOverlay;
import androidx.media3.effect.OverlayEffect;
import androidx.media3.effect.Presentation;
import androidx.media3.transformer.Composition;
import androidx.media3.transformer.DefaultEncoderFactory;
import androidx.media3.transformer.EditedMediaItem;
import androidx.media3.transformer.Effects;
import androidx.media3.transformer.ExportException;
import androidx.media3.transformer.ExportResult;
import androidx.media3.transformer.ProgressHolder;
import androidx.media3.transformer.Transformer;
import androidx.media3.transformer.VideoEncoderSettings;
import com.google.common.collect.ImmutableList;
import java.io.File;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.atomic.AtomicReference;

/**
 * Pure-Java Media3 Transformer helper invoked directly from Dart via JNI.
 */
@OptIn(markerClass = UnstableApi.class)
@SuppressWarnings("UnsafeOptInUsageError")
public final class FastWatermarkVideoHelper {
  private static final String TAG = "FastWatermarkVideo";
  public static final int STATUS_RUNNING = 0;
  public static final int STATUS_COMPLETED = 1;
  public static final int STATUS_FAILED = 2;
  public static final int STATUS_CANCELLED = 3;

  private static final ConcurrentHashMap<Long, FastWatermarkVideoHelper> SESSIONS =
      new ConcurrentHashMap<>();
  private static final AtomicLong NEXT_ID = new AtomicLong(1);

  private final Handler mainHandler = new Handler(Looper.getMainLooper());
  private final AtomicInteger status = new AtomicInteger(STATUS_RUNNING);
  private final AtomicInteger progressPercent = new AtomicInteger(-1);
  private final AtomicReference<String> errorMessage = new AtomicReference<>(null);
  private final AtomicBoolean cancelledRequested = new AtomicBoolean(false);
  private final AtomicBoolean bitmapRecycled = new AtomicBoolean(false);

  private final Bitmap overlayBitmap;
  private final String outputPath;
  private Transformer transformer;
  private Runnable progressRunnable;

  private FastWatermarkVideoHelper(Bitmap overlayBitmap, String outputPath) {
    this.overlayBitmap = overlayBitmap;
    this.outputPath = outputPath;
  }

  /**
   * Probes [inputPath] using {@link MediaMetadataRetriever} and returns
   * {@code [rawWidth, rawHeight, rotationDegrees, durationMs]}.
   */
  public static long[] probeVideo(String inputPath) {
    MediaMetadataRetriever retriever = new MediaMetadataRetriever();
    try {
      retriever.setDataSource(inputPath);
      long width =
          parseLongOrDefault(
              retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH), 0L);
      long height =
          parseLongOrDefault(
              retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT), 0L);
      long rotation =
          parseLongOrDefault(
              retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION), 0L);
      long durationMs =
          parseLongOrDefault(
              retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION), 0L);
      if (width <= 0 || height <= 0) {
        throw new IllegalArgumentException(
            "Unable to determine video dimensions for input: " + inputPath);
      }
      return new long[] {width, height, rotation, Math.max(0L, durationMs)};
    } finally {
      try {
        retriever.release();
      } catch (Exception ignored) {
      }
    }
  }

  /**
   * Registers and schedules a Media3 {@link Transformer} watermarking session on the main looper.
   * Ownership of {@code overlayBitmap} transfers to this helper, which recycles it on completion,
   * failure, or cancellation.
   */
  public static long startSession(
      Context context,
      String inputPath,
      String outputPath,
      Bitmap overlayBitmap,
      String videoMimeType,
      int targetWidth,
      int targetHeight,
      boolean applyPresentationScale,
      int bitrateBps,
      boolean includeAudio,
      int pollIntervalMs) {
    final Context appContext =
        context.getApplicationContext() != null ? context.getApplicationContext() : context;
    final long sessionId = NEXT_ID.getAndIncrement();
    final FastWatermarkVideoHelper session =
        new FastWatermarkVideoHelper(overlayBitmap, outputPath);
    SESSIONS.put(sessionId, session);
    session.postStart(
        appContext,
        inputPath,
        videoMimeType,
        targetWidth,
        targetHeight,
        applyPresentationScale,
        bitrateBps,
        includeAudio,
        Math.max(25, pollIntervalMs));
    return sessionId;
  }

  public static int getStatus(long sessionId) {
    FastWatermarkVideoHelper session = SESSIONS.get(sessionId);
    return session != null ? session.status.get() : STATUS_FAILED;
  }

  public static int getProgress(long sessionId) {
    FastWatermarkVideoHelper session = SESSIONS.get(sessionId);
    return session != null ? session.progressPercent.get() : -1;
  }

  public static String getErrorMessage(long sessionId) {
    FastWatermarkVideoHelper session = SESSIONS.get(sessionId);
    return session != null ? session.errorMessage.get() : "Video watermark session not found.";
  }

  public static void cancelSession(long sessionId) {
    FastWatermarkVideoHelper session = SESSIONS.get(sessionId);
    if (session != null) {
      session.requestCancel();
    }
  }

  public static void disposeSession(long sessionId) {
    FastWatermarkVideoHelper session = SESSIONS.remove(sessionId);
    if (session != null && session.status.get() == STATUS_RUNNING) {
      session.requestCancel();
    }
  }

  private void postStart(
      Context appContext,
      String inputPath,
      String videoMimeType,
      int targetWidth,
      int targetHeight,
      boolean applyPresentationScale,
      int bitrateBps,
      boolean includeAudio,
      int clampedPollIntervalMs) {
    mainHandler.post(
        () -> {
          if (cancelledRequested.get() || status.get() == STATUS_CANCELLED) {
            status.compareAndSet(STATUS_RUNNING, STATUS_CANCELLED);
            safeRecycleBitmap();
            return;
          }
          try {
            ImmutableList.Builder<Effect> videoEffects = new ImmutableList.Builder<>();
            if (applyPresentationScale) {
              // Downscale before applying the overlay so the watermark renders at crisp target
              // resolution instead of being scaled together with the source frames.
              videoEffects.add(
                  Presentation.createForWidthAndHeight(
                      targetWidth, targetHeight, Presentation.LAYOUT_SCALE_TO_FIT));
            }
            BitmapOverlay overlay = BitmapOverlay.createStaticBitmapOverlay(overlayBitmap);
            videoEffects.add(new OverlayEffect(ImmutableList.of(overlay)));

            MediaItem mediaItem = MediaItem.fromUri(Uri.fromFile(new File(inputPath)));
            EditedMediaItem editedMediaItem =
                new EditedMediaItem.Builder(mediaItem)
                    .setRemoveAudio(!includeAudio)
                    .setEffects(new Effects(ImmutableList.of(), videoEffects.build()))
                    .build();

            DefaultEncoderFactory.Builder encoderFactoryBuilder =
                new DefaultEncoderFactory.Builder(appContext).setEnableFallback(true);
            if (bitrateBps > 0) {
              encoderFactoryBuilder.setRequestedVideoEncoderSettings(
                  new VideoEncoderSettings.Builder().setBitrate(bitrateBps).build());
            }

            Transformer builtTransformer =
                new Transformer.Builder(appContext)
                    .setVideoMimeType(videoMimeType)
                    .setEncoderFactory(encoderFactoryBuilder.build())
                    .addListener(
                        new Transformer.Listener() {
                          @Override
                          public void onCompleted(
                              Composition composition, ExportResult exportResult) {
                            if (cancelledRequested.get()
                                || status.get() == STATUS_CANCELLED) {
                              stopProgressPolling();
                              deletePartialOutput();
                              safeRecycleBitmap();
                              return;
                            }
                            if (status.compareAndSet(STATUS_RUNNING, STATUS_COMPLETED)) {
                              progressPercent.set(100);
                            }
                            stopProgressPolling();
                            safeRecycleBitmap();
                          }

                          @Override
                          public void onError(
                              Composition composition,
                              ExportResult exportResult,
                              ExportException exportException) {
                            if (cancelledRequested.get()
                                || status.get() == STATUS_CANCELLED) {
                              stopProgressPolling();
                              deletePartialOutput();
                              safeRecycleBitmap();
                              return;
                            }
                            String message = exportException.getMessage();
                            if (message == null || message.isEmpty()) {
                              message = exportException.toString();
                            }
                            Log.e(TAG, "Media3 Transformer export failed: " + message, exportException);
                            errorMessage.compareAndSet(null, message);
                            status.compareAndSet(STATUS_RUNNING, STATUS_FAILED);
                            stopProgressPolling();
                            safeRecycleBitmap();
                          }
                        })
                    .build();

            this.transformer = builtTransformer;
            builtTransformer.start(editedMediaItem, outputPath);

            final ProgressHolder progressHolder = new ProgressHolder();
            this.progressRunnable =
                new Runnable() {
                  @Override
                  public void run() {
                    if (cancelledRequested.get() || status.get() != STATUS_RUNNING) {
                      return;
                    }
                    Transformer active = FastWatermarkVideoHelper.this.transformer;
                    if (active == null) {
                      return;
                    }
                    int state = active.getProgress(progressHolder);
                    if (state == Transformer.PROGRESS_STATE_AVAILABLE) {
                      progressPercent.set(
                          Math.max(0, Math.min(100, progressHolder.progress)));
                    } else if (state == Transformer.PROGRESS_STATE_WAITING_FOR_AVAILABILITY
                        || state == Transformer.PROGRESS_STATE_UNAVAILABLE) {
                      progressPercent.set(-1);
                    } else if (state == Transformer.PROGRESS_STATE_NOT_STARTED) {
                      return;
                    }
                    mainHandler.postDelayed(this, clampedPollIntervalMs);
                  }
                };
            mainHandler.post(this.progressRunnable);
          } catch (Throwable t) {
            String message = t.getMessage();
            if (message == null || message.isEmpty()) {
              message = t.toString();
            }
            Log.e(TAG, "Failed to start Media3 Transformer session: " + message, t);
            errorMessage.compareAndSet(null, message);
            status.compareAndSet(STATUS_RUNNING, STATUS_FAILED);
            stopProgressPolling();
            safeRecycleBitmap();
          }
        });
  }

  private void requestCancel() {
    cancelledRequested.set(true);
    mainHandler.post(
        () -> {
          boolean transitioned = status.compareAndSet(STATUS_RUNNING, STATUS_CANCELLED);
          if (!transitioned && status.get() != STATUS_CANCELLED) {
            return;
          }
          stopProgressPolling();
          if (transformer != null) {
            try {
              transformer.cancel();
            } catch (Exception ignored) {
            }
            transformer = null;
          }
          deletePartialOutput();
          safeRecycleBitmap();
        });
  }

  private void stopProgressPolling() {
    if (progressRunnable != null) {
      mainHandler.removeCallbacks(progressRunnable);
      progressRunnable = null;
    }
  }

  private void deletePartialOutput() {
    if (outputPath == null || outputPath.isEmpty()) {
      return;
    }
    try {
      File file = new File(outputPath);
      if (file.exists()) {
        //noinspection ResultOfMethodCallIgnored
        file.delete();
      }
    } catch (Exception ignored) {
    }
  }

  private void safeRecycleBitmap() {
    if (bitmapRecycled.compareAndSet(false, true) && overlayBitmap != null) {
      try {
        if (!overlayBitmap.isRecycled()) {
          overlayBitmap.recycle();
        }
      } catch (Exception ignored) {
      }
    }
  }

  private static long parseLongOrDefault(String value, long defaultValue) {
    if (value == null) {
      return defaultValue;
    }
    String trimmed = value.trim();
    if (trimmed.isEmpty()) {
      return defaultValue;
    }
    try {
      return Long.parseLong(trimmed);
    } catch (NumberFormatException ignored) {
      return defaultValue;
    }
  }
}
