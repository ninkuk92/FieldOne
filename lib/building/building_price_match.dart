import '../price_catalog.dart';
import 'building_models.dart';
import 'building_catalog.dart';

String normalizeBuildingSpec(String raw) =>
    raw.toUpperCase().replaceAll(RegExp(r'[\s\u00a0]+'), '');

/// Strict material candidate lookup from bundled design-price catalog.
/// No nearest-name fallback, unapproved unit conversion, or labor substitution.
List<PriceCatalogEntry> buildingMaterialCandidates(
  List<PriceCatalogEntry> catalog,
  BuildingSurveyItem survey, {
  required String query,
  int limit = 35,
}) {
  final kind = findBuildingKind(survey.kindId);
  if (kind == null ||
      survey.specification.trim().isEmpty ||
      query.trim().isEmpty) {
    return const <PriceCatalogEntry>[];
  }
  final words = query.trim().toUpperCase().split(RegExp(r'\s+'));
  final target = normalizeBuildingSpec(survey.specification);
  final results = <PriceCatalogEntry>[];
  for (final entry in catalog) {
    if (entry.source != '2026 설계단가' ||
        entry.unit.trim() != kind.unit.trim() ||
        entry.material <= 0 ||
        !entry.material.isFinite ||
        normalizeBuildingSpec(entry.spec) != target) {
      continue;
    }
    final haystack = '${entry.name} ${entry.spec} ${entry.code}'.toUpperCase();
    if (!words.every(haystack.contains)) {
      continue;
    }
    results.add(entry);
    if (results.length >= limit) break;
  }
  return results;
}

/// A catalog total is never a substitute for a missing cost component.
/// Unit/specification mismatches require a separate, explicitly sourced input.
double? buildingCatalogComponent(
  PriceCatalogEntry entry, {
  required String stage,
  required String unit,
  required String specification,
}) {
  if (unit.trim().isEmpty ||
      specification.trim().isEmpty ||
      entry.unit.trim() != unit.trim() ||
      normalizeBuildingSpec(entry.spec) != normalizeBuildingSpec(specification)) {
    return null;
  }
  final rate = stage == 'material'
      ? entry.material
      : stage == 'installation' || stage == 'removal'
      ? entry.labor
      : entry.expense;
  return rate.isFinite && rate > 0 ? rate : null;
}
