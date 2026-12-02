import 'panel_catalog.dart';
import 'panel_models.dart';

class PanelEstimateRow {
  const PanelEstimateRow(this.line, this.status, this.note, this.amount);
  final ElectricalPanelLine line;
  /// 검토 필요 / 근거 입력 / 산출 가능 / 제외
  final String status;
  final String note;
  /// Null denotes unmatched/unpriced; null must not enter a grand total.
  final double? amount;
}

class PanelEstimateResult {
  const PanelEstimateResult({required this.rows, required this.reviewNotes,
    required this.verifiedMaterial, required this.verifiedLabor,
    required this.verifiedExpense});
  final List<PanelEstimateRow> rows;
  final List<String> reviewNotes;
  final double verifiedMaterial;
  final double verifiedLabor;
  final double verifiedExpense;
  double get verifiedSubtotal =>
      verifiedMaterial + verifiedLabor + verifiedExpense;
  int get unresolvedCount => rows.where((r) =>
      r.line.included && r.status != '산출 가능').length;
  bool get canFinalize => unresolvedCount == 0 && reviewNotes.isEmpty &&
      rows.any((r) => r.line.included);
}

PanelEstimateResult calculatePanelEstimate(ElectricalPanelRecord panel) {
  final rows = <PanelEstimateRow>[];
  final issues = <String>[];
  var materials = 0.0;
  var labor = 0.0;
  var expenses = 0.0;
  if (!panelTypeLabels.containsKey(panel.panelType)) {
    issues.add('등록되지 않은 반 종류: ${panel.panelType}');
  }
  if (panel.name.trim().isEmpty) issues.add('반 이름을 입력해 주세요.');
  if (panel.action != 'full' && panel.action != 'partial') {
    issues.add('교체 범위(전체·부분)를 확인해 주세요.');
  }
  final ids = <String>{};
  final duplicateKeys = <String>{};
  final seenKeys = <String>{};
  for (final line in panel.lines) {
    if (!ids.add(line.id)) issues.add('중복 행 ID: ${line.id}');
    if (!line.included) {
      rows.add(PanelEstimateRow(line, '제외', '해당 없음·미시공', null));
      continue;
    }
    final key = '${line.category}|${line.kindId}|${line.specification.trim().toLowerCase()}';
    if (!seenKeys.add(key)) duplicateKeys.add(key);
    final template = getPanelLineTemplate(line.kindId);
    if (template == null || template.category != line.category ||
        template.unit != line.unit) {
      rows.add(PanelEstimateRow(line, '검토 필요', '공종·단위 매칭 확인 필요', null));
      continue;
    }
    if (line.quantity == null) {
      rows.add(PanelEstimateRow(line, '검토 필요', '실측/확정 수량 미입력', null));
      continue;
    }
    if (!line.quantity!.isFinite || line.quantity! <= 0) {
      rows.add(PanelEstimateRow(line, '검토 필요', '수량은 유한한 양수여야 합니다.', null));
      continue;
    }
    final double rate;
    double? persons;
    if (line.category == 'labor' &&
        (line.laborCoefficient != null || line.laborWage != null)) {
      if (line.unitPrice != null) {
        rows.add(PanelEstimateRow(line, '검토 필요',
          '노무 일위대가와 품셈계수×노임 중복 적용 금지', null));
        continue;
      }
      final factor = line.laborCoefficient;
      final wage = line.laborWage;
      if (factor == null || wage == null || !factor.isFinite ||
          !wage.isFinite || factor <= 0 || wage < 0) {
        rows.add(PanelEstimateRow(line, '검토 필요',
          '품셈 노무계수(인/단위)·노임(원/인) 모두 필요', null));
        continue;
      }
      rate = factor * wage;
      persons = factor * line.quantity!;
    } else {
      final price = line.unitPrice;
      if (price == null) {
        rows.add(PanelEstimateRow(line, '검토 필요', '단가 미매칭 (0원 처리 금지)', null));
        continue;
      }
      if (!price.isFinite || price < 0) {
        rows.add(PanelEstimateRow(line, '검토 필요', '단가가 올바르지 않습니다.', null));
        continue;
      }
      rate = price;
    }
    final total = line.quantity! * rate;
    if (!total.isFinite || (persons != null && !persons.isFinite)) {
      rows.add(PanelEstimateRow(line, '검토 필요', '금액 계산 범위 초과', null));
      continue;
    }
    if (line.source.trim().isEmpty) {
      rows.add(PanelEstimateRow(line, '근거 입력', '단가 출처·기준일/견적번호 입력 필요', total));
      continue;
    }
    // "산출 가능" denotes user-referenced arithmetic, NOT independently
    // verified Korean standard work coefficients or an approved project cost.
    rows.add(PanelEstimateRow(line, '산출 가능', persons == null ? '입력 출처 기준의 잠정금액' : '노무량 ${persons.toStringAsFixed(3)}인 · 입력 출처 기준 잠정금액', total));
    switch (line.category) {
      case 'material': materials += total; break;
      case 'labor': labor += total; break;
      case 'expense': expenses += total; break;
    }
  }
  if (duplicateKeys.isNotEmpty) {
    issues.add('동일 공종·규격 중복 가능성 ${duplicateKeys.length}건: 수량 합산 또는 중복 확인 필요');
  }
  if (panel.action == 'full') {
    for (final requiredKind in <String>['enclosure', 'assembly', 'installation',
      'termination', 'commissioning', 'removal', 'transport']) {
      final matches = panel.lines.where((l) => l.kindId == requiredKind).toList();
      final title = getPanelLineTemplate(requiredKind)?.label ?? requiredKind;
      if (matches.isEmpty) {
        issues.add('전체교체 검토항목 누락: $title');
      } else if (matches.every((l) => !l.included && l.note.trim().isEmpty)) {
        issues.add('전체교체 검토항목 제외 사유 미입력: $title');
      }
    }
  }
  // Deliberately never add a whole-panel package to the individual parts.
  if (panel.lines.any((x) => x.kindId == 'panel_package' && x.included)) {
    issues.add('배전반 일괄 패키지 가격은 구성품과 합산할 수 없습니다.');
  }
  return PanelEstimateResult(rows: rows, reviewNotes: issues,
    verifiedMaterial: materials, verifiedLabor: labor,
    verifiedExpense: expenses);
}
