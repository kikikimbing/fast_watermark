import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watermarker/watermarker.dart';
import 'package:watermarker_example/main.dart';

void main() {
  testWidgets(
    'renders text/image modes, preset/custom position controls, and Add Watermark button',
    (WidgetTester tester) async {
      await tester.pumpWidget(const WatermarkerExampleApp());

      expect(find.text('Watermarker Example'), findsOneWidget);
      expect(find.text('Camera'), findsOneWidget);
      expect(find.text('File Picker'), findsOneWidget);

      expect(find.text('Text'), findsOneWidget);
      expect(find.text('Image (PNG/WebP)'), findsOneWidget);

      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('© Watermarker'), findsOneWidget);

      expect(find.text('Preset'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);
      expect(
        find.byType(DropdownButtonFormField<WatermarkPosition>),
        findsOneWidget,
      );
      expect(find.text('Bottom Right'), findsOneWidget);
      expect(find.text('Margin X'), findsOneWidget);
      expect(find.text('Margin Y'), findsOneWidget);

      expect(find.text('Bold'), findsOneWidget);
      expect(find.text('JPEG'), findsOneWidget);
      expect(find.text('PNG'), findsOneWidget);
      expect(find.text('Add Watermark'), findsOneWidget);

      // Switch to Image (PNG/WebP) mode.
      await tester.tap(find.text('Image (PNG/WebP)'));
      await tester.pumpAndSettle();
      expect(find.text('Pick Watermark (PNG / WebP)'), findsOneWidget);
      expect(find.text('Watermark width'), findsOneWidget);
      expect(find.text('Opacity'), findsOneWidget);

      // Switch to Custom position mode.
      await tester.ensureVisible(find.text('Custom'));
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      expect(find.text('Custom X'), findsOneWidget);
      expect(find.text('Custom Y'), findsOneWidget);
    },
  );
}
