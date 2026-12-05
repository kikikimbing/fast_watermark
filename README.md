# watermarker

A Flutter package for rendering text watermarks onto images on Android and iOS using direct native interop (`jni` / `jni_flutter` on Android and `objective_c` / `ffi` on iOS).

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

### Watermark image bytes in memory

```dart
import 'dart:typed_data';
import 'dart:ui';

import 'package:watermarker/watermarker.dart';

Future<Uint8List> applyWatermark(Uint8List imageBytes) async {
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

### Watermark from and to files

```dart
import 'dart:io';

import 'package:watermarker/watermarker.dart';

Future<void> watermarkFiles(String inputPath, String outputPath) async {
  final watermarker = Watermarker();

  // Returns watermarked bytes from a file on disk:
  final bytes = await watermarker.addTextWatermarkFromFile(
    filePath: inputPath,
    text: 'Draft Copy',
  );

  // Or read, watermark, and write directly to an output file:
  final File outputFile = await watermarker.addTextWatermarkToFile(
    inputPath: inputPath,
    outputPath: outputPath,
    text: '© 2026',
    options: const TextWatermarkOptions(
      position: WatermarkPosition.topLeft,
      outputFormat: WatermarkOutputFormat.png,
    ),
  );
}
```

### Options & Error Handling

- **`WatermarkPosition`**: `topLeft`, `topCenter`, `topRight`, `centerLeft`, `center`, `centerRight`, `bottomLeft`, `bottomCenter`, `bottomRight`.
- **`WatermarkOutputFormat`**: `jpeg` (uses `quality` from `0` to `100`, default `90`) and `png`.
- **Exceptions**:
  - Invalid inputs (empty `imageBytes`, empty/whitespace `text`, non-positive `fontSize`, negative `marginX`/`marginY`, out-of-range `quality`) throw `ArgumentError`.
  - Missing input files in `addTextWatermarkFromFile` / `addTextWatermarkToFile` throw `FileSystemException`.
  - Native processing failures throw `WatermarkerException`.

## Example App

See the [example](example/lib/main.dart) app for a complete Material 3 UI demonstrating camera capture, image file picking, watermark customization, and original vs. watermarked previews.
