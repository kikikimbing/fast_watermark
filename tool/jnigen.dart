import 'dart:io';

import 'package:jnigen/jnigen.dart';

Future<void> main() async {
  final packageRoot = Platform.script.resolve('..');
  final androidJar = _resolveAndroidJar();

  final generator = JniGenerator(
    input: Input(
      classPath: [androidJar.uri],
      backend: SummarizerBackend.asm,
      workingDirectory: packageRoot,
      classes: const [
        'android.graphics.Bitmap',
        'android.graphics.BitmapFactory',
        'android.graphics.Canvas',
        'android.graphics.Paint',
        'android.graphics.Rect',
        'android.graphics.RectF',
        'android.graphics.Typeface',
        'android.graphics.Matrix',
        'android.text.TextPaint',
        'android.text.StaticLayout',
        'android.text.Layout',
        'android.media.ExifInterface',
        'java.io.ByteArrayInputStream',
        'java.io.ByteArrayOutputStream',
        'java.io.FileOutputStream',
      ],
    ),
    output: Output(
      dart: DartOutput(
        path: packageRoot.resolve('lib/src/android/android_bindings.g.dart'),
        structure: OutputStructure.singleFile,
      ),
      preamble: '''
// coverage:ignore-file
// ignore_for_file: type=lint
''',
    ),
  );

  await generator.generate();
}

File _resolveAndroidJar() {
  final env = Platform.environment;
  final candidates = <String>[
    if (env['ANDROID_HOME'] case final home? when home.isNotEmpty) home,
    if (env['ANDROID_SDK_ROOT'] case final root? when root.isNotEmpty) root,
    if (env['HOME'] case final home? when home.isNotEmpty) ...[
      '$home/Library/Android/sdk',
      '$home/Android/Sdk',
    ],
  ];

  for (final sdkRoot in candidates) {
    final platformsDir = Directory('$sdkRoot/platforms');
    if (!platformsDir.existsSync()) continue;

    final matches = <(List<int>, File)>[];
    for (final entity in platformsDir.listSync()) {
      if (entity is! Directory) continue;
      final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (!name.startsWith('android-')) continue;

      final jar = File('${entity.path}/android.jar');
      if (!jar.existsSync()) continue;

      final version = _parsePlatformVersion(name.substring('android-'.length));
      if (version != null) {
        matches.add((version, jar));
      }
    }

    if (matches.isNotEmpty) {
      matches.sort((a, b) => _compareVersions(b.$1, a.$1));
      return matches.first.$2;
    }
  }

  throw StateError(
    'Could not locate android.jar under ANDROID_HOME, ANDROID_SDK_ROOT, '
    'or default Android SDK directories.',
  );
}

List<int>? _parsePlatformVersion(String raw) {
  final parts = raw.split(RegExp(r'[.-]'));
  final parsed = <int>[];
  for (final part in parts) {
    final value = int.tryParse(part);
    if (value == null) return null;
    parsed.add(value);
  }
  return parsed.isEmpty ? null : parsed;
}

int _compareVersions(List<int> a, List<int> b) {
  final maxLen = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < maxLen; i++) {
    final av = i < a.length ? a[i] : 0;
    final bv = i < b.length ? b[i] : 0;
    if (av != bv) return av.compareTo(bv);
  }
  return 0;
}
