import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as xls;
import 'package:field_report_mvp/facility_catalog.dart';
import 'package:field_report_mvp/facility_logic.dart';
import 'package:field_report_mvp/hwpx_exporter.dart';
import 'package:field_report_mvp/kakao_map_service.dart';
import 'package:field_report_mvp/main.dart';
import 'package:field_report_mvp/photo_storage.dart';
import 'package:field_report_mvp/price_catalog.dart';
import 'package:field_report_mvp/pump_repair_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:xml/xml.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Project JSON round trip preserves site records', () {
    final project = Project(
      id: 'project-1',
      title: '배수문 현장조사',
      estimateCoverTitle: '배수문 보수공사 설계서',
      tripDate: DateTime(2026, 7, 27),
      area: '광주',
      reporter: '홍길동',
      estimateInitialized: true,
      estimateEngineVersion: EstimateService.currentEngineVersion,
      estimateItems: [
        EstimateItem(
          id: 'estimate-1',
          siteId: 'site-1',
          locationNo: 'A-01',
          category: '제작',
          name: '수문 제작',
          spec: '2.50×1.80m',
          unit: '문',
          quantity: 2,
          unitPrice: 1500000,
          remark: '시험 항목',
        ),
      ],
      sites: [
        SiteRecord(
          id: 'site-1',
          locationNo: 'A-01',
          facilityName: '제1배수문',
          address: '광주광역시',
          widthM: 2.5,
          heightM: 1.8,
          quantity: 2,
          photo1Path: '/tmp/photo1.jpg',
          photo2Path: '/tmp/photo2.jpg',
          photo1Caption: '현장 전경',
          photo2Caption: '권양기 상세',
          mapLongitude: 126.7321,
          mapLatitude: 35.1595,
          mapZoomLevel: 5,
          mapMatchedAddress: '광주광역시 서구',
          mapStyle: 'SKYVIEW',
          mapRendererVersion: 1,
          dimensionUnit: 'mm',
          equipmentSubtype: '밸브',
          diameterSpec: 'D300',
          valveDriveType: '전동식',
          hoistType: '핸들형 파워',
          gateSurveyMaterial: 'SS',
          gateRepairMaterial: 'STS',
          includeDemolition: true,
          pipeLengthM: 12.5,
          additionalPhotos: [
            AdditionalPhoto(
              id: 'extra-1',
              path: '/tmp/photo3.jpg',
              caption: '제어반 상세',
            ),
          ],
        ),
      ],
    );

    final restored = Project.fromJson(project.toJson());

    expect(restored.title, project.title);
    expect(restored.estimateCoverTitle, '배수문 보수공사 설계서');
    expect(restored.tripDate, project.tripDate);
    expect(restored.sites, hasLength(1));
    expect(restored.sites.single.facilityName, '제1배수문');
    expect(restored.sites.single.widthM, 2.5);
    expect(restored.sites.single.photo1Path, '/tmp/photo1.jpg');
    expect(restored.sites.single.photo2Caption, '권양기 상세');
    expect(restored.sites.single.mapLongitude, 126.7321);
    expect(restored.sites.single.mapLatitude, 35.1595);
    expect(restored.sites.single.mapZoomLevel, 5);
    expect(restored.sites.single.mapMatchedAddress, '광주광역시 서구');
    expect(restored.sites.single.mapStyle, 'SKYVIEW');
    expect(restored.sites.single.mapRendererVersion, 1);
    expect(restored.sites.single.dimensionUnit, 'mm');
    expect(restored.sites.single.diameterSpec, 'D300');
    expect(restored.sites.single.valveDriveType, '전동식');
    expect(restored.sites.single.hoistType, '렉크형');
    expect(restored.sites.single.gateSurveyMaterial, 'SS');
    expect(restored.sites.single.gateRepairMaterial, 'STS');
    expect(restored.sites.single.pipeLengthM, 12.5);
    expect(restored.sites.single.includeDemolition, isTrue);
    expect(restored.sites.single.hasCurrentSatelliteMap, isFalse);
    expect(restored.sites.single.additionalPhotos, hasLength(1));
    expect(restored.sites.single.additionalPhotos.single.caption, '제어반 상세');
    expect(restored.estimateInitialized, isTrue);
    expect(restored.estimateItems, hasLength(1));
    expect(restored.estimateItems.single.siteId, 'site-1');
    expect(restored.estimateItems.single.amount, 3000000);
  });

  test('Gate units and pump or valve specifications are formatted correctly', () {
    final gate = SiteRecord(
      id: 'gate-unit',
      locationNo: 'A-01',
      facilityType: '용배수로_제수문·방수문',
      widthM: 2.5,
      heightM: 1.8,
      dimensionUnit: 'mm',
    );
    final valve = SiteRecord(
      id: 'valve-spec',
      locationNo: 'A-02',
      facilityType: '양수장_밸브·관로',
      equipmentSubtype: '밸브',
      diameterSpec: '200',
      valveDriveType: '전동식',
      quantity: 2,
    );
    final pipe = SiteRecord(
      id: 'pipe-spec',
      locationNo: 'A-03',
      facilityType: '양수장_밸브·관로',
      equipmentSubtype: '배관',
      diameterSpec: 'D300',
      pipeLengthM: 12.5,
    );

    expect(gate.dimensionSpecification, '2500mm × 1800mm');
    expect(valve.normalizedDiameterSpec, 'D200');
    expect(valve.reportSpecification, contains('전동식'));
    expect(pipe.reportSpecification, contains('D300'));
    expect(pipe.reportSpecification, contains('12.5m'));
  });

  test('Demolition cost is independent and optional', () {
    final site = SiteRecord(
      id: 'site-1',
      locationNo: 'A-01',
      actionPlan: '교체',
    );

    final withoutDemolition = BoqRuleEngine.create(site);
    expect(withoutDemolition.any((item) => item.category == '철거'), isFalse);

    site.includeDemolition = true;
    final withDemolition = BoqRuleEngine.create(site);
    expect(withDemolition.any((item) => item.category == '철거'), isTrue);
    expect(withDemolition.any((item) => item.category == '제작·설치'), isTrue);
    expect(withDemolition.any((item) => item.category == '운반'), isTrue);
  });

  test('Legacy replacement JSON migrates demolition to the optional switch', () {
    final site = SiteRecord.fromJson({
      'id': 'legacy-site',
      'locationNo': 'A-01',
      'actionPlan': '철거 후 교체',
    });

    expect(site.actionPlan, '교체');
    expect(site.includeDemolition, isTrue);
    expect(site.hoistType, '렉크형');
  });

  test('Legacy gate components migrate to partial repair', () {
    final site = SiteRecord.fromJson({
      'id': 'legacy-gate-component',
      'locationNo': 'A-01',
      'facilityCategory': '용배수로',
      'equipmentGroup': '수문류',
      'equipmentItem': '권양기',
    });

    expect(site.gateRepairScope, '부분보수');
    expect(site.hoistType, '렉크형');
  });

  test('Estimate items calculate amount and Excel exports price columns', () {
    final project = Project(
      id: 'estimate-project',
      title: '내역서 시험',
      tripDate: DateTime(2026, 8, 1),
      estimateInitialized: true,
      estimateItems: [
        EstimateItem(
          id: 'line-1',
          locationNo: 'A-01',
          category: '설치',
          name: '수문 설치',
          spec: '2.0×1.5m',
          unit: '문',
          quantity: 2,
          unitPrice: 1250000,
        ),
      ],
    );

    expect(EstimateService.total(project), 2500000);
    final bytes = ExcelExporter.build(project);
    final workbook = xls.Excel.decodeBytes(bytes);
    final sheet = workbook['순공사비'];
    final totalHeader = sheet.cell(xls.CellIndex.indexByString('H3')).value;
    final unitPriceHeader = sheet.cell(xls.CellIndex.indexByString('H4')).value;
    final amountHeader = sheet.cell(xls.CellIndex.indexByString('I4')).value;
    final remarkHeader = sheet.cell(xls.CellIndex.indexByString('P3')).value;
    expect((totalHeader as xls.TextCellValue).value.text, contains('총'));
    expect((unitPriceHeader as xls.TextCellValue).value.text, '단가');
    expect((amountHeader as xls.TextCellValue).value.text, '금액');
    expect((remarkHeader as xls.TextCellValue).value.text, '비고');
    expect(
      sheet.cell(xls.CellIndex.indexByString('I5')).value,
      isA<xls.FormulaCellValue>(),
    );
    expect(
      workbook['총괄표'].cell(xls.CellIndex.indexByString('E28')).value,
      isA<xls.FormulaCellValue>(),
    );
    expect(
      workbook.tables.keys.toList(),
      [
        '표지',
        '사업개요',
        '총괄표',
        '순공사비',
        '일위대가',
        '일위대가산출근거',
        '단가대비',
        '물량산출표',
        '운임',
        '견적서',
      ],
    );
  });

  test('Direct cost has a site summary and a separate detail block per site', () {
    final project = Project(
      id: 'site-detail-layout',
      title: '조사별 명세서',
      tripDate: DateTime(2026, 8, 4),
      estimateInitialized: true,
      sites: [
        SiteRecord(id: 'site-a', locationNo: 'A-01', facilityName: '제1배수문'),
        SiteRecord(id: 'site-b', locationNo: 'A-02', facilityName: '제2배수문'),
      ],
      estimateItems: [
        EstimateItem(
          id: 'a-material',
          siteId: 'site-a',
          locationNo: 'A-01',
          category: '재료비',
          name: '문비 자재',
          unit: '식',
          materialUnitPrice: 1000,
        ),
        EstimateItem(
          id: 'a-install',
          siteId: 'site-a',
          locationNo: 'A-01',
          category: '설치비',
          name: '문비 설치',
          unit: '식',
          laborUnitPrice: 2000,
        ),
        EstimateItem(
          id: 'a-demo',
          siteId: 'site-a',
          locationNo: 'A-01',
          category: '철거비',
          name: '문비 철거',
          unit: '식',
          laborUnitPrice: 500,
        ),
        EstimateItem(
          id: 'a-freight',
          siteId: 'site-a',
          locationNo: 'A-01',
          category: '운반비',
          name: '운임',
          unit: 'ton',
          expenseUnitPrice: 100,
        ),
        EstimateItem(
          id: 'b-install',
          siteId: 'site-b',
          locationNo: 'A-02',
          category: '설치비',
          name: '문비 설치',
          unit: '식',
          laborUnitPrice: 3000,
        ),
      ],
    );

    final bytes = ExcelExporter.build(project);
    final workbook = xls.Excel.decodeBytes(bytes);
    final sheet = workbook['순공사비'];
    final textRows = <String, int>{};
    var detailTitleCount = 0;
    for (var row = 0; row < sheet.maxRows; row++) {
      for (var column = 0; column < 16; column++) {
        final value = sheet
            .cell(xls.CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row))
            .value;
        if (value is! xls.TextCellValue) continue;
        final text = value.value.text;
        if (text == null) continue;
        textRows.putIfAbsent(text, () => row + 1);
        if (text == '공  사  비  명  세  서') detailTitleCount++;
      }
    }

    expect(detailTitleCount, 2);
    expect(sheet.cell(xls.CellIndex.indexByString('I5')).value, isA<xls.FormulaCellValue>());
    expect(sheet.cell(xls.CellIndex.indexByString('I6')).value, isA<xls.FormulaCellValue>());
    expect(textRows['① 자 재 비']!, lessThan(textRows['② 설 치 비']!));
    expect(textRows['② 설 치 비']!, lessThan(textRows['③ 철 거 비']!));
    expect(textRows['③ 철 거 비']!, lessThan(textRows['④ 운 반 비']!));
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final directXml = utf8.decode(
      List<int>.from(
        package.findFile('xl/worksheets/sheet4.xml')!.content as List,
      ),
    );
    expect(directXml, contains('<rowBreaks'));
    expect(directXml, contains('manualBreakCount="2"'));
    expect(directXml, contains('paperSize="9"'));
    expect(directXml, contains('orientation="landscape"'));
    expect(directXml, contains('fitToWidth="1"'));
    expect(directXml, contains('fitToHeight="0"'));
    // BUILD132: 비고는 고정 문자열이 아니라 D열 요율 연동 수식이다.
    final summaryNote = workbook['총괄표']
        .cell(xls.CellIndex.indexByString('I11')).value;
    expect(summaryNote, isA<xls.FormulaCellValue>());
  });

  test('Catalog prices preserve material, labor and expense components', () {
    const catalog = PriceCatalogEntry(
      id: 'P1',
      source: '2026 표준시장단가',
      domain: '설비',
      kind: '시장단가',
      code: 'MBA001',
      name: '강관 옥외일반배관',
      spec: 'D100mm',
      unit: 'm',
      material: 1000,
      labor: 2000,
      expense: 300,
      total: 3300,
      date: '2026-05-27',
      note: '',
    );
    final item = EstimateItem(id: 'catalog-item', quantity: 2)
      ..applyCatalogEntry(catalog);

    expect(item.effectiveUnitPrice, 3300);
    expect(item.materialAmount, 2000);
    expect(item.laborAmount, 4000);
    expect(item.expenseAmount, 600);
    expect(item.amount, 6600);
    expect(item.priceCode, 'MBA001');

    final restored = EstimateItem.fromJson(item.toJson());
    expect(restored.catalogId, 'P1');
    expect(restored.priceSource, '2026 표준시장단가');
    expect(restored.effectiveUnitPrice, 3300);
    expect(restored.appliedBases, hasLength(1));
    expect(restored.appliedBases.single.code, 'MBA001');
  });

  test('Excel lists used unit-cost components in a separate basis sheet', () {
    const catalog = PriceCatalogEntry(
      id: 'DETAIL-1',
      source: '2026 전문 일위대가',
      domain: '기계',
      kind: '전문일위',
      code: 'DET-001',
      name: '시험 설비 설치',
      spec: 'D300',
      unit: '대',
      material: 1000,
      labor: 2000,
      expense: 300,
      total: 3300,
      date: '2026',
      note: '',
      details: [
        PriceCatalogDetail(
          name: '기계설비공',
          quantity: 2,
          unit: '인',
          laborUnitPrice: 1000,
          laborAmount: 2000,
          totalAmount: 2000,
          sourceRow: 123,
        ),
        PriceCatalogDetail(
          name: '소계',
          laborAmount: 2000,
          materialAmount: 1000,
          expenseAmount: 300,
          totalAmount: 3300,
          sourceRow: 124,
          subtotal: true,
        ),
      ],
    );
    final item = EstimateItem(
      id: 'detail-line',
      locationNo: 'A-01',
      quantity: 2,
    )..applyCatalogEntry(catalog);
    final project = Project(
      id: 'unit-cost-detail',
      title: '일위대가 상세 시험',
      tripDate: DateTime(2026, 8, 4),
      estimateInitialized: true,
      estimateItems: [item],
    );

    final workbook = xls.Excel.decodeBytes(ExcelExporter.build(project));
    final sheet = workbook['일위대가산출근거'];
    final title = sheet.cell(xls.CellIndex.indexByString('A1')).value;
    final header = sheet.cell(xls.CellIndex.indexByString('I3')).value;
    final basisTitle = sheet.cell(xls.CellIndex.indexByString('A5')).value;
    final detailName = sheet.cell(xls.CellIndex.indexByString('A6')).value;
    final detailNote = sheet.cell(xls.CellIndex.indexByString('M6')).value;

    expect((title as xls.TextCellValue).value.text, contains('일  위  대  가'));
    expect((header as xls.TextCellValue).value.text, contains('재'));
    expect((basisTitle as xls.TextCellValue).value.text, contains('시험 설비 설치'));
    expect((detailName as xls.TextCellValue).value.text, '기계설비공');
    expect((detailNote as xls.TextCellValue).value.text, contains('원문 123행'));
    expect(
      sheet.cell(xls.CellIndex.indexByString('F7')).value,
      isA<xls.FormulaCellValue>(),
    );
  });

  test('Excel separates detailed unit prices and material-only comparisons', () {
    final material = EstimateItem(
      id: 'material-only',
      locationNo: 'A-01',
      category: '재료비',
      name: '배수펌프 (자재비)',
      spec: '100D*5.5kW',
      unit: '대',
      materialUnitPrice: 1000,
      priceSource: '2026 설계단가',
      priceCode: 'M-001',
      alternatives: const [
        PriceMatchBasis(
          id: 'procurement-1',
          source: '조달단가',
          code: 'G2B-001',
          name: '배수펌프',
          spec: '100D*5.5kW',
          unit: '대',
          material: 1100,
          labor: 0,
          expense: 0,
          total: 1100,
          date: '2026',
        ),
      ],
    );
    final installation = EstimateItem(
      id: 'detailed-install',
      locationNo: 'A-01',
      category: '설치비',
      name: '배수펌프 설치',
      spec: '5.5kW',
      unit: '대',
      laborUnitPrice: 2000,
      expenseUnitPrice: 100,
      priceSource: '2026 기계설비 일위대가',
      priceCode: '기계-32',
      appliedBases: const [
        PriceMatchBasis(
          id: 'unit-1',
          source: '2026 기계설비 일위대가',
          code: '기계-32',
          name: '배수펌프 설치',
          spec: '5.5kW',
          unit: '대',
          material: 0,
          labor: 2000,
          expense: 100,
          total: 2100,
          date: '2026',
          details: [
            PriceCatalogDetail(
              name: '기계설비공',
              quantity: 1,
              unit: '인',
              laborUnitPrice: 2000,
              laborAmount: 2000,
              totalAmount: 2000,
            ),
          ],
        ),
      ],
    );
    final freight = EstimateItem(
      id: 'freight-50',
      locationNo: 'A-01',
      category: '운반비',
      name: '기계 운반비',
      spec: '50 km',
      unit: 'ton',
      expenseUnitPrice: 40588,
      priceSource: '2026 기전분야 운임단가',
    );
    final project = Project(
      id: 'separated-price-sheets',
      title: '수식 연결 시험',
      tripDate: DateTime(2026, 8, 4),
      estimateInitialized: true,
      estimateItems: [
        material,
        installation,
        freight,
        EstimateItem(
          id: 'unloading',
          locationNo: 'A-01',
          category: '하차료',
          name: '기계 하차료',
          spec: '2,030원/ton',
          unit: 'ton',
          expenseUnitPrice: 2030,
          priceSource: '2026 기전분야 운임단가',
        ),
      ],
    );

    final bytes = ExcelExporter.build(project);
    final workbook = xls.Excel.decodeBytes(bytes);
    final comparison = workbook['단가대비'];
    final unitCost = workbook['일위대가'];

    expect(
      (comparison.cell(xls.CellIndex.indexByString('E3')).value
              as xls.TextCellValue)
          .value
          .text,
      '거래가격',
    );
    expect(
      (comparison.cell(xls.CellIndex.indexByString('J3')).value
              as xls.TextCellValue)
          .value
          .text,
      '설계/사급자재 단가',
    );
    expect(
      (comparison.cell(xls.CellIndex.indexByString('B4')).value
              as xls.TextCellValue)
          .value
          .text,
      '배수펌프',
    );
    expect(comparison.cell(xls.CellIndex.indexByString('I4')).value, isNull);
    expect(comparison.cell(xls.CellIndex.indexByString('J4')).value, isNotNull);
    expect(
      comparison.cell(xls.CellIndex.indexByString('K4')).value,
      isA<xls.FormulaCellValue>(),
    );
    expect(
      (unitCost.cell(xls.CellIndex.indexByString('C4')).value
              as xls.TextCellValue)
          .value
          .text,
      '배수펌프 설치',
    );

    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final directXml = utf8.decode(
      List<int>.from(
        package.findFile('xl/worksheets/sheet4.xml')!.content as List,
      ),
    );
    expect(directXml, contains("'단가대비'!K4"));
    expect(directXml, contains("'일위대가'!I4"));
    expect(directXml, contains("'운임'!C8"));
    expect(directXml, contains("'운임'!D4"));
  });

  test('Bundled 2026 price catalog loads and searches uploaded data', () async {
    final entries = await PriceCatalogRepository.instance.load();

    expect(entries, hasLength(10234));
    final gates = PriceCatalogRepository.instance.search(
      entries,
      query: '제수밸브',
      limit: 20,
    );
    expect(gates, isNotEmpty);
    expect(gates.any((entry) => entry.name.contains('제수밸브')), isTrue);
    expect(gates.every((entry) => entry.total >= 0), isTrue);
    final detailed = entries.firstWhere((entry) => entry.code == '기계-32');
    expect(detailed.details, isNotEmpty);
    expect(detailed.details.any((detail) => detail.name.contains('기 계 설 비 공')), isTrue);
  });

  test('Specification automatically selects gate, hoist and valve prices', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final gate = AutoPriceMatcher.match(
      entries,
      name: '일체식문비 자재',
      spec: '0.4m × 0.6m',
      unit: '조',
      category: '재료',
    );
    final hoist = AutoPriceMatcher.match(
      entries,
      name: '권양기',
      spec: '렉크형 / 0.8톤',
      unit: '대',
      category: '제작',
    );
    final valve = AutoPriceMatcher.match(
      entries,
      name: '제수변 교체 및 설치',
      spec: 'D300 / 수동식',
      unit: '대',
      category: '설치',
    );
    final handleHoist = AutoPriceMatcher.match(
      entries,
      name: '권양기',
      spec: '핸들형 파워 / 0.8톤',
      unit: '대',
      category: '제작',
    );

    expect(gate?.selected.code, 'M056302');
    expect(gate?.selected.source, '2026 설계단가');
    expect(gate?.selected.spec, contains('400용'));
    expect(hoist?.selected.spec, contains('800㎏'));
    expect(hoist?.selected.name, '권양기(신형)');
    expect(handleHoist?.selected.name, '권양기(신형)');
    expect(valve?.selected.code, '양배-49');
    expect(valve?.selected.labor, greaterThan(0));
    expect(valve?.selected.expense, greaterThan(0));
  });

  test('Automatic estimate separates components and applies gate demolition rate', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'auto-estimate',
      title: '자동 내역',
      tripDate: DateTime(2026, 8, 4),
      sites: [
        SiteRecord(
          id: 'gate-400',
          locationNo: 'A-01',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '문비',
          widthM: 0.4,
          heightM: 0.6,
          gateRepairScope: '전체교체',
          gateReplacementType: '일체식분수문',
          actionPlan: '교체',
          includeDemolition: true,
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(project, entries);
    final material = project.estimateItems.firstWhere(
      (item) => item.category == '재료비' && item.name.contains('일체식'),
    );
    final installation = project.estimateItems.firstWhere(
      (item) => item.priceCode == '수문-441' && item.category == '설치비',
    );
    final demolition = project.estimateItems.firstWhere(
      (item) => item.category == '철거비',
    );

    expect(material.materialUnitPrice, greaterThan(0));
    expect(material.priceSource, '2026 설계단가');
    expect(material.priceCode, '직선보간');
    expect(installation.unit, 'ton');
    expect(
      installation.quantity,
      closeTo(
        SteelQuantityCalculator.gateTotalTons(project.sites.single),
        0.0001,
      ),
    );
    expect(installation.materialUnitPrice, greaterThan(0));
    expect(installation.laborUnitPrice, greaterThan(0));
    expect(demolition.materialUnitPrice, greaterThan(0));
    expect(
      demolition.effectiveUnitPrice,
      closeTo(
        (installation.materialUnitPrice +
                installation.laborUnitPrice +
                installation.expenseUnitPrice) *
            0.5,
        0.01,
      ),
    );
    expect(demolition.priceCode, '4-1-7');
    expect(demolition.matchReason, contains('철구조물 철거율 50%'));
    expect(project.estimateEngineVersion, EstimateService.currentEngineVersion);
  });

  test('Pump demolition uses the 2026 standard labor quantities and tool cost', () {
    const laborCatalog = <PriceCatalogEntry>[
      PriceCatalogEntry(
        id: 'labor-mechanical',
        source: '2026 노임',
        domain: '노임',
        kind: '노임',
        code: '기계설비공',
        name: '기계설비공',
        spec: '',
        unit: '인',
        material: 0,
        labor: 241698,
        expense: 0,
        total: 241698,
        date: '2026',
        note: '',
      ),
      PriceCatalogEntry(
        id: 'labor-common',
        source: '2026 노임',
        domain: '노임',
        kind: '노임',
        code: '보통인부',
        name: '보통인부',
        spec: '',
        unit: '인',
        material: 0,
        labor: 172068,
        expense: 0,
        total: 172068,
        date: '2026',
        note: '',
      ),
    ];
    final project = Project(
      id: 'pump-demolition',
      title: '펌프 철거',
      tripDate: DateTime(2026, 8, 4),
      sites: [
        SiteRecord(
          id: 'pump-site',
          locationNo: 'P-01',
          facilityCategory: '배수장',
          equipmentGroup: '주펌프',
          equipmentItem: '수중펌프',
          pumpPowerKw: 5.5,
          actionPlan: '철거만',
          includeDemolition: true,
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(project, laborCatalog);
    final demolition = project.estimateItems.singleWhere(
      (item) => item.category == '철거비',
    );
    final expectedLabor = 241698 * 0.432 + 172068 * 0.288;

    expect(demolition.priceCode, '4-1-6');
    expect(demolition.laborUnitPrice, closeTo(expectedLabor, 0.001));
    expect(demolition.expenseUnitPrice, closeTo(expectedLabor * 0.02, 0.001));
    expect(demolition.appliedBases.single.details, hasLength(5));
  });

  test('Demolition applies category-specific 40, 50 and 60 percent rates', () {
    final project = Project(
      id: 'demolition-category-rates',
      title: '철거율 구분',
      tripDate: DateTime(2026, 8, 4),
      sites: [
        SiteRecord(
          id: 'pipe-site',
          locationNo: 'D-01',
          facilityCategory: '배수장',
          equipmentGroup: '배관류',
          equipmentItem: '배관',
          actionPlan: '철거만',
        ),
        SiteRecord(
          id: 'hoist-site',
          locationNo: 'D-02',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '권양기',
          actionPlan: '철거만',
        ),
        SiteRecord(
          id: 'machine-site',
          locationNo: 'D-03',
          facilityCategory: '기타 시설',
          equipmentGroup: '기타',
          equipmentItem: '기타',
          customEquipmentItem: '특수기계',
          actionPlan: '철거만',
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(
      project,
      const <PriceCatalogEntry>[],
    );
    final demolition = {
      for (final item in project.estimateItems)
        if (item.category == '철거비') item.locationNo: item,
    };

    expect(demolition['D-01']!.spec, contains('배관류 · 설치품의 40%'));
    expect(demolition['D-02']!.spec, contains('크레인·권양기 · 설치품의 50%'));
    expect(demolition['D-03']!.spec, contains('기계류 · 설치품의 60%'));
  });

  test('Estimate rows are ordered by site and cost category', () {
    final project = Project(
      id: 'ordered-estimate',
      title: '순서 시험',
      tripDate: DateTime(2026, 8, 4),
      estimateInitialized: true,
      sites: [
        SiteRecord(id: 'site-a', locationNo: 'A-01'),
        SiteRecord(id: 'site-b', locationNo: 'B-01'),
      ],
      estimateItems: [
        EstimateItem(id: 'b-install', siteId: 'site-b', category: '설치비'),
        EstimateItem(id: 'a-freight', siteId: 'site-a', category: '운반비'),
        EstimateItem(id: 'a-install', siteId: 'site-a', category: '설치비'),
        EstimateItem(id: 'a-material', siteId: 'site-a', category: '재료비'),
        EstimateItem(id: 'a-demo', siteId: 'site-a', category: '철거비'),
      ],
    );

    expect(
      EstimateService.ordered(project).map((item) => item.id).toList(),
      ['a-material', 'a-install', 'a-demo', 'a-freight', 'b-install'],
    );
  });

  test('Unpriced items are linked from the quote sheet to direct cost', () {
    final project = Project(
      id: 'quote-estimate',
      title: '견적 시험',
      estimateCoverTitle: '맞춤 표지 제목',
      tripDate: DateTime(2026, 8, 4),
      estimateInitialized: true,
      estimateItems: [
        EstimateItem(
          id: 'quote-line',
          siteId: 'quote-site',
          locationNo: 'Q-01',
          category: '견적',
          name: '특수 제어장치',
          spec: '현장제작',
          unit: '식',
          quantity: 1,
          priceSource: '견적',
          priceCode: '견적대상',
        ),
      ],
    );

    final workbook = xls.Excel.decodeBytes(ExcelExporter.build(project));
    expect(
      workbook['표지'].cell(xls.CellIndex.indexByString('C5')).value,
      isA<xls.TextCellValue>(),
    );
    expect(
      (workbook['표지'].cell(xls.CellIndex.indexByString('C5')).value
              as xls.TextCellValue)
          .value
          .text,
      '맞춤 표지 제목',
    );
    expect(
      (workbook['표지'].cell(xls.CellIndex.indexByString('C17')).value
              as xls.TextCellValue)
          .value
          .text,
      '한국농어촌공사',
    );
    expect(
      (workbook['표지'].cell(xls.CellIndex.indexByString('C18')).value
              as xls.TextCellValue)
          .value
          .text,
      '설계내역서',
    );
    expect(
      workbook['견적서'].cell(xls.CellIndex.indexByString('H4')).value,
      isNotNull,
    );
    final direct = workbook['순공사비'];
    int? quoteDirectRow;
    for (var row = 1; row <= direct.maxRows; row++) {
      final value = direct.cell(xls.CellIndex.indexByString('A$row')).value;
      if (value is xls.TextCellValue &&
          (value.value.text ?? '').contains('특수 제어장치')) {
        quoteDirectRow = row;
        break;
      }
    }
    expect(quoteDirectRow, isNotNull);
    final linkedRow = quoteDirectRow!;
    expect(
      direct.cell(xls.CellIndex.indexByString('H$linkedRow')).value,
      isA<xls.FormulaCellValue>(),
    );
  });

  test('Unknown catalog work becomes an installation quote automatically', () {
    final project = Project(
      id: 'unknown-catalog',
      title: '미등록 품목',
      tripDate: DateTime(2026, 8, 4),
      sites: [
        SiteRecord(
          id: 'unknown-site',
          locationNo: 'U-01',
          facilityCategory: '기타 시설',
          equipmentGroup: '기타',
          equipmentItem: '기타',
          customEquipmentItem: '특수 제어장치',
          actionPlan: '교체',
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(
      project,
      const <PriceCatalogEntry>[],
    );
    final quote = project.estimateItems.firstWhere(
      (item) => item.name.contains('특수 제어장치'),
    );

    expect(quote.priceSource, '견적');
    expect(quote.priceCode, '견적대상');
    expect(quote.category, '설치비');
  });

  test('Valve specification separates design material and installation breakdown', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'valve-auto-estimate',
      title: '밸브 자동 내역',
      tripDate: DateTime(2026, 8, 4),
      sites: [
        SiteRecord(
          id: 'valve-300',
          locationNo: 'B-01',
          facilityCategory: '배수장',
          equipmentGroup: '밸브',
          equipmentItem: '제수변',
          diameterSpec: 'D300',
          valveDriveType: '수동식',
          actionPlan: '교체',
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(project, entries);
    final material = project.estimateItems.firstWhere(
      (item) =>
          item.category == '재료비' &&
          item.priceSource == '2026 설계단가',
    );
    final installation = project.estimateItems.firstWhere(
      (item) => item.priceCode == '양배-49' && item.category == '설치비',
    );

    expect(material.materialUnitPrice, greaterThan(0));
    expect(installation.laborUnitPrice, greaterThan(0));
    expect(installation.expenseUnitPrice, greaterThan(0));
    expect(installation.priceSource, '2026 양배수장 일위대가');
    expect(material.appliedBases, hasLength(1));
    expect(installation.appliedBases, hasLength(1));
  });

  test('Submersible pump uses mechanical unit price up to 7.5 kW and flow price above it', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final small = AutoPriceMatcher.match(
      entries,
      name: '수중펌프 교체 및 설치',
      spec: 'D80 / 5.5kW / Q=40㎥/h',
      unit: '대',
      category: '설치',
    );
    final large = AutoPriceMatcher.match(
      entries,
      name: '수중펌프 교체 및 설치',
      spec: 'D200 / 11kW / Q=400㎥/h',
      unit: '대',
      category: '설치',
    );

    final smallMaterial = AutoPriceMatcher.match(
      entries,
      name: '수중펌프 자재',
      spec: 'D80 / 5.5kW / Q=40㎥/h',
      unit: '대',
      category: '자재',
    );

    expect(small?.selected.source, '2026 기계설비 일위대가');
    expect(small?.selected.code, '기계-32');
    expect(smallMaterial?.selected.source, '2026 설계단가');
    expect(smallMaterial?.selected.code, 'M071103');
    expect(smallMaterial?.selected.name, contains('수중펌프'));
    expect(large?.selected.source, '2026 양배수장 일위대가');
    expect(large?.selected.code, '양배-11');

    final project = Project(
      id: 'small-submersible',
      title: '소규모 수중펌프',
      tripDate: DateTime(2026, 8, 4),
      sites: [
        SiteRecord(
          id: 'pump-1',
          locationNo: 'P-01',
          facilityCategory: '배수장',
          equipmentGroup: '주펌프',
          equipmentItem: '수중펌프',
          diameterSpec: 'D80',
          pumpPowerKw: 5.5,
          pumpFlowM3h: 40,
          actionPlan: '교체',
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(project, entries);
    final material = project.estimateItems.firstWhere(
      (item) => item.name.contains('수중펌프') && item.category == '재료비',
    );
    final installation = project.estimateItems.firstWhere(
      (item) => item.name.contains('수중펌프') && item.category == '설치비',
    );
    expect(material.materialUnitPrice, greaterThan(0));
    expect(installation.laborUnitPrice, greaterThan(0));
    expect(installation.priceSource, '2026 기계설비 일위대가');
    expect(material.appliedBases, hasLength(1));
    expect(installation.appliedBases, hasLength(1));
    expect(installation.name, '수중펌프 교체(보수)');
    expect(installation.name, isNot(contains('집수정')));
  });

  test('Submersible material requires exact diameter and power or remains quote', () {
    const catalog = <PriceCatalogEntry>[
      PriceCatalogEntry(
        id: 'pump-d80-55',
        source: '2026 설계단가',
        domain: '기계',
        kind: '자재',
        code: 'PUMP8055',
        name: '수중펌프',
        spec: 'D80 / 5.5kW',
        unit: '대',
        material: 1000000,
        labor: 0,
        expense: 0,
        total: 1000000,
        date: '2026',
        note: '',
      ),
      PriceCatalogEntry(
        id: 'pump-d100-75',
        source: '2026 설계단가',
        domain: '기계',
        kind: '자재',
        code: 'PUMP10075',
        name: '수중펌프',
        spec: 'D100 / 7.5kW',
        unit: '대',
        material: 1200000,
        labor: 0,
        expense: 0,
        total: 1200000,
        date: '2026',
        note: '',
      ),
    ];

    final mismatch = AutoPriceMatcher.match(
      catalog,
      name: '수중펌프 자재',
      spec: 'D80 / 7.5kW / Q=2㎥/min',
      unit: '대',
      category: '자재',
    );
    expect(mismatch, isNull);

    final project = Project(
      id: 'submersible-quote-fallback',
      title: '수중펌프 견적 유지',
      tripDate: DateTime(2026, 8, 13),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'submersible-quote-site',
          locationNo: 'P-01',
          facilityName: '시험양수장',
          facilityCategory: '양수장',
          equipmentGroup: '주펌프',
          equipmentItem: '수중펌프',
          diameterSpec: 'D80',
          pumpPowerKw: 7.5,
          pumpFlowM3h: 120,
          actionPlan: '교체',
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(project, catalog);
    final material = project.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.name.contains('수중펌프'),
    );
    expect(material.materialUnitPrice, 0);
    expect(material.priceSource, '견적');
    expect(material.priceCode, '견적대상');

    final workbook = xls.Excel.decodeBytes(ExcelExporter.build(project));
    final quoteSheet = workbook['견적서'];
    expect(quoteSheet.cell(xls.CellIndex.indexByString('A4')).value, isNotNull);
    final directSheet = workbook['순공사비'];
    // 첫 상세 명세는 32행부터 시작하고, 자재 항목은 39행에 배치된다.
    expect(
      directSheet.cell(xls.CellIndex.indexByString('L39')).value,
      isA<xls.FormulaCellValue>(),
    );
    expect(
      directSheet.cell(xls.CellIndex.indexByString('M39')).value,
      isA<xls.FormulaCellValue>(),
    );
    expect(
      directSheet.cell(xls.CellIndex.indexByString('P39')).value,
      anyOf(isNull, isA<xls.TextCellValue>()),
    );
  });

  test('Gate repair scope selects product or regulated-steel installation', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final whole = Project(
      id: 'whole-gate',
      title: '전체교체',
      tripDate: DateTime(2026, 8, 4),
      sites: [
        SiteRecord(
          id: 'whole',
          locationNo: 'G-01',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '일체식분수문',
          gateRepairScope: '전체교체',
          gateReplacementType: '일체식분수문',
          widthM: 0.6,
          heightM: 0.8,
          actionPlan: '보수',
        ),
      ],
    );
    final partial = Project(
      id: 'partial-gate',
      title: '부분보수',
      tripDate: DateTime(2026, 8, 4),
      sites: [
        SiteRecord(
          id: 'partial',
          locationNo: 'G-02',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '문틀',
          gateRepairScope: '부분보수',
          widthM: 0.6,
          heightM: 0.8,
          actionPlan: '보수',
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(whole, entries);
    EstimateService.resetFromSitesWithCatalog(partial, entries);

    expect(
      whole.estimateItems.any(
        (item) =>
            item.category == '설치비' &&
            item.name == '잡철물제작설치' &&
            item.spec.contains('제품설치') &&
            item.unit == 'ton',
      ),
      isTrue,
    );
    expect(
      partial.estimateItems.any(
        (item) =>
            item.category == '설치비' &&
            item.name == '잡철물제작설치' &&
            item.spec.contains('규격철물설치') &&
            item.unit == 'ton',
      ),
      isTrue,
    );
    final wholeSteelInstall = whole.estimateItems.singleWhere(
      (item) => item.category == '설치비' && item.name == '잡철물제작설치',
    );
    final partialSteelInstall = partial.estimateItems.singleWhere(
      (item) => item.category == '설치비' && item.name == '잡철물제작설치',
    );
    expect(wholeSteelInstall.materialUnitPrice, greaterThan(0));
    expect(partialSteelInstall.materialUnitPrice, greaterThan(0));
  });

  test('Hoist estimate displays only rack type and capacity', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'rack-hoist',
      title: '권양기',
      tripDate: DateTime(2026, 8, 4),
      sites: [
        SiteRecord(
          id: 'hoist',
          locationNo: 'H-01',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '권양기',
          gateRepairScope: '부분보수',
          hoistCapacityTon: 0.8,
          actionPlan: '교체',
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(project, entries);
    final hoistItems = project.estimateItems.where(
      (item) => item.name.contains('권양기'),
    );
    expect(hoistItems, isNotEmpty);
    expect(hoistItems.every((item) => item.name == '렉크형권양기'), isTrue);
    expect(hoistItems.every((item) => item.spec.contains('0.8톤')), isTrue);
    expect(
      hoistItems.any((item) => item.name.contains('호형') || item.spec.contains('호형')),
      isFalse,
    );
  });

  test('Steel structures use the detailed miscellaneous-steel unit price', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'miscellaneous-steel',
      title: '철구조물 자동적용',
      tripDate: DateTime(2026, 8, 4),
      sites: [
        SiteRecord(
          id: 'steel-site',
          locationNo: 'S-01',
          facilityName: '제1스크린',
          facilityCategory: '기타 시설',
          equipmentGroup: '기타',
          equipmentItem: '철구조물',
          widthM: 1,
          heightM: 1,
          actionPlan: '교체',
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(project, entries);
    final steel = project.estimateItems.firstWhere(
      (item) => item.name == '잡철물제작설치',
    );

    expect(steel.category, '설치비');
    expect(steel.spec, '현장제작설치(일반철재)');
    expect(steel.unit, 'ton');
    expect(steel.priceSource, contains('일위대가'));
    expect(steel.materialUnitPrice, greaterThan(0));
    expect(steel.appliedBases, isNotEmpty);
    expect(steel.appliedBases.single.unit, 'ton');
    expect(steel.appliedBases.single.details, isNotEmpty);
  });

  test('Pump vibration base is not added automatically', () {
    SiteRecord pump({required String item, required String action}) => SiteRecord(
          id: '$item-$action',
          locationNo: 'P-01',
          facilityCategory: '배수장',
          equipmentGroup: '주펌프',
          equipmentItem: item,
          actionPlan: action,
          pumpPowerKw: 15,
        );

    final newHorizontal = BoqRuleEngine.create(
      pump(item: '횡축펌프', action: '신설'),
    );
    final replacedHorizontal = BoqRuleEngine.create(
      pump(item: '횡축펌프', action: '교체'),
    );
    final newSubmersible = BoqRuleEngine.create(
      pump(item: '수중펌프', action: '신설'),
    );

    expect(newHorizontal.any((item) => item.name.contains('방진가대')), isFalse);
    expect(replacedHorizontal.any((item) => item.name.contains('방진가대')), isFalse);
    expect(newSubmersible.any((item) => item.name.contains('방진가대')), isFalse);
  });

  test('Other equipment keeps a manually entered item name and optional address', () {
    final site = SiteRecord(
      id: 'custom-equipment',
      locationNo: '조사-01',
      address: '',
      facilityCategory: '배수장',
      equipmentGroup: '보조펌프',
      equipmentItem: '기타',
      customEquipmentItem: '비상 배수펌프',
      pumpPowerKw: 3.7,
      pumpFlowM3h: 45,
    );

    expect(site.effectiveEquipmentItem, '비상 배수펌프');
    expect(site.equipmentSpecification, contains('3.7kW'));
    expect(site.equipmentSpecification, contains('45㎥/h'));
    final restored = SiteRecord.fromJson(site.toJson());
    expect(restored.address, isEmpty);
    expect(restored.effectiveEquipmentItem, '비상 배수펌프');
    expect(restored.pumpPowerKw, 3.7);
    final report = buildReport(
      Project(
        id: 'optional-address',
        title: '주소 선택 시험',
        tripDate: DateTime(2026, 8, 4),
        sites: [restored],
      ),
    );
    expect(report, contains('조사위치 : 조사-01'));
    expect(report, contains('주소 : 추후 입력'));
  });

  test('Report contains the recorded site details', () {
    final project = Project(
      id: 'project-1',
      title: '시설물 점검',
      tripDate: DateTime(2026, 7, 27),
      sites: [
        SiteRecord(
          id: 'site-1',
          locationNo: 'A-01',
          facilityName: '제1배수문',
          address: '광주광역시',
          widthM: 2.5,
          heightM: 1.8,
          dimensionUnit: 'mm',
        ),
      ],
    );

    final report = buildReport(project);

    expect(report, contains('출장복명서'));
    expect(report, contains('A-01 / 제1배수문'));
    expect(report, contains('주소 : 광주광역시'));
    expect(report, contains('2500mm × 1800mm'));
  });

  test('Excel export contains the ten steel-template sheets', () {
    final project = Project(
      id: 'project-1',
      title: '시설물 점검',
      tripDate: DateTime(2026, 7, 27),
      sites: [
        SiteRecord(
          id: 'site-1',
          locationNo: 'A-01',
          facilityName: '제1배수문',
          address: '광주광역시',
        ),
      ],
    );

    final bytes = ExcelExporter.build(project);
    final workbook = xls.Excel.decodeBytes(bytes);

    expect(bytes, isNotEmpty);
    expect(
      workbook.tables.keys.toList(),
      [
        '표지',
        '사업개요',
        '총괄표',
        '순공사비',
        '일위대가',
        '일위대가산출근거',
        '단가대비',
        '물량산출표',
        '운임',
        '견적서',
      ],
    );
    expect(workbook['순공사비'].maxRows, greaterThan(3));
    final locationValue = workbook['물량산출표']
        .cell(xls.CellIndex.indexByString('B4'))
        .value;
    expect(locationValue, isA<xls.TextCellValue>());
    expect((locationValue as xls.TextCellValue).value.text, 'A-01');

    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final worksheets = package.files
        .where(
          (file) =>
              file.isFile &&
              file.name.startsWith('xl/worksheets/sheet') &&
              file.name.endsWith('.xml'),
        )
        .toList();
    expect(worksheets, hasLength(10));
    expect(
      worksheets.any(
        (worksheet) => utf8
            .decode(List<int>.from(worksheet.content as List))
            .contains('ROUNDDOWN'),
      ),
      isTrue,
    );
    for (final worksheet in worksheets) {
      final xml = utf8.decode(List<int>.from(worksheet.content as List));
      expect(xml, contains('paperSize="9"'));
      expect(xml, contains('orientation="landscape"'));
      expect(xml, contains('fitToWidth="1"'));
    }
  });

  test('HWPX export preserves exact forms and creates one section per site', () async {
    final project = Project(
      id: 'project-1',
      title: '시설물 점검',
      tripDate: DateTime(2026, 7, 27),
      purpose: '시설물 점검 및 민원처리',
      area: '봉산면',
      department: '담양지사장',
      reporter: '5급 홍길동',
      sites: [
        SiteRecord(
          id: 'site-1',
          locationNo: '봉산면지구',
          facilityName: '제1양수장',
          address: '전남 담양군 봉산면 1',
          facilityType: '양수장_펌프',
          widthM: 0.15,
          quantity: 1,
          pumpPowerKw: 15,
          pumpPoleCount: 4,
          pumpFlowM3h: 180,
          operationStatus: '작동가능',
          waterTightness: '진공 이상무',
          urgency: true,
          guardian: '홍길동/010-0000-0000',
          complainant: '이순신/010-0000-0000',
          repairOpinion: '이상 없음',
          notes: '육상펌프',
          photo1Caption: '양수장 전경',
          photo2Caption: '펌프 상세',
        ),
        SiteRecord(
          id: 'site-2',
          locationNo: '삼만지구',
          facilityName: '삼만보',
          address: '전남 담양군 봉산면 2',
          facilityType: '보_배사문',
          widthM: 2.5,
          heightM: 1.8,
          hoistCapacityTon: 1,
          operationStatus: '작동가능',
          waterTightness: '지수가능',
          photo1Caption: '보 전경',
          photo2Caption: '배사문 상세',
        ),
      ],
    );

    final bytes = await HwpxExporter.build(project);
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final files = package.files.where((file) => file.isFile).toList();
    final byName = {for (final file in files) file.name: file};

    String textOf(String name) {
      final content = byName[name]!.content;
      return utf8.decode(List<int>.from(content as List));
    }

    expect(bytes, isNotEmpty);
    expect(files.first.name, 'mimetype');
    expect(textOf('mimetype'), 'application/hwp+zip');
    expect(byName, contains('Contents/section0.xml'));
    expect(byName, contains('Contents/section1.xml'));
    expect(textOf('Contents/header.xml'), contains('secCnt="2"'));

    final pumpSection = textOf('Contents/section0.xml');
    expect(pumpSection, contains('<hp:t>출장복명서</hp:t>'));
    final singleDocument = XmlDocument.parse(pumpSection);
    final firstParagraph = singleDocument.rootElement.childElements
        .firstWhere((element) => element.name.local == 'p');
    expect(
      firstParagraph.descendants
          .whereType<XmlElement>()
          .any((element) => element.name.local == 'secPr'),
      isTrue,
    );
    expect(
      firstParagraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join(),
      contains('출장복명서'),
    );
    // BUILD94: the first physical page must start with content (not a
    // standalone section-property paragraph or a forced page break).
    final directReportParagraphs = singleDocument.rootElement.childElements
        .where((element) => element.name.local == 'p')
        .toList(growable: false);
    expect(identical(directReportParagraphs.first, firstParagraph), isTrue);
    expect(firstParagraph.getAttribute('pageBreak'), '0');
    expect(firstParagraph.getAttribute('columnBreak'), '0');
    expect(
      firstParagraph.descendants
          .whereType<XmlElement>()
          .any((element) => element.name.local == 'tbl'),
      isTrue,
    );
    expect(
      directReportParagraphs.any((paragraph) => paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .any((element) => element.innerText.contains('(붙임) 사진대지'))),
      isFalse,
    );
    final singleInspectionTable = singleDocument.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')
        .singleWhere(
          (table) => table.getAttribute('colCnt') == '4' &&
              table.descendants
                  .whereType<XmlElement>()
                  .where((element) => element.name.local == 't')
                  .map((element) => element.innerText)
                  .join()
                  .contains('점검 항목'),
        );
    expect(singleInspectionTable.getAttribute('rowCnt'), '11');
    expect(singleInspectionTable.getAttribute('colCnt'), '4');
    final outerReportTable = singleDocument.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')
        .firstWhere(
          (table) => table.getAttribute('colCnt') == '6' &&
              table.descendants
                  .whereType<XmlElement>()
                  .where((element) => element.name.local == 't')
                  .map((element) => element.innerText)
                  .join()
                  .contains('출장복명서'),
        );
    XmlNode? parent = singleInspectionTable.parent;
    var nestedInsideReport = false;
    while (parent != null) {
      if (identical(parent, outerReportTable)) {
        nestedInsideReport = true;
        break;
      }
      parent = parent.parent;
    }
    expect(nestedInsideReport, isTrue);
    final outerText = outerReportTable.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 't')
        .map((element) => element.innerText)
        .join();
    expect(outerText, contains('위와 같이 출장용무 집행상황을 보고합니다'));
    expect(outerText, contains('담당'));
    expect(pumpSection, contains('펌프구분'));
    expect(pumpSection, contains('동작여부'));
    expect(pumpSection, contains('진    공'));
    expect(pumpSection, contains('제1양수장'));
    expect(pumpSection, contains('전남 담양군 봉산면 1'));
    expect(pumpSection, contains('D150'));
    expect(pumpSection, contains('15kW'));
    expect(pumpSection, contains('4P'));
    expect(pumpSection, contains('Q=3㎥/min'));
    expect(pumpSection, isNot(contains('180CMH')));
    expect(pumpSection, contains('육상펌프'));
    expect(pumpSection, contains('5급 홍길동'));
    expect(pumpSection, isNot(contains('{{')));

    final weirSection = textOf('Contents/section1.xml');
    expect(weirSection, contains('<hp:t>출장복명서</hp:t>'));
    expect(weirSection, contains('삼만보'));
    expect(weirSection, contains('2.5'));
    expect(weirSection, contains('1.8'));
    expect(weirSection, contains('2.5m × 1.8m'));
    expect(weirSection, isNot(contains('<hp:t>cm</hp:t>')));
    expect(weirSection, contains('보 전경'));
    expect(weirSection, contains('배사문 상세'));
    expect(weirSection, contains('binaryItemIDRef="photo1_1"'));
    expect(weirSection, contains('binaryItemIDRef="photo1_2"'));
    expect(weirSection, isNot(contains('{{')));

    expect(pumpSection, contains('양수장 전경'));
    expect(pumpSection, contains('펌프 상세'));
    expect(pumpSection, contains('binaryItemIDRef="photo0_1"'));
    expect(pumpSection, contains('binaryItemIDRef="photo0_2"'));
    expect(pumpSection, isNot(contains('(붙임) 사진대지')));
    expect(pumpSection, contains('사   진   대   지'));

    final pumpDocument = XmlDocument.parse(pumpSection);
    final pumpPhotoTableParagraph = pumpDocument.rootElement.childElements
        .where((element) => element.name.local == 'p')
        .firstWhere(
          (paragraph) => paragraph.descendants
              .whereType<XmlElement>()
              .where((element) => element.name.local == 'tbl')
              .any(
                (table) => table.descendants
                    .whereType<XmlElement>()
                    .where((element) => element.name.local == 't')
                    .map((element) => element.innerText)
                    .join()
                    .contains('사   진   대   지'),
              ),
        );
    expect(pumpPhotoTableParagraph.getAttribute('pageBreak'), '1');
    expect(byName, contains('BinData/photo0_1.jpg'));
    expect(byName, contains('BinData/photo0_2.jpg'));
    expect(byName, contains('BinData/photo1_1.jpg'));
    expect(byName, contains('BinData/photo1_2.jpg'));

    final content = textOf('Contents/content.hpf');
    expect(content, contains('href="Contents/section0.xml"'));
    expect(content, contains('href="Contents/section1.xml"'));
    expect(content, contains('idref="section0"'));
    expect(content, contains('idref="section1"'));
    expect(content, contains('id="photo0_1"'));
    expect(content, contains('href="BinData/photo1_2.jpg"'));
    expect(content, isNot(contains('href="BinData/image1.bmp"')));
    expect(content, isNot(contains('href="BinData/image2.jpg"')));
  });

  test('Kakao address search uses the JS SDK without paid Cloud Run', () {
    const address = '전남 완도군 군외면 황진리 40';
    const publicJsKey = '0123456789abcdef0123456789abcdef';
    final html = KakaoMapService.mapHtml(
      javascriptKey: publicJsKey,
      address: address,
      zoomLevel: 4,
      mapStyle: 'SKYVIEW',
    );
    expect(html, contains('dapi.kakao.com/v2/maps/sdk.js'));
    expect(html, contains('libraries=services'));
    expect(html, contains('new kakao.maps.services.Geocoder()'));
    expect(html, contains('coder.addressSearch(query'));
    expect(html, contains(jsonEncode(address)));
    expect(html, contains('MapTypeId.SKYVIEW'));
    expect(html, isNot(contains('field-report-map-server')));
    expect(html, isNot(contains('KakaoAK')));
    expect(KakaoMapService.registeredOrigin,
        'https://fieldon-survey.vercel.app/');
  });

  test('Kakao map address text is safely encoded into inline JavaScript', () {
    const address = '</script><script>alert(1)</script>';
    final html = KakaoMapService.mapHtml(
      javascriptKey: '0123456789abcdef0123456789abcdef',
      address: address,
      zoomLevel: 4,
      mapStyle: 'HYBRID',
    );
    expect(html, isNot(contains(address)));
    expect(html, contains(r'<\/script>'));
    expect(html, contains('MapTypeId.HYBRID'));
  });

  test('HWPX export appends photo-only pages for additional photos', () async {
    final project = Project(
      id: 'project-extra',
      title: '추가 사진 시험',
      tripDate: DateTime(2026, 8, 1),
      sites: [
        SiteRecord(
          id: 'site-extra',
          locationNo: 'A-01',
          facilityName: '제1배수문',
          address: '전남 완도군 군외면 황진리 40',
          additionalPhotos: [
            AdditionalPhoto(id: 'e1', caption: '권양기 전경'),
            AdditionalPhoto(id: 'e2', caption: '수문 상세'),
            AdditionalPhoto(id: 'e3', caption: '제어반 상세'),
          ],
        ),
      ],
    );

    final bytes = await HwpxExporter.build(project);
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final files = package.files.where((file) => file.isFile).toList();
    final byName = {for (final file in files) file.name: file};

    String textOf(String name) {
      final content = byName[name]!.content;
      return utf8.decode(List<int>.from(content as List));
    }

    expect(byName, contains('Contents/section0.xml'));
    expect(byName, contains('Contents/section1.xml'));
    expect(byName, contains('Contents/section2.xml'));
    expect(textOf('Contents/header.xml'), contains('secCnt="3"'));
    expect(textOf('Contents/section0.xml'), contains('<hp:t>출장복명서</hp:t>'));

    final firstExtraPage = textOf('Contents/section1.xml');
    expect(firstExtraPage, isNot(contains('출장복명서')));
    expect(firstExtraPage, isNot(contains('(붙임) 사진대지')));
    expect(firstExtraPage, contains('사   진   대   지'));
    expect(firstExtraPage, contains('권양기 전경'));
    expect(firstExtraPage, contains('수문 상세'));
    expect(firstExtraPage, contains('binaryItemIDRef="photo1_1"'));
    expect(firstExtraPage, contains('binaryItemIDRef="photo1_2"'));

    final firstExtraDocument = XmlDocument.parse(firstExtraPage);
    final directParagraphs = firstExtraDocument.rootElement.childElements
        .where((element) => element.name.local == 'p')
        .toList();
    expect(directParagraphs.length, 2);
    expect(
      directParagraphs.any(
        (paragraph) => paragraph.descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == 't')
            .map((element) => element.innerText)
            .join()
            .contains('(붙임) 사진대지'),
      ),
      isFalse,
    );
    expect(
      directParagraphs.any(
        (paragraph) => paragraph.descendants
            .whereType<XmlElement>()
            .any((element) => element.name.local == 'tbl'),
      ),
      isTrue,
    );
    final addedPhotoTableParagraph = directParagraphs.firstWhere(
      (paragraph) => paragraph.descendants
          .whereType<XmlElement>()
          .any((element) => element.name.local == 'tbl'),
    );
    expect(addedPhotoTableParagraph.getAttribute('pageBreak'), '0');

    final secondExtraPage = textOf('Contents/section2.xml');
    expect(secondExtraPage, isNot(contains('출장복명서')));
    expect(secondExtraPage, contains('제어반 상세'));
    expect(secondExtraPage, isNot(contains('추가 사진 없음')));
    expect(byName, contains('BinData/photo2_1.jpg'));
    expect(byName, contains('BinData/photo2_2.jpg'));
  });

  test('One second field photo creates another sheet with a blank lower slot', () async {
    final project = Project(
      id: 'project-second-photo',
      title: '현장사진 2 시험',
      tripDate: DateTime(2026, 8, 1),
      sites: [
        SiteRecord(
          id: 'site-second-photo',
          locationNo: 'A-01',
          facilityName: '제1배수문',
          address: '전남 완도군 군외면 황진리 40',
          additionalPhotos: [
            AdditionalPhoto(
              id: 'field-photo-2',
              caption: '현장사진 2',
            ),
          ],
        ),
      ],
    );

    final bytes = await HwpxExporter.build(project);
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final files = package.files.where((file) => file.isFile).toList();
    final byName = {for (final file in files) file.name: file};

    String textOf(String name) {
      final content = byName[name]!.content;
      return utf8.decode(List<int>.from(content as List));
    }

    expect(byName, contains('Contents/section0.xml'));
    expect(byName, contains('Contents/section1.xml'));
    expect(byName, isNot(contains('Contents/section2.xml')));
    expect(textOf('Contents/header.xml'), contains('secCnt="2"'));

    final secondSheet = textOf('Contents/section1.xml');
    expect(secondSheet, isNot(contains('(붙임) 사진대지')));
    expect(secondSheet, contains('사   진   대   지'));
    expect(secondSheet, contains('현장사진 2'));
    expect(secondSheet, isNot(contains('추가 사진 없음')));
    expect(secondSheet, contains('binaryItemIDRef="photo1_1"'));
    expect(secondSheet, contains('binaryItemIDRef="photo1_2"'));
    expect(byName, contains('BinData/photo1_1.jpg'));
    expect(byName, contains('BinData/photo1_2.jpg'));
  });

  test('Kakao Maps JS page uses satellite layers and no paid Cloud Run', () {
    const publicKey = '0123456789abcdef0123456789abcdef';
    final skyview = KakaoMapService.mapHtml(
      javascriptKey: publicKey,
      address: '전라남도 무안군',
      longitude: 126.72,
      latitude: 34.35,
      zoomLevel: 4,
      mapStyle: 'SKYVIEW',
    );
    expect(skyview, contains('mapTypeId'));
    expect(skyview, contains('MapTypeId.SKYVIEW'));
    expect(skyview, contains('126.7200000'));
    expect(skyview, contains('34.3500000'));
    expect(skyview, contains('libraries=services'));
    expect(skyview, isNot(contains('field-report-map-server')));
  });

  test('Map and field photos normalize to the same pixel dimensions', () {
    final wide = img.Image(width: 2200, height: 900);
    final portrait = img.Image(width: 900, height: 2200);

    final mapBytes = PhotoStorage.normalizeBytes(
      Uint8List.fromList(img.encodeJpg(wide)),
      slot: 1,
    );
    final fieldBytes = PhotoStorage.normalizeBytes(
      Uint8List.fromList(img.encodeJpg(portrait)),
      slot: 2,
    );

    final normalizedMap = img.decodeImage(mapBytes);
    final normalizedField = img.decodeImage(fieldBytes);
    expect(normalizedMap, isNotNull);
    expect(normalizedField, isNotNull);
    expect(normalizedMap!.width, 1472);
    expect(normalizedMap.height, 1056);
    expect(normalizedField!.width, 1472);
    expect(normalizedField.height, 1056);
  });

  test('Every photo sheet uses identical HWPX picture frame sizes', () async {
    final project = Project(
      id: 'equal-frame-test',
      title: '사진크기 통일 시험',
      tripDate: DateTime(2026, 8, 1),
      sites: [
        SiteRecord(
          id: 'equal-frame-site',
          locationNo: 'A-01',
          facilityName: '제1배수문',
          address: '전남 완도군 군외면 황진리 40',
          additionalPhotos: [
            AdditionalPhoto(id: 'photo-2', caption: '현장사진 2'),
            AdditionalPhoto(id: 'photo-3', caption: '현장사진 3'),
          ],
        ),
      ],
    );

    final bytes = await HwpxExporter.build(project);
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final sectionFiles = package.files
        .where(
          (file) =>
              file.isFile &&
              RegExp(r'^Contents/section\d+\.xml$').hasMatch(file.name),
        )
        .toList();

    expect(sectionFiles.length, 2);

    for (final sectionFile in sectionFiles) {
      final sectionXml = utf8.decode(
        List<int>.from(sectionFile.content as List),
      );
      final document = XmlDocument.parse(sectionXml);
      final sizes = <String>[];

      for (final picture in document.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'pic')) {
        final imageRef = picture.descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == 'img')
            .map((element) => element.getAttribute('binaryItemIDRef'))
            .whereType<String>()
            .cast<String?>()
            .firstWhere(
              (value) => value != null,
              orElse: () => null,
            );
        if (imageRef == null || !imageRef.startsWith('photo')) continue;

        final size = picture.descendants
            .whereType<XmlElement>()
            .firstWhere((element) => element.name.local == 'sz');
        sizes.add(
          '${size.getAttribute('width')}x${size.getAttribute('height')}',
        );
      }

      expect(sizes.length, 2);
      expect(sizes.toSet().length, 1);
    }
  });

  test('Excel filename is safe and includes the trip date', () {
    final project = Project(
      id: 'excel-filename',
      title: '배수문/보수:내역',
      tripDate: DateTime(2026, 8, 1),
    );
    expect(
      ExcelExporter.fileName(project),
      '배수문_보수_내역_설계내역서_20260801.xlsx',
    );
  });

  test('HWPX filename is safe and includes the trip date', () {
    final project = Project(
      id: 'filename-test',
      title: '배수문/점검:1',
      tripDate: DateTime(2026, 8, 1),
    );

    expect(
      HwpxExporter.fileName(project),
      '배수문_점검_1_R01_기존_출장복명서_20260801.hwpx',
    );
  });

  test('New sites use a dedicated location-map caption', () {
    final site = SiteRecord(id: 'site-map', locationNo: 'A-01');
    expect(site.photo1Caption, '위치도');
    expect(site.mapZoomLevel, 4);
    expect(site.mapStyle, 'HYBRID');
    expect(site.mapRendererVersion, 0);
  });

  test('Facility hierarchy contains the requested equipment catalog', () {
    expect(
      facilityEquipmentCatalog['양수장']!['주펌프'],
      containsAll(['양흡입펌프', '입축펌프', '횡축펌프', '다단펌프', '수중펌프', '엔진구동펌프']),
    );
    expect(
      facilityEquipmentCatalog['배수장']!['밸브'],
      containsAll(['제수변', '접형변', '체크밸브', '볼밸브', '공기변']),
    );
    expect(
      facilityEquipmentCatalog['배수장']!['제진기'],
      containsAll(['로타리식 제진기', '유압식 제진기']),
    );
    expect(
      facilityEquipmentCatalog['양수장']!['컨베이어'],
      containsAll(['경사 컨베이어', '수평 컨베이어']),
    );
    expect(
      facilityEquipmentCatalog['기계준설']!['준설 방식'],
      containsAll(['기계준설', '인력준설', '잠관준설', '암거준설', '기타']),
    );
    expect(
      facilityEquipmentCatalog['용배수로']!['수문류'],
      <String>['일체식분수문', '삽자루분수문', '급수개폐기', '기타'],
    );
    expect(
      facilityEquipmentCatalog['저수지']!.keys,
      containsAll(['사통', '비상방류시설', '수위계']),
    );
    expect(
      facilityEquipmentCatalog['저수지']!['사통'],
      containsAll(['사통권양기', '사통수문', '사통문비', '사통문틀']),
    );
    expect(
      facilityEquipmentCatalog['저수지']!['비상방류시설'],
      containsAll(['수문', '전도수문', '사이펀', '각낙판']),
    );
    expect(
      facilityEquipmentCatalog['방조제']!['비상비'],
      containsAll(['문비', '권양기', '문틀', '랙바(렉크바)', '리미트 스위치', '토크 센서']),
    );
  });

  test('Structured facility selection survives JSON and selects an HWPX template', () {
    final site = SiteRecord(
      id: 'structured-valve',
      locationNo: 'B-01',
      facilityCategory: '배수장',
      equipmentGroup: '밸브',
      equipmentItem: '체크밸브',
      diameterSpec: 'D400',
      valveDriveType: '전동식',
      quantity: 2,
    );
    site.syncTemplateTypeFromSelection();

    expect(site.facilityType, '양수장_밸브·관로');
    expect(site.componentPath, '배수장 > 밸브 > 체크밸브');
    expect(site.reportSpecification, contains('D400'));
    expect(site.reportSpecification, contains('전동식'));

    final restored = SiteRecord.fromJson(site.toJson());
    expect(restored.facilityCategory, '배수장');
    expect(restored.equipmentGroup, '밸브');
    expect(restored.equipmentItem, '체크밸브');
    expect(restored.componentPath, site.componentPath);
  });

  test('Mechanical dredging stores B H L and calculates volume', () {
    final site = SiteRecord(
      id: 'dredging',
      locationNo: 'C-01',
      facilityCategory: '기계준설',
      equipmentGroup: '수로 준설',
      equipmentItem: '기계준설',
      widthM: 2,
      heightM: 1.5,
      channelLengthM: 100,
      actionPlan: '준설',
    );
    site.syncTemplateTypeFromSelection();

    expect(site.dredgingSpecification, 'B=2m × H=1.5m × L=100m');
    expect(site.dredgingVolumeM3, 300);
    expect(site.reportSpecification, contains('준설량 300㎥'));

    final items = BoqRuleEngine.create(site);
    final dredging = items.singleWhere((item) => item.category == '준설');
    expect(dredging.name, '기계준설');
    expect(dredging.unit, '㎥');
    expect(dredging.qty, 300);
  });

  test('Structured facility labels are written into HWPX', () async {
    final site = SiteRecord(
      id: 'structured-hwpx',
      locationNo: 'D-01',
      facilityName: '제1배수장',
      facilityCategory: '배수장',
      equipmentGroup: '밸브',
      equipmentItem: '체크밸브',
      diameterSpec: 'D400',
      valveDriveType: '전동식',
    );
    site.syncTemplateTypeFromSelection();
    final project = Project(
      id: 'structured-hwpx-project',
      title: '배수장 점검',
      tripDate: DateTime(2026, 8, 3),
      sites: [site],
    );

    final bytes = await HwpxExporter.build(project);
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final section = package.files.firstWhere(
      (file) => file.name == 'Contents/section0.xml',
    );
    final xml = utf8.decode(List<int>.from(section.content as List));

    expect(xml, contains('배수장_체크밸브'));
    expect(xml, contains('제1배수장 / 체크밸브'));

    final document = XmlDocument.parse(xml);
    final textContent = document.descendants
        .whereType<XmlText>()
        .map((node) => node.value)
        .join(' ');
    expect(textContent, contains('배수장 > 밸브 > 체크밸브'));
  });

  test('Material matching accepts only uploaded design-price sources', () {
    const design = PriceCatalogEntry(
      id: 'design-gate',
      source: '2026 설계단가',
      domain: '토목',
      kind: '자재',
      code: 'M056302',
      name: '랙크형일체식분수비(SS,STS)',
      spec: '400용,권양기,랙크바포함(조달단가)',
      unit: '련',
      material: 816364,
      labor: 0,
      expense: 0,
      total: 816364,
      date: '2026',
      note: '2026년 설계단가(토목)',
    );
    const unitPrice = PriceCatalogEntry(
      id: 'daily-gate',
      source: '2026 수문5x5이하 일위대가',
      domain: '수문',
      kind: '일위대가',
      code: 'IH424040',
      name: '일체식문비(SS,STS)',
      spec: '400용,권양기,렉크바포함',
      unit: '조',
      material: 827998,
      labor: 145447,
      expense: 0,
      total: 973445,
      date: '2026',
      note: '일위대가',
    );

    final selected = AutoPriceMatcher.match(
      const [unitPrice, design],
      name: '일체식문비 자재',
      spec: '0.4m × 0.6m',
      unit: '조',
      category: '재료',
    );
    final rejected = AutoPriceMatcher.match(
      const [unitPrice],
      name: '일체식문비 자재',
      spec: '0.4m × 0.6m',
      unit: '조',
      category: '재료',
    );

    expect(selected?.selected.source, '2026 설계단가');
    expect(selected?.selected.code, 'M056302');
    expect(rejected, isNull);
  });

  test('Unregistered material stays blank in comparison and never enters quote', () {
    final project = Project(
      id: 'manual-material',
      title: '수기 자재단가',
      tripDate: DateTime(2026, 8, 5),
      estimateInitialized: true,
      estimateItems: [
        EstimateItem(
          id: 'manual-material-row',
          siteId: 'site-1',
          locationNo: 'M-01',
          category: '재료비',
          name: '미등록 특수자재',
          spec: '현장규격',
          unit: '식',
          quantity: 1,
          matchReason: '설계단가 미등록 · 단가대비표 적용단가를 수기로 입력',
        ),
      ],
    );

    final bytes = ExcelExporter.build(project);
    final workbook = xls.Excel.decodeBytes(bytes);
    expect(
      (workbook['단가대비'].cell(xls.CellIndex.indexByString('B4')).value
              as xls.TextCellValue)
          .value
          .text,
      '미등록 특수자재',
    );
    expect(
      workbook['단가대비'].cell(xls.CellIndex.indexByString('K4')).value,
      isNull,
    );
    expect(
      (workbook['견적서'].cell(xls.CellIndex.indexByString('A4')).value
              as xls.TextCellValue)
          .value
          .text,
      contains('견적 입력 대상 품목이 없습니다'),
    );

    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final directXml = utf8.decode(
      List<int>.from(
        package.findFile('xl/worksheets/sheet4.xml')!.content as List,
      ),
    );
    final comparisonXml = utf8.decode(
      List<int>.from(
        package.findFile('xl/worksheets/sheet7.xml')!.content as List,
      ),
    );
    expect(directXml, contains("'단가대비'!K4"));
    expect(comparisonXml, isNot(contains('일위대가')));
  });

  test('Reference weight tables calculate pump valve gate and transport tons', () {
    final pump = SiteRecord(
      id: 'pump-weight',
      locationNo: 'W-01',
      facilityCategory: '배수장',
      equipmentGroup: '주펌프',
      equipmentItem: '횡축펌프',
      diameterSpec: 'D300',
      quantity: 2,
    );
    final manualValve = SiteRecord(
      id: 'manual-valve-weight',
      locationNo: 'W-02',
      facilityCategory: '배수장',
      equipmentGroup: '밸브',
      equipmentItem: '제수변',
      diameterSpec: 'D300',
      valveDriveType: '수동식',
    );
    final electricValve = SiteRecord(
      id: 'electric-valve-weight',
      locationNo: 'W-03',
      facilityCategory: '배수장',
      equipmentGroup: '밸브',
      equipmentItem: '제수변',
      diameterSpec: 'D300',
      valveDriveType: '전동식',
    );
    final wholeGate = SiteRecord(
      id: 'whole-gate-weight',
      locationNo: 'W-04',
      facilityCategory: '용배수로',
      equipmentGroup: '수문류',
      equipmentItem: '문비',
      gateRepairScope: '전체교체',
      widthM: 0.4,
      heightM: 0.6,
    );
    final frameOnly = SiteRecord(
      id: 'frame-weight',
      locationNo: 'W-05',
      facilityCategory: '용배수로',
      equipmentGroup: '수문류',
      equipmentItem: '문틀',
      gateRepairScope: '부분보수',
      widthM: 0.6,
      heightM: 0.8,
    );

    expect(SteelQuantityCalculator.estimate(pump).unitWeightKg, 600);
    expect(SteelQuantityCalculator.transportTons(pump), 1.2);
    expect(SteelQuantityCalculator.estimate(manualValve).unitWeightKg, 420);
    expect(SteelQuantityCalculator.estimate(electricValve).unitWeightKg, 537);
    expect(SteelQuantityCalculator.gateTotalTons(wholeGate), closeTo(0.1174, 0.0001));
    expect(SteelQuantityCalculator.gateComponentTons(frameOnly), closeTo(0.067, 0.0001));
  });

  test('Exported money cells use accounting number format', () {
    final project = Project(
      id: 'accounting-format',
      title: '회계서식',
      tripDate: DateTime(2026, 8, 5),
      estimateInitialized: true,
      estimateItems: [
        EstimateItem(
          id: 'accounting-row',
          locationNo: 'A-01',
          category: '재료비',
          name: '시험자재',
          spec: '규격',
          unit: '개',
          quantity: 1,
          materialUnitPrice: 1000,
          priceSource: '2026 설계단가',
          priceCode: 'M-001',
        ),
      ],
    );

    final bytes = ExcelExporter.build(project);
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final stylesXml = utf8.decode(
      List<int>.from(
        package.findFile('xl/styles.xml')!.content as List,
      ),
    );
    expect(stylesXml, contains('_(* #,##0_)'));
  });


  test('Pump repair applies only the selected repair processes', () {
    final site = SiteRecord(
      id: 'pump-repair-selective',
      locationNo: '',
      facilityCategory: '배수장',
      equipmentGroup: '주펌프',
      equipmentItem: '수중펌프',
      actionPlan: '보수',
      diameterSpec: 'D300',
      pumpFlowM3h: 180,
      pumpRepairProcesses: const <String>[
        '작업준비 및 정리',
        '분해 및 설치',
      ],
    );

    final boq = BoqRuleEngine.create(site);
    expect(boq.map((item) => item.name), containsAll(<String>[
      '펌프보수 - 작업준비 및 정리',
      '펌프보수 - 분해 및 설치',
    ]));
    expect(boq, hasLength(7));
    expect(
      boq.where((item) => item.category == '펌프보수자재견적'),
      hasLength(5),
    );
    expect(boq.where((item) => item.name.contains('교체 및 설치')), isEmpty);
    expect(boq.where((item) => item.category == '운반'), isEmpty);
  });

  test('Pump repair labor and crane quantities follow the repair basis', () {
    final project = Project(
      id: 'pump-repair-price',
      title: '수중펌프 보수',
      tripDate: DateTime(2026, 8, 6),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'pump-repair-site',
          locationNo: '',
          facilityCategory: '배수장',
          equipmentGroup: '주펌프',
          equipmentItem: '수중펌프',
          actionPlan: '보수',
          diameterSpec: 'D300',
          pumpFlowM3h: 180,
          pumpRepairProcesses: const <String>[
            '작업준비 및 정리',
            '분해 및 설치',
          ],
        ),
      ],
    );

    final items = EstimateService.generatePriced(project, const <PriceCatalogEntry>[]);
    final preparation = items.singleWhere(
      (item) => item.name.contains('작업준비 및 정리'),
    );
    final lifting = items.singleWhere(
      (item) => item.name.contains('분해 및 설치'),
    );
    expect(preparation.laborUnitPrice, greaterThan(0));
    expect(preparation.expenseUnitPrice, 0);
    expect(lifting.laborUnitPrice, 0);
    expect(lifting.expenseUnitPrice, greaterThan(0));
    expect(lifting.appliedBases.single.details.any(
      (detail) => detail.name == '이동식크레인' && detail.quantity == 8,
    ), isTrue);
  });

  test('Ceiling crane excludes mobile crane from submersible repair', () {
    final project = Project(
      id: 'ceiling-crane',
      title: '천장크레인 적용',
      tripDate: DateTime(2026, 8, 6),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'ceiling-crane-site',
          locationNo: '',
          facilityCategory: '배수장',
          equipmentGroup: '주펌프',
          equipmentItem: '수중펌프',
          actionPlan: '보수',
          pumpFlowM3h: 500,
          useCeilingCrane: true,
          pumpRepairProcesses: const <String>['분해 및 설치'],
        ),
      ],
    );

    final item = EstimateService.generatePriced(
      project,
      const <PriceCatalogEntry>[],
    ).singleWhere((item) => item.name.contains('분해 및 설치'));
    expect(item.expenseUnitPrice, 0);
    expect(item.remark, contains('이동식크레인 제외'));
    expect(
      item.appliedBases.single.details.where(
        (detail) => detail.name == '이동식크레인',
      ),
      isEmpty,
    );
  });

  test('Pump repair catalog separates capacity-specific unit costs', () {
    final small = PumpRepairCatalog.basisFor(
      equipmentName: '수중펌프',
      flowM3h: 200,
      process: '작업준비 및 정리',
    );
    final large = PumpRepairCatalog.basisFor(
      equipmentName: '수중펌프',
      flowM3h: 3000,
      process: '작업준비 및 정리',
    );
    expect(small, isNotNull);
    expect(large, isNotNull);
    expect(small!.capacityLabel, isNot(large!.capacityLabel));
    expect(small.laborQuantities, isNot(large.laborQuantities));
  });

  test('Gate partial repair allows multiple components with one install item', () {
    final site = SiteRecord(
      id: 'gate-multi-repair',
      locationNo: '',
      facilityCategory: '용배수로',
      equipmentGroup: '수문류',
      equipmentItem: '일체식분수문',
      actionPlan: '보수',
      gateRepairScope: '부분보수',
      gateRepairComponents: const <String>['문비', '문틀'],
      widthM: 0.6,
      heightM: 0.8,
    );

    final boq = BoqRuleEngine.create(site);
    expect(boq.where((item) => item.category == '재료'), hasLength(2));
    expect(boq.where((item) => item.name == '잡철물제작설치'), hasLength(1));
    final install = boq.singleWhere((item) => item.name == '잡철물제작설치');
    expect(install.unit, 'ton');
    expect(
      install.qty,
      closeTo(SteelQuantityCalculator.gateComponentTons(site), 0.000001),
    );
  });

  test('Missing material uses bounded linear interpolation and comparison note', () {
    const catalog = <PriceCatalogEntry>[
      PriceCatalogEntry(
        id: 'pe-100',
        source: '2026 설계단가',
        domain: '기계설비',
        kind: '재료',
        code: 'PE100',
        name: '폴리에틸렌관',
        spec: 'D100',
        unit: 'm',
        material: 1000,
        labor: 0,
        expense: 0,
        total: 1000,
        date: '2026',
        note: '',
      ),
      PriceCatalogEntry(
        id: 'pe-200',
        source: '2026 설계단가',
        domain: '기계설비',
        kind: '재료',
        code: 'PE200',
        name: '폴리에틸렌관',
        spec: 'D200',
        unit: 'm',
        material: 3000,
        labor: 0,
        expense: 0,
        total: 3000,
        date: '2026',
        note: '',
      ),
    ];

    final result = AutoPriceMatcher.interpolateMaterial(
      catalog,
      name: '폴리에틸렌관 자재',
      spec: 'D150',
      unit: 'm',
    );
    expect(result, isNotNull);
    expect(result!.selected.material, 2000);
    expect(result.selected.code, '직선보간');
    expect(result.reason, contains('시중물가지와 비교할것'));
  });

  test('Unregistered material is retained as a manual-input row', () {
    final project = Project(
      id: 'manual-material-row',
      title: '미등록 자재',
      tripDate: DateTime(2026, 8, 6),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'manual-material-site',
          locationNo: '',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '문비',
          actionPlan: '보수',
          gateRepairScope: '부분보수',
          gateRepairComponents: const <String>['문비'],
          widthM: 0.6,
          heightM: 0.8,
        ),
      ],
    );

    final material = EstimateService.generatePriced(
      project,
      const <PriceCatalogEntry>[],
    ).singleWhere((item) => item.category.contains('재료'));
    expect(material.priceSource, '수기입력');
    expect(material.priceCode, '수기입력');
    expect(material.materialUnitPrice, 0);
    expect(material.remark, contains('수기입력'));
    expect(material.remark, contains('시중물가지와 비교할것'));
  });

  test('Repair selections persist through site JSON', () {
    final site = SiteRecord(
      id: 'repair-json',
      locationNo: '',
      facilityCategory: '배수장',
      equipmentGroup: '주펌프',
      equipmentItem: '수중펌프',
      actionPlan: '보수',
      gateRepairComponents: const <String>['문비', '권양기'],
      pumpRepairProcesses: const <String>['작업준비 및 정리', '분해 및 설치'],
      useCeilingCrane: true,
    );
    final restored = SiteRecord.fromJson(site.toJson());
    expect(restored.locationNo, isEmpty);
    expect(restored.gateRepairComponents, containsAll(<String>['문비', '권양기']));
    expect(restored.pumpRepairProcesses, containsAll(<String>[
      '작업준비 및 정리',
      '분해 및 설치',
    ]));
    expect(restored.useCeilingCrane, isTrue);
  });


  test('Pump report flow uses cubic meters per minute and CMH conversion', () {
    final site = SiteRecord(
      id: 'pump-flow-convert',
      locationNo: '',
      facilityCategory: '배수장',
      equipmentGroup: '주펌프',
      equipmentItem: '수중펌프',
    )..pumpFlowM3min = 3;
    expect(site.pumpFlowM3h, 180);
    expect(site.pumpFlowM3min, 3);
    expect(site.equipmentSpecification, contains('3㎥/min'));
    expect(site.equipmentSpecification, contains('180CMH'));
  });

  test('Gate type provides type-specific partial repair checklist', () {
    final integrated = SiteRecord(
      id: 'integrated-options',
      locationNo: '',
      facilityCategory: '용배수로',
      equipmentGroup: '수문류',
      equipmentItem: '일체식분수문',
      gateRepairScope: '부분보수',
      gateRepairComponents: const <String>['문비', '렉크바'],
    );
    final shovel = SiteRecord(
      id: 'shovel-options',
      locationNo: '',
      facilityCategory: '용배수로',
      equipmentGroup: '수문류',
      equipmentItem: '삽자루분수문',
      gateRepairScope: '부분보수',
      gateRepairComponents: const <String>['문비', '손잡이'],
    );
    expect(integrated.gateRepairOptions,
        <String>['문비', '문틀', '권양기', '렉크바', '지수고무', '기타(직접입력)']);
    expect(shovel.gateRepairOptions,
        <String>['문비', '손잡이', '기타(직접입력)']);
    expect(integrated.gateRepairChecklistText, contains('☑ 문비'));
    final integratedHoist = SiteRecord(
      id: 'integrated-hoist-option',
      locationNo: '',
      facilityCategory: '용배수로',
      equipmentGroup: '수문류',
      equipmentItem: '일체식분수문',
      gateRepairScope: '부분보수',
      gateRepairComponents: const <String>['권양기'],
    );
    expect(integratedHoist.effectiveGateRepairComponents, <String>['권양기']);
    expect(integratedHoist.gateRepairChecklistText, contains('☑ 권양기'));
    expect(shovel.gateRepairChecklistText, contains('☑ 손잡이'));
  });

  test('Gate dimensions 0.8 to 0.9 meters select a 0.8 ton hoist', () {
    final site = SiteRecord(
      id: 'hoist-auto',
      locationNo: '',
      facilityCategory: '용배수로',
      equipmentGroup: '수문류',
      equipmentItem: '일체식분수문',
      widthM: 0.8,
      heightM: 0.9,
    );
    expect(SteelQuantityCalculator.defaultHoistCapacity(site), 0.8);
  });

  test('Estimate snapshots preserve every generated version with time', () {
    final project = Project(
      id: 'history-project',
      title: '내역 이력',
      tripDate: DateTime(2026, 8, 6),
      estimateCoverTitle: '첫 내역',
      estimateInitialized: true,
      estimateCreatedAt: DateTime(2026, 8, 6, 1),
      estimateItems: <EstimateItem>[
        EstimateItem(id: 'history-item', name: '문비', unit: '문'),
      ],
    );
    EstimateService.archiveCurrent(project);
    expect(project.estimateHistory, hasLength(1));
    final restored = Project.fromJson(project.toJson());
    expect(restored.estimateHistory, hasLength(1));
    expect(restored.estimateHistory.single.title, '첫 내역');
    expect(restored.estimateHistory.single.createdAt.hour, 1);
  });


  test('Legacy irrigation gate items migrate into the new four-item catalog', () {
    final integrated = normalizeFacilitySelection(
      facilityType: '용배수로_제수문·방수문',
      equipmentSubtype: '밸브',
      category: '용배수로',
      group: '수문류',
      item: '문비',
    );
    final shovel = normalizeFacilitySelection(
      facilityType: '용배수로_제수문·방수문',
      equipmentSubtype: '밸브',
      category: '용배수로',
      group: '수문류',
      item: '삽자루식 분수문',
    );
    expect(integrated.item, '일체식분수문');
    expect(shovel.item, '삽자루분수문');
  });

  test('Integrated gate partial material uses area interpolation and weight ratio', () {
    final project = Project(
      id: 'integrated-material-price',
      title: '일체식 부분보수',
      tripDate: DateTime(2026, 8, 6),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'integrated-material-site',
          locationNo: '',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '일체식분수문',
          actionPlan: '보수',
          gateRepairScope: '부분보수',
          gateRepairComponents: const <String>['문비'],
          gateMaterial: 'SS',
          widthM: 0.75,
          heightM: 0.75,
        ),
      ],
    );
    const catalog = <PriceCatalogEntry>[
      PriceCatalogEntry(
        id: 'gate-700',
        source: '2026 설계단가',
        domain: '토목',
        kind: '자재',
        code: 'M056305',
        name: '랙크형일체식분수비(SS,STS)',
        spec: '700용,권양기,랙크바포함(조달단가)',
        unit: '련',
        material: 1000000,
        labor: 0,
        expense: 0,
        total: 1000000,
        date: '2026',
        note: '',
      ),
      PriceCatalogEntry(
        id: 'gate-800',
        source: '2026 설계단가',
        domain: '토목',
        kind: '자재',
        code: 'M056306',
        name: '랙크형일체식분수비(SS,STS)',
        spec: '800용,권양기,랙크바포함(조달단가)',
        unit: '련',
        material: 1200000,
        labor: 0,
        expense: 0,
        total: 1200000,
        date: '2026',
        note: '',
      ),
    ];
    EstimateService.resetFromSitesWithCatalog(project, catalog);
    final material = project.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.name.contains('문비'),
    );
    expect(material.priceCode, '직선보간');
    expect(material.materialUnitPrice, greaterThan(0));
    expect(material.remark, contains('중량비'));
    expect(material.remark, contains('시중물가지와 비교할것'));
  });

  test('Shovel gate leaf uses whole-gate price weight ratio and D38 handle price', () {
    final project = Project(
      id: 'shovel-material-price',
      title: '삽자루 부분보수',
      tripDate: DateTime(2026, 8, 6),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'shovel-material-site',
          locationNo: '',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '삽자루분수문',
          actionPlan: '보수',
          gateRepairScope: '부분보수',
          gateMaterial: 'STS',
          gateRepairComponents: const <String>['문비', '손잡이'],
          widthM: 0.6,
          heightM: 0.3,
        ),
      ],
    );
    const catalog = <PriceCatalogEntry>[
      PriceCatalogEntry(
        id: 'shovel-400',
        source: '사급자재 단가대비표',
        domain: '공통',
        kind: '자재',
        code: 'SGB-20',
        name: '농수로 삽자루 수문 STS',
        spec: '400x400',
        unit: '조',
        material: 396000,
        labor: 0,
        expense: 0,
        total: 396000,
        date: '2026-08-13',
        note: '',
      ),
      PriceCatalogEntry(
        id: 'shovel-500',
        source: '사급자재 단가대비표',
        domain: '공통',
        kind: '자재',
        code: 'SGB-21',
        name: '농수로 삽자루 수문 STS',
        spec: '500x500',
        unit: '조',
        material: 462000,
        labor: 0,
        expense: 0,
        total: 462000,
        date: '2026-08-13',
        note: '',
      ),
      PriceCatalogEntry(
        id: 'sts-handle',
        source: '2026 설계단가',
        domain: '토목',
        kind: '자재',
        code: 'M060238',
        name: '구조용스테인레스강관',
        spec: 'STS304 ø38.1*1.5t',
        unit: 'm',
        material: 8210,
        labor: 0,
        expense: 0,
        total: 8210,
        date: '2026',
        note: '',
      ),
    ];
    EstimateService.resetFromSitesWithCatalog(project, catalog);
    final leaf = project.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.name.contains('문비'),
    );
    final handle = project.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.name.contains('손잡이'),
    );
    expect(leaf.priceSource, '사급자재 단가대비표');
    expect(leaf.priceCode, '직선보간');
    expect(leaf.materialUnitPrice, closeTo(383314, 1));
    expect(leaf.materialUnitPrice, isNot(32000));
    expect(leaf.remark, contains('문비 중량비'));
    expect(leaf.remark, contains('사급자재 대체단가'));
    expect(SteelQuantityCalculator.shovelGateLeafKg(project.sites.single), 23);
    expect(leaf.remark, contains('삽자루문비 중량계산서'));
    expect(leaf.remark, contains('23kg'));
    expect(handle.priceCode, contains('M060238'));
    expect(handle.remark, contains('1.2m'));
  });

  test('Direct cost one-money cell is stored in merged C to D with a formula', () {
    final project = Project(
      id: 'direct-cost-accounting',
      title: '회계서식',
      tripDate: DateTime(2026, 8, 6),
      estimateInitialized: true,
      estimateItems: <EstimateItem>[
        EstimateItem(
          id: 'accounting-item',
          category: '재료비',
          name: '재료',
          unit: '식',
          materialUnitPrice: 1000,
        ),
      ],
    );
    final workbook = xls.Excel.decodeBytes(ExcelExporter.build(project));
    expect(
      workbook['순공사비'].cell(xls.CellIndex.indexByString('C2')).value,
      isA<xls.FormulaCellValue>(),
    );
  });

  test('Survey number groups multiple equipment in one HWPX inspection table', () async {
    final project = Project(
      id: 'grouped-report',
      title: '복합시설 점검',
      tripDate: DateTime(2026, 8, 6),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'group-pump',
          locationNo: '조사-1',
          facilityName: '제1배수장',
          facilityCategory: '배수장',
          equipmentGroup: '주펌프',
          equipmentItem: '양흡입펌프',
          diameterSpec: 'D400',
          pumpFlowM3h: 120,
          inspectionDetails: '베어링 소음 확인',
        ),
        SiteRecord(
          id: 'group-gate',
          locationNo: '조사-1',
          facilityName: '제1분수문',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '일체식분수문',
          gateRepairScope: '부분보수',
          gateRepairComponents: <String>['문비', '렉크바'],
          gateSurveyMaterial: 'SS',
          gateRepairMaterial: 'STS',
          widthM: 0.8,
          heightM: 0.8,
          inspectionDetails: '문비 부식 확인',
        ),
        SiteRecord(
          id: 'group-rake',
          locationNo: '조사-1',
          facilityName: '제1제진기',
          facilityCategory: '배수장',
          equipmentGroup: '제진기',
          equipmentItem: '로타리식 제진기',
          actionPlan: '보수',
          stationRepairComponents: <String>['레이크', '체인류'],
          inspectionDetails: '체인 장력 불량',
        ),
      ],
    );
    for (final site in project.sites) {
      site.syncTemplateTypeFromSelection();
    }

    final bytes = await HwpxExporter.build(project);
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final section0 = package.files.firstWhere(
      (file) => file.name == 'Contents/section0.xml',
    );
    final xml = utf8.decode(List<int>.from(section0.content as List));
    final text = XmlDocument.parse(xml).descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 't')
        .map((element) => element.innerText)
        .join(' ');

    expect(text, contains('출장복명서'));
    expect(text, contains('제1배수장'));
    expect(text, contains('제1분수문'));
    expect(text, contains('제1제진기'));
    expect(text, contains('점검대상'));
    expect(text, contains('점검내용'));
    expect(text, contains('베어링 소음 확인'));
    expect(text, contains('문비 부식 확인'));
    expect(text, contains('조사재질: SS'));
    expect(text, contains('보수재질: STS'));
    expect(text, contains('체인 장력 불량'));
    expect(RegExp('출장복명서').allMatches(text).length, 1);

    final document = XmlDocument.parse(xml);
    final inspectionTable = document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')
        .singleWhere(
          (table) => table.getAttribute('colCnt') == '7' &&
              table.descendants
                  .whereType<XmlElement>()
                  .where((element) => element.name.local == 't')
                  .map((element) => element.innerText)
                  .join()
                  .contains('점검대상'),
        );
    expect(inspectionTable.getAttribute('rowCnt'), '5');
    expect(inspectionTable.getAttribute('colCnt'), '7');
    expect(text, contains('규격(mm)'));
    final firstCellWidth = inspectionTable.descendants
        .whereType<XmlElement>()
        .firstWhere((element) => element.name.local == 'cellSz')
        .getAttribute('width');
    expect(firstCellWidth, '3600');
  });

  test('Blank guardian and complainant rows are removed from single HWPX', () async {
    final project = Project(
      id: 'compact-single-report',
      title: '출장복명서',
      tripDate: DateTime(2026, 8, 10),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'compact-pump',
          facilityType: '양수장_펌프',
          facilityName: '제1배수장',
          notes: '수중펌프',
          diameterSpec: 'D300',
          pumpPowerKw: 15,
          pumpPoleCount: 4,
          pumpFlowM3h: 180,
        ),
      ],
    );
    final bytes = await HwpxExporter.build(project);
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final section = package.files.firstWhere(
      (file) => file.name == 'Contents/section0.xml',
    );
    final xml = utf8.decode(List<int>.from(section.content as List));
    final document = XmlDocument.parse(xml);
    final inspection = document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')
        .singleWhere((table) => table.getAttribute('colCnt') == '4' &&
            table.descendants
                .whereType<XmlElement>()
                .where((element) => element.name.local == 't')
                .map((element) => element.innerText)
                .join()
                .contains('점검 항목'));
    final text = inspection.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 't')
        .map((element) => element.innerText)
        .join();
    expect(inspection.getAttribute('rowCnt'), '9');
    expect(text, isNot(contains('감 시 원')));
    expect(text, isNot(contains('민 원 인')));
    expect(text, contains('수중펌프'));
    expect(text, contains('D300 / 15kW / 4P / Q=3㎥/min'));
  });

  test('Dredging choices do not create demolition items', () {
    for (final type in const <String>[
      '기계준설',
      '인력준설',
      '잠관준설',
      '암거준설',
      '기타',
    ]) {
      final site = SiteRecord(
        id: 'dredging-$type',
        facilityCategory: '기계준설',
        equipmentGroup: '준설 방식',
        equipmentItem: type,
        actionPlan: '준설',
        includeDemolition: true,
        widthM: 2,
        heightM: 1,
        channelLengthM: 10,
      );
      final items = BoqRuleEngine.create(site);
      expect(items.any((item) => item.category == '철거'), isFalse);
      expect(items.singleWhere((item) => item.category == '준설').name, type);
    }
  });

  test('Station rake and conveyor repair selections create only selected quote rows', () {
    final rake = SiteRecord(
      id: 'rake-repair',
      facilityCategory: '배수장',
      equipmentGroup: '제진기',
      equipmentItem: '로타리식 제진기',
      actionPlan: '보수',
      stationRepairComponents: <String>['레이크', '체인류'],
    );
    final rakeItems = BoqRuleEngine.create(rake);
    expect(
      rakeItems.where((item) => item.category == '설비보수자재견적')
          .map((item) => item.name),
      containsAll(<String>['레이크 자재', '체인류 자재']),
    );
    expect(rakeItems.any((item) => item.name.contains('스프라켓')), isFalse);
    expect(
      rakeItems.where((item) => item.name == '로타리식 제진기 부분보수'),
      hasLength(1),
    );

    final conveyor = SiteRecord(
      id: 'conveyor-repair',
      facilityCategory: '양수장',
      equipmentGroup: '컨베이어',
      equipmentItem: '경사 컨베이어',
      actionPlan: '보수',
      stationRepairComponents: <String>['벨트', '기타(직접입력)'],
      stationCustomRepairComponent: '베어링',
    );
    expect(conveyor.effectiveStationRepairComponents, <String>['벨트', '베어링']);
  });

  test('Pump repair leaves five quote rows and double suction excludes auto detach', () {
    final repairProject = Project(
      id: 'pump-repair-quotes',
      title: '펌프보수',
      tripDate: DateTime(2026, 8, 6),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'pump-repair-site',
          facilityCategory: '배수장',
          equipmentGroup: '주펌프',
          equipmentItem: '양흡입펌프',
          actionPlan: '보수',
          pumpRepairProcesses: <String>['작업준비 및 정리'],
        ),
      ],
    );
    final quoteNames = BoqRuleEngine.create(repairProject.sites.first)
        .where((item) => item.category == '펌프보수자재견적')
        .map((item) => item.name)
        .toList();
    expect(quoteNames, <String>['견적1', '견적2', '견적3', '견적4', '견적5']);

    final replacement = Project(
      id: 'double-suction-match',
      title: '양흡입펌프 교체',
      tripDate: DateTime(2026, 8, 6),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'double-suction-site',
          facilityCategory: '배수장',
          equipmentGroup: '주펌프',
          equipmentItem: '양흡입펌프',
          actionPlan: '교체',
          diameterSpec: 'D300',
        ),
      ],
    );
    const catalog = <PriceCatalogEntry>[
      PriceCatalogEntry(
        id: 'auto-detach',
        source: '2026 설계단가',
        domain: '기계',
        kind: '자재',
        code: 'AUTO',
        name: '수중모터펌프 자동탈착장치',
        spec: 'D300',
        unit: '대',
        material: 999999,
        labor: 0,
        expense: 0,
        total: 999999,
        date: '2026',
        note: '',
      ),
      PriceCatalogEntry(
        id: 'double-suction',
        source: '2026 설계단가',
        domain: '기계',
        kind: '자재',
        code: 'DOUBLE',
        name: '양흡입볼류트펌프',
        spec: 'D300',
        unit: '대',
        material: 123456,
        labor: 0,
        expense: 0,
        total: 123456,
        date: '2026',
        note: '',
      ),
    ];
    EstimateService.resetFromSitesWithCatalog(replacement, catalog);
    final material = replacement.estimateItems.singleWhere(
      (item) => item.name == '양흡입펌프 자재',
    );
    expect(material.priceCode, isNot('AUTO'));
    // BUILD88+ requires an actual H(m) to select a double-suction pump.
    // D300 alone is insufficient even if one catalog entry is available.
    expect(material.priceCode, '견적대상');
    expect(material.matchReason, contains('양정'));
  });

  test('Direct cost group headings use facility name without district name', () {
    final project = Project(
      id: 'direct-facility-only',
      title: '시설명 출력',
      tripDate: DateTime(2026, 8, 6),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'direct-site',
          locationNo: '지구명-01',
          facilityName: '제1배수장',
          facilityCategory: '배수장',
          equipmentGroup: '밸브',
          equipmentItem: '체크밸브',
        ),
      ],
    );
    EstimateService.resetFromSites(project);
    final workbook = xls.Excel.decodeBytes(ExcelExporter.build(project));
    final sheet = workbook['순공사비'];
    final values = <String>[];
    for (var row = 0; row < sheet.maxRows; row++) {
      final value = sheet.cell(
        xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
      ).value;
      if (value is xls.TextCellValue) values.add(value.value.text ?? '');
    }
    expect(values, contains('1. 제1배수장'));
    expect(values.any((value) => value.contains('지구명-01 제1배수장')), isFalse);
  });

  test('Photo captions use location map and blank direct input defaults', () {
    final fresh = SiteRecord(id: 'photo-default');
    expect(fresh.photo1Caption, '위치도');
    expect(fresh.photo2Caption, isEmpty);
    expect(AdditionalPhoto(id: 'extra-default').caption, isEmpty);

    final migrated = SiteRecord.fromJson(<String, dynamic>{
      'id': 'photo-legacy',
      'photo1Caption': '위성위치도(지명포함)',
      'photo2Caption': '시설물 상세',
      'additionalPhotos': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'legacy-extra',
          'caption': '시설물 상세',
        },
      ],
    });
    expect(migrated.photo1Caption, '위치도');
    expect(migrated.photo2Caption, isEmpty);
    expect(migrated.additionalPhotos.single.caption, isEmpty);

    final capped = SiteRecord.fromJson(<String, dynamic>{
      'id': 'photo-cap',
      'additionalPhotos': List<Map<String, dynamic>>.generate(
        60,
        (index) => <String, dynamic>{'id': 'extra-$index'},
      ),
    });
    expect(capped.additionalPhotos, hasLength(58));
  });

  test('Rack integrated gate STS repair uses full gate price times leaf weight ratio', () {
    final project = Project(
      id: 'rack-sts-only',
      title: '렉크형 STS 부분보수',
      tripDate: DateTime(2026, 8, 7),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'rack-sts-site',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '일체식분수문',
          actionPlan: '보수',
          gateRepairScope: '부분보수',
          gateRepairComponents: const <String>['문비'],
          gateSurveyMaterial: 'SS',
          gateRepairMaterial: 'STS',
          widthM: 0.8,
          heightM: 0.8,
        ),
      ],
    );
    const catalog = <PriceCatalogEntry>[
      PriceCatalogEntry(
        id: 'mixed-product',
        source: '2026 설계단가',
        domain: '토목',
        kind: '자재',
        code: 'M056306',
        name: '랙크형일체식분수비(SS,STS)',
        spec: '800용,권양기,랙크바포함(조달단가)',
        unit: '련',
        material: 1200000,
        labor: 0,
        expense: 0,
        total: 1200000,
        date: '2026',
        note: '',
      ),
      PriceCatalogEntry(
        id: 'sts-product',
        source: '2026 설계단가',
        domain: '토목',
        kind: '자재',
        code: 'M056326',
        name: '랙크형일체식분수비(STS,STS)',
        spec: '800용,권양기,랙크바포함(조달단가)',
        unit: '련',
        material: 1576363,
        labor: 0,
        expense: 0,
        total: 1576363,
        date: '2026',
        note: '',
      ),
      PriceCatalogEntry(
        id: 'pure-sts-kg',
        source: '2026 설계단가',
        domain: '전기',
        kind: '자재',
        code: 'M078200',
        name: '외함재질(가공비포함)',
        spec: 'Kg당, STAINLESS STEEL(STS)',
        unit: 'kg',
        material: 32000,
        labor: 0,
        expense: 0,
        total: 32000,
        date: '2026',
        note: '',
      ),
    ];

    EstimateService.resetFromSitesWithCatalog(project, catalog);
    final material = project.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.name.contains('문비'),
    );
    final weights = SteelQuantityCalculator.interpolatedGate(project.sites.single);
    final expected = 1576363 * weights.gateLeafKg / weights.totalKg;
    expect(project.sites.single.gateSurveyMaterial, 'SS');
    expect(project.sites.single.gateRepairMaterial, 'STS');
    expect(material.priceCode, 'M056326');
    expect(material.materialUnitPrice, closeTo(expected.roundToDouble(), 1));
    expect(material.materialUnitPrice, isNot(32000));
    expect(material.remark, contains('중량비'));
    expect(material.remark, contains('STS,STS'));
  });


  test('Rack hoist uses private material price only when design price is absent', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'rack-private-fallback',
      title: '렉크형권양기 사급자재 대체단가',
      tripDate: DateTime(2026, 8, 13),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'rack-private-site',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '일체식분수문',
          actionPlan: '보수',
          gateRepairScope: '부분보수',
          gateRepairComponents: const <String>['권양기'],
          hoistCapacityTon: 0.8,
          widthM: 0.8,
          heightM: 0.9,
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(project, entries);
    final hoist = project.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.name.contains('렉크형권양기'),
    );
    expect(hoist.name, '렉크형권양기');
    expect(hoist.spec, '0.8톤');
    expect(hoist.materialUnitPrice, 1050000);
    expect(hoist.priceSource, '사급자재 단가대비표');
    expect(hoist.priceCode, 'SGB-26');
  });

  test('Rack hoist keeps exact design price ahead of private fallback', () {
    const catalog = <PriceCatalogEntry>[
      PriceCatalogEntry(
        id: 'design-rack-08',
        source: '2026 설계단가',
        domain: '기계',
        kind: '자재',
        code: 'DESIGN-RACK-08',
        name: '랙크형권양기',
        spec: '0.8Ton',
        unit: '대',
        material: 990000,
        labor: 0,
        expense: 0,
        total: 990000,
        date: '2026',
        note: '',
      ),
      PriceCatalogEntry(
        id: 'private-rack-08',
        source: '사급자재 단가대비표',
        domain: '공통',
        kind: '자재',
        code: 'SGB-26',
        name: '랙크형권양기',
        spec: '0.8Ton',
        unit: '대',
        material: 1050000,
        labor: 0,
        expense: 0,
        total: 1050000,
        date: '2026-08-13',
        note: '',
      ),
    ];
    final project = Project(
      id: 'rack-design-priority',
      title: '렉크형권양기 설계단가 우선',
      tripDate: DateTime(2026, 8, 13),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'rack-design-site',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '일체식분수문',
          actionPlan: '보수',
          gateRepairScope: '부분보수',
          gateRepairComponents: const <String>['권양기'],
          hoistCapacityTon: 0.8,
          widthM: 0.8,
          heightM: 0.9,
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(project, catalog);
    final hoist = project.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.name.contains('렉크형권양기'),
    );
    expect(hoist.name, '렉크형권양기');
    expect(hoist.spec, '0.8톤');
    expect(hoist.materialUnitPrice, 990000);
    expect(hoist.priceSource, '2026 설계단가');
    expect(hoist.priceCode, 'DESIGN-RACK-08');
  });

  test('Freight and unloading are separated in direct cost', () {
    final project = Project(
      id: 'freight-unloading',
      title: '하차료 검증',
      tripDate: DateTime(2026, 8, 13),
      sites: <SiteRecord>[
        SiteRecord(
          id: 'freight-site',
          locationNo: '1',
          facilityCategory: '양수장/배수장',
          equipmentGroup: '주펌프',
          equipmentItem: '수중펌프',
          actionPlan: '교체',
          diameterSpec: 'D400',
          pumpPowerKw: 15,
          quantity: 1,
        ),
      ],
    );
    final workbook = xls.Excel.decodeBytes(ExcelExporter.build(project));
    final freight = workbook['운임'];
    expect(
      freight.cell(xls.CellIndex.indexByString('D8')).value.toString(),
      contains('2030'),
    );
    expect(
      freight.cell(xls.CellIndex.indexByString('E8')).value,
      isA<xls.FormulaCellValue>(),
    );
    final package = ZipDecoder().decodeBytes(ExcelExporter.build(project), verify: true);
    final directXml = utf8.decode(
      List<int>.from(package.findFile('xl/worksheets/sheet4.xml')!.content as List),
    );
    expect(directXml, contains("'운임'!C8"));
    expect(directXml, contains("'운임'!D4"));
  });

  test('Summary stacks cost group labels and overview leaves overflow cells empty', () {
    final project = Project(
      id: 'layout-build79',
      title: '아주 긴 사업명은 옆 셀을 비워 가로로 계속 표시되어야 함',
      area: '아주 긴 위치명도 한 셀에 맞춤 없이 오른쪽으로 표시',
      purpose: '시설물 보수를 위한 아주 긴 공사목적 문구',
      tripDate: DateTime(2026, 8, 13),
      sites: <SiteRecord>[
        SiteRecord(
          id: '9876543210-internal-id',
          locationNo: '1',
          facilityName: '테스트수문',
          facilityCategory: '용배수로',
          equipmentGroup: '수문류',
          equipmentItem: '일체식분수문',
          actionPlan: '보수',
          gateRepairScope: '부분보수',
          gateRepairComponents: const <String>['문비'],
          address: '',
          widthM: 0.8,
          heightM: 0.8,
        ),
      ],
    );
    final bytes = ExcelExporter.build(project);
    final workbook = xls.Excel.decodeBytes(bytes);
    final overview = workbook['사업개요'];
    final summary = workbook['총괄표'];
    expect(overview.cell(xls.CellIndex.indexByString('C3')).value, isNull);
    expect(overview.cell(xls.CellIndex.indexByString('C4')).value, isNull);
    expect(overview.cell(xls.CellIndex.indexByString('C5')).value, isNull);
    expect(
      (summary.cell(xls.CellIndex.indexByString('A5')).value as xls.TextCellValue)
          .value
          .text,
      '순\n공\n사\n비',
    );
    expect(
      (summary.cell(xls.CellIndex.indexByString('B7')).value as xls.TextCellValue)
          .value
          .text,
      '노\n무\n비',
    );
    expect(
      (summary.cell(xls.CellIndex.indexByString('B10')).value as xls.TextCellValue)
          .value
          .text,
      '경\n비',
    );
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final directXml = utf8.decode(
      List<int>.from(package.findFile('xl/worksheets/sheet4.xml')!.content as List),
    );
    expect(directXml, isNot(contains('9876543210-internal-id')));
  });



  test('Vacuum pump replacement uses kW general-pump basis even when flow is entered', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'vacuum-pump-build86',
      title: '진공펌프 단가 검증',
      tripDate: DateTime(2026, 9, 7),
      sites: [
        SiteRecord(
          id: 'vacuum-01',
          locationNo: 'VP-01',
          facilityCategory: '배수장',
          equipmentGroup: '보조펌프',
          equipmentItem: '진공펌프',
          actionPlan: '교체',
          includeDemolition: true,
          pumpPowerKw: 5.5,
          pumpFlowM3h: 600,
          diameterSpec: 'D50',
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(project, entries);

    final material = project.estimateItems.firstWhere(
      (item) => item.category == '재료비' && item.name.contains('진공펌프'),
    );
    final installation = project.estimateItems.firstWhere(
      (item) => item.category == '설치비' && item.name.contains('일반펌프'),
    );

    expect(material.materialUnitPrice, 3744000);
    expect(installation.priceCode, '양배-142');
    expect(installation.unitPrice, 415977);
    expect(installation.spec, contains('5.5'));
    expect(installation.unitPrice, lessThan(1000000));
    expect(
      project.estimateItems.any(
        (item) => item.name == '펌프 설치 (1대당)' && item.spec.contains('501 - 600'),
      ),
      isFalse,
    );
    expect(EstimateService.total(project), lessThan(6000000));
  });


  test('Vacuum pump without motor kW does not auto-pick material or flow installation', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'vacuum-pump-no-kw-build86',
      title: '진공펌프 동력 누락 검증',
      tripDate: DateTime(2026, 9, 7),
      sites: [
        SiteRecord(
          id: 'vacuum-no-kw',
          locationNo: 'VP-02',
          facilityCategory: '배수장',
          equipmentGroup: '보조펌프',
          equipmentItem: '진공펌프',
          actionPlan: '교체',
          pumpFlowM3h: 600,
          diameterSpec: 'D50',
        ),
      ],
    );

    EstimateService.resetFromSitesWithCatalog(project, entries);

    final material = project.estimateItems.firstWhere(
      (item) => item.category == '재료비' && item.name.contains('진공펌프'),
    );
    final installation = project.estimateItems.firstWhere(
      (item) => item.category == '설치비',
    );
    expect(material.priceSource, '견적');
    expect(material.materialUnitPrice, 0);
    expect(installation.priceSource, '견적');
    expect(installation.unitPrice, 0);
    expect(
      project.estimateItems.any((item) => item.name == '펌프 설치 (1대당)'),
      isFalse,
    );
  });


  test('BUILD88 freight separates transport and unloading and uses Gwangju regional distance', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final site = SiteRecord(
      id: 'freight-mokpo',
      facilityCategory: '배수장',
      equipmentGroup: '보조펌프',
      equipmentItem: '배수펌프',
      actionPlan: '교체',
      diameterSpec: 'D100',
      pumpPowerKw: 5.5,
      address: '전라남도 목포시',
    );
    final basis = FreightCalculator.basisFor(site);
    expect(basis.appliedDistanceKm, 90);
    expect(basis.ratePerTon, 61333);

    final project = Project(
      id: 'freight-build87',
      title: '운반 하차 분리 검증',
      tripDate: DateTime(2026, 9, 8),
      sites: [site],
    );
    EstimateService.resetFromSitesWithCatalog(project, entries);
    final freight = project.estimateItems.singleWhere(
      (item) => item.category == '운반비',
    );
    final unloading = project.estimateItems.singleWhere(
      (item) => item.category == '하차료',
    );
    expect(freight.spec, contains('90 km'));
    expect(freight.expenseUnitPrice, 61333);
    expect(unloading.expenseUnitPrice, 2030);
    expect(freight.name, '기계 운반비');
    expect(unloading.name, '기계 하차료');
  });

  test('BUILD88 drain pump uses sump-drain kW installation even when large flow is entered', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'drain-pump-build87',
      title: '배수펌프 적산 검증',
      tripDate: DateTime(2026, 9, 8),
      sites: [
        SiteRecord(
          id: 'drain-01',
          facilityCategory: '배수장',
          equipmentGroup: '보조펌프',
          equipmentItem: '배수펌프',
          actionPlan: '교체',
          diameterSpec: 'D100',
          pumpPowerKw: 5.5,
          pumpFlowM3h: 600,
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(project, entries);
    final material = project.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.name.contains('배수펌프'),
    );
    final installation = project.estimateItems.singleWhere(
      (item) => item.category == '설치비' && item.name.contains('집수정'),
    );
    expect(material.materialUnitPrice, 7616000);
    expect(installation.priceCode, '양배-154');
    expect(installation.unitPrice, 755050);
    expect(project.estimateItems.any((item) => item.name == '펌프 설치 (1대당)'), isFalse);
  });

  test('BUILD88 check valve below D300 uses valve-cock basis and D300 uses gate-valve fallback', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final d250 = AutoPriceMatcher.match(
      entries,
      name: '체크밸브 교체 및 설치',
      spec: 'D250 / 수동식',
      unit: '대',
      category: '설치',
    );
    final d225 = AutoPriceMatcher.match(
      entries,
      name: '체크밸브 교체 및 설치',
      spec: 'D225 / 수동식',
      unit: '대',
      category: '설치',
    );
    final d300 = AutoPriceMatcher.match(
      entries,
      name: '체크밸브 교체 및 설치',
      spec: 'D300 / 수동식',
      unit: '대',
      category: '설치',
    );
    expect(d250?.selected.code, '기계-56');
    expect(d250?.selected.name.replaceAll(' ', ''), '밸브및콕류설치');
    expect(d225?.selected.name, contains('제수밸브'));
    expect(d300?.selected.code, '양배-49');
    expect(d300?.selected.name, contains('제수밸브'));
  });

  test('BUILD88 flexible flange and expansion joint use gate-valve installation basis', () async {
    final entries = await PriceCatalogRepository.instance.load();
    for (final name in ['유동후렌지 교체 및 설치', '신축관 교체 및 설치']) {
      final match = AutoPriceMatcher.match(
        entries,
        name: name,
        spec: 'D300',
        unit: '대',
        category: '설치',
      );
      expect(match?.selected.code, '양배-49');
      expect(match?.selected.name, contains('제수밸브'));
    }
  });

  test('BUILD88 double suction pump head between catalog points uses linear interpolation', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'head-interpolation-build87',
      title: '양정 직선보간 검증',
      tripDate: DateTime(2026, 9, 8),
      sites: [
        SiteRecord(
          id: 'double-head-35',
          facilityCategory: '배수장',
          equipmentGroup: '주펌프',
          equipmentItem: '양흡입펌프',
          actionPlan: '교체',
          diameterSpec: 'D300',
          pumpHeadM: 35,
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(project, entries);
    final material = project.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.name == '양흡입펌프 자재',
    );
    expect(material.priceCode, '직선보간-양정');
    expect(material.materialUnitPrice, 28303000);
    expect(material.matchReason, contains('직선보간'));
  });

  test('BUILD88 vertical pump stage and electric butterfly stage do not cross-match', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final verticalProject = Project(
      id: 'vertical-stage-build87',
      title: '입축펌프 상식 검증',
      tripDate: DateTime(2026, 9, 8),
      sites: [
        SiteRecord(
          id: 'vertical-01',
          facilityCategory: '배수장',
          equipmentGroup: '주펌프',
          equipmentItem: '입축사류펌프',
          actionPlan: '교체',
          diameterSpec: 'D300',
          pumpStageType: '2상식',
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(verticalProject, entries);
    final verticalMaterial = verticalProject.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.name.contains('입축사류펌프'),
    );
    expect(verticalMaterial.priceCode, 'M071003');
    expect(verticalMaterial.materialUnitPrice, 36611000);

    final valveProject = Project(
      id: 'valve-stage-build87',
      title: '접형변 상식 검증',
      tripDate: DateTime(2026, 9, 8),
      sites: [
        SiteRecord(
          id: 'bfv-2stage',
          facilityCategory: '배수장',
          equipmentGroup: '밸브',
          equipmentItem: '접형변',
          actionPlan: '교체',
          diameterSpec: 'D300',
          valveDriveType: '전동식',
          valveStageType: '2상식',
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(valveProject, entries);
    final valveMaterial = valveProject.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.siteId == 'bfv-2stage',
    );
    expect(valveMaterial.priceCode, 'M073303');
    expect(valveMaterial.materialUnitPrice, 6492000);

    final unavailable = Project(
      id: 'valve-1stage-build87',
      title: '없는 상식 대체금지',
      tripDate: DateTime(2026, 9, 8),
      sites: [
        SiteRecord(
          id: 'bfv-1stage',
          facilityCategory: '배수장',
          equipmentGroup: '밸브',
          equipmentItem: '접형변',
          actionPlan: '교체',
          diameterSpec: 'D300',
          valveDriveType: '전동식',
          valveStageType: '1상식',
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(unavailable, entries);
    final unavailableMaterial = unavailable.estimateItems.singleWhere(
      (item) => item.category == '재료비' && item.siteId == 'bfv-1stage',
    );
    expect(unavailableMaterial.priceSource, '견적');
    expect(unavailableMaterial.materialUnitPrice, 0);
    expect(unavailableMaterial.matchReason, contains('다른 상식으로 대체 금지'));
  });

  test('BUILD88 screen creates one combined fabrication-installation rule', () {
    final site = SiteRecord(
      id: 'screen-build87',
      facilityCategory: '용배수로',
      equipmentGroup: '스크린류',
      equipmentItem: '스크린',
      actionPlan: '교체',
      widthM: 2,
      heightM: 2,
    );
    final items = BoqRuleEngine.create(site);
    expect(items.where((item) => item.name == '스크린 제작·설치'), hasLength(1));
    expect(items.any((item) => item.name == '스크린 제작'), isFalse);
    expect(items.any((item) => item.name == '스크린 설치'), isFalse);
  });


  test('BUILD89 strainer uses valve-cock installation and keeps body material as quote', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'strainer-build89',
      title: '스트레이너 검증',
      tripDate: DateTime(2026, 9, 8),
      sites: [
        SiteRecord(
          id: 'strainer-01',
          facilityCategory: '배수장',
          equipmentGroup: '기타부속',
          equipmentItem: '스트레이너',
          actionPlan: '교체',
          diameterSpec: 'D100',
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(project, entries);
    final material = project.estimateItems.singleWhere(
      (item) => item.siteId == 'strainer-01' && item.priceCode == '스트레이너자재견적',
    );
    final installation = project.estimateItems.singleWhere(
      (item) => item.siteId == 'strainer-01' && item.priceCode == '기계-52',
    );
    expect(material.priceSource, '견적');
    expect(material.materialUnitPrice, 0);
    expect(installation.unitPrice, 72539);
    expect(installation.name, contains('스트레이너'));
  });

  test('BUILD90 seal and drain lines support galvanized steel and STS with matching pipe bases', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'service-pipe-build90',
      title: '봉수 드레인 배관 SS STS 검증',
      tripDate: DateTime(2026, 9, 8),
      sites: [
        SiteRecord(
          id: 'seal-line-ss-01',
          facilityCategory: '배수장',
          equipmentGroup: '기타부속',
          equipmentItem: '봉수라인',
          actionPlan: '교체',
          equipmentMaterial: 'SS',
          diameterSpec: 'D50',
          pipeLengthM: 10,
          installationLocation: '옥내',
        ),
        SiteRecord(
          id: 'drain-line-ss-01',
          facilityCategory: '배수장',
          equipmentGroup: '기타부속',
          equipmentItem: '드레인배관',
          actionPlan: '교체',
          equipmentMaterial: 'SS',
          diameterSpec: 'D50',
          pipeLengthM: 10,
          installationLocation: '옥외',
        ),
        SiteRecord(
          id: 'seal-line-sts-01',
          facilityCategory: '배수장',
          equipmentGroup: '기타부속',
          equipmentItem: '봉수라인',
          actionPlan: '교체',
          equipmentMaterial: 'STS',
          diameterSpec: 'D50',
          pipeLengthM: 10,
          installationLocation: '옥내',
        ),
        SiteRecord(
          id: 'drain-line-sts-01',
          facilityCategory: '배수장',
          equipmentGroup: '기타부속',
          equipmentItem: '드레인배관',
          actionPlan: '교체',
          equipmentMaterial: 'STS',
          diameterSpec: 'D50',
          pipeLengthM: 10,
          installationLocation: '옥외',
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(project, entries);
    final sealSsMaterial = project.estimateItems.singleWhere(
      (item) => item.siteId == 'seal-line-ss-01' && item.priceCode == 'M053395',
    );
    final sealSsInstall = project.estimateItems.singleWhere(
      (item) => item.siteId == 'seal-line-ss-01' && item.priceCode == 'MBA261100070',
    );
    final drainSsInstall = project.estimateItems.singleWhere(
      (item) => item.siteId == 'drain-line-ss-01' && item.priceCode == 'MBA261100030',
    );
    final sealStsMaterial = project.estimateItems.singleWhere(
      (item) => item.siteId == 'seal-line-sts-01' && item.priceCode == 'M061105',
    );
    final sealStsInstall = project.estimateItems.singleWhere(
      (item) => item.siteId == 'seal-line-sts-01' && item.priceCode == '기계-237',
    );
    final drainStsInstall = project.estimateItems.singleWhere(
      (item) => item.siteId == 'drain-line-sts-01' && item.priceCode == '기계-238',
    );
    expect(sealSsMaterial.materialUnitPrice, 8170);
    expect(sealSsInstall.unitPrice, 27554);
    expect(drainSsInstall.unitPrice, 19075);
    expect(sealStsMaterial.materialUnitPrice, 27280);
    expect(sealStsInstall.unitPrice, 26835);
    expect(drainStsInstall.unitPrice, 24032);
  });

  test('BUILD89 overhead crane auto-applies only new installation and repair stays review', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final newProject = Project(
      id: 'crane-new-build89',
      title: '천장크레인 신규 검증',
      tripDate: DateTime(2026, 9, 8),
      sites: [
        SiteRecord(
          id: 'crane-new-01',
          facilityCategory: '배수장',
          equipmentGroup: '부대설비',
          equipmentItem: '천장주행크레인',
          actionPlan: '신설',
          equipmentWeightTon: 2,
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(newProject, entries);
    final newInstall = newProject.estimateItems.singleWhere(
      (item) => item.siteId == 'crane-new-01' && item.priceCode == '양배-37',
    );
    expect(newInstall.unitPrice, 2385578);

    final repairSite = SiteRecord(
      id: 'crane-repair-01',
      facilityCategory: '배수장',
      equipmentGroup: '부대설비',
      equipmentItem: '천장주행크레인',
      actionPlan: '보수',
      stationRepairComponents: const ['와이어로프'],
      wireRopeDiameterMm: 12,
      wireRopeLengthM: 20,
    );
    final repairItems = BoqRuleEngine.create(repairSite);
    expect(repairItems.any((item) => item.category == '와이어로프자재'), isTrue);
    expect(repairItems.any((item) => item.category == '기전보수검토'), isTrue);
    expect(repairItems.any((item) => item.category == '천장크레인설치'), isFalse);
  });

  test('BUILD90 reducer uses kg input converted to ton against the dedicated ton basis', () async {
    final entries = await PriceCatalogRepository.instance.load();
    final project = Project(
      id: 'reducer-build90',
      title: '감속기 설치 kg 환산 검증',
      tripDate: DateTime(2026, 9, 8),
      sites: [
        SiteRecord(
          id: 'reducer-01',
          facilityCategory: '배수장',
          equipmentGroup: '부대설비',
          equipmentItem: '감속기',
          actionPlan: '교체',
          equipmentWeightTon: 0.1,
        ),
      ],
    );
    EstimateService.resetFromSitesWithCatalog(project, entries);
    final install = project.estimateItems.singleWhere(
      (item) => item.siteId == 'reducer-01' && item.priceCode == '양배-34',
    );
    expect(install.unitPrice, 4324127);
    expect(install.quantity, closeTo(0.1, 0.000001));
    expect(install.amount, closeTo(432412.7, 0.1));
    expect(install.matchReason, contains('감속기 설치'));
  });

  test('BUILD89 rake and conveyor repair parts remain quote until repair basis is supplied', () {
    final site = SiteRecord(
      id: 'conveyor-repair-build89',
      facilityCategory: '배수장',
      equipmentGroup: '컨베이어',
      equipmentItem: '수평 컨베이어',
      actionPlan: '보수',
      stationRepairComponents: const ['벨트', '베어링', '구동모터'],
    );
    final items = BoqRuleEngine.create(site);
    expect(items.where((item) => item.category == '설비보수자재견적'), hasLength(3));
    expect(items.where((item) => item.category == '기전보수검토'), hasLength(1));
  });

}
