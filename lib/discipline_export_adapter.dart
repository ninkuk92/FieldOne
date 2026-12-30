// Transient mappings into the mechanical exporters. Never stored in project JSON.
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'main.dart' show Project, SiteRecord, AdditionalPhoto, EstimateItem;
import 'krc_excel_standard.dart';
import 'hwpx_exporter.dart';
import 'survey_location_map.dart';
import 'building/building_models.dart';
import 'building/building_catalog.dart';
import 'building/building_cost.dart';
import 'building/building_rules.dart';
import 'electrical/panel_models.dart';
import 'electrical/panel_rules.dart';
import 'electrical/panel_catalog.dart';
import 'electrical/work_models.dart';
import 'electrical/work_rules.dart';

class DisciplineExportSite extends SiteRecord {
  DisciplineExportSite({
    required super.id,
    required String number,
    required String facility,
    required String location,
    required String trade,
    required String equipment,
    required this.exactSpec,
    required this.measuredQuantity,
    required this.measuredUnit,
    required String action,
    this.measureBasis = '',
    this.length,
    this.width,
  }) : super(
         locationNo: number,
         facilityName: facility,
         address: location,
         facilityType: '기타_철구조물',
         facilityCategory: trade,
         equipmentItem: equipment,
         actionPlan: action,
         quantity: 0,
         operationStatus: '',
         waterTightness: '',
         widthM: 0,
         heightM: 0,
       );
  final String exactSpec, measuredUnit, measureBasis;
  final double? measuredQuantity, length, width;
  @override
  String get equipmentSpecification => exactSpec;
  @override
  bool get isPumpEquipment => false;
}

class DisciplineExportCost extends EstimateItem {
  DisciplineExportCost({
    required super.id,
    required super.siteId,
    required String number,
    required super.name,
    required super.spec,
    required super.unit,
    required this.measuredQuantity,
    required this.rate,
    required this.costKind,
    required String stage,
    required String source,
    required String code,
    required String date,
    required String status,
    required String note,
  }) : super(
         locationNo: number,
         category: costKind == 'material'
             ? '재료비'
             : stage == 'removal'
             ? '철거비'
             : '설치비',
         quantity: measuredQuantity ?? 0,
         unitPrice: rate ?? 0,
         materialUnitPrice: costKind == 'material' ? rate ?? 0 : 0,
         laborUnitPrice: costKind == 'labor' ? rate ?? 0 : 0,
         expenseUnitPrice: costKind == 'expense' ? rate ?? 0 : 0,
         priceSource: source,
         priceCode: code,
         priceDate: date,
         remark: [
           status,
           source,
           code,
           date,
           note,
         ].where((s) => s.trim().isNotEmpty).join(' · '),
       );
  final double? measuredQuantity, rate;
  final String costKind;
  bool get priced => rate != null && measuredQuantity != null;
}

class DisciplineExportProject extends Project {
  DisciplineExportProject({
    required ExcelProjectMeta meta,
    required this.trade,
    required List<SiteRecord> sites,
    required List<EstimateItem> costs,
    required this.unresolved,
    this.warnings = const [],
  }) : super(
         id: meta.projectId,
         title: meta.projectTitle,
         tripDate: meta.tripDate ?? DateTime.now(),
         purpose: meta.purpose,
         area: meta.area,
         reporter: meta.reporter,
         department: meta.branchName,
         estimateCoverTitle: meta.coverTitle,
         sites: sites,
         estimateItems: costs,
         estimateInitialized: true,
       );
  final String trade;
  final int unresolved;
  final List<String> warnings;
}

class DisciplineReportInput {
  const DisciplineReportInput({
    required this.id,
    required this.surveyNo,
    required this.facility,
    required this.location,
    required this.spec,
    required this.condition,
    required this.action,
    required this.memo,
    required this.photos,
  });
  final String id, surveyNo, facility, location, spec, condition, action, memo;
  final List<String> photos;
}

