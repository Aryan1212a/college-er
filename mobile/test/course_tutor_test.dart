import 'dart:convert';

import 'package:college_erp/course_materials_screen.dart';
import 'package:college_erp/services/api_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('course tutor answers with expandable material citation', (
    tester,
  ) async {
    final mock = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response(
          jsonEncode([
            {
              'id': 4,
              'title': 'Cell division',
              'filename': 'biology.txt',
              'size_bytes': 64,
            },
          ]),
          200,
        );
      }
      expect(request.url.path, '/api/v1/offerings/7/tutor');
      expect(jsonDecode(request.body)['question'], 'What does mitosis do?');
      return http.Response(
        jsonEncode({
          'answer': 'Mitosis produces two daughter cells.',
          'sources': [
            {
              'title': 'Cell division',
              'filename': 'biology.txt',
              'chunk': 1,
              'excerpt': 'Mitosis produces two genetically identical cells.',
            },
          ],
        }),
        200,
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: CourseMaterialsScreen(
            api: ApiClient(baseUrl: 'https://example.test'),
            offeringId: 7,
            courseName: 'BIO 101',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask the course tutor'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'What does mitosis do?');
      await tester.tap(find.byTooltip('Send question'));
      await tester.pumpAndSettle();

      expect(find.text('Mitosis produces two daughter cells.'), findsOneWidget);
      expect(find.text('Cell division'), findsOneWidget);
      await tester.tap(find.text('Cell division'));
      await tester.pumpAndSettle();
      expect(
        find.text('Mitosis produces two genetically identical cells.'),
        findsOneWidget,
      );
    }, () => mock);

    mock.close();
  });
}
