import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/features/manual/operator_manual_screen.dart';

void main() {
  testWidgets('OperatorManualScreen renders sections and filters search', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: OperatorManualScreen(),
      ),
    );

    // Initial view assertions
    expect(find.text('TrueLap Operator Manual & Rules'), findsOneWidget);
    expect(find.text('1. Quick Start Guide (Race Day Checklist)'), findsOneWidget);
    expect(find.text('4. Photo-Finish Analysis & World Athletics Rule 164.2'), findsOneWidget);

    // Search for "WA Rule 164.2"
    await tester.enterText(find.byType(TextField), 'WA Rule 164.2');
    await tester.pump();

    expect(find.text('4. Photo-Finish Analysis & World Athletics Rule 164.2'), findsOneWidget);
    expect(find.text('1. Quick Start Guide (Race Day Checklist)'), findsNothing);

    // Clear search
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();

    expect(find.text('1. Quick Start Guide (Race Day Checklist)'), findsOneWidget);
  });
}
