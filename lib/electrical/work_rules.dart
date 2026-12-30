import 'work_models.dart';

/// Normalize insignificant IEEE-754 rounding noise for surveyed quantities
/// and provisional monetary figures. This is NOT statutory won rounding;
/// final contract amounts must still use the approved pricing-rounding rules.
double _calculationPrecision(double n) =>
    n.isFinite && n.abs() < 1e15 ? double.parse(n.toStringAsFixed(8)) : n;


List<WorkCostLine> defaultWorkLines(String kind, String action) {
  if (!workKinds.containsKey(kind) || !workActions.containsKey(action)) {
    throw ArgumentError('지원되지 않는 전기 공종/작업 범위입니다.');
  }
  final name=workKinds[kind]!;
  final unit=workUnits[kind]!;
  final result=<WorkCostLine>[];
  if (action!='remove') {
    result.add(WorkCostLine(id:'material',stage:'material',category:'material',
      label:'$name 자재',unit:unit));
    result.add(WorkCostLine(id:'install',stage:'installation',category:'labor',
      label:'$name 설치·포설',unit:unit));
    if(kind=='motor'||kind=='inverter') {
      result.add(WorkCostLine(id:'testing',stage:'testing',category:'labor',
        label:'$name 시험·시운전',unit:unit));
    }
    if(workSupportsAllowance(kind)) {
      result.add(const WorkCostLine(id:'termination',stage:'termination',
        category:'labor',label:'케이블 단말·접속 (개소 별도 계측)',unit:'개소'));
    }
  }
  if(action!='new') {
    result.add(WorkCostLine(id:'removal',stage:'removal',category:'labor',
      label:'기존 $name 철거',unit:unit));
  }
  // Freight/hoisting are intentionally independent and may not be needed.
  // They require a project-specific quantity and approved price reference.
  return result;
}

class WorkEstimateRow {
  const WorkEstimateRow({required this.line,required this.quantity,
    required this.status,required this.reason,this.amount});
  final WorkCostLine line;
  final double? quantity;
  final String status; // 산출 가능, 검토 필요
  final String reason;
  final double? amount;
}
class WorkEstimateResult {
  const WorkEstimateResult(this.rows,this.issues);
  final List<WorkEstimateRow> rows;
  final List<String> issues;
  int get unresolvedCount => rows.where((x)=>x.status!='산출 가능').length + issues.length;
  double get pricedSubtotal => rows.fold<double>(0,(sum,x)=>sum+(x.amount??0));
  bool get complete => rows.isNotEmpty && unresolvedCount==0;
}

