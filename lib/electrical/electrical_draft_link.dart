import 'electrical_models.dart';
import 'electrical_catalog.dart';
import 'work_models.dart';

/// The stable survey-item ID is the link identity, not the equipment spec.
/// Existing `draft:<id>` records remain valid; no stored data is migrated.
enum DraftLinkState { invalidId, alreadyLinked, possibleManualDuplicate, ready }

/// A match is only a warning, never a merge. Keep the original specification
/// and stable IDs unchanged. Common typography differences should not hide a
/// potentially duplicate manual entry.
String _specKey(String value) => value
    .toUpperCase()
    .replaceAll(RegExp(r'\s+'), '')
    .replaceAll(RegExp(r'[×✕✖*]'), 'X')
    .replaceAll('㎟', 'MM2')
    .replaceAll('MM²', 'MM2')
    .replaceAllMapped(RegExp(r'(\d+(?:\.\d+)?)SQ(?=X|$)'), (m) => '${m[1]}MM2');

List<ElectricalWorkRecord> matchingWorkSpecs(
  String kind,
  String specification,
  Iterable<ElectricalWorkRecord> works,
) => works
    .where(
      (w) =>
          w.kindId == kind &&
          _specKey(w.specification) == _specKey(specification),
    )
    .toList();

List<ElectricalWorkRecord> possibleManualMatches(
  ElectricalDraftItem item,
  Iterable<ElectricalWorkRecord> works,
) => matchingWorkSpecs(
  item.catalogId,
  item.specification,
  works,
).where((w) => !w.id.startsWith('draft:')).toList();

DraftLinkState draftLinkState(
  ElectricalDraftItem item,
  Iterable<ElectricalWorkRecord> works,
) {
  if (item.id.trim().isEmpty) return DraftLinkState.invalidId;
  // Do not trim stored keys: old links must continue to resolve exactly.
  if (works.any((w) => w.id == 'draft:${item.id}')) {
    return DraftLinkState.alreadyLinked;
  }
  // Reject malformed new IDs rather than creating a second, ambiguous link.
  if (item.id != item.id.trim()) return DraftLinkState.invalidId;
  return possibleManualMatches(item, works).isNotEmpty
      ? DraftLinkState.possibleManualDuplicate
      : DraftLinkState.ready;
}

typedef SurveyLinkDifference = ({String label, String survey, String work});

/// Compare without modifying either record. Never silently overwrite prices.
List<SurveyLinkDifference> surveyLinkDifferences(
  ElectricalDraftItem item,
  ElectricalWorkRecord work,
) {
  final differences = <SurveyLinkDifference>[];
  String display(Object? value) =>
      value == null || value.toString().trim().isEmpty
      ? '미지정'
      : value.toString().trim();
  void compare(String label, Object? survey, Object? estimate) {
    if (display(survey) != display(estimate)) {
      differences.add((
        label: label,
        survey: display(survey),
        work: display(estimate),
      ));
    }
  }

  compare('조사번호', item.surveyNo.trim(), work.surveyNo.trim());
  compare(
    '공종',
    workKinds[item.catalogId] ?? item.catalogId,
    workKinds[work.kindId] ?? work.kindId,
  );
  compare('규격', item.specification.trim(), work.specification.trim());
  compare('수량', item.quantity, work.physicalQuantity);
  compare(
    '조치',
    item.actionPlan,
    const {'new': '신설', 'replace': '교체', 'remove': '철거'}[work.action] ??
        work.action,
  );
  final location = [
    item.facility,
    item.position,
  ].where((v) => v.trim().isNotEmpty).map((v) => v.trim()).join(' / ');
  String normalizeLocation(String value) => value
      .split('/')
      .map((v) => v.trim())
      .where((v) => v.isNotEmpty)
      .join(' / ');
  compare('위치', normalizeLocation(location), normalizeLocation(work.location));
  if (item.actionPlan != '철거' &&
      work.action != 'remove' &&
      (workSupportsAllowance(item.catalogId) ||
          workSupportsAllowance(work.kindId))) {
    compare('자재할증(%)', item.materialAllowancePercent, work.allowancePercent);
  }
  return differences;
}

/// Warn about linked records whose original survey was deleted.
List<ElectricalWorkRecord> orphanedWorkMatches(
  ElectricalDraftItem item,
  Iterable<ElectricalWorkRecord> works,
  Set<String> activeSurveyIds,
) => matchingWorkSpecs(item.catalogId, item.specification, works)
    .where(
      (w) =>
          w.id.startsWith('draft:') &&
          !activeSurveyIds.contains(w.id.substring('draft:'.length)),
    )
    .toList();

Map<String, String> electricalLinkWarnings(
  Iterable<ElectricalDraftItem> items,
  Iterable<ElectricalWorkRecord> works,
) {
  final byId = {for (final item in items) item.id: item};
  final result = <String, String>{};
  for (final work in works) {
    if (!work.id.startsWith('draft:')) continue;
    final item = byId[work.id.substring('draft:'.length)];
    if (item == null) {
      result[work.id] = '원 조사 삭제됨 또는 찾을 수 없음. 별도 물량인지 확인하세요.';
      continue;
    }
    final diffs = surveyLinkDifferences(item, work);
    if (diffs.isNotEmpty) {
      result[work.id] = '조사와 다름: ${diffs.map((d) => d.label).join(', ')}';
    }
  }
  return result;
}

/// Only stable draft links are certain. Manual panels/work may correspond to
/// a survey, but are never silently merged or counted as linked.
String? unlinkedElectricalSurveyWarning(
    Iterable<ElectricalDraftItem> items, Iterable<ElectricalWorkRecord> works) {
  final linked = works.map((w) => w.id).toSet();
  final missing = items.where((i) =>
    workKinds.containsKey(i.catalogId) &&
    const {'신설', '교체', '철거'}.contains(i.actionPlan) &&
    !linked.contains('draft:${i.id}')).toList();
  if (missing.isEmpty) return null;
  final names = missing.take(6).map((i) =>
    '${i.surveyNo.isEmpty ? "번호 미지정" : "조사 ${i.surveyNo}"} · '
    '${findElectricalCatalogEntry(i.catalogId)?.name ?? i.catalogId}').join(', ');
  return '연결 ID 없는 조사 ${missing.length}건: $names'
    '${missing.length > 6 ? " 외" : ""}. 배전반 등 수동 내역과 대조해 누락·중복을 확인하세요.';
}

/// Panel, maintenance and other unsupported actions require manual comparison;
/// they must not be presented as broken automatic links.
String? electricalManualReviewWarning(Iterable<ElectricalDraftItem> items) {
  final manual = items.where((i) => !workKinds.containsKey(i.catalogId) ||
    !const {'신설', '교체', '철거'}.contains(i.actionPlan)).toList();
  if (manual.isEmpty) return null;
  return '자동 연결 대상이 아닌 조사 ${manual.length}건은 배전반·시공 내역과 수동 대조하세요.';
}
