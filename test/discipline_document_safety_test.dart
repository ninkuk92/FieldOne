import 'dart:io';
import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as xls;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:field_report_mvp/main.dart';
import 'package:field_report_mvp/hwpx_exporter.dart';
import 'package:field_report_mvp/discipline_export_adapter.dart';
import 'package:field_report_mvp/krc_excel_standard.dart';
import 'package:field_report_mvp/survey_location_map.dart';
import 'package:field_report_mvp/electrical/electrical_models.dart';
import 'package:field_report_mvp/electrical/electrical_draft_link.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('mechanical preview preserves component and unclassified costs', () {
    final items = [
      EstimateItem(
        id: 'a',
        name: '혼합',
        quantity: 2,
        materialUnitPrice: 100,
        laborUnitPrice: 200,
        expenseUnitPrice: 30,
        unitPrice: 330,
      ),
      EstimateItem(id: 'b', name: '견적', quantity: 3, unitPrice: 50),
    ];
    final lines = mechanicalPreviewLines(items);
    expect(lines.map((l) => l.categoryLabel), ['재료비', '노무비', '경비', '미분류']);
    expect(lines.map((l) => l.amount), [200, 400, 60, 150]);
    expect(
      lines.fold<double>(0, (s, l) => s + (l.amount ?? 0)),
      items.fold<double>(0, (s, i) => s + i.amount),
    );
  });

  test(
    'quoted material is material in preview and linked to editable quote',
    () {
      final item = EstimateItem(
        id: 'q',
        name: '견적 자재',
        category: '재료비',
        quantity: 2,
        unitPrice: 1000000,
        priceSource: '견적',
        priceCode: '견적대상',
      );
      final missing = EstimateItem(
        id: 'm',
        name: '미확정 자재',
        category: '재료비',
        quantity: 1,
        priceSource: '견적',
        priceCode: '견적대상',
      );
      final lines = mechanicalPreviewLines([item, missing]);
      expect(lines.first.categoryLabel, '재료비');
      expect(lines.first.amount, 2000000);
      expect(lines.last.status, '견적 필요');
      expect(lines.last.amount, isNull);
      final project = Project(
        id: 'p',
        title: '시험',
        tripDate: DateTime(2026),
        estimateInitialized: true,
        sites: [SiteRecord(id: 's')],
        estimateItems: [item, missing],
      );
      final book = xls.Excel.decodeBytes(ExcelExporter.build(project));
      final detail = book['순공사비'];
      final row = List.generate(detail.maxRows, (i) => i + 1).firstWhere((r) {
        final value = detail.cell(xls.CellIndex.indexByString('A$r')).value;
        return value is xls.TextCellValue && value.value.text == '견적 자재';
      });
      final formula = detail.cell(xls.CellIndex.indexByString('L$row')).value;
      expect(formula, isA<xls.FormulaCellValue>());
      expect((formula as xls.FormulaCellValue).formula, contains('견적서'));
    },
  );

  test('report selection does not mix other sites or mutate project', () {
    final mechanical = SiteRecord(id: 'm', facilityCategory: '양수장');
    final other = SiteRecord(id: 'o', facilityCategory: '기계준설');
    final project = Project(
      id: 'p',
      title: '현장',
      tripDate: DateTime(2026),
      reportTemplateId: 'R03',
      summary: '종합검토의견시험',
      sites: [mechanical, other],
    );
    expect(isOtherMechanicalSite(mechanical), isFalse);
    expect(isOtherMechanicalSite(other), isTrue);
    final copy = reportProjectForSites(project, [mechanical]);
    expect(copy.sites.map((s) => s.id), ['m']);
    expect(copy.reportTemplateId, 'R02');
    expect(copy.summary, '종합검토의견시험');
    expect(project.reportTemplateId, 'R03');
    expect(project.sites.length, 2);
  });

  test('selected mechanical HWPX contains only the selected site', () async {
    final chosen = SiteRecord(
      id: 'a',
      locationNo: 'A',
      facilityName: '선택시설가나다',
      facilityType: '양수장_펌프',
    );
    final other = SiteRecord(
      id: 'b',
      locationNo: 'B',
      facilityName: '제외시설라마바',
      facilityType: '양수장_펌프',
    );
    final source = Project(
      id: 'p',
      title: '시험',
      tripDate: DateTime(2026),
      reportTemplateId: 'R03',
      summary: '종합검토의견시험',
      sites: [chosen, other],
    );
    final bytes = await HwpxExporter.build(
      reportProjectForSites(source, [chosen]),
    );
    final archive = ZipDecoder().decodeBytes(bytes);
    final xml = utf8.decode(
      archive.files.firstWhere((f) => f.name == 'Contents/section0.xml').content
          as List<int>,
    );
    expect(xml, contains('선택시설가나다'));
    expect(xml, isNot(contains('제외시설라마바')));
    expect(source.sites, hasLength(2));
    expect(source.reportTemplateId, 'R03');
    expect(xml, contains('종합검토의견시험'));
  });

  test('stale estimates are identified without discarding manual rows', () {
    final project = Project(
      id: 'p',
      title: '현장',
      tripDate: DateTime(2026),
      sites: [SiteRecord(id: 'm')],
      estimateInitialized: true,
      estimateEngineVersion: 0,
      estimateItems: [EstimateItem(id: 'manual', name: '수동', unitPrice: 100)],
    );
    expect(needsMechanicalEstimateReview(project), isTrue);
    expect(project.estimateItems.single.id, 'manual');
    project.estimateEngineVersion = EstimateService.currentEngineVersion;
    expect(needsMechanicalEstimateReview(project), isFalse);
  });

  test('shared map is used only for the same address or one group', () async {
    final dir = await Directory.systemTemp.createTemp('fieldone_map_test');
    addTearDown(() => dir.delete(recursive: true));
    final photo = File('${dir.path}/map.jpg')..writeAsBytesSync([1, 2, 3]);
    SharedPreferences.setMockInitialValues({});
    await SurveyMapStorage.save(
      'p',
      'building',
      'building_default',
      SurveyLocationMap(
        address: '광주 A',
        captureAddress: '광주 A',
        photoPath: photo.path,
      ),
    );
    final same = await resolveDisciplineReportMap(
      projectId: 'p',
      discipline: 'building',
      key: '1',
      location: '옥상 동측',
      singleGroup: true,
    );
    final other = await resolveDisciplineReportMap(
      projectId: 'p',
      discipline: 'building',
      key: '2',
      location: '광주 B',
      singleGroup: false,
    );
    expect(same.photoPath, photo.path);
    expect(other.photoPath, isEmpty);
    final ambiguous = await resolveDisciplineReportMap(
      projectId: 'p',
      discipline: 'building',
      key: '2',
      location: '광주 A',
      singleGroup: false,
    );
    expect(ambiguous.photoPath, isEmpty);
    final subset = await mapDisciplineReport(
      meta: const ExcelProjectMeta(projectId: 'p', projectTitle: '현장'),
      discipline: 'building',
      title: '건축분야',
      totalSurveyGroups: 2,
      rows: const [
        DisciplineReportInput(
          id: 'b',
          surveyNo: '2',
          facility: '관리동 B',
          location: '옥상 동측',
          spec: '창호',
          condition: '파손',
          action: '보수',
          memo: '',
          photos: [],
        ),
      ],
    );
    expect(subset.sites.single.photo1Path, isEmpty);
    expect(subset.sites.single.address, '옥상 동측');
    final report = await mapDisciplineReport(
      meta: const ExcelProjectMeta(projectId: 'p', projectTitle: '현장'),
      discipline: 'building',
      title: '건축분야',
      rows: const [
        DisciplineReportInput(
          id: 'internal-id',
          surveyNo: '',
          facility: '관리동',
          location: '광주 A',
          spec: '창호',
          condition: '파손',
          action: '보수',
          memo: '',
          photos: [],
        ),
      ],
    );
    expect(report.sites.single.locationNo, '미지정');
    expect(report.sites.single.photo1Path, photo.path);
  });

  test('unlinked electrical surveys are reported, not auto merged', () {
    const items = [
      ElectricalDraftItem(
        id: 'a',
        catalogId: 'power_cable',
        specification: 'CV 4C×6㎟',
        quantity: 30,
        surveyNo: '1',
      ),
    ];
    expect(unlinkedElectricalSurveyWarning(items, []), contains('1건'));
    expect(items.single.id, 'a');
    const panel = ElectricalDraftItem(
      id: 'p',
      catalogId: 'hv_panel',
      specification: '22.9 kV',
      quantity: 1,
    );
    expect(unlinkedElectricalSurveyWarning([panel], []), isNull);
    expect(electricalManualReviewWarning([panel]), contains('수동 대조'));
  });

  test(
    'discipline HWPX includes real mapped content and approval settings',
    () async {
      SharedPreferences.setMockInitialValues({});
      final photo = File('assets/images/photo_placeholder_1.jpg').absolute.path;
      await SurveyMapStorage.save(
        'p',
        'electrical',
        '7',
        SurveyLocationMap(
          address: '시험 주소',
          captureAddress: '시험 주소',
          photoPath: photo,
        ),
      );
      final report = await mapDisciplineReport(
        meta: const ExcelProjectMeta(
          projectId: 'p',
          projectTitle: '시험',
          approvalRole1: '검토담당',
          approvalRole2: '검토부장',
          approvalRole3: '승인책임자',
        ),
        discipline: 'electrical',
        title: '전기설비',
        totalSurveyGroups: 2,
        rows: [
          DisciplineReportInput(
            id: 'internal',
            surveyNo: '7',
            facility: '고압반시험',
            location: '전기실',
            spec: '22.9kV시험',
            condition: '절연저하시험',
            action: '교체시험',
            memo: '메모시험',
            photos: [photo],
          ),
        ],
      );
      final package = ZipDecoder().decodeBytes(
        await HwpxExporter.build(report),
      );
      final xml = utf8.decode(
        package.findFile('Contents/section0.xml')!.content as List<int>,
      );
      for (final value in [
        '고압반시험',
        '22.9kV시험',
        '절연저하시험',
        '교체시험',
        '검토담당',
        '승인책임자',
      ]) {
        expect(xml, contains(value));
      }
      expect(
        package.files.where((f) => f.name.startsWith('BinData/photo')),
        isNotEmpty,
      );
      expect(report.sites.single.photo1Path, photo);
      expect(report.sites.single.photo2Path, photo);
    },
  );
}