WorkEstimateResult calculateWorkEstimate(ElectricalWorkRecord work) {
  final issues=<String>[];
  final rows=<WorkEstimateRow>[];
  if(!workKinds.containsKey(work.kindId)) issues.add('등록되지 않은 전기 공종');
  if(!workActions.containsKey(work.action)) issues.add('작업 범위 확인 필요');
  if(work.name.trim().isEmpty || work.specification.trim().isEmpty) {
    issues.add('설비명/실제 규격 입력 필요');
  }
  if(!work.physicalQuantity.isFinite || work.physicalQuantity<=0) {
    issues.add('실측 설치수량은 양수여야 합니다.');
  }
  if(work.allowancePercent!=null &&
    (!work.allowancePercent!.isFinite || work.allowancePercent!<0 || work.allowancePercent!>100)) {
    issues.add('케이블 자재할증률 확인 필요');
  }
  if(work.removalQuantity!=null &&
    (!work.removalQuantity!.isFinite || work.removalQuantity!<=0)) {
    issues.add('철거수량 확인 필요');
  }
  if(work.terminationCount!=null &&
    (!work.terminationCount!.isFinite || work.terminationCount!<0 ||
      work.terminationCount!%1 != 0)) {
    issues.add('단말·접속 개소 수량 확인 필요');
  }
  final counts=<String,int>{};
  for(final line in work.lines) { counts.update(line.id,(n)=>n+1,ifAbsent:()=>1); }
  final seen=<String>{};
  for(final line in work.lines) {
    final first=seen.add(line.id);
    if((counts[line.id]??0)>1) {
      if(first) issues.add('동일 공종 내 중복 산출행 ID: ${line.id}');
      rows.add(WorkEstimateRow(line:line,quantity:null,status:'검토 필요',
        reason:'중복 산출행 ID. 중복 해소 전에는 합산하지 않습니다.'));
      continue;
    }
    if(line.reviewRequired) {
      rows.add(WorkEstimateRow(line:line,quantity:null,status:'검토 필요',
        reason:line.reviewReason.isEmpty ? '이전 기준 단가 재확인 필요' : line.reviewReason));
      continue;
    }
    if(!const ['material','labor','expense'].contains(line.category)) {
      rows.add(WorkEstimateRow(line:line,quantity:null,status:'검토 필요',reason:'비용 분류 오류'));
      continue;
    }
    final templates=workKinds.containsKey(work.kindId) &&
        workActions.containsKey(work.action)
      ? defaultWorkLines(work.kindId,work.action) : <WorkCostLine>[];
    final isExpenseStage = workExpenseStages.containsKey(line.stage) && line.category == 'expense';
    final isCustomLine = line.stage == 'custom';
    if(!isExpenseStage && !isCustomLine && !templates.any((t)=>t.id==line.id && t.stage==line.stage &&
        t.category==line.category && t.unit==line.unit)) {
      rows.add(WorkEstimateRow(line:line,quantity:null,status:'검토 필요',
        reason:'공종·비용 분류·단위 일치 여부 확인 필요'));
      continue;
    }
    if(!isExpenseStage && !isCustomLine && ((work.action=='remove' && line.stage!='removal') ||
       (work.action=='new' && line.stage=='removal'))) {
      rows.add(WorkEstimateRow(line:line,quantity:null,status:'검토 필요',reason:'작업 범위와 공정이 일치하지 않음'));
      continue;
    }
    final double? qty;
    if(isExpenseStage || isCustomLine) {
      qty=line.manualQuantity;
    } else if(line.stage=='material') {
      qty=workSupportsAllowance(work.kindId)
        ? (work.allowancePercent==null ? null : _calculationPrecision(work.physicalQuantity*(1+work.allowancePercent!/100)))
        : work.physicalQuantity;
    } else if (line.stage=='removal') {
      qty=work.removalQuantity;
    } else if (line.stage=='termination') {
      // Explicit 0 means user verified no terminals are included; suppress line.
      if(work.terminationCount==0) continue;
      qty=work.terminationCount;
    } else {
      qty=work.physicalQuantity;
    }
    if(qty==null || !qty.isFinite || qty<=0) {
      rows.add(WorkEstimateRow(line:line,quantity:qty,status:'검토 필요',
        reason:line.stage=='material' && workSupportsAllowance(work.kindId)
          ? '케이블 자재할증 근거·적용률 미확정'
          : line.stage=='removal' ? '별도 철거 실측수량 미확정'
          : line.stage=='termination' ? '단말·접속 개소 입력 필요'
          : '물량 확인 필요'));
      continue;
    }
    if(line.category!='labor' && (line.laborCoefficient!=null || line.laborWage!=null)) {
      rows.add(WorkEstimateRow(line:line,quantity:qty,status:'검토 필요',
        reason:'노무계수는 노무비 행에만 입력'));
      continue;
    }
    double? rate;
    if(line.category=='labor' && (line.laborCoefficient!=null||line.laborWage!=null)) {
      if(line.unitPrice!=null) {
        rows.add(WorkEstimateRow(line:line,quantity:qty,status:'검토 필요',
          reason:'일위대가 단가와 노무계수×노임 중복 입력'));
        continue;
      }
      if(line.laborCoefficient!=null && line.laborWage!=null &&
        line.laborCoefficient!.isFinite && line.laborWage!.isFinite &&
        line.laborCoefficient!>0 && line.laborWage!>0) {
        rate=line.laborCoefficient!*line.laborWage!;
      }
    } else {
      rate=line.unitPrice;
    }
    if(rate==null || !rate.isFinite || rate<=0) {
      rows.add(WorkEstimateRow(line:line,quantity:qty,status:'검토 필요',
        reason:'검증된 단가/품셈 노무계수 미입력'));
      continue;
    }
    if(line.source.trim().isEmpty) {
      rows.add(WorkEstimateRow(line:line,quantity:qty,status:'검토 필요',
        reason:'단가 출처·기준일/견적번호 미입력'));
      continue;
    }
    final amount=_calculationPrecision(qty*rate);
    if(!amount.isFinite) {
      rows.add(WorkEstimateRow(line:line,quantity:qty,status:'검토 필요',
        reason:'공사비 계산값이 유효한 범위를 벗어남'));
      continue;
    }
    rows.add(WorkEstimateRow(line:line,quantity:qty,status:'산출 가능',
      reason:'입력된 단가·근거에 따른 잠정 직접공사비', amount:amount));
  }
  // Legacy records may contain only a subset of standard rows. Never treat a
  // partially priced record as complete. Surface missing rows as unpriced
  // review items without changing storage; the editor can restore them.
  if(workKinds.containsKey(work.kindId) && workActions.containsKey(work.action)) {
    for(final template in defaultWorkLines(work.kindId,work.action)) {
      if(seen.contains(template.id)) continue;
      if(template.stage=='termination' && work.terminationCount==0) continue;
      rows.add(WorkEstimateRow(line:template,quantity:null,status:'검토 필요',
        reason:'표준 산출행 누락. 수량·규격 수정에서 복구 후 단가를 확인하세요.'));
    }
  }
  if(workSupportsAllowance(work.kindId) && work.terminationCount==null &&
     work.action!='remove') {
    issues.add('단말·접속 개소 확인 필요(포설 길이에서 자동 추정 금지)');
  }
  if(work.lines.isEmpty) issues.add('시공/철거 비용 행 누락');
  return WorkEstimateResult(rows,issues);
}
