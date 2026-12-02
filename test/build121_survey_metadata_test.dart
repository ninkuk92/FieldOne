import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/electrical/electrical_models.dart';
import 'package:field_report_mvp/building/building_catalog.dart';
import 'package:field_report_mvp/building/building_models.dart';

void main() {
  test('electrical survey metadata survives JSON without changing project id', () {
    const item = ElectricalDraftItem(
      id: 'el_1', catalogId: 'motor', specification: '15 kW', quantity: 2,
      surveyNo: '3', facility: '1배수장', position: '전기실',
      condition: '불량', actionPlan: '교체', memo: '절연저항 점검',
    );
    final document = ElectricalDraft(projectId: 'project_A', items: [item]);
    final restored = ElectricalDraft.decode(document.encode(), 'project_A');
    expect(restored.items.single.surveyNo, '3');
    expect(restored.items.single.facility, '1배수장');
    expect(restored.items.single.condition, '불량');
    expect(restored.items.single.actionPlan, '교체');
    expect(() => ElectricalDraft.decode(document.encode(), 'other'), throwsFormatException);
  });

  test('legacy electrical record remains readable with optional metadata', () {
    final old = jsonEncode({
      'schemaVersion': 1, 'projectId': 'P', 'items': [
        {'id': 'old', 'catalogId': 'lv_panel', 'specification': 'ACB',
          'quantity': 1, 'materialAllowancePercent': null, 'memo': ''}
      ],
    });
    final item = ElectricalDraft.decode(old, 'P').items.single;
    expect(item.surveyNo, isEmpty);
    expect(item.facility, isEmpty);
    expect(item.actionPlan, '교체');
  });

  test('building survey number survives amount editing and old JSON', () {
    final kind = findBuildingKind('paint')!;
    final survey = BuildingSurveyItem(
      id: 'b_1', kindId: kind.id, facility: '2배수장 관리동',
      surveyNo: '2', position: '외벽', specification: '페인트',
      defect: buildingDefects.first, method: kind.methods.first,
      scope: 'partial', operation: 'repair', count: 1,
      lengthM: 2, widthM: 3,
    );
    expect(survey.withPrices([]).surveyNo, '2');
    final collection = BuildingSurveyCollection(projectId: 'P', items: [survey]);
    final item = BuildingSurveyCollection.decode(collection.encode(), 'P').items.single;
    expect(item.surveyNo, '2');
    final legacy = jsonDecode(collection.encode()) as Map<String,dynamic>;
    (legacy['items'] as List).first.remove('surveyNo');
    expect(BuildingSurveyCollection.decode(jsonEncode(legacy), 'P')
        .items.single.surveyNo, isEmpty);
  });
}
