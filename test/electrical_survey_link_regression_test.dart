import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:field_report_mvp/electrical/electrical_models.dart';
import 'package:field_report_mvp/electrical/electrical_ui.dart';
import 'package:field_report_mvp/electrical/work_models.dart';
import 'package:field_report_mvp/electrical/work_rules.dart';
import 'package:field_report_mvp/electrical/work_revision.dart';
import 'package:field_report_mvp/electrical/electrical_draft_link.dart';
import 'package:field_report_mvp/electrical/work_ui.dart';
import 'package:field_report_mvp/discipline_export_adapter.dart';
import 'package:field_report_mvp/krc_excel_standard.dart';
import 'package:field_report_mvp/electrical/electrical_integrated_excel.dart';
import 'package:excel/excel.dart' as excel;

void main() {
  testWidgets(
    'same-spec cables in different surveys link separately; relinking is idempotent',
    (tester) async {
      const project = 'two-cables';
      const entries = [
        ElectricalDraftItem(
          id: 'e30',
          catalogId: 'power_cable',
          specification: 'CV 4C×16㎟',
          quantity: 30,
          materialAllowancePercent: 5,
          surveyNo: '1',
          facility: '시험시설 A',
          position: '전기실 A',
        ),
        ElectricalDraftItem(
          id: 'e50',
          catalogId: 'power_cable',
          specification: 'CV 4C×16㎟',
          quantity: 50,
          materialAllowancePercent: 5,
          surveyNo: '2',
          facility: '시험시설 B',
          position: '전기실 B',
        ),
      ];
      SharedPreferences.setMockInitialValues({
        'electrical_draft_v1_$project': const ElectricalDraft(
          projectId: project,
          items: entries,
        ).encode(),
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: ElectricalDraftPage(projectId: project, projectTitle: '현장'),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> link(String label) async {
        final button = find.text(label).first;
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      await link('내역 연결');
      await link('연결 내역 보기');
      await link('내역 연결');
      final prefs = await SharedPreferences.getInstance();
      final records = ElectricalWorkCollection.decode(
        prefs.getString('electrical_work_v1_$project')!,
        project,
      ).works;
      expect(records.map((w) => w.id), ['draft:e30', 'draft:e50']);
      expect(records.map((w) => w.physicalQuantity), [30, 50]);
      expect(records.map((w) => w.location), [
        '시험시설 A / 전기실 A',
        '시험시설 B / 전기실 B',
      ]);
      final exported = mapElectricalEstimate(
        ExcelProjectMeta(projectId: project, projectTitle: '현장'),
        [],
        records,
      );
      expect(exported.sites.map((s) => s.locationNo), ['1', '2']);
      expect(exported.estimateItems.map((c) => c.locationNo).toSet(), {
        '1',
        '2',
      });
      // Synthetic rates only. No real contract price is assumed.
      final priced = [
        for (final w in records)
          w.withLines([
            for (final l in w.lines)
              if (l.id == 'material')
                l.withPricing(unitPrice: 2000, source: '시험 자재')
              else if (l.id == 'install')
                l.withPricing(unitPrice: 500, source: '시험 노무')
              else
                l,
          ]),
      ];
      expect(
        priced.fold<double>(
          0,
          (n, w) => n + calculateWorkEstimate(w).pricedSubtotal,
        ),
        208000,
      );
      expect(priced.every((w) => !calculateWorkEstimate(w).complete), isTrue);
      final workbook = excel.Excel.decodeBytes(
        ElectricalIntegratedExcel.build(
          projectId: project,
          projectTitle: '현장',
          panels: [],
          works: priced,
        ),
      );
      expect(workbook.tables.keys.toList(), ElectricalIntegratedExcel.sheets);
      expect(
        records.map(
          (w) => calculateWorkEstimate(
            w,
          ).rows.firstWhere((r) => r.line.id == 'material').quantity,
        ),
        [31.5, 52.5],
      );
      expect(
        records.map(
          (w) => calculateWorkEstimate(
            w,
          ).rows.firstWhere((r) => r.line.id == 'install').quantity,
        ),
        [30, 50],
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('possible manual duplicate requires explicit confirmation', (
    tester,
  ) async {
    const project = 'manual-match';
    const item = ElectricalDraftItem(
      id: 'survey-item',
      catalogId: 'power_cable',
      specification: 'CV 4C×16㎟',
      quantity: 50,
      surveyNo: '2',
      facility: '시험시설 B',
      position: '전기실',
    );
    const manual = ElectricalWorkRecord(
      id: 'work_manual',
      kindId: 'power_cable',
      name: '기존 수동',
      specification: 'CV 4C×16㎟',
      action: 'replace',
      physicalQuantity: 30,
      lines: [],
    );
    SharedPreferences.setMockInitialValues({
      'electrical_draft_v1_$project': const ElectricalDraft(
        projectId: project,
        items: [item],
      ).encode(),
      'electrical_work_v1_$project': const ElectricalWorkCollection(
        projectId: project,
        works: [manual],
      ).encode(),
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: ElectricalDraftPage(projectId: project, projectTitle: '현장'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('내역 연결'));
    await tester.tap(find.text('내역 연결'));
    await tester.pumpAndSettle();
    expect(find.text('동일 규격 수동 내역 확인'), findsOneWidget);
    expect(find.text('기존 수동'), findsOneWidget);
    expect(find.text('수량: 30.0 m · 조치: 교체'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    List<ElectricalWorkRecord> read() => ElectricalWorkCollection.decode(
      prefs.getString('electrical_work_v1_$project')!,
      project,
    ).works;
    expect(read().map((w) => w.id), ['work_manual']);
    await tester.ensureVisible(find.text('내역 연결'));
    await tester.tap(find.text('내역 연결'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('별도 조사로 연결'));
    await tester.pumpAndSettle();
    expect(read().map((w) => w.id), ['work_manual', 'draft:survey-item']);
    expect(read().map((w) => w.physicalQuantity), [30, 50]);
    await tester.pageBack();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'a link saved while duplicate confirmation is open is not added twice',
    (tester) async {
      const project = 'concurrent-link';
      const item = ElectricalDraftItem(
        id: 'one',
        catalogId: 'power_cable',
        specification: 'CV 4C×16㎟',
        quantity: 50,
        surveyNo: '2',
        facility: '시험 B',
      );
      const manual = ElectricalWorkRecord(
        id: 'manual',
        kindId: 'power_cable',
        name: '기존 수동',
        specification: 'CV 4C×16㎟',
        action: 'replace',
        physicalQuantity: 30,
        lines: [],
      );
      const linked = ElectricalWorkRecord(
        id: 'draft:one',
        kindId: 'power_cable',
        name: '먼저 저장',
        specification: 'CV 4C×16㎟',
        action: 'replace',
        physicalQuantity: 50,
        lines: [],
      );
      SharedPreferences.setMockInitialValues({
        'electrical_draft_v1_$project': const ElectricalDraft(
          projectId: project,
          items: [item],
        ).encode(),
        'electrical_work_v1_$project': const ElectricalWorkCollection(
          projectId: project,
          works: [manual],
        ).encode(),
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: ElectricalDraftPage(projectId: project, projectTitle: '현장'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('내역 연결'));
      await tester.tap(find.text('내역 연결'));
      await tester.pumpAndSettle();
      expect(find.text('동일 규격 수동 내역 확인'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'electrical_work_v1_$project',
        const ElectricalWorkCollection(
          projectId: project,
          works: [manual, linked],
        ).encode(),
      );
      await tester.tap(find.text('별도 조사로 연결'));
      await tester.pumpAndSettle();
      final saved = ElectricalWorkCollection.decode(
        prefs.getString('electrical_work_v1_$project')!,
        project,
      ).works;
      expect(saved.map((w) => w.id), ['manual', 'draft:one']);
      expect(saved.last.name, '먼저 저장');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'two equipment records in one survey retain separate Excel site links',
    () {
      ElectricalWorkRecord make(String id, String location, double quantity) =>
          ElectricalWorkRecord(
            id: id,
            kindId: 'power_cable',
            surveyNo: '3',
            name: '시험 $location',
            specification: 'CV 4C×16㎟',
            action: 'new',
            physicalQuantity: quantity,
            allowancePercent: 5,
            terminationCount: 0,
            location: location,
            lines: [
              for (final l in defaultWorkLines('power_cable', 'new'))
                if (l.id == 'material')
                  l.withPricing(unitPrice: 2000, source: '시험')
                else if (l.id == 'install')
                  l.withPricing(unitPrice: 500, source: '시험')
                else
                  l,
            ],
          );
      final works = [
        make('draft:a', '전기실 A', 30),
        make('draft:b', '전기실 B', 50),
      ];
      final mapped = mapElectricalEstimate(
        ExcelProjectMeta(projectId: 'p', projectTitle: '시험'),
        [],
        works,
      );
      expect(mapped.sites.map((s) => s.locationNo), ['3', '3']);
      expect(mapped.sites.map((s) => s.id).toSet().length, 2);
      expect(mapped.estimateItems.map((i) => i.siteId).toSet(), {
        'work:draft:a',
        'work:draft:b',
      });
      final book = excel.Excel.decodeBytes(
        ElectricalIntegratedExcel.build(
          projectId: 'p',
          projectTitle: '시험',
          panels: [],
          works: works,
        ),
      );
      final rows = book['순공사비'].rows
          .map((r) => r.map((c) => c?.value?.toString() ?? '').join(' '))
          .join('\n');
      expect(rows, contains('전기실 A'));
      expect(rows, contains('전기실 B'));
      final quantities = book['물량산출표'];
      expect(
        quantities.cell(excel.CellIndex.indexByString('B4')).value.toString(),
        contains('3'),
      );
      expect(
        quantities.cell(excel.CellIndex.indexByString('B5')).value.toString(),
        contains('3'),
      );
      expect(
        quantities.cell(excel.CellIndex.indexByString('I4')).value.toString(),
        contains('30'),
      );
      expect(
        quantities.cell(excel.CellIndex.indexByString('I5')).value.toString(),
        contains('50'),
      );
    },
  );

  testWidgets(
    'linked work remains viewable when survey action changes to maintenance',
    (tester) async {
      const project = 'changed-action';
      const item = ElectricalDraftItem(
        id: 'linked',
        catalogId: 'power_cable',
        specification: 'CV 4C×16㎟',
        quantity: 30,
        surveyNo: '1',
        facility: '시험시설',
        actionPlan: '보수',
      );
      const work = ElectricalWorkRecord(
        id: 'draft:linked',
        kindId: 'power_cable',
        name: '연결된 내역',
        specification: 'CV 4C×16㎟',
        action: 'replace',
        physicalQuantity: 30,
        lines: [],
      );
      SharedPreferences.setMockInitialValues({
        'electrical_draft_v1_$project': const ElectricalDraft(
          projectId: project,
          items: [item],
        ).encode(),
        'electrical_work_v1_$project': const ElectricalWorkCollection(
          projectId: project,
          works: [work],
        ).encode(),
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: ElectricalDraftPage(projectId: project, projectTitle: '현장'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('연결 내역 보기'));
      await tester.tap(find.text('연결 내역 보기'));
      await tester.pumpAndSettle();
      expect(find.text('조사와 연결 내역이 다릅니다'), findsOneWidget);
      await tester.tap(find.text('연결 내역 보기'));
      await tester.pumpAndSettle();
      expect(find.text('연결된 내역 · 전력케이블'), findsOneWidget);
      expect(find.text('수량·규격 수정'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('duplicate confirmation fits a narrow phone with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const project = 'narrow-ui';
    const item = ElectricalDraftItem(
      id: 'a',
      catalogId: 'power_cable',
      specification: 'CV 4C×16㎟',
      quantity: 50,
      surveyNo: '2',
      facility: '시험시설',
      position: '전기실 B',
    );
    const work = ElectricalWorkRecord(
      id: 'manual',
      kindId: 'power_cable',
      name: '기존 수동',
      specification: 'CV 4C×16㎟',
      action: 'replace',
      physicalQuantity: 30,
      location: '전기실 A',
      lines: [],
    );
    SharedPreferences.setMockInitialValues({
      'electrical_draft_v1_$project': const ElectricalDraft(
        projectId: project,
        items: [item],
      ).encode(),
      'electrical_work_v1_$project': const ElectricalWorkCollection(
        projectId: project,
        works: [work],
      ).encode(),
    });
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: const ElectricalDraftPage(projectId: project, projectTitle: '현장'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.widgetWithText(FilledButton, '내역 연결'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '내역 연결'));
    await tester.pumpAndSettle();
    expect(find.text('동일 규격 수동 내역 확인'), findsOneWidget);
    expect(find.text('기존 수동'), findsOneWidget);
    expect(find.textContaining('이번 조사: 시험시설'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('retired survey kind still opens its existing work', (
    tester,
  ) async {
    const project = 'retired-kind';
    const item = ElectricalDraftItem(
      id: 'retired',
      catalogId: 'retired_kind',
      specification: 'CV',
      quantity: 30,
      actionPlan: '교체',
    );
    const work = ElectricalWorkRecord(
      id: 'draft:retired',
      kindId: 'power_cable',
      name: '기존 케이블',
      specification: 'CV',
      action: 'replace',
      physicalQuantity: 30,
      lines: [],
    );
    SharedPreferences.setMockInitialValues({
      'electrical_draft_v1_$project': const ElectricalDraft(
        projectId: project,
        items: [item],
      ).encode(),
      'electrical_work_v1_$project': const ElectricalWorkCollection(
        projectId: project,
        works: [work],
      ).encode(),
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: ElectricalDraftPage(projectId: project, projectTitle: '현장'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('연결 내역 보기'));
    await tester.tap(find.text('연결 내역 보기'));
    await tester.pumpAndSettle();
    expect(find.text('조사와 연결 내역이 다릅니다'), findsOneWidget);
    await tester.tap(find.text('연결 내역 보기').last);
    await tester.pumpAndSettle();
    expect(find.text('기존 케이블 · 전력케이블'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'manual matches require confirmation and legacy IDs are not guessed',
    () {
      const item = ElectricalDraftItem(
        id: 'a',
        catalogId: 'power_cable',
        specification: 'CV 4C×16㎟',
        quantity: 30,
      );
      const manual = ElectricalWorkRecord(
        id: 'work_1',
        kindId: 'power_cable',
        name: '수동',
        specification: 'cv 4c×16㎟',
        action: 'new',
        physicalQuantity: 30,
        lines: [],
      );
      expect(
        draftLinkState(item, [manual]),
        DraftLinkState.possibleManualDuplicate,
      );
      expect(
        draftLinkState(
          const ElectricalDraftItem(
            id: 'b',
            catalogId: 'power_cable',
            specification: 'CV 4C x 16 mm²',
            quantity: 1,
          ),
          [manual],
        ),
        DraftLinkState.possibleManualDuplicate,
      );
      expect(
        draftLinkState(
          const ElectricalDraftItem(
            id: 'sq',
            catalogId: 'power_cable',
            specification: 'CV 4C×16SQ',
            quantity: 1,
          ),
          [manual],
        ),
        DraftLinkState.possibleManualDuplicate,
      );
      expect(
        draftLinkState(
          const ElectricalDraftItem(
            id: ' spaced ',
            catalogId: 'power_cable',
            specification: 'CV',
            quantity: 1,
          ),
          [],
        ),
        DraftLinkState.invalidId,
      );
      expect(
        draftLinkState(
          const ElectricalDraftItem(
            id: '',
            catalogId: 'power_cable',
            specification: 'CV',
            quantity: 1,
          ),
          [manual],
        ),
        DraftLinkState.invalidId,
      );
    },
  );

  testWidgets('editing quantity preserves custom cost rows and their sources', (
    tester,
  ) async {
    const project = 'preserve-lines';
    const work = ElectricalWorkRecord(
      id: 'work_1',
      kindId: 'power_cable',
      surveyNo: '7',
      name: '케이블 A',
      specification: 'CV 4C×16㎟',
      action: 'new',
      physicalQuantity: 30,
      allowancePercent: 5,
      terminationCount: 0,
      lines: [
        WorkCostLine(
          id: 'material',
          stage: 'material',
          category: 'material',
          label: '전력케이블 자재',
          unit: 'm',
          unitPrice: 2000,
          source: '시험 자재',
        ),
        WorkCostLine(
          id: 'custom_1',
          stage: 'custom',
          category: 'labor',
          label: '추가 접지',
          unit: '개소',
          manualQuantity: 2,
          unitPrice: 1000,
          source: '시험 노무',
        ),
        WorkCostLine(
          id: 'expense_freight',
          stage: 'freight',
          category: 'expense',
          label: '운반·하차',
          unit: '식',
          manualQuantity: 1,
          unitPrice: 5000,
          source: '시험 견적',
        ),
      ],
    );
    SharedPreferences.setMockInitialValues({
      'electrical_work_v1_$project': const ElectricalWorkCollection(
        projectId: project,
        works: [work],
      ).encode(),
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: ElectricalWorkPage(projectId: project, projectTitle: '현장'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('케이블 A · 전력케이블'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('수량·규격 수정'));
    await tester.tap(find.text('수량·규격 수정'));
    await tester.pumpAndSettle();
    final quantity = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == '실측 시공수량 (m)',
    );
    await tester.ensureVisible(quantity);
    await tester.enterText(quantity, '40');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    final saved = ElectricalWorkCollection.decode(
      prefs.getString('electrical_work_v1_$project')!,
      project,
    ).works.single;
    expect(saved.physicalQuantity, 40);
    expect(saved.surveyNo, '7');
    for (final original in work.lines) {
      expect(
        saved.lines.firstWhere((l) => l.id == original.id).toJson(),
        original.toJson(),
      );
    }
    expect(
      saved.lines.map((l) => l.id),
      containsAll(['material', 'install', 'termination']),
    );
    await tester.ensureVisible(find.text('수량·규격 수정'));
    await tester.tap(find.text('수량·규격 수정'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('신설').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('교체').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(find.text('산출 기준 변경 확인'), findsOneWidget);
    await tester.tap(find.text('기준 변경'));
    await tester.pumpAndSettle();
    final changed = ElectricalWorkCollection.decode(
      prefs.getString('electrical_work_v1_$project')!,
      project,
    ).works.single;
    expect(changed.action, 'replace');
    expect(changed.surveyNo, '7');
    expect(changed.basisHistory.length, 1);
    expect(changed.basisHistory.single.lines.first.unitPrice, 2000);
    expect(changed.basisHistory.single.physicalQuantity, 40);
    final custom = calculateWorkEstimate(
      changed,
    ).rows.firstWhere((r) => r.line.id == 'custom_1');
    final freight = calculateWorkEstimate(
      changed,
    ).rows.firstWhere((r) => r.line.id == 'expense_freight');
    expect(custom.status, '검토 필요');
    expect(custom.amount, isNull);
    expect(freight.status, '검토 필요');
    expect(freight.amount, isNull);
    final restored = changed.restoreBasis(changed.basisHistory.single);
    expect(restored.action, 'new');
    expect(restored.lines.first.unitPrice, 2000);
    expect(restored.basisHistory.length, 2);
    final roundTrip = ElectricalWorkRecord.fromJson(restored.toJson());
    expect(roundTrip.basisHistory.length, 2);
    expect(roundTrip.basisHistory.every((w) => w.basisHistory.isEmpty), isTrue);
    expect(changed.lines.firstWhere((l) => l.id == 'material').unitPrice, 2000);
    expect(changed.lines.firstWhere((l) => l.id == 'custom_1').source, '시험 노무');
    expect(
      changed.lines.firstWhere((l) => l.id == 'expense_freight').source,
      '시험 견적',
    );
    await tester.ensureVisible(find.text('이전 산출 이력'));
    await tester.tap(find.text('이전 산출 이력'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CV 4C×16㎟ · 신설').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('이 기준 복원 선택'));
    await tester.tap(find.text('이 기준 복원 선택'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('복원'));
    await tester.pumpAndSettle();
    final afterRestore = ElectricalWorkCollection.decode(
      prefs.getString('electrical_work_v1_$project')!,
      project,
    ).works.single;
    expect(afterRestore.action, 'new');
    expect(
      afterRestore.lines.firstWhere((l) => l.id == 'material').unitPrice,
      2000,
    );
    expect(afterRestore.basisHistory.length, 2);
    expect(tester.takeException(), isNull);
  });

  test(
    'changing specification retains history but blocks old extra prices',
    () {
      const old = ElectricalWorkRecord(
        id: 'w',
        kindId: 'power_cable',
        name: '시험',
        specification: 'CV 16SQ',
        action: 'replace',
        physicalQuantity: 30,
        removalQuantity: 20,
        lines: [
          WorkCostLine(
            id: 'material',
            stage: 'material',
            category: 'material',
            label: '자재',
            unit: 'm',
            unitPrice: 2000,
            source: '기존 근거',
          ),
          WorkCostLine(
            id: 'custom_1',
            stage: 'custom',
            category: 'labor',
            label: '추가 접지',
            unit: '개소',
            manualQuantity: 2,
            unitPrice: 1000,
            source: '기존 노무',
          ),
        ],
      );
      final lines = reconcileWorkLines(
        previous: old,
        kind: 'power_cable',
        action: 'replace',
        specification: 'CV 35SQ',
      );
      expect(lines.firstWhere((l) => l.id == 'material').unitPrice, isNull);
      final extra = lines.firstWhere((l) => l.id == 'custom_1');
      expect(extra.unitPrice, 1000);
      expect(extra.source, '기존 노무');
      expect(extra.reviewRequired, isTrue);
      final revised = ElectricalWorkRecord(
        id: 'w',
        kindId: 'power_cable',
        name: '시험',
        specification: 'CV 35SQ',
        action: 'replace',
        physicalQuantity: 30,
        lines: lines,
        basisHistory: [old.snapshot()],
      );
      final result = calculateWorkEstimate(revised);
      expect(
        result.rows.firstWhere((r) => r.line.id == 'custom_1').amount,
        isNull,
      );
      final restored = revised.restoreBasis(revised.basisHistory.single);
      expect(restored.removalQuantity, 20);
      expect(restored.lines.first.unitPrice, 2000);
    },
  );

  test('linked differences are visible without changing the saved work', () {
    const item = ElectricalDraftItem(
      id: 'x',
      catalogId: 'power_cable',
      specification: 'CV 16SQ',
      quantity: 50,
      surveyNo: '4',
      facility: '시험',
      position: '전기실',
      actionPlan: '교체',
    );
    const work = ElectricalWorkRecord(
      id: 'draft:x',
      kindId: 'power_cable',
      name: '시험',
      specification: 'CV 16SQ',
      action: 'replace',
      physicalQuantity: 30,
      surveyNo: '1',
      location: '시험 / 전기실',
      lines: [],
    );
    final differences = surveyLinkDifferences(item, work);
    expect(differences.map((d) => d.label), containsAll(['조사번호', '수량']));
    expect(work.physicalQuantity, 30);
    expect(work.surveyNo, '1');
  });

  test(
    'action change keeps material price but holds prior labor for review',
    () {
      final lines = defaultWorkLines('power_cable', 'new')
          .map(
            (l) => l.id == 'material' || l.id == 'install'
                ? l.withPricing(unitPrice: 500, source: '시험')
                : l,
          )
          .toList();
      final old = ElectricalWorkRecord(
        id: 'w',
        kindId: 'power_cable',
        name: '시험',
        specification: 'CV',
        action: 'new',
        physicalQuantity: 30,
        allowancePercent: 5,
        terminationCount: 0,
        lines: lines,
      );
      final next = reconcileWorkLines(
        previous: old,
        kind: 'power_cable',
        action: 'replace',
        specification: 'CV',
      );
      expect(next.firstWhere((l) => l.id == 'material').unitPrice, 500);
      final labor = next.firstWhere((l) => l.id == 'install');
      expect(labor.unitPrice, 500);
      expect(labor.reviewRequired, isTrue);
      final revised = ElectricalWorkRecord(
        id: 'w',
        kindId: 'power_cable',
        name: '시험',
        specification: 'CV',
        action: 'replace',
        physicalQuantity: 30,
        allowancePercent: 5,
        lines: next,
      );
      expect(
        calculateWorkEstimate(
          revised,
        ).rows.firstWhere((r) => r.line.id == 'install').amount,
        isNull,
      );
    },
  );

  test('deleted survey links are flagged without merging active surveys', () {
    const item = ElectricalDraftItem(
      id: 'new',
      catalogId: 'power_cable',
      specification: 'CV 16SQ×4C',
      quantity: 30,
      surveyNo: '2',
      facility: '시험',
    );
    const old = ElectricalWorkRecord(
      id: 'draft:deleted',
      kindId: 'power_cable',
      name: '기존',
      specification: 'CV 16㎟×4C',
      action: 'new',
      physicalQuantity: 30,
      lines: [],
    );
    const active = ElectricalWorkRecord(
      id: 'draft:active',
      kindId: 'power_cable',
      name: '별도',
      specification: 'CV 16㎟×4C',
      action: 'new',
      physicalQuantity: 50,
      lines: [],
    );
    expect(
      orphanedWorkMatches(
        item,
        [old, active],
        {'new', 'active'},
      ).map((w) => w.id),
      ['draft:deleted'],
    );
    expect(
      electricalLinkWarnings([item], [old, active]).keys,
      contains('draft:deleted'),
    );
  });

  test(
    'legacy missing quantities round trip without NaN or invented quantities',
    () {
      final raw = jsonEncode({
        'schemaVersion': 1,
        'projectId': 'p',
        'works': [
          {
            'id': 'w',
            'kindId': 'power_cable',
            'name': '시험',
            'specification': 'CV',
            'action': 'new',
            'lines': [],
          },
        ],
      });
      final restored = ElectricalWorkCollection.decode(raw, 'p');
      expect(restored.works.single.quantityUnconfirmed, isTrue);
      final encoded = jsonDecode(restored.encode()) as Map<String, dynamic>;
      expect(encoded['schemaVersion'], 2);
      expect(encoded['works'][0]['physicalQuantity'], isNull);
      expect(calculateWorkEstimate(restored.works.single).complete, isFalse);
    },
  );

  test('duplicate cost IDs never contribute to the subtotal', () {
    const line = WorkCostLine(
      id: 'material',
      stage: 'material',
      category: 'material',
      label: '자재',
      unit: 'm',
      unitPrice: 2000,
      source: '시험',
    );
    const work = ElectricalWorkRecord(
      id: 'w',
      kindId: 'power_cable',
      name: '시험',
      specification: 'CV',
      action: 'new',
      physicalQuantity: 30,
      allowancePercent: 0,
      terminationCount: 0,
      lines: [line, line],
    );
    final result = calculateWorkEstimate(work);
    expect(result.pricedSubtotal, 0);
    expect(
      result.rows
          .where((r) => r.line.id == 'material')
          .every((r) => r.amount == null),
      isTrue,
    );
    expect(result.complete, isFalse);
  });

  test('link warnings are present in exported notes', () {
    const work = ElectricalWorkRecord(
      id: 'draft:x',
      kindId: 'power_cable',
      name: '시험',
      specification: 'CV',
      action: 'new',
      physicalQuantity: 30,
      surveyNo: '1',
      allowancePercent: 5,
      terminationCount: 0,
      lines: [
        WorkCostLine(
          id: 'material',
          stage: 'material',
          category: 'material',
          label: '자재',
          unit: 'm',
          unitPrice: 2000,
          source: '시험',
        ),
      ],
    );
    final book = excel.Excel.decodeBytes(
      ElectricalIntegratedExcel.build(
        projectId: 'p',
        projectTitle: '시험',
        panels: [],
        works: [work],
        linkWarnings: {'draft:x': '조사와 다름: 수량'},
      ),
    );
    final notes = book['순공사비'].rows
        .expand((r) => r)
        .map((c) => c?.value?.toString() ?? '')
        .join(' ');
    expect(notes, contains('조사와 다름: 수량'));
  });

  testWidgets('deleted survey link warns before another quantity is added', (
    tester,
  ) async {
    const project = 'orphan';
    const item = ElectricalDraftItem(
      id: 'new',
      catalogId: 'power_cable',
      specification: 'CV 4C×16㎟',
      quantity: 30,
      surveyNo: '2',
      facility: '시험',
    );
    const old = ElectricalWorkRecord(
      id: 'draft:deleted',
      kindId: 'power_cable',
      name: '기존 내역',
      specification: 'CV 4C×16㎟',
      action: 'replace',
      physicalQuantity: 30,
      lines: [],
    );
    SharedPreferences.setMockInitialValues({
      'electrical_draft_v1_$project': const ElectricalDraft(
        projectId: project,
        items: [item],
      ).encode(),
      'electrical_work_v1_$project': const ElectricalWorkCollection(
        projectId: project,
        works: [old],
      ).encode(),
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: ElectricalDraftPage(projectId: project, projectTitle: '현장'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('내역 연결'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('내역 연결'));
    await tester.pumpAndSettle();
    expect(find.text('기존 연결 내역 확인'), findsOneWidget);
    expect(find.text('원 조사 삭제됨'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(
      ElectricalWorkCollection.decode(
        prefs.getString('electrical_work_v1_$project')!,
        project,
      ).works.length,
      1,
    );
  });

  testWidgets('missing standard row can be priced and saved directly', (
    tester,
  ) async {
    const project = 'missing-price';
    const work = ElectricalWorkRecord(
      id: 'w',
      kindId: 'power_cable',
      name: '케이블 A',
      specification: 'CV',
      action: 'new',
      physicalQuantity: 30,
      allowancePercent: 5,
      terminationCount: 0,
      lines: [
        WorkCostLine(
          id: 'material',
          stage: 'material',
          category: 'material',
          label: '자재',
          unit: 'm',
        ),
      ],
    );
    SharedPreferences.setMockInitialValues({
      'electrical_work_v1_$project': const ElectricalWorkCollection(
        projectId: project,
        works: [work],
      ).encode(),
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: ElectricalWorkPage(projectId: project, projectTitle: '현장'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('케이블 A · 전력케이블'));
    await tester.pumpAndSettle();
    final row = find.text('전력케이블 설치·포설 (m)');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    final price = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == '적용단가 (원/단위)',
    );
    final source = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == '단가 근거·기준일/견적번호',
    );
    await tester.ensureVisible(price);
    await tester.enterText(price, '500');
    await tester.ensureVisible(source);
    await tester.enterText(source, '시험 근거');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    final saved = ElectricalWorkCollection.decode(
      prefs.getString('electrical_work_v1_$project')!,
      project,
    ).works.single;
    expect(saved.lines.firstWhere((l) => l.id == 'install').unitPrice, 500);
    expect(saved.lines.firstWhere((l) => l.id == 'install').source, '시험 근거');
  });

  testWidgets('stale work editor does not overwrite a newer save', (
    tester,
  ) async {
    const project = 'stale';
    const work = ElectricalWorkRecord(
      id: 'w',
      kindId: 'power_cable',
      name: '케이블 A',
      specification: 'CV',
      action: 'new',
      physicalQuantity: 30,
      lines: [],
    );
    SharedPreferences.setMockInitialValues({
      'electrical_work_v1_$project': const ElectricalWorkCollection(
        projectId: project,
        works: [work],
      ).encode(),
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: ElectricalWorkPage(projectId: project, projectTitle: '현장'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('케이블 A · 전력케이블'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('수량·규격 수정'));
    await tester.tap(find.text('수량·규격 수정'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    const other = ElectricalWorkRecord(
      id: 'other',
      kindId: 'motor',
      name: '다른 저장',
      specification: '시험',
      action: 'new',
      physicalQuantity: 1,
      lines: [],
    );
    final newer = const ElectricalWorkCollection(
      projectId: project,
      works: [work, other],
    ).encode();
    await prefs.setString('electrical_work_v1_$project', newer);
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(prefs.getString('electrical_work_v1_$project'), newer);
    expect(find.textContaining('다른 화면에서 내역이 변경되었습니다'), findsOneWidget);
  });

  testWidgets('changing a work unit requires a new measured quantity', (
    tester,
  ) async {
    const project = 'units';
    const work = ElectricalWorkRecord(
      id: 'w',
      kindId: 'power_cable',
      name: '케이블 A',
      specification: 'CV 4C×16㎟',
      action: 'new',
      physicalQuantity: 30,
      lines: [],
    );
    SharedPreferences.setMockInitialValues({
      'electrical_work_v1_$project': const ElectricalWorkCollection(
        projectId: project,
        works: [work],
      ).encode(),
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: ElectricalWorkPage(projectId: project, projectTitle: '현장'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('케이블 A · 전력케이블'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('수량·규격 수정'));
    await tester.tap(find.text('수량·규격 수정'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('work-kind-power_cable')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('전동기').last);
    await tester.pumpAndSettle();
    final qty = tester.widget<TextField>(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == '실측 시공수량 (대)',
      ),
    );
    expect(qty.controller!.text, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('partial legacy rows remain visibly unresolved until restored', () {
    const work = ElectricalWorkRecord(
      id: 'legacy',
      kindId: 'power_cable',
      name: '시험',
      specification: 'CV',
      action: 'new',
      physicalQuantity: 10,
      allowancePercent: 0,
      terminationCount: 0,
      lines: [
        WorkCostLine(
          id: 'material',
          stage: 'material',
          category: 'material',
          label: '자재',
          unit: 'm',
          unitPrice: 1000,
          source: '시험 근거',
        ),
      ],
    );
    final result = calculateWorkEstimate(work);
    expect(result.complete, isFalse);
    final missing = result.rows.firstWhere((r) => r.line.id == 'install');
    expect(missing.status, '검토 필요');
    expect(missing.amount, isNull);
    expect(work.lines.length, 1); // Reading must not mutate stored data.
  });

  test(
    'legacy work without survey number stays readable without migration',
    () {
      final legacy = ElectricalWorkRecord.fromJson({
        'id': 'draft:legacy',
        'kindId': 'power_cable',
        'name': '기존 자료',
        'specification': 'CV',
        'action': 'new',
        'physicalQuantity': 10,
        'lines': <dynamic>[],
      });
      expect(legacy.surveyNo, isEmpty);
      expect(legacy.withLines([]).surveyNo, isEmpty);
      final result = mapElectricalEstimate(
        ExcelProjectMeta(projectId: 'legacy', projectTitle: '시험'),
        [],
        [legacy],
      );
      expect(result.sites.single.locationNo, '미지정');
      expect(legacy.toJson().containsKey('surveyNo'), isFalse);
    },
  );
}
