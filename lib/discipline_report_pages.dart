import 'package:shared_preferences/shared_preferences.dart';
import 'building/building_catalog.dart';
import 'building/building_models.dart';
import 'building/building_rules.dart';
import 'discipline_export_adapter.dart';
import 'discipline_report.dart';
import 'electrical/electrical_catalog.dart';
import 'electrical/electrical_models.dart';
import 'krc_excel_standard.dart';

DisciplineReportPage _reportPage({
  required ExcelProjectMeta meta,
  required String discipline,
  required String title,
  required List<DisciplineReportInput> inputs,
  int? totalSurveyGroups,
}) => DisciplineReportPage(
  disciplineTitle: title,
  projectId: meta.projectId,
  projectTitle: meta.projectTitle,
  meta: meta,
  formNotice:
      (totalSurveyGroups ??
              inputs
                  .map(
                    (r) => r.surveyNo.trim().isEmpty ? r.id : r.surveyNo.trim(),
                  )
                  .toSet()
                  .length) >
          1
      ? '여러 조사건은 조사별 위치도만 사용합니다. 미등록 위치도는 공란입니다.'
      : null,
  rows: [
    for (final r in inputs)
      DisciplineReportRow(
        indexLabel: r.surveyNo.isEmpty ? '미지정' : r.surveyNo,
        facility: r.facility,
        location: r.location,
        spec: r.spec,
        condition: r.condition,
        actionPlan: r.action,
        memo: r.memo,
      ),
  ],
  onExportCustomFile: () => exportDisciplineReport(
    meta: meta,
    discipline: discipline,
    title: title,
    rows: inputs,
    totalSurveyGroups: totalSurveyGroups,
  ),
);

DisciplineReportPage electricalReportPage(
  ExcelProjectMeta meta,
  List<ElectricalDraftItem> items, {
  int? totalSurveyGroups,
}) => _reportPage(
  meta: meta,
  discipline: 'electrical',
  title: '전기설비',
  totalSurveyGroups: totalSurveyGroups,
  inputs: [
    for (final item in items)
      DisciplineReportInput(
        id: item.id,
        surveyNo: item.surveyNo,
        facility: item.facility,
        location: item.position,
        spec:
            '${findElectricalCatalogEntry(item.catalogId)?.name ?? item.catalogId} / ${item.specification} / ${item.quantity} ${findElectricalCatalogEntry(item.catalogId)?.unit ?? ""}',
        condition: item.condition,
        action: item.actionPlan,
        memo: item.memo,
        photos: item.photoPaths,
      ),
  ],
);

DisciplineReportPage buildingReportPage(
  ExcelProjectMeta meta,
  List<BuildingSurveyItem> items, {
  int? totalSurveyGroups,
}) => _reportPage(
  meta: meta,
  discipline: 'building',
  title: '건축분야',
  totalSurveyGroups: totalSurveyGroups,
  inputs: [
    for (final item in items)
      DisciplineReportInput(
        id: item.id,
        surveyNo: item.surveyNo,
        facility: item.facility,
        location: item.position,
        spec:
            '${findBuildingKind(item.kindId)?.name ?? item.kindId} / ${item.specification} / ${item.method} / ${calculateBuildingQuantity(item).quantity ?? "미확정"} ${findBuildingKind(item.kindId)?.unit ?? ""}',
        condition: item.defect,
        action:
            '${buildingScopes[item.scope] ?? item.scope} · ${buildingOperations[item.operation] ?? item.operation}',
        memo: item.memo,
        photos: item.photoPaths,
      ),
  ],
);

/// Read-only entry points. A malformed legacy collection throws rather than
/// writing over it or silently producing an incomplete report.
Future<DisciplineReportPage?> loadElectricalReportPage(
  ExcelProjectMeta meta,
) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final raw = prefs.getString('electrical_draft_v1_${meta.projectId}');
  if (raw == null) return null;
  final items = ElectricalDraft.decode(raw, meta.projectId).items;
  return items.isEmpty ? null : electricalReportPage(meta, items);
}

Future<DisciplineReportPage?> loadBuildingReportPage(
  ExcelProjectMeta meta,
) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final raw = prefs.getString('building_survey_v1_${meta.projectId}');
  if (raw == null) return null;
  final items = BuildingSurveyCollection.decode(raw, meta.projectId).items;
  return items.isEmpty ? null : buildingReportPage(meta, items);
}
