import '../price_catalog.dart';
import 'panel_models.dart';

/// Catalog is mixed (mechanical, civil, electrical). A suggested candidate is
/// NEVER silently applied: the surveyor chooses a source row after seeing the
/// exact unit and specification. Coefficients are never inferred from prices.
class PanelPriceCandidate {
  const PanelPriceCandidate(this.entry, this.componentPrice);
  final PriceCatalogEntry entry;
  final double componentPrice;
}

String normalizePanelSpec(String s) => s.toUpperCase().replaceAll(
  RegExp(r'[\s\u00a0]+'), '');

/// Strict component/category/source/unit/spec filters. Do not search a generic
/// whole-panel package as a replacement for individual components.
List<PanelPriceCandidate> panelCatalogCandidates(
  List<PriceCatalogEntry> entries,
  ElectricalPanelLine line, {
  required String query,
  int limit = 40,
}) {
  if (line.category != 'material' || query.trim().isEmpty ||
      line.kindId == 'enclosure' && line.unit == '면') {
    // For enclosure '면' is not a packaged switchboard costing basis.
    return const <PanelPriceCandidate>[];
  }
  final terms = query.trim().toUpperCase().split(RegExp(r'\s+'));
  final requestedSpec = normalizePanelSpec(line.specification);
  final matched = <PanelPriceCandidate>[];
  for (final e in entries) {
    if (e.source != '2026 설계단가' || e.material <= 0 ||
        !e.material.isFinite || e.unit.trim() != line.unit.trim()) {
      continue;
    }
    if (requestedSpec.isNotEmpty &&
        normalizePanelSpec(e.spec) != requestedSpec) {
      continue;
    }
    final haystack = '${e.name} ${e.spec} ${e.code}'.toUpperCase();
    if (!terms.every(haystack.contains)) continue;
    matched.add(PanelPriceCandidate(e, e.material));
    if (matched.length >= limit) break;
  }
  return matched;
}

/// Adopt the catalog's own specification. Quantity remains measured input;
/// price and source are snapshotted, preserving the price-book date/code.
ElectricalPanelLine applyPanelCatalogPrice(
  ElectricalPanelLine line, PanelPriceCandidate selected) {
  final entry = selected.entry;
  if (line.category != 'material' || entry.source != '2026 설계단가' ||
      line.unit.trim() != entry.unit.trim() ||
      (line.specification.trim().isNotEmpty &&
       normalizePanelSpec(line.specification) != normalizePanelSpec(entry.spec)) ||
      selected.componentPrice <= 0 || !selected.componentPrice.isFinite) {
    throw ArgumentError('전기 자재분류·단위·규격 또는 출처가 일치하지 않습니다.');
  }
  return line.copyWith(
    specification: entry.spec,
    unitPrice: selected.componentPrice,
    source: '${entry.source} / ${entry.code.isEmpty ? entry.id : entry.code} / ${entry.date}',
    catalogEntryId: entry.id, catalogCode: entry.code, catalogDate: entry.date,
  );
}
