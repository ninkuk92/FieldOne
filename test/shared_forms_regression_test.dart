import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as xls;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xml/xml.dart';
import 'package:field_report_mvp/building/building_cost_input.dart';
import 'package:field_report_mvp/building/building_excel.dart';
import 'package:field_report_mvp/building/building_models.dart';
import 'package:field_report_mvp/discipline_export_adapter.dart';
import 'package:field_report_mvp/electrical/electrical_integrated_excel.dart';
import 'package:field_report_mvp/electrical/panel_models.dart';
import 'package:field_report_mvp/hwpx_exporter.dart';
import 'package:field_report_mvp/krc_excel_standard.dart';
import 'package:field_report_mvp/survey_location_map.dart';

const meta = ExcelProjectMeta(projectId: 'regression-only',
    projectTitle: '공통 출력 회귀 검증', approvalRole1: '담당',
    approvalRole2: '부장', approvalRole3: '지사장');

BuildingSurveyItem buildingFixture() => BuildingSurveyItem(
    id: 'B1', kindId: 'waterproof_coat', facility: '건축 시험시설',
    position: '옥상', specification: '우레탄 옥상 방수', defect: '누수·백화',
    method: '우레탄 도막', scope: 'partial', operation: 'replace',
    count: 2, lengthM: 5, widthM: 4, deductionM2: 2, removalQuantity: 30,
    prices: [
      for (final entry in {'material': 10000.0, 'installation': 5000.0,
        'removal': 2000.0}.entries)
        BuildingCostInput(stage: entry.key, label: entry.key, unit: '㎡',
          unitPrice: entry.value, source: '회귀 시험용 견적',
          boundSpec: '우레탄 옥상 방수', boundMethod: '우레탄 도막'),
    ]);

ElectricalPanelRecord electricalFixture() => ElectricalPanelRecord(
    id: 'P1', panelType: 'hv', name: '전기 시험시설', action: 'partial',
    lines: [
      ElectricalPanelLine(id: 'known', kindId: 'hv_breaker', category: 'material',
        label: '확정 자재', unit: '대', specification: '24kV',
        quantity: 2, unitPrice: 10000, source: '회귀 시험용 견적'),
      ElectricalPanelLine(id: 'unknown', kindId: 'installation', category: 'labor',
        label: '미확정 설치', unit: '면', quantity: 1),
    ]);

