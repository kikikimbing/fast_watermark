import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watermarker/watermarker.dart';
import 'package:watermarker_example/main.dart';

void main() {
  testWidgets('renders image picker controls, options, and Add Watermark button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const WatermarkerExampleApp());

    expect(find.text('Watermarker Example'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('File Picker'), findsOneWidget);

    final textFieldFinder = find.byType(TextField);
    expect(textFieldFinder, findsOneWidget);
    expect(find.text('© Watermarker'), findsOneWidget);

    expect(
      find.byType(DropdownButtonFormField<WatermarkPosition>),
      findsOneWidget,
    );
    expect(find.text('Bottom Right'), findsOneWidget);

    expect(find.text('Bold'), findsOneWidget);
    expect(find.text('JPEG'), findsOneWidget);
    expect(find.text('PNG'), findsOneWidget);
    expect(find.text('Add Watermark'), findsOneWidget);
  });
}
