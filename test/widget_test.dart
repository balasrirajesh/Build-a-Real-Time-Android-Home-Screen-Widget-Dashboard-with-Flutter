import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutterandroidwidget/main.dart';

void main() {
  testWidgets('Dashboard smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const WidgetBoardApp());

    expect(find.text('WidgetBoard Hub'), findsOneWidget);
    expect(find.text('Home Screen Widgets'), findsOneWidget);
    expect(find.byIcon(Icons.widgets_rounded), findsWidgets);
  });
}
