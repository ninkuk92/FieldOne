import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/electrical/panel_catalog.dart';
import 'package:field_report_mvp/electrical/panel_models.dart';
import 'package:field_report_mvp/electrical/panel_rules.dart';

ElectricalPanelRecord panel(List<ElectricalPanelLine> lines,
    {String action = 'partial', String type = 'lv'}) => ElectricalPanelRecord(
  id: 'panel1', panelType: type, name: '저압반 1호', action: action,
  lines: lines);

ElectricalPanelLine line({String id = 'mat1', String kindId = 'lv_breaker',
  String category = 'material', String unit = '대', String spec = 'MCCB 100A',
  double? quantity, double? price, String source = '',
  double? laborCoefficient, double? laborWage,
  bool included = true, String note = ''}) => ElectricalPanelLine(
    id: id, kindId: kindId, category: category, label: kindId,
    unit: unit, specification: spec, quantity: quantity, unitPrice: price,
    laborCoefficient: laborCoefficient, laborWage: laborWage,
    source: source, included: included, note: note,
  );

void main() {
  test('full replacement creates unpriced individual material + work slots', () {
    for (final type in panelTypeLabels.keys) {
      final x = buildPanelReviewLines(type, 'full');
      expect(x.where((r) => r.category == 'material'), isNotEmpty);
      expect(x.where((r) => r.category == 'labor'), isNotEmpty);
      expect(x.any((r) => r.kindId == 'transport'), isTrue);
      expect(x.any((r) => r.kindId == 'panel_package'), isFalse);
      expect(x.every((r) => r.quantity == null && r.unitPrice == null), isTrue);
      expect(x.map((r) => r.id).toSet().length, x.length);
      final estimate = calculatePanelEstimate(panel(x, action: 'full', type: type));
      expect(estimate.verifiedSubtotal, 0);
      expect(estimate.canFinalize, isFalse);
      expect(estimate.unresolvedCount, x.length);
    }
  });
  test('partial work has no fabricated components or prices', () {
    expect(buildPanelReviewLines('lv', 'partial'), isEmpty);
    expect(calculatePanelEstimate(panel(<ElectricalPanelLine>[])).canFinalize, isFalse);
  });
  test('quantity + price without source are preview-only and not finalized', () {
    final result = calculatePanelEstimate(panel(<ElectricalPanelLine>[
      line(quantity: 2, price: 120000),
    ]));
    expect(result.rows.single.amount, 240000);
    expect(result.rows.single.status, '근거 입력');
    expect(result.verifiedMaterial, 0);
    expect(result.canFinalize, isFalse);
  });
  test('entered evidence allows arithmetic subtotals by distinct category', () {
    final result = calculatePanelEstimate(panel(<ElectricalPanelLine>[
      line(quantity: 2, price: 100000, source: '견적 A / 2026-10-01'),
      line(id: 'labor', kindId: 'installation', category: 'labor', unit: '면',
        spec: '설치', quantity: 1, price: 200000, source: '승인 일위대가 123'),
      line(id: 'expense', kindId: 'transport', category: 'expense', unit: '식',
        quantity: 1, price: 30000, source: '운임 견적 34'),
    ]));
    expect(result.verifiedMaterial, 200000);
    expect(result.verifiedLabor, 200000);
    expect(result.verifiedExpense, 30000);
    expect(result.verifiedSubtotal, 430000);
    expect(result.canFinalize, isTrue);
  });
  test('labor manpower coefficient only applies when sourced and complete', () {
    final result = calculatePanelEstimate(panel(<ElectricalPanelLine>[
      line(id: 'labor', kindId: 'installation', category: 'labor', unit: '면',
        quantity: 2, laborCoefficient: 1.5, laborWage: 200000,
        source: '예시 노무계수·노임 근거'),
    ]));
    expect(result.verifiedLabor, 600000);
    expect(result.rows.single.note, contains('3.000인'));
  });
  test('labor unit price cannot be double counted with coefficient × wage', () {
    final result = calculatePanelEstimate(panel(<ElectricalPanelLine>[
      line(id: 'labor', kindId: 'installation', category: 'labor', unit: '면',
        quantity: 1, price: 100000, laborCoefficient: 1,
        laborWage: 100000, source: '인증'),
    ]));
    expect(result.verifiedLabor, 0);
    expect(result.rows.single.status, '검토 필요');
  });
  test('duplicate same kind/spec is flagged; distinct specs are okay', () {
    final one = line(quantity: 1, price: 200, source: 'A');
    final two = line(id: 'another', quantity: 2, price: 200, source: 'B');
    final duplicated = calculatePanelEstimate(panel(<ElectricalPanelLine>[one,two]));
    expect(duplicated.reviewNotes.single, contains('중복'));
    expect(duplicated.canFinalize, isFalse);
    final distinct = calculatePanelEstimate(panel(<ElectricalPanelLine>[
      one, line(id: 'another', spec: 'MCCB 200A', quantity: 2,
        price: 200, source: 'B')
    ]));
    expect(distinct.reviewNotes, isEmpty);
  });
  test('excluded items are not billed, and reasoned exclusions are allowed', () {
    final r = calculatePanelEstimate(panel(<ElectricalPanelLine>[
      line(quantity: 1, price: 200, source: 'A', included: false),
    ]));
    expect(r.rows.single.status, '제외');
    expect(r.verifiedSubtotal, 0);
    expect(r.canFinalize, isFalse);
  });
  test('missing costs cannot turn into a confirmed zero-won estimate', () {
    final r = calculatePanelEstimate(panel(<ElectricalPanelLine>[
      line(quantity: 5),
    ]));
    expect(r.rows.single.amount, isNull);
    expect(r.unresolvedCount, 1);
  });
  test('project/version isolation and all form fields roundtrip', () {
    final original = ElectricalPanelCollection(projectId: 'a', panels: <ElectricalPanelRecord>[
      panel(<ElectricalPanelLine>[
        line(quantity: 2, laborCoefficient: 1.2,
          laborWage: 250000, source: '근거', note: '현장검토'),
      ])
    ]);
    final copied = ElectricalPanelCollection.decode(original.encode(), 'a');
    expect(copied.panels.single.lines.single.laborCoefficient, 1.2);
    expect(copied.panels.single.lines.single.note, '현장검토');
    expect(() => ElectricalPanelCollection.decode(original.encode(), 'b'),
      throwsFormatException);
    expect(() => ElectricalPanelCollection.decode('{"schemaVersion":4}', 'a'),
      throwsFormatException);
  });
}
