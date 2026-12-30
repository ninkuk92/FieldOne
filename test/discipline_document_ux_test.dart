import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:field_report_mvp/discipline_actions.dart';
import 'package:field_report_mvp/discipline_report.dart';
import 'package:field_report_mvp/electrical/electrical_estimate_hub.dart';
import 'package:field_report_mvp/electrical/panel_models.dart';
import 'package:field_report_mvp/electrical/work_models.dart';
import 'package:field_report_mvp/main.dart'
    show Project, SiteRecord, EstimateItem, reviewMechanicalEstimate;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('all disciplines use the same two document actions', (
    tester,
  ) async {
    final reports = <FieldDiscipline>[];
    final estimates = <FieldDiscipline>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DisciplineActionsCard(
              onReport: reports.add,
              onEstimate: estimates.add,
            ),
          ),
        ),
      ),
    );
    expect(find.text('복명서·이메일'), findsNWidgets(3));
    expect(find.text('내역서·Excel'), findsNWidgets(3));
    for (var i = 0; i < FieldDiscipline.values.length; i++) {
      await tester.tap(find.text('복명서·이메일').at(i));
      await tester.tap(find.text('내역서·Excel').at(i));
    }
    expect(reports, FieldDiscipline.values);
    expect(estimates, FieldDiscipline.values);
    expect(tester.takeException(), isNull);
  });

  testWidgets('report is a document action, not a pretend HWPX preview', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DisciplineReportPage(
          disciplineTitle: '기계설비',
          projectId: 'p',
          projectTitle: '테스트',
          rows: const [
            DisciplineReportRow(
              indexLabel: '1',
              facility: '펌프',
              location: '1호',
              spec: 'D300',
              condition: '점검',
              actionPlan: '보수',
            ),
          ],
          onExportCustomFile: () async => null,
        ),
      ),
    );
    expect(find.text('한글 원본 열기'), findsOneWidget);
    expect(find.text('이메일 보내기'), findsOneWidget);
    expect(find.textContaining('복명서 미리보기'), findsNothing);
  });

  testWidgets('electrical panel and work share one hub and export', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: ElectricalEstimateHubPage(projectId: 'p', projectTitle: '테스트'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('전체'), findsOneWidget);
    expect(find.text('배전반'), findsOneWidget);
    expect(find.text('전동기·케이블 등'), findsOneWidget);
    expect(find.text('내역서 미리보기'), findsOneWidget);
    expect(find.text('Excel 출력'), findsOneWidget);
    await tester.tap(find.text('전동기·케이블 등'));
    await tester.pumpAndSettle();
    expect(find.text('시공공종 추가'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'electrical overview combines saved panels and work without rewriting',
    (tester) async {
      final panels = ElectricalPanelCollection(
        projectId: 'p',
        panels: const [
          ElectricalPanelRecord(
            id: 'p1',
            panelType: 'hv',
            name: '고압반 A',
            action: 'full',
            lines: [],
          ),
        ],
      ).encode();
      final works = ElectricalWorkCollection(
        projectId: 'p',
        works: const [
          ElectricalWorkRecord(
            id: 'w1',
            kindId: 'power_cable',
            name: '케이블 B',
            specification: 'CV 4C×6㎟',
            action: 'new',
            physicalQuantity: 30,
            lines: [],
          ),
        ],
      ).encode();
      SharedPreferences.setMockInitialValues({
        'electrical_panel_v1_p': panels,
        'electrical_work_v1_p': works,
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: ElectricalEstimateHubPage(projectId: 'p', projectTitle: '테스트'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('고압반 A'), findsOneWidget);
      expect(find.text('케이블 B'), findsOneWidget);
      await tester.tap(find.text('케이블 B'));
      await tester.pumpAndSettle();
      expect(find.textContaining('케이블 B'), findsWidgets);
      await tester.tap(find.text('배전반'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('내역서 미리보기'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('전체'));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('electrical_panel_v1_p'), panels);
      expect(prefs.getString('electrical_work_v1_p'), works);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('cancel stale estimate review keeps manual rows', (tester) async {
    final project = Project(
      id: 'p',
      title: '현장',
      tripDate: DateTime(2026),
      sites: [SiteRecord(id: 's')],
      estimateInitialized: true,
      estimateItems: [EstimateItem(id: 'manual', name: '수동 항목')],
    );
    var changed = false;
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                result = await reviewMechanicalEstimate(
                  context,
                  project,
                  () async {
                    changed = true;
                  },
                );
              },
              child: const Text('검토'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('검토'));
    await tester.pumpAndSettle();
    expect(find.text('현재 내역 사용'), findsOneWidget);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    expect(changed, isFalse);
    expect(project.estimateItems.single.id, 'manual');
  });
}
