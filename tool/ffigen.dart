import 'dart:io';

import 'package:ffigen/ffigen.dart';

const _defaultIosSdkPath =
    '/Applications/Xcode.app/Contents/Developer/Platforms/'
    'iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk';

String _resolveIosSdkPath() {
  try {
    final result = Process.runSync('xcrun', [
      '--sdk',
      'iphoneos',
      '--show-sdk-path',
    ]);
    if (result.exitCode == 0) {
      final path = (result.stdout as String).trim();
      if (path.isNotEmpty && Directory(path).existsSync()) {
        return path;
      }
    }
  } on ProcessException {
    // Fall back to Xcode's default iPhoneOS SDK path below.
  }

  if (Directory(_defaultIosSdkPath).existsSync()) {
    return _defaultIosSdkPath;
  }

  throw StateError(
    'Unable to locate the iPhoneOS SDK via xcrun or at $_defaultIosSdkPath.',
  );
}

String? _findClangBuiltinIncludeDir() {
  var xcodeDir = '/Applications/Xcode.app/Contents/Developer';
  try {
    final result = Process.runSync('xcode-select', ['-p']);
    if (result.exitCode == 0) {
      final path = (result.stdout as String).trim();
      if (path.isNotEmpty) {
        xcodeDir = path;
      }
    }
  } on ProcessException {
    // Use default Xcode developer directory.
  }

  final clangDir = Directory(
    '$xcodeDir/Toolchains/XcodeDefault.xctoolchain/usr/lib/clang',
  );
  if (!clangDir.existsSync()) {
    return null;
  }
  for (final entry in clangDir.listSync().whereType<Directory>()) {
    final includeDir = Directory('${entry.path}/include');
    if (includeDir.existsSync()) {
      return includeDir.path;
    }
  }
  return null;
}

Future<void> main() async {
  final packageRoot = Platform.script.resolve('../');
  final sdkPath = _resolveIosSdkPath();
  final clangInclude = _findClangBuiltinIncludeDir();
  final uiKitHeadersDir = '$sdkPath/System/Library/Frameworks/UIKit.framework/Headers';

  final compilerOptions = <String>[
    '-target',
    'arm64-apple-ios',
    '-isysroot',
    sdkPath,
    '-I$sdkPath/usr/include',
    if (clangInclude != null) '-I$clangInclude',
    '-Wno-nullability-completeness',
  ];

  const includedInterfaces = {'UIImage', 'UIColor', 'UIFont'};
  const includedInterfaceMethods = <String, Set<String>>{
    'UIImage': {
      'imageWithData:',
      'size',
      'scale',
      'drawInRect:',
      'drawInRect:blendMode:alpha:',
    },
    'UIColor': {'colorWithRed:green:blue:alpha:'},
    'UIFont': {'systemFontOfSize:', 'boldSystemFontOfSize:'},
  };
  const includedCategoryMethods = <String>{
    'sizeWithAttributes:',
    'drawInRect:withAttributes:',
    'drawAtPoint:withAttributes:',
  };
  const includedFunctions = {
    'UIGraphicsBeginImageContextWithOptions',
    'UIGraphicsGetImageFromCurrentImageContext',
    'UIGraphicsEndImageContext',
    'UIImageJPEGRepresentation',
    'UIImagePNGRepresentation',
  };
  const includedGlobals = {
    'NSFontAttributeName',
    'NSForegroundColorAttributeName',
  };

  final generator = FfiGenerator(
    output: Output(
      dart: DartOutput(
        path: packageRoot.resolve('lib/src/ios/uikit_bindings.g.dart'),
      ),
      format: true,
      preamble: '''
// ignore_for_file: type=lint, unused_import, unused_element, deprecated_member_use_from_same_package
''',
    ),
    input: Input(
      entryPoints: [
        Uri.file('$uiKitHeadersDir/UIImage.h'),
        Uri.file('$uiKitHeadersDir/UIColor.h'),
        Uri.file('$uiKitHeadersDir/UIFont.h'),
        Uri.file('$uiKitHeadersDir/UIGraphics.h'),
        Uri.file('$uiKitHeadersDir/NSStringDrawing.h'),
        Uri.file('$uiKitHeadersDir/NSAttributedString.h'),
      ],
      include: (header) {
        final path = header.toFilePath();
        return path.contains('/UIKit.framework/') ||
            path.contains('/UIKitCore.framework/') ||
            path.contains('/UIFoundation.framework/');
      },
      compilerOptions: compilerOptions,
    ),
    objectiveC: const ObjectiveC(),
    visitors: [
      Visitor(
        objCInterface: (node) {
          if (includedInterfaces.contains(node.originalName)) {
            node.isIncluded = true;
            node.includeCategories = false;
          }
        },
        objCCategory: (node) {
          if (node.originalName == 'NSStringDrawing' &&
              node.interface.originalName == 'NSString') {
            node.isIncluded = true;
          }
        },
        objCMethod: (node) {
          final parent = node.parent;
          if (parent is ObjCInterface &&
              includedInterfaces.contains(parent.originalName)) {
            final allowed = includedInterfaceMethods[parent.originalName];
            node.isIncluded = allowed != null && allowed.contains(node.selector);
          } else if (parent is ObjCCategory &&
              parent.originalName == 'NSStringDrawing' &&
              parent.interface.originalName == 'NSString') {
            node.isIncluded = includedCategoryMethods.contains(node.selector);
          }
        },
        func: (node) {
          if (includedFunctions.contains(node.originalName)) {
            node.isIncluded = true;
          }
        },
        global: (node) {
          if (includedGlobals.contains(node.originalName)) {
            node.isIncluded = true;
          }
        },
      ),
    ],
  );

  await generator.generate();
}
