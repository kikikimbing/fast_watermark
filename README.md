# fast_watermark

Production-grade native image watermarking for Flutter on **Android** and **iOS** with **zero platform channels**, **zero Kotlin/Swift glue**, and **single-pass multi-layer compositing**.

Built directly on [`package:jni`](https://pub.dev/packages/jni) / [`package:jni_flutter`](https://pub.dev/packages/jni_flutter) (Android `Bitmap` + `Canvas` + `StaticLayout`) and [`package:objective_c`](https://pub.dev/packages/objective_c) / `dart:ffi` (iOS `CoreGraphics` + `ImageIO`), `fast_watermark` keeps 48MP camera photos off the Dart isolate heap and streams files straight through OS hardware pipelines.

## Why `fast_watermark`?

| Capability | `fast_watermark` | `watermark_kit` | `image_watermark` |
| --- | --- | --- | --- |
| **Native Architecture** | Direct `jni` + `objective_c` FFI (zero method channels, zero Kotlin/Swift glue) | MethodChannel + Swift/Kotlin plugin | Pure-Dart `package:image` CPU decode/draw/encode |
| **File-to-File Streaming** | `composeFile` & `composeBatch` (never loads 48MP bytes into Dart) | Partial / bytes-first | Bytes-only in Dart |
| **48MP `maxDimension` Downsampling** | Hardware subsampled decode (`inSampleSize` / `CGImageSourceCreateThumbnailAtIndex`) | Manual resize after decode | Full-res Dart decode first |
| **Multi-line OS Typography + Scrims** | Native `StaticLayout` / `NSAttributedString`, alignment, scrim pills, shadow, stroke | Basic text | Bitmap font only |
| **Diagonal KYC Tiling** | `TiledWatermarkLayer` & `WatermarkPresets.kycTiled` (staggered, corner-covering) | Manual | Manual |
| **EXIF & Color Management** | `ExifPolicy.preserve` / `strip` + Display P3 color space preservation | Stripped / basic | Stripped (sRGB only) |

## Supported Platforms & Requirements

- **Android** (direct JNI native interop) and **iOS** (direct Objective-C / FFI native interop).
- Calling `Watermarker` on desktop or web without a custom `WatermarkerEngine` throws `UnsupportedError`.
- **Flutter**: `>=3.38.0` | **Dart SDK**: `^3.10.0`

## Installation

```yaml
dependencies:
  fast_watermark: ^0.1.0
```

```sh
flutter pub get
```

Import the package:

```dart
import 'package:fast_watermark/fast_watermark.dart';
```

## Quick Start

### 1. Text Watermark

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

### 2. PNG / WebP Image Watermark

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

## Key API Highlights

- **`WatermarkPosition` & `WatermarkCustomPosition`**: 9 corner/edge presets with pixel margins, or `WatermarkCustomPosition.normalized(...)` / `WatermarkCustomPosition.pixels(...)` overrides.
- **`WatermarkTextAlign`, `WatermarkBackgroundStyle`, `WatermarkShadow`, `WatermarkStroke`**: Multi-line text layout with translucent scrim pills, drop shadows, and glyph outlines.
- **`WatermarkComposeOptions`**: Configure `outputFormat` (`jpeg` / `png`), `quality` (`0..100`), `maxDimension` hardware downsampling (never upscales), `exifPolicy` (`ExifPolicy.preserve` or `ExifPolicy.strip`), and `runInIsolate`.
- **`WatermarkPresets`**: Ready-to-compose builders for `kycTiled`, `infoCard`, and `brandStamp`.
- **Validation & Exceptions**: Invalid parameters throw `ArgumentError`; missing files throw `FileSystemException`; native decode/draw/encode failures throw `WatermarkerException`.

## Example App

See `example/lib/main.dart` for a complete Material 3 playground featuring Camera & File Picker input, all 4 watermark modes (`Text`, `Image`, `KYC Tiled`, `Info Card`), `Max Dimension` downsampling, `EXIF Policy` toggle, and live latency (`ms`) + output size reporting.
