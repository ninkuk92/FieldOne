import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:field_report_mvp/building/building_ui.dart';
import 'package:field_report_mvp/electrical/electrical_ui.dart';

void main() {
  for (final discipline in ['건축', '전기']) {
    testWidgets(
      '$discipline empty survey exposes consistent document actions',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(
          MaterialApp(
            home: discipline == '건축'
                ? const BuildingSurveyPage(projectId: 'p', projectTitle: '시험')
                : const ElectricalDraftPage(projectId: 'p', projectTitle: '시험'),
          ),
        );
        await tester.pumpAndSettle();
        for (final label in ['복명서·이메일', '내역서·Excel', '생성 파일']) {
          expect(
            find.text(label),
            findsOneWidget,
            reason: '$discipline: $label',
          );
        }
      },
    );
  }
  testWidgets('building estimate entry opens a dedicated cost editor', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: BuildingSurveyPage(
          projectId: 'p',
          projectTitle: '시험',
          documentsOnly: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('내역 편집'));
    await tester.pumpAndSettle();
    expect(find.text('건축 내역 편집'), findsOneWidget);
    expect(find.text('건축 조사 등록'), findsOneWidget);
  });
}
