import 'electrical_catalog.dart';
import 'electrical_models.dart';

/// Estimates are deliberately not priced without a verified catalog or labor
/// standard. Do not show a zero-won total for an unmatched item.
class ElectricalQuantityResult {
  const ElectricalQuantityResult({required this.physicalQuantity,
      required this.unit,required this.materialQuantity,
      required this.laborQuantity,required this.status,required this.reason});
  final double physicalQuantity;
  final String unit;
  final double? materialQuantity;
  final double laborQuantity;
  final String status;
  final String reason;
}

ElectricalQuantityResult calculateElectricalQuantity(ElectricalDraftItem item) {
  final entry=findElectricalCatalogEntry(item.catalogId);
  if(entry==null)throw StateError('등록되지 않은 전기공종입니다.');
  if(!item.quantity.isFinite || item.quantity<=0) {
    throw ArgumentError.value(item.quantity,'quantity','시공수량은 양수여야 합니다.');
  }
  final allowance=item.materialAllowancePercent;
  if(allowance!=null && (!allowance.isFinite || allowance<0 || allowance>100)) {
    throw ArgumentError.value(allowance,'materialAllowancePercent','할증률을 확인해 주세요.');
  }
  // Material allowance applies to the purchased cable material, not the
  // length used for installation labor or work volume.
  final material=entry.supportsCableAllowance
      ? (allowance==null ? null : item.quantity*(1+allowance/100))
      : item.quantity;
  return ElectricalQuantityResult(
    physicalQuantity:item.quantity,unit:entry.unit,
    materialQuantity:material,laborQuantity:item.quantity,
    status:'검토 필요',
    reason:entry.supportsCableAllowance&&allowance==null
      ? '케이블 자재할증률과 자재·노무 품셈 원문 확인 필요'
      : '자재단가·2026년 표준품셈 및 노무량 검증 전',
  );
}
