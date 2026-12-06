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
  final uiKitHeadersDir =
      '$sdkPath/System/Library/Frameworks/UIKit.framework/Headers';
  final coreGraphicsHeadersDir =
      '$sdkPath/System/Library/Frameworks/CoreGraphics.framework/Headers';
  final imageIOHeadersDir =
      '$sdkPath/System/Library/Frameworks/ImageIO.framework/Headers';
  final coreFoundationHeadersDir =
      '$sdkPath/System/Library/Frameworks/CoreFoundation.framework/Headers';

  final compilerOptions = <String>[
    '-target',
    'arm64-apple-ios',
    '-isysroot',
    sdkPath,
    '-I$sdkPath/usr/include',
    if (clangInclude != null) '-I$clangInclude',
    '-Wno-nullability-completeness',
  ];

  const includedInterfaces = {
    'UIImage',
    'UIColor',
    'UIFont',
    'UIBezierPath',
    'NSShadow',
    'NSMutableParagraphStyle',
  };
  const includedInterfaceMethods = <String, Set<String>>{
    'UIImage': {
      'imageWithData:',
      'imageWithCGImage:scale:orientation:',
      'size',
      'scale',
      'drawInRect:',
      'drawInRect:blendMode:alpha:',
    },
    'UIColor': {'colorWithRed:green:blue:alpha:', 'setFill'},
    'UIFont': {'systemFontOfSize:', 'boldSystemFontOfSize:'},
    'UIBezierPath': {'bezierPathWithRoundedRect:cornerRadius:', 'fill'},
    'NSShadow': {
      'alloc',
      'new',
      'init',
      'shadowOffset',
      'setShadowOffset:',
      'shadowBlurRadius',
      'setShadowBlurRadius:',
      'shadowColor',
      'setShadowColor:',
    },
    'NSMutableParagraphStyle': {
      'alloc',
      'new',
      'init',
      'alignment',
      'setAlignment:',
      'lineBreakMode',
      'setLineBreakMode:',
    },
  };
  const includedCategoryMethods = <String, Set<String>>{
    'NSStringDrawing': {'sizeWithAttributes:', 'drawInRect:withAttributes:'},
    'NSExtendedStringDrawing': {
      'boundingRectWithSize:options:attributes:context:',
      'drawWithRect:options:attributes:context:',
    },
  };
  const includedFunctions = {
    // UIKit
    'UIGraphicsPushContext',
    'UIGraphicsPopContext',
    // CoreGraphics
    'CGBitmapContextCreate',
    'CGBitmapContextCreateImage',
    'CGColorSpaceCreateWithName',
    'CGColorSpaceGetModel',
    'CGColorSpaceRelease',
    'CGContextSaveGState',
    'CGContextRestoreGState',
    'CGContextTranslateCTM',
    'CGContextScaleCTM',
    'CGContextRotateCTM',
    'CGContextRelease',
    'CGImageGetWidth',
    'CGImageGetHeight',
    'CGImageGetColorSpace',
    'CGImageRelease',
    // ImageIO
    'CGImageSourceCreateWithURL',
    'CGImageSourceCreateWithData',
    'CGImageSourceCopyPropertiesAtIndex',
    'CGImageSourceCreateImageAtIndex',
    'CGImageSourceCreateThumbnailAtIndex',
    'CGImageDestinationCreateWithURL',
    'CGImageDestinationCreateWithData',
    'CGImageDestinationAddImage',
    'CGImageDestinationFinalize',
    // CoreFoundation
    'CFRelease',
  };
  const includedGlobals = {
    // UIKit
    'NSFontAttributeName',
    'NSForegroundColorAttributeName',
    'NSParagraphStyleAttributeName',
    'NSShadowAttributeName',
    'NSStrokeColorAttributeName',
    'NSStrokeWidthAttributeName',
    // CoreGraphics
    'kCGColorSpaceSRGB',
    'kCGColorSpaceDisplayP3',
    // ImageIO
    'kCGImageSourceCreateThumbnailFromImageAlways',
    'kCGImageSourceCreateThumbnailWithTransform',
    'kCGImageSourceThumbnailMaxPixelSize',
    'kCGImageDestinationLossyCompressionQuality',
    'kCGImagePropertyOrientation',
    'kCGImagePropertyTIFFDictionary',
    'kCGImagePropertyTIFFOrientation',
    'kCGImagePropertyPixelWidth',
    'kCGImagePropertyPixelHeight',
    // CoreFoundation
    'kCFBooleanTrue',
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
        Uri.file('$uiKitHeadersDir/UIBezierPath.h'),
        Uri.file('$uiKitHeadersDir/NSShadow.h'),
        Uri.file('$uiKitHeadersDir/NSParagraphStyle.h'),
        Uri.file('$uiKitHeadersDir/UIGraphics.h'),
        Uri.file('$uiKitHeadersDir/NSStringDrawing.h'),
        Uri.file('$uiKitHeadersDir/NSAttributedString.h'),
        Uri.file('$coreGraphicsHeadersDir/CoreGraphics.h'),
        Uri.file('$imageIOHeadersDir/ImageIO.h'),
        Uri.file('$coreFoundationHeadersDir/CoreFoundation.h'),
      ],
      include: (header) {
        final path = header.toFilePath();
        return path.contains('/UIKit.framework/') ||
            path.contains('/UIKitCore.framework/') ||
            path.contains('/UIFoundation.framework/') ||
            path.contains('/CoreGraphics.framework/') ||
            path.contains('/ImageIO.framework/') ||
            path.contains('/CoreFoundation.framework/');
      },
      compilerOptions: compilerOptions,
    ),
    objectiveC: const ObjectiveC(),
    visitors: [
      Visitor(
        enumClass: (node) {
          node.silenceWarning = true;
          if (node.originalName == 'CGImageAlphaInfo') {
            node.isIncluded = true;
          }
        },
        objCInterface: (node) {
          if (includedInterfaces.contains(node.originalName)) {
            node.isIncluded = true;
            node.includeCategories = false;
          }
        },
        objCCategory: (node) {
          if (node.interface.originalName == 'NSString' &&
              includedCategoryMethods.containsKey(node.originalName)) {
            node.isIncluded = true;
          }
        },
        objCMethod: (node) {
          final parent = node.parent;
          if (parent is ObjCInterface &&
              includedInterfaces.contains(parent.originalName)) {
            final allowed = includedInterfaceMethods[parent.originalName];
            node.isIncluded =
                allowed != null && allowed.contains(node.selector);
          } else if (parent is ObjCCategory &&
              parent.interface.originalName == 'NSString' &&
              includedCategoryMethods.containsKey(parent.originalName)) {
            final allowed = includedCategoryMethods[parent.originalName];
            node.isIncluded =
                allowed != null && allowed.contains(node.selector);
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
