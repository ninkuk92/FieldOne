import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:field_report_mvp/building/building_ui.dart';
import 'package:field_report_mvp/electrical/work_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('BUILD135: changing building kind then defect never raises a red screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home:BuildingSurveyPage(
      projectId:'test-building-135',projectTitle:'현장 검증')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('건축 조사번호·시설·손상부위 등록'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('균열 표면 보수 (m)').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(),isNull);
    final fields=find.byType(DropdownButtonFormField<String>);
    expect(tester.widget<DropdownButtonFormField<String>>(fields.at(1)).initialValue,'균열');
    expect(tester.widget<DropdownButtonFormField<String>>(fields.at(2)).initialValue,'V컷·실링');
    await tester.tap(fields.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('마감 노후').last);
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButtonFormField<String>>(fields.at(2)).initialValue,'표면 피복');
    expect(tester.takeException(),isNull);
  });

  testWidgets('BUILD135: switching to power cable presents selectable specs', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home:ElectricalWorkPage(
      projectId:'test-electrical-135',projectTitle:'전기 현장 검증')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('시공공종 추가'));
    await tester.pumpAndSettle();
    final fields=find.byType(DropdownButtonFormField<String>);
    await tester.tap(fields.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('전력케이블').last);
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButtonFormField<String>>(fields.at(2)).initialValue,'CV 4C×6㎟');
    expect(find.text('자재 규격 선택'),findsOneWidget);
    expect(find.text('목록에 없는 실제 규격 입력'),findsNothing);
    expect(tester.takeException(),isNull);
  });
}
