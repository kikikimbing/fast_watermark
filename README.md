# watermarker

A Flutter package for rendering text and image (PNG / WebP) watermarks onto images on Android and iOS using direct native interop (`jni` / `jni_flutter` on Android and `objective_c` / `ffi` on iOS).

## Supported Platforms

- **Android** (via direct JNI native interop)
- **iOS** (via direct Objective-C / FFI native interop)

Calling `Watermarker` on unsupported platforms without a custom `WatermarkerEngine` throws `UnsupportedError`.

## Requirements

- **Flutter**: `>=3.38.0`
- **Dart SDK**: `^3.10.0`

## Installation

Add `watermarker` to your `pubspec.yaml`:

```yaml
dependencies:
  watermarker: ^0.0.1
```

Then fetch packages:

```sh
flutter pub get
```

## Usage

### Text watermark

```dart
import 'dart:typed_data';
import 'dart:ui';

import 'package:watermarker/watermarker.dart';

Future<Uint8List> applyTextWatermark(Uint8List imageBytes) async {
  final watermarker = Watermarker();

  return watermarker.addTextWatermark(
    imageBytes: imageBytes,
    text: '© Watermarker',
    options: const TextWatermarkOptions(
      fontSize: 36.0,
      color: Color(0xCCFFFFFF),
      position: WatermarkPosition.bottomRight,
      marginX: 24.0,
      marginY: 24.0,
      bold: true,
      outputFormat: WatermarkOutputFormat.jpeg,
      quality: 90,
    ),
  );
}
```

### PNG / WebP image watermark

```dart
import 'dart:typed_data';

import 'package:watermarker/watermarker.dart';

Future<Uint8List> applyLogoWatermark(
  Uint8List imageBytes,
  Uint8List pngOrWebpBytes,
) async {
  final watermarker = Watermarker();

  return watermarker.addImageWatermark(
    imageBytes: imageBytes,
    watermarkBytes: pngOrWebpBytes,
    options: const ImageWatermarkOptions(
      widthFraction: 0.25,
      opacity: 0.85,
      position: WatermarkPosition.bottomRight,
      marginX: 24.0,
      marginY: 24.0,
      outputFormat: WatermarkOutputFormat.jpeg,
      quality: 90,
    ),
  );
}
```

### Custom watermark positioning

Pass `customPosition` on either `TextWatermarkOptions` or `ImageWatermarkOptions` to override the preset `WatermarkPosition` and margins:

```dart
// Normalized coordinates (0.0..1.0), centered at (50%, 80%) of the photo:
const centeredLower = WatermarkCustomPosition.normalized(
  x: 0.5,
  y: 0.8,
  anchorX: 0.5,
  anchorY: 0.5,
);

// Or exact pixel coordinates for the watermark's top-left corner:
const exactPixels = WatermarkCustomPosition.pixels(x: 40.0, y: 60.0);
```

### Watermark from and to files

```dart
import 'dart:io';

import 'package:watermarker/watermarker.dart';

Future<void> watermarkFiles(
  String inputPath,
  String watermarkPath,
  String outputPath,
) async {
  final watermarker = Watermarker();

  final File outputFile = await watermarker.addImageWatermarkToFile(
    inputPath: inputPath,
    watermarkFilePath: watermarkPath,
    outputPath: outputPath,
    options: const ImageWatermarkOptions(
      customPosition: WatermarkCustomPosition.normalized(x: 0.5, y: 0.5),
      outputFormat: WatermarkOutputFormat.png,
    ),
  );
}
```

### Options & Error Handling

- **`WatermarkPosition`**: `topLeft`, `topCenter`, `topRight`, `centerLeft`, `center`, `centerRight`, `bottomLeft`, `bottomCenter`, `bottomRight`.
- **`WatermarkCustomPosition`**: `WatermarkCustomPosition.normalized(...)` or `WatermarkCustomPosition.pixels(...)` (clamped inside image bounds).
- **`WatermarkOutputFormat`**: `jpeg` (uses `quality` from `0` to `100`, default `90`) and `png`.
- **Exceptions**:
  - Invalid inputs (empty `imageBytes`, empty/whitespace `text`, empty or non-PNG/WebP `watermarkBytes`, invalid dimensions/opacity/margins/quality/coordinates) throw `ArgumentError`.
  - Missing input files in `*FromFile` / `*ToFile` throw `FileSystemException`.
  - Native processing failures throw `WatermarkerException`.

## Example App

See the [example](example/lib/main.dart) app for a complete Material 3 UI demonstrating camera capture, image file picking, text & PNG/WebP image watermarks, preset & custom positioning, and original vs. watermarked previews.