void verifySummary(List<int> bytes, String trade) {
  final book = xls.Excel.decodeBytes(bytes);
  expect(book.tables.keys.toList(), ['표지', '사업개요', '총괄표', '순공사비',
    '일위대가', '일위대가산출근거', '단가대비', '물량산출표', '운임', '견적서']);
  final summary = book['총괄표'];
  expect(summary.cell(xls.CellIndex.indexByString('E4')).value.toString(), trade);
  int? totalRow;
  for (final entry in {'E6': 'M', 'E7': 'K', 'E10': 'O'}.entries) {
    final value = summary.cell(xls.CellIndex.indexByString(entry.key)).value;
    expect(value, isA<xls.FormulaCellValue>());
    final match = RegExp("^'순공사비'!${entry.value}([0-9]+)\u0024")
        .firstMatch((value as xls.FormulaCellValue).formula);
    expect(match, isNotNull);
    final row = int.parse(match!.group(1)!);
    expect(row, 29, reason: 'Two surveys must feed the common grand total, not a site subtotal');
    totalRow ??= row;
    expect(row, totalRow);
    final target = book['순공사비'].cell(xls.CellIndex.indexByString('${entry.value}$row')).value;
    expect(target, isA<xls.FormulaCellValue>());
    expect((target as xls.FormulaCellValue).formula,
      'SUM(${entry.value}5:${entry.value}28)');
    final first = book['순공사비'].cell(xls.CellIndex.indexByString('${entry.value}5')).value;
    final second = book['순공사비'].cell(xls.CellIndex.indexByString('${entry.value}6')).value;
    expect(first, isA<xls.FormulaCellValue>());
    expect(second, isA<xls.FormulaCellValue>());
    expect((first as xls.FormulaCellValue).formula,
      isNot((second as xls.FormulaCellValue).formula));
  }
  final zip = ZipDecoder().decodeBytes(bytes);
  final workbook = utf8.decode(zip.findFile('xl/workbook.xml')!.content as List<int>);
  expect(workbook, contains('fullCalcOnLoad="1"'));
  final output = Platform.environment['FIELDONE_QA_OUTPUT'];
  if (output != null) {
    Directory(output).createSync(recursive: true);
    File('$output/${trade == '건축공사' ? 'building' : 'electrical'}-regression.xlsx')
        .writeAsBytesSync(bytes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('building mapping preserves measured quantities and source records', () {
    final item = buildingFixture();
    final before = jsonEncode(item.toJson());
    final mapped = mapBuildingEstimate(meta, [item]);
    final costs = mapped.estimateItems.cast<DisciplineExportCost>();
    expect(costs.map((r) => r.measuredQuantity), [36, 36, 30]);
    expect(costs.every((r) => r.priced), isTrue, reason: mapped.warnings.join('; '));
    expect(costs.fold<double>(0, (n, r) => n + r.rate! * r.measuredQuantity!), 600000);
    expect(jsonEncode(item.toJson()), before);
    final second = BuildingSurveyItem.fromJson({...item.toJson(), 'id': 'B2',
      'facility': '두 번째 건축 시험시설'});
    final bytes = BuildingExcelExporter.build(projectId: meta.projectId,
      projectTitle: meta.projectTitle, surveys: [item, second]);
    verifySummary(bytes, '건축공사');
    expect(jsonEncode(item.toJson()), before);
  });

  test('electrical export keeps unpriced amounts blank and links summary', () {
    final panel = electricalFixture();
    final before = jsonEncode(panel.toJson());
    final mapped = mapElectricalEstimate(meta, [panel], []);
    final costs = mapped.estimateItems.cast<DisciplineExportCost>().toList();
    expect(costs.first.rate! * costs.first.measuredQuantity!, 20000);
    expect(costs.last.priced, isFalse);
    final second = ElectricalPanelRecord.fromJson({...panel.toJson(), 'id': 'P2',
      'name': '두 번째 전기 시험시설'});
    final bytes = ElectricalIntegratedExcel.build(projectId: meta.projectId,
      projectTitle: meta.projectTitle, panels: [panel, second], works: []);
    verifySummary(bytes, '전기공사');
    final detail = xls.Excel.decodeBytes(bytes)['순공사비'];
    final row = detail.rows.indexWhere((r) => r.isNotEmpty &&
      r[0]?.value.toString() == '미확정 설치') + 1;
    expect(row, greaterThan(0));
    for (final column in ['H', 'I', 'J', 'K', 'L', 'M', 'N', 'O']) {
      expect(detail.cell(xls.CellIndex.indexByString('$column$row')).value, isNull);
    }
    expect(jsonEncode(panel.toJson()), before);
  });

  test('duplicate survey IDs cannot silently combine building costs', () {
    expect(() => mapBuildingEstimate(meta, [buildingFixture(), buildingFixture()]),
      throwsStateError);
    expect(() => mapElectricalEstimate(meta, [electricalFixture(), electricalFixture()], []),
      throwsStateError);
  });

  for (final discipline in ['electrical', 'building']) {
    test('$discipline report uses R02 and retains survey-scoped data', () async {
      final ownKey = SurveyMapStorage.key(meta.projectId, discipline, 'S1');
      final otherKey = SurveyMapStorage.key(meta.projectId,
          discipline == 'building' ? 'electrical' : 'building', 'S1');
      SharedPreferences.setMockInitialValues({
        ownKey: jsonEncode(const SurveyLocationMap(address: '현재 공종 위치').toJson()),
        otherKey: jsonEncode(const SurveyLocationMap(address: '다른 공종 위치').toJson()),
        'projects_v1': '원본 저장자료 보존',
      });
      final prefs = await SharedPreferences.getInstance();
      final before = {for (final k in prefs.getKeys()) k: prefs.get(k)};
      final project = await mapDisciplineReport(meta: meta, discipline: discipline,
        title: discipline == 'building' ? '건축공사' : '전기공사', rows: [
          const DisciplineReportInput(id: 'record1', surveyNo: 'S1',
            facility: '공통양식 시험시설', location: '시험주소', spec: '시험규격',
            condition: '균열 확인', action: '보수 필요', memo: '시험메모', photos: []),
        ]);
      expect(project.reportTemplateId, 'R02');
      expect(project.sites.single.address, '시험주소 / 현재 공종 위치');
      expect(project.sites.single.inspectionDetails, contains('균열 확인'));
      expect(project.approvalRole3, '지사장');
      final bytes = await HwpxExporter.build(project);
      final archive = ZipDecoder().decodeBytes(bytes);
      final sections = archive.files.where((f) =>
        RegExp(r'^Contents/section[0-9]+\.xml$').hasMatch(f.name)).toList();
      expect(sections, isNotEmpty);
      final text = sections.map((f) => XmlDocument.parse(
        utf8.decode(f.content as List<int>)).innerText).join('\n');
      expect(text, contains('공통양식 시험시설'));
      expect(text, contains('보수 필요'));
      expect(text, isNot(contains('다른 공종 위치')));
      expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, before);
      final output = Platform.environment['FIELDONE_QA_OUTPUT'];
      if (output != null) {
        Directory(output).createSync(recursive: true);
        File('$output/$discipline-regression.hwpx').writeAsBytesSync(bytes);
      }
    });
  }

  test('empty report is rejected before exporting an unrelated form', () async {
    await expectLater(mapDisciplineReport(meta: meta, discipline: 'building',
      title: '건축공사', rows: []), throwsStateError);
  });
}

