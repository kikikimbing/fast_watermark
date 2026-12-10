import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fast_watermark/fast_watermark.dart';
import 'package:watermarker_example/main.dart';

void main() {
  testWidgets(
    'renders all 4 watermark modes, pipeline controls, position controls, and Add Watermark button',
    (WidgetTester tester) async {
      await tester.pumpWidget(const WatermarkerExampleApp());

      expect(tester.takeException(), isNull);
      expect(find.text('Watermarker Example'), findsOneWidget);
      expect(find.text('Camera'), findsOneWidget);
      expect(find.text('File Picker'), findsOneWidget);

      // 4 watermark modes.
      expect(find.text('Text'), findsOneWidget);
      expect(find.text('Image'), findsOneWidget);
      expect(find.text('KYC Tiled'), findsOneWidget);
      expect(find.text('Info Card'), findsOneWidget);

      // Text mode controls.
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('© Watermarker'), findsOneWidget);
      expect(find.text('Text align'), findsOneWidget);
      expect(find.text('Left'), findsOneWidget);
      expect(find.text('Center'), findsOneWidget);
      expect(find.text('Right'), findsOneWidget);
      expect(find.text('Bold'), findsOneWidget);
      expect(find.text('Scrim Pill'), findsOneWidget);
      expect(find.text('Drop Shadow'), findsOneWidget);
      expect(find.text('Rotation'), findsOneWidget);

      // Position controls.
      expect(find.text('Preset'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);
      expect(
        find.byType(DropdownButtonFormField<WatermarkPosition>),
        findsOneWidget,
      );
      expect(find.text('Bottom Right'), findsOneWidget);
      expect(find.text('Margin X'), findsOneWidget);
      expect(find.text('Margin Y'), findsOneWidget);

      // Shared pipeline controls.
      expect(find.text('Max Dimension'), findsOneWidget);
      expect(find.text('Original'), findsOneWidget);
      expect(find.text('EXIF Policy'), findsOneWidget);
      expect(find.text('Preserve'), findsOneWidget);
      expect(find.text('Strip'), findsOneWidget);
      expect(find.text('JPEG'), findsOneWidget);
      expect(find.text('PNG'), findsOneWidget);
      expect(find.text('Add Watermark'), findsOneWidget);

      // Switch to Image mode.
      await tester.tap(find.text('Image'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Pick Watermark (PNG / WebP)'), findsOneWidget);
      expect(find.text('Watermark width'), findsOneWidget);
      expect(find.text('Opacity'), findsOneWidget);
      expect(find.text('Rotation'), findsOneWidget);

      // Switch to Custom position mode while in Image mode.
      await tester.ensureVisible(find.text('Custom'));
      await tester.tap(find.text('Custom'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Custom X'), findsOneWidget);
      expect(find.text('Custom Y'), findsOneWidget);

      // Switch to KYC Tiled mode.
      await tester.ensureVisible(find.text('KYC Tiled'));
      await tester.tap(find.text('KYC Tiled'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('FOR KYC VERIFICATION ONLY'), findsOneWidget);
      expect(find.text('Angle'), findsOneWidget);
      expect(find.text('Spacing'), findsOneWidget);
      expect(find.text('Stagger odd rows'), findsOneWidget);
      expect(find.text('Preset'), findsNothing);
      expect(find.text('Custom'), findsNothing);

      // Switch to Info Card mode.
      await tester.ensureVisible(find.text('Info Card'));
      await tester.tap(find.text('Info Card'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Telemetry lines'), findsOneWidget);
      expect(find.text('Include logo overlay'), findsOneWidget);
      expect(find.text('Scrim opacity'), findsOneWidget);
      expect(find.text('Corner radius'), findsOneWidget);
      expect(
        find.byType(DropdownButtonFormField<WatermarkPosition>),
        findsOneWidget,
      );

      // Toggle logo overlay in Info Card mode.
      await tester.ensureVisible(find.text('Include logo overlay'));
      await tester.tap(find.text('Include logo overlay'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Pick Logo (PNG / WebP)'), findsOneWidget);

      // Switch to Video media mode.
      await tester.ensureVisible(find.text('Video'));
      await tester.tap(find.text('Video'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.text('Photo'), findsOneWidget);
      expect(find.text('Video'), findsOneWidget);
      expect(find.text('Record Video'), findsOneWidget);
      expect(find.text('Pick Video'), findsOneWidget);
      expect(find.text('H.264'), findsOneWidget);
      expect(find.text('HEVC'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);
      expect(find.text('Medium'), findsOneWidget);
      expect(find.text('Low'), findsOneWidget);
      expect(find.text('1280 px'), findsOneWidget);
      expect(find.text('1920 px'), findsOneWidget);
      expect(find.text('720 px'), findsOneWidget);
      expect(find.text('Keep Audio'), findsOneWidget);
      expect(find.text('Original Video'), findsOneWidget);
      expect(find.text('Watermarked Video'), findsOneWidget);
    },
  );
}
