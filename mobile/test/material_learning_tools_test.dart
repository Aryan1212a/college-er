import 'dart:convert';

import 'package:college_erp/course_materials_screen.dart';
import 'package:college_erp/services/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('quiz answer can be checked and completed', (tester) async {
    final mock = MockClient(
      (request) async => http.Response(
        jsonEncode({
          'tool': 'quiz',
          'questions': [
            {
              'question': 'Which is the correct answer?',
              'options': ['Red', 'Blue', 'Green', 'Yellow'],
              'correct_option': 1,
              'explanation': 'Blue is correct.',
            },
          ],
        }),
        200,
      ),
    );

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: MaterialLearningToolsScreen(
            api: ApiClient(baseUrl: 'https://example.test'),
            material: {'id': 1, 'title': 'Color notes'},
            courseName: 'ART 101',
          ),
        ),
      );

      await tester.tap(find.text('Quiz'));
      await tester.tap(find.text('Generate study set'));
      await tester.pumpAndSettle();
      expect(find.text('Which is the correct answer?'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blue'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text('Check answer'),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Check answer'));
      await tester.pumpAndSettle();
      expect(find.text('That’s right!'), findsOneWidget);

      await tester.tap(find.text('See my score'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 1 correct'), findsOneWidget);
    }, () => mock);

    mock.close();
  });
}
