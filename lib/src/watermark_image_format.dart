import 'dart:typed_data';

/// Supported raster image formats for image watermarks.
enum WatermarkImageFormat {
  /// Portable Network Graphics (`.png`).
  png,

  /// WebP image format (`.webp`).
  webp,
}

const List<int> _pngMagic = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
];

const List<int> _riffMagic = <int>[0x52, 0x49, 0x46, 0x46];
const List<int> _webpMagic = <int>[0x57, 0x45, 0x42, 0x50];

/// Inspects the leading magic bytes of [bytes] and returns the detected
/// [WatermarkImageFormat], or `null` if [bytes] is not a valid PNG or WebP
/// header.
WatermarkImageFormat? detectWatermarkImageFormat(Uint8List bytes) {
  if (_matchesAt(bytes, 0, _pngMagic)) {
    return WatermarkImageFormat.png;
  }
  if (bytes.length >= 12 &&
      _matchesAt(bytes, 0, _riffMagic) &&
      _matchesAt(bytes, 8, _webpMagic)) {
    return WatermarkImageFormat.webp;
  }
  return null;
}

bool _matchesAt(Uint8List bytes, int offset, List<int> magic) {
  if (bytes.length < offset + magic.length) {
    return false;
  }
  for (var i = 0; i < magic.length; i++) {
    if (bytes[offset + i] != magic[i]) {
      return false;
    }
  }
  return true;
}
