import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ai_assistant/screens/welcome_screen.dart';

void main() {
  testWidgets('Welcome screen shows title and start button', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: WelcomeScreen()));

    expect(find.text('Мой AI-помощник'), findsOneWidget);
    expect(find.text('Начать общение'), findsOneWidget);
  });
}
