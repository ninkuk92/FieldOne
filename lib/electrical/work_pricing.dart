import '../price_catalog.dart';
import 'work_models.dart';

String normalizeWorkSpec(String s) => s.toUpperCase()
  .replaceAll(RegExp(r'[\s\u00a0]+'),'');

/// Only material component of 2026 design price. User must select exact unit
/// and specification; no substring approximation or mixed labor costs.
List<PriceCatalogEntry> workMaterialCandidates(
  List<PriceCatalogEntry> entries, ElectricalWorkRecord record,
  WorkCostLine line,{required String query, int limit=40}) {
  if(line.category!='material' || line.stage!='material' ||
    query.trim().isEmpty || record.specification.trim().isEmpty) {
    return const [];
  }
  final terms=query.trim().toUpperCase().split(RegExp(r'\s+'));
  final expected=normalizeWorkSpec(record.specification);
  final result=<PriceCatalogEntry>[];
  for(final entry in entries) {
    if(entry.source!='2026 설계단가' || entry.material<=0 ||
      !entry.material.isFinite || entry.unit.trim()!=line.unit.trim() ||
      normalizeWorkSpec(entry.spec)!=expected) {
      continue;
    }
    final haystack='${entry.name} ${entry.spec} ${entry.code}'.toUpperCase();
    if(!terms.every(haystack.contains)) continue;
    result.add(entry);
    if(result.length>=limit) break;
  }
  return result;
}

WorkCostLine adoptWorkMaterialPrice(ElectricalWorkRecord record,
  WorkCostLine line,PriceCatalogEntry entry) {
  if(line.category!='material' || line.stage!='material' ||
    entry.source!='2026 설계단가' || entry.unit.trim()!=line.unit.trim() ||
    normalizeWorkSpec(entry.spec)!=normalizeWorkSpec(record.specification) ||
    entry.material<=0 || !entry.material.isFinite) {
    throw ArgumentError('원문 자재단가 규격·단위·출처가 일치하지 않습니다.');
  }
  return line.withPricing(unitPrice:entry.material,
    laborCoefficient:null,laborWage:null,
    source:'${entry.source} / ${entry.code.isEmpty?entry.id:entry.code} / ${entry.date}',
    catalogId:entry.id,catalogCode:entry.code,catalogDate:entry.date);
}
