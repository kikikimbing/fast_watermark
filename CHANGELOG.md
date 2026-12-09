## 0.1.0

* Initial release of `fast_watermark` for Android and iOS using direct native interop (`jni` / `jni_flutter` and `objective_c` / `ffi`, with zero platform channels).
* Added single-pass multi-layer compositing (`compose`, `composeFile`, `composeBatch`) supporting `TextWatermarkLayer`, `ImageWatermarkLayer`, and full-bleed rotated `TiledWatermarkLayer.text` / `TiledWatermarkLayer.image`.
* Added production presets via `WatermarkPresets` (`kycTiled`, `infoCard`, and `brandStamp`).
* Added text styling options (`WatermarkTextAlign`, `fontSizeFraction`, `maxWidthFraction`, `rotationDegrees`, `WatermarkBackgroundStyle` scrim pills, `WatermarkShadow`, and `WatermarkStroke`) and image rotation/backdrop support.
* Added `WatermarkComposeOptions` with hardware `maxDimension` downsampling (`computeDownsampledDimensions`), `ExifPolicy.preserve` / `ExifPolicy.strip`, Display P3 preservation, and background isolate offloading (`runInIsolate`).
* Added text watermarking (`addTextWatermark`, `addTextWatermarkFromFile`, `addTextWatermarkToFile`) configured with `TextWatermarkOptions`.
* Added PNG and WebP image watermarking (`addImageWatermark`, `addImageWatermarkFromFile`, `addImageWatermarkToFile`) with magic-byte validation (`detectWatermarkImageFormat`) and `ImageWatermarkOptions`.
* Added preset (`WatermarkPosition`) and custom (`WatermarkCustomPosition.normalized` and `WatermarkCustomPosition.pixels`) watermark positioning.
* Added an example Flutter app demonstrating camera/file picker integration, all 4 watermark modes, pipeline controls (`Max Dimension`, `EXIF Policy`), and processing latency reporting.
