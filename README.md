# fast_watermark

Production-grade native **image and video** watermarking for Flutter on **Android** and **iOS** with **zero FFmpeg bloat**, **zero platform channels**, **zero Kotlin/Swift glue**, and **single-pass multi-layer compositing**.

Built directly on [`package:jni`](https://pub.dev/packages/jni) / [`package:jni_flutter`](https://pub.dev/packages/jni_flutter) (Android `Bitmap` + `Canvas` + `StaticLayout` for images; Media3 `Transformer` + OpenGL for video) and [`package:objective_c`](https://pub.dev/packages/objective_c) / `dart:ffi` (iOS `CoreGraphics` + `ImageIO` for images; `AVFoundation` + `CoreGraphics` for video), `fast_watermark` keeps 48MP photos and HD/4K videos off the Dart isolate heap and streams files straight through OS hardware pipelines.

## Why `fast_watermark`?

| Capability | `fast_watermark` | `watermark_kit` | `image_watermark` |
| --- | --- | --- | --- |
| **Native Architecture** | Direct `jni` + `objective_c` FFI (zero method channels, zero Kotlin/Swift glue) | MethodChannel + Swift/Kotlin plugin | Pure-Dart `package:image` CPU decode/draw/encode |
| **Video Watermarking (0.2.0)** | Hardware Media3 Transformer + AVFoundation (zero FFmpeg binary bloat) | Not supported / separate tools | Not supported |
| **File-to-File Streaming** | `composeFile`, `composeBatch`, `composeVideo`, `startComposeVideo` | Partial / bytes-first | Bytes-only in Dart |
| **48MP & Video `maxDimension` Scaling** | Hardware subsampled image decode + even-aligned video downscaling | Manual resize after decode | Full-res Dart decode first |
| **Multi-line OS Typography + Scrims** | Native `StaticLayout` / `NSAttributedString`, alignment, scrim pills, shadow, stroke | Basic text | Bitmap font only |
| **Diagonal KYC Tiling** | `TiledWatermarkLayer` & `WatermarkPresets.kycTiled` (staggered, corner-covering) | Manual | Manual |
| **EXIF & Color Management** | `ExifPolicy.preserve` / `strip` + Display P3 color space preservation | Stripped / basic | Stripped (sRGB only) |

## Supported Platforms & Requirements

- **Android** (direct JNI native interop + AndroidX Media3) and **iOS** (direct Objective-C / FFI native interop + AVFoundation).
- Calling `Watermarker` on desktop or web without a custom `WatermarkerEngine` / `VideoWatermarkerEngine` throws `UnsupportedError`.
- **Flutter**: `>=3.38.0` | **Dart SDK**: `^3.10.0`

## Installation

```yaml
dependencies:
  fast_watermark: ^0.2.0
```

```sh
flutter pub get
```

Import the package:

```dart
import 'package:fast_watermark/fast_watermark.dart';
```

### Android Media3 Version Override

On Android, `fast_watermark` uses AndroidX Media3 for hardware-accelerated video watermarking. If another plugin in your app (such as `video_player` or `media_kit`) pins a different Media3 release and causes a Gradle dependency conflict, align the version in your app's root `android/build.gradle` or `android/build.gradle.kts`:

**Groovy (`android/build.gradle`):**

```groovy
ext {
    // Either property is supported; fastWatermarkMedia3Version takes precedence.
    fastWatermarkMedia3Version = "1.5.1"
    // or: media3Version = "1.5.1"
}
```

**Kotlin DSL (`android/build.gradle.kts`):**

```kotlin
extra["fastWatermarkMedia3Version"] = "1.5.1"
// or: extra["media3Version"] = "1.5.1"
```

## Quick Start

### 1. Text Watermark (Image)

```dart
final watermarker = Watermarker();
final result = await watermarker.addTextWatermark(
  imageBytes: photoBytes,
  text: '© Acme Studio\n2026-04-12',
  options: const TextWatermarkOptions(
    fontSizeFraction: 0.032,
    bold: true,
    background: WatermarkBackgroundStyle(),
  ),
);
```

### 2. PNG / WebP Image Watermark (Image)

```dart
final watermarker = Watermarker();
final result = await watermarker.addImageWatermark(
  imageBytes: photoBytes,
  watermarkBytes: logoPngOrWebpBytes,
  options: const ImageWatermarkOptions(
    widthFraction: 0.22,
    opacity: 0.85,
    rotationDegrees: -12,
    position: WatermarkPosition.bottomRight,
  ),
);
```

### 3. KYC Diagonal Tiled Anti-Crop Stamp

```dart
final watermarker = Watermarker();
final result = await watermarker.compose(
  imageBytes: idCardBytes,
  layers: WatermarkPresets.kycTiled(
    text: 'FOR KYC VERIFICATION ONLY',
    angleDegrees: -30,
    horizontalSpacing: 120,
    verticalSpacing: 120,
    stagger: true,
  ),
  options: const WatermarkComposeOptions(
    maxDimension: 2048,
    exifPolicy: ExifPolicy.strip,
  ),
);
```

### 4. Proof-of-Delivery Telemetry Info Card

```dart
final watermarker = Watermarker();
final result = await watermarker.compose(
  imageBytes: deliveryPhotoBytes,
  layers: WatermarkPresets.infoCard(
    lines: const [
      '2026-04-12 14:32:18 UTC',
      '37.7749° N, 122.4194° W',
      'Job ID: POD-84920',
    ],
    logoBytes: companyLogoPngBytes,
    position: WatermarkPosition.bottomLeft,
    logoPosition: WatermarkPosition.topRight,
  ),
  options: const WatermarkComposeOptions(
    maxDimension: 2048,
    exifPolicy: ExifPolicy.preserve,
  ),
);
```

### 5. File-to-File Multi-Layer `composeFile` & `composeBatch`

Stream large photos directly on the native side without copying raw bytes into Dart memory:

```dart
final watermarker = Watermarker();
final layers = [
  ...WatermarkPresets.kycTiled(text: 'CONFIDENTIAL'),
  ...WatermarkPresets.brandStamp(
    logoBytes: logoPngBytes,
    caption: 'Verified Capture',
  ),
];

await watermarker.composeFile(
  inputPath: '/path/to/raw_48mp.jpg',
  outputPath: '/path/to/watermarked.jpg',
  layers: layers,
  options: const WatermarkComposeOptions(
    maxDimension: 2048,
    quality: 90,
    exifPolicy: ExifPolicy.preserve,
  ),
);

final outputs = await watermarker.composeBatch(
  items: [
    (inputPath: '/tmp/photo_1.jpg', outputPath: '/tmp/out_1.jpg'),
    (inputPath: '/tmp/photo_2.jpg', outputPath: '/tmp/out_2.jpg'),
  ],
  layers: layers,
);
```

### 6. Video Watermarking with Progress & Cancellation (`composeVideo` & `startComposeVideo`)

Composite the exact same `WatermarkLayer`s and `WatermarkPresets` onto video files using hardware-accelerated encoding, live progress updates, and cooperative cancellation:

```dart
final watermarker = Watermarker();
final cancelToken = VideoWatermarkCancelToken();

// Option A: Await completion with an onProgress callback.
final result = await watermarker.composeVideo(
  inputPath: '/path/to/input.mp4',
  outputPath: '/path/to/output.mp4',
  layers: WatermarkPresets.infoCard(
    lines: const ['2026-12-10 12:00 UTC', 'Job ID: VID-1042'],
    logoBytes: logoPngBytes,
  ),
  options: const VideoWatermarkOptions(
    codec: VideoOutputCodec.h264,
    qualityPreset: VideoQualityPreset.high,
    maxDimension: 1280,
    includeAudio: true,
  ),
  onProgress: (progress) {
    print('Exporting: ${progress.percentage}% (${progress.elapsed.inMilliseconds} ms)');
  },
  cancelToken: cancelToken,
);

print('Saved ${result.width}x${result.height} video to ${result.outputFile.path}');
```

Or use `startComposeVideo` for a `VideoWatermarkTask` handle with a broadcast `progress` stream and `cancel()` method:

```dart
final task = watermarker.startComposeVideo(
  inputPath: '/path/to/input.mp4',
  outputPath: '/path/to/output.mp4',
  layers: [
    const TextWatermarkLayer(
      text: '© Acme Studio',
      background: WatermarkBackgroundStyle(),
    ),
  ],
  options: const VideoWatermarkOptions(
    codec: VideoOutputCodec.hevc,
    qualityPreset: VideoQualityPreset.medium,
  ),
  cancelToken: cancelToken,
);

final sub = task.progress.listen((progress) {
  print('${progress.percentage}%');
});

try {
  final result = await task.result;
  print('Done in ${result.elapsed.inMilliseconds} ms');
} on VideoWatermarkCancelledException {
  print('Export cancelled by user');
} finally {
  await sub.cancel();
}
```

Convenience single-layer video helpers are also available: `addTextWatermarkToVideo`, `addImageWatermarkToVideo`, and `addImageWatermarkFileToVideo`.

## Key API Highlights

- **`WatermarkPosition` & `WatermarkCustomPosition`**: 9 corner/edge presets with pixel margins, or `WatermarkCustomPosition.normalized(...)` / `WatermarkCustomPosition.pixels(...)` overrides.
- **`WatermarkTextAlign`, `WatermarkBackgroundStyle`, `WatermarkShadow`, `WatermarkStroke`**: Multi-line text layout with translucent scrim pills, drop shadows, and glyph outlines.
- **`WatermarkComposeOptions`**: Configure image `outputFormat` (`jpeg` / `png`), `quality` (`0..100`), `maxDimension` hardware downsampling (never upscales), `exifPolicy` (`ExifPolicy.preserve` or `ExifPolicy.strip`), and `runInIsolate`.
- **`VideoWatermarkOptions`, `VideoWatermarkProgress`, `VideoWatermarkResult`, `VideoWatermarkCancelToken`, `VideoWatermarkTask`**: Configure `outputFormat` (`VideoOutputFormat.mp4` / `mov`), `codec` (`VideoOutputCodec.h264` / `hevc`), `qualityPreset` (`low` / `medium` / `high`), `bitrateBps`, even-aligned `maxDimension` (`>= 2`), `includeAudio`, `optimizeForNetworkUse`, and `progressInterval`.
- **`WatermarkPresets`**: Ready-to-compose builders for `kycTiled`, `infoCard`, and `brandStamp` across both photos and videos.
- **Validation & Exceptions**: Invalid parameters throw `ArgumentError`; missing files throw `FileSystemException`; cancelled exports throw `VideoWatermarkCancelledException`; native decode/draw/encode failures throw `WatermarkerException`.

## Example App

See `example/lib/main.dart` for a complete Material 3 playground featuring a **Photo / Video** media switcher, Camera / Video Recorder & File Picker input, all 4 watermark modes (`Text`, `Image`, `KYC Tiled`, `Info Card`), photo & video pipeline controls (`Codec`, `Quality`, `Max Dimension`, `Keep Audio`, `EXIF Policy`), live video export progress with cancellation, and side-by-side before/after previews with resolution, duration, and latency reporting.
