import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:field_report_mvp/electrical/electrical_ui.dart';
import 'package:field_report_mvp/electrical/electrical_models.dart';
import 'package:field_report_mvp/building/building_ui.dart';
import 'package:field_report_mvp/building/building_models.dart';

void main() {
  testWidgets('Electrical opens list first and adds equipment within the same survey', (tester) async {
    const project = 'ux-elec';
    SharedPreferences.setMockInitialValues({
      'electrical_draft_v1_$project': const ElectricalDraft(projectId: project, items: [
        ElectricalDraftItem(id:'e1',catalogId:'hv_panel',specification:'22.9 kV',quantity:1,
          surveyNo:'3',facility:'테스트 배수장',position:'전기실'),
      ]).encode(),
    });
    await tester.pumpWidget(const MaterialApp(home:ElectricalDraftPage(projectId:project,projectTitle:'현장')));
    await tester.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<String>),findsNothing);
    await tester.ensureVisible(find.text('설비 추가'));
    await tester.tap(find.text('설비 추가'));
    await tester.pumpAndSettle();
    final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields.any((f) => f.controller?.text == '3'),isTrue);
    expect(fields.any((f) => f.controller?.text == '테스트 배수장'),isTrue);
    expect(tester.takeException(),isNull);
  });
  testWidgets('Building adds a repair to the selected survey', (tester) async {
    const project = 'ux-building';
    final item = BuildingSurveyItem(id:'b1',surveyNo:'7',kindId:'waterproof_coat',
      facility:'테스트 관리동',position:'옥상',specification:'우레탄',defect:'누수·백화',
      method:'우레탄 도막',scope:'partial',operation:'repair',count:1,lengthM:2,widthM:2);
    SharedPreferences.setMockInitialValues({
      'building_survey_v1_$project': BuildingSurveyCollection(projectId:project,items:[item]).encode(),
    });
    await tester.pumpWidget(const MaterialApp(home:BuildingSurveyPage(projectId:project,projectTitle:'현장')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('보수공종 추가'));
    await tester.tap(find.text('보수공종 추가'));
    await tester.pumpAndSettle();
    final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields.any((f) => f.controller?.text == '7'),isTrue);
    expect(fields.any((f) => f.controller?.text == '테스트 관리동'),isTrue);
    expect(tester.takeException(),isNull);
  });
}