/// Prefer the survey-specific map. A shared map is safe only when the whole
/// project has one survey group. Position is not a postal address.
Future<SurveyLocationMap> resolveDisciplineReportMap({
  required String projectId,
  required String discipline,
  required String key,
  required String location,
  required bool singleGroup,
}) async {
  final specific = await SurveyMapStorage.read(projectId, discipline, key);
  if (specific.imageIsCurrent) return specific;
  final fallback = await SurveyMapStorage.read(
    projectId,
    discipline,
    '${discipline}_default',
  );
  return fallback.imageIsCurrent && singleGroup ? fallback : specific;
}

Future<Project> mapDisciplineReport({
  required ExcelProjectMeta meta,
  required String discipline,
  required String title,
  required List<DisciplineReportInput> rows,
  int? totalSurveyGroups,
}) async {
  if (rows.isEmpty) throw StateError('조사자료를 먼저 등록하세요.');
  final sites = <SiteRecord>[];
  final groups = rows
      .map((r) => r.surveyNo.trim().isEmpty ? r.id : r.surveyNo.trim())
      .toSet();
  for (final r in rows) {
    final key = r.surveyNo.trim().isEmpty ? r.id : r.surveyNo.trim();
    final map = await resolveDisciplineReportMap(
      projectId: meta.projectId,
      discipline: discipline,
      key: key,
      location: r.location,
      singleGroup: (totalSurveyGroups ?? groups.length) == 1,
    );
    final photos = r.photos.where((v) => v.trim().isNotEmpty).toList();
    sites.add(
      SiteRecord(
        id: r.id,
        locationNo: r.surveyNo.trim().isEmpty ? '미지정' : r.surveyNo.trim(),
        facilityName: r.facility,
        address: [
          r.location,
          map.address,
        ].where((x) => x.trim().isNotEmpty).toSet().join(' / '),
        facilityType: '기타_철구조물',
        facilityCategory: title,
        equipmentItem: r.spec,
        quantity: 0,
        operationStatus: '',
        waterTightness: '',
        actionPlan: r.action,
        inspectionDetails: [r.condition, '조치: ${r.action}'].join(' / '),
        notes: r.memo,
        repairOpinion: r.action,
        photo1Path: map.imageIsCurrent ? map.photoPath : '',
        mapRendererVersion: map.imageIsCurrent ? 2 : 0,
        photo2Path: photos.isEmpty ? '' : photos.first,
        additionalPhotos: [
          for (var i = 1; i < photos.length; i++)
            AdditionalPhoto(
              id: '${r.id}_$i',
              path: photos[i],
              caption: '현장사진 ${i + 1}',
            ),
        ],
      ),
    );
  }
  // Existing R02 mechanical form, approval block and photo annex. No new HWPX template.
  return Project(
    id: meta.projectId,
    title: meta.projectTitle,
    tripDate: meta.tripDate ?? DateTime.now(),
    purpose: meta.purpose,
    area: meta.area,
    reporter: meta.reporter,
    department: meta.branchName,
    reportTemplateId: 'R02',
    sites: sites,
    approvalRole1: meta.approvalRole1,
    approvalRole2: meta.approvalRole2,
    approvalRole3: meta.approvalRole3,
    approvalRole2Delegated: meta.approvalRole2Delegated,
    cooperatorEnabled: meta.cooperatorEnabled,
    cooperatorName: meta.cooperatorName,
  );
}

Future<String> exportDisciplineReport({
  required ExcelProjectMeta meta,
  required String discipline,
  required String title,
  required List<DisciplineReportInput> rows,
  int? totalSurveyGroups,
}) async {
  final project = await mapDisciplineReport(
    meta: meta,
    discipline: discipline,
    title: title,
    rows: rows,
    totalSurveyGroups: totalSurveyGroups,
  );
  final bytes = await HwpxExporter.build(project);
  final dir = Directory(
    p.join((await getApplicationDocumentsDirectory()).path, 'generated_hwpx'),
  );
  await dir.create(recursive: true);
  final safe = meta.projectTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final file = File(
    p.join(
      dir.path,
      '${safe}_${title}_${DateTime.now().microsecondsSinceEpoch}_출장복명서.hwpx',
    ),
  );
  await file.writeAsBytes(bytes, flush: true);
  if (await file.length() != bytes.length) throw StateError('HWPX 저장 실패');
  return file.path;
}

