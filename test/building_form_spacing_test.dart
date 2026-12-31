import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:field_report_mvp/building/building_ui.dart';

void main() {
  testWidgets('building form labels have room on a narrow large-text screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const BuildingSurveyPage(projectId: 'p', projectTitle: '현장'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('건축 조사 등록'));
    await tester.tap(find.text('건축 조사 등록'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    final dropdowns = find.byType(DropdownButtonFormField<String>);
    expect(fields, findsWidgets);
    expect(dropdowns, findsWidgets);
    expect(
      tester.getRect(fields.first).top - tester.getRect(dropdowns.first).bottom,
      greaterThanOrEqualTo(8),
    );
    expect(
      tester.getRect(fields.at(1)).top - tester.getRect(fields.first).bottom,
      greaterThanOrEqualTo(8),
    );
    expect(tester.takeException(), isNull);
  });
}