DisciplineExportProject mapBuildingEstimate(
  ExcelProjectMeta meta,
  List<BuildingSurveyItem> items,
) {
  final sites = <SiteRecord>[], costs = <EstimateItem>[], warnings = <String>[];
  final ids = <String>{};
  var unresolved = 0;
  for (final item in items) {
    if (item.id.isEmpty || !ids.add(item.id)) {
      throw StateError('건축 조사 ID 중복/누락');
    }
    final estimate = calculateBuildingEstimate(item);
    final measured = calculateBuildingQuantity(item);
    final kind = findBuildingKind(item.kindId);
    final number = item.surveyNo.trim().isEmpty ? '미지정' : item.surveyNo.trim();
    unresolved += estimate.unresolved;
    warnings.addAll(estimate.issues);
    sites.add(
      DisciplineExportSite(
        id: item.id,
        number: number,
        facility: item.facility,
        location: item.position,
        trade: '건축공사',
        equipment: kind?.name ?? item.kindId,
        exactSpec: '${item.specification} / ${item.method}',
        measuredQuantity: measured.quantity,
        measuredUnit: kind?.unit ?? '',
        action:
            '${buildingScopes[item.scope] ?? item.scope} · ${buildingOperations[item.operation] ?? item.operation}',
        length: item.lengthM,
        width: item.widthM,
        measureBasis: [
          item.measureNote,
          if (item.deductionM2 > 0) '공제 ${item.deductionM2}㎡',
          if (measured.removalQuantity != null)
            '철거 ${measured.removalQuantity}',
          for (final row in estimate.rows)
            if (row.resourceQuantity != null)
              '${row.input?.resourceName ?? row.label}: ${row.resourceQuantity!.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')} ${row.resourceUnit ?? ''}',
          ...estimate.issues,
        ].where((s) => s.isNotEmpty).join(' · '),
      ),
    );
    var i = 0;
    for (final row in estimate.rows) {
      costs.add(
        DisciplineExportCost(
          id: '${item.id}:${i++}',
          siteId: item.id,
          number: number,
          name: row.label,
          spec: item.specification,
          unit: row.unit,
          measuredQuantity: row.quantity,
          rate: row.priced ? row.unitRate : null,
          costKind: row.category,
          stage: row.stage,
          source: row.input?.source ?? '',
          code: row.input?.sourceCode ?? '',
          date: row.input?.sourceDate ?? '',
          status: row.status,
          note: row.reason,
        ),
      );
    }
  }
  return DisciplineExportProject(
    meta: meta,
    trade: '건축공사',
    sites: sites,
    costs: costs,
    unresolved: unresolved,
    warnings: warnings,
  );
}

DisciplineExportProject mapElectricalEstimate(
  ExcelProjectMeta meta,
  List<ElectricalPanelRecord> panels,
  List<ElectricalWorkRecord> works, {
  Map<String, String> linkWarnings = const {},
}) {
  final sites = <SiteRecord>[], costs = <EstimateItem>[], warnings = <String>[];
  final ids = <String>{};
  var unresolved = 0;
  warnings.addAll(
    linkWarnings.entries
        .where((e) => e.key.startsWith('*'))
        .map((e) => e.value),
  );
  unresolved += linkWarnings.keys.where((k) => k.startsWith('*')).length;
  for (final panel in panels) {
    final id = 'panel:${panel.id}';
    if (panel.id.isEmpty || !ids.add(id)) throw StateError('배전반 ID 중복/누락');
    final result = calculatePanelEstimate(panel);
    unresolved += result.unresolvedCount + result.reviewNotes.length;
    warnings.addAll(result.reviewNotes);
    sites.add(
      DisciplineExportSite(
        id: id,
        number: panel.name.trim().isEmpty ? '미지정' : panel.name.trim(),
        facility: panel.name,
        location: panel.location,
        trade: '전기공사',
        equipment: panelTypeLabels[panel.panelType] ?? panel.panelType,
        exactSpec: panel.voltage,
        measuredQuantity: 1,
        measuredUnit: '면',
        action: panel.action == 'full' ? '전체교체' : '부분교체',
        measureBasis: result.reviewNotes.join(' · '),
      ),
    );
    var i = 0;
    for (final row in result.rows) {
      final l = row.line;
      if (!l.included) continue;
      final q = l.quantity;
      final rate =
          row.status == '산출 가능' && row.amount != null && q != null && q > 0
          ? row.amount! / q
          : null;
      costs.add(
        DisciplineExportCost(
          id: '$id:${i++}',
          siteId: id,
          number: panel.name.trim().isEmpty ? '미지정' : panel.name.trim(),
          name: l.label,
          spec: l.specification,
          unit: l.unit,
          measuredQuantity: q,
          rate: rate,
          costKind: l.category,
          stage: '',
          source: l.source,
          code: l.catalogCode,
          date: l.catalogDate,
          status: row.status,
          note: row.note,
        ),
      );
    }
  }
  for (final work in works) {
    final id = 'work:${work.id}';
    if (work.id.isEmpty || !ids.add(id)) throw StateError('전기공종 ID 중복/누락');
    final result = calculateWorkEstimate(work);
    unresolved += result.unresolvedCount;
    warnings.addAll(result.issues);
    final number = work.surveyNo.trim().isEmpty ? '미지정' : work.surveyNo.trim();
    sites.add(
      DisciplineExportSite(
        id: id,
        number: number,
        facility: work.name,
        location: work.location,
        trade: '전기공사',
        equipment: workKinds[work.kindId] ?? work.kindId,
        exactSpec: work.specification,
        measuredQuantity: work.quantityUnconfirmed
            ? null
            : work.physicalQuantity,
        measuredUnit: workUnits[work.kindId] ?? '',
        action: workActions[work.action] ?? work.action,
        measureBasis: [
          if (work.allowancePercent != null) '자재할증 ${work.allowancePercent}%',
          if (work.removalQuantity != null) '철거 ${work.removalQuantity}',
          if (work.terminationCount != null) '단말 ${work.terminationCount}개소',
          for (final row in result.rows)
            if (row.line.stage == 'material')
              '자재수량 ${row.quantity ?? "미확정"} ${row.line.unit}',
          work.memo,
          if (linkWarnings[work.id] != null) linkWarnings[work.id]!,
          ...result.issues,
        ].where((s) => s.isNotEmpty).join(' · '),
      ),
    );
    var i = 0;
    for (final row in result.rows) {
      final l = row.line, q = row.quantity;
      final rate =
          row.status == '산출 가능' && row.amount != null && q != null && q > 0
          ? row.amount! / q
          : null;
      costs.add(
        DisciplineExportCost(
          id: '$id:${i++}',
          siteId: id,
          number: number,
          name: l.label,
          spec: work.specification,
          unit: l.unit,
          measuredQuantity: q,
          rate: rate,
          costKind: l.category,
          stage: l.stage,
          source: l.source,
          code: l.catalogCode,
          date: l.catalogDate,
          status: row.status,
          note: '${row.reason} ${l.note} ${linkWarnings[work.id] ?? ''}',
        ),
      );
    }
  }
  if (panels.isNotEmpty && works.any((w) => w.kindId == 'inverter')) {
    warnings.add('인버터 배전반 구성품/독립공종 중복 확인');
    unresolved++;
  }
  return DisciplineExportProject(
    meta: meta,
    trade: '전기공사',
    sites: sites,
    costs: costs,
    unresolved: unresolved,
    warnings: warnings,
  );
}
