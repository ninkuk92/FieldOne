import 'building_catalog.dart';
import 'building_models.dart';

/// A review line deliberately has no amount until construction prices and
/// verified installation / removal standards are attached in a later module.
class BuildingQuantityRow {
  const BuildingQuantityRow(this.stage,this.description,this.unit,this.quantity,
    this.status);
  final String stage,description,unit,status;
  final double? quantity;
}
class BuildingQuantityResult {
  const BuildingQuantityResult(this.quantity,this.removalQuantity,this.rows,this.issues);
  final double? quantity,removalQuantity;
  final List<BuildingQuantityRow> rows;
  final List<String> issues;
  bool get valid=>issues.isEmpty;
}
bool _positive(double? n)=>n!=null&&n.isFinite&&n>0;

BuildingQuantityResult calculateBuildingQuantity(BuildingSurveyItem x){
  final issues=<String>[];
  final kind=findBuildingKind(x.kindId);
  if(kind==null)issues.add('지원하지 않는 건축 공종');
  if(!buildingOperations.containsKey(x.operation))issues.add('작업 구분 오류');
  if(!buildingScopes.containsKey(x.scope))issues.add('부분/전체 구분 오류');
  if(x.facility.trim().isEmpty||x.position.trim().isEmpty){
    issues.add('시설명·손상 위치 입력 필요');
  }
  if(x.specification.trim().isEmpty||x.method.trim().isEmpty||x.defect.trim().isEmpty){
    issues.add('규격·손상 상태·보수공법 입력 필요');
  }
  if(kind!=null&&!kind.methods.contains(x.method)){
    issues.add('해당 공종에서 선택 가능한 보수공법인지 확인 필요');
  }
  if(!buildingDefects.contains(x.defect))issues.add('손상 유형 확인 필요');
  if(x.count<=0)issues.add('반복 개소수는 1 이상 정수로 입력');
  if(!x.deductionM2.isFinite||x.deductionM2<0){
    issues.add('개구부 공제면적은 0 이상 유효값이어야 합니다.');
  }
  if(x.crackWidthMm!=null&&(!_positive(x.crackWidthMm)||x.crackWidthMm!>100)){
    issues.add('균열폭(mm) 입력값 확인 필요');
  }
  if(x.crackWidthMm!=null&&!const ['crack_injection','crack_seal'].contains(x.kindId)){
    issues.add('균열폭은 균열 보수 공종에만 입력');
  }

  double? physical;
  if(kind!=null&&x.count>0){
    if(x.directQuantity!=null){
      if(!_positive(x.directQuantity))issues.add('직접 실측수량 오류');
      if(x.measureNote.trim().isEmpty)issues.add('불규칙 형상 실측 산출근거를 입력하세요');
      if(x.lengthM!=null||x.widthM!=null){
        issues.add('직접 실측수량과 치수 자동계산을 동시에 적용할 수 없습니다.');
      }
      if(_positive(x.directQuantity)&&x.measureNote.trim().isNotEmpty){
        physical=x.directQuantity; // total quantity, not multiplied by count
      }
    }else if(kind.measure=='area'){
      if(!_positive(x.lengthM)||!_positive(x.widthM)){
        issues.add('면적 공종: 실측 길이·폭(높이)을 m 단위로 입력하세요');
      }else if(x.deductionM2.isFinite&&x.deductionM2>=0){
        final net=x.lengthM!*x.widthM!-x.deductionM2;
        if(net<=0){issues.add('개구부 공제면적이 실측 면적 이상입니다.');}
        else {physical=net*x.count;}
      }
    }else if(kind.measure=='linear'){
      if(!_positive(x.lengthM)){issues.add('길이 공종: 실측 길이(m) 입력 필요');}
      else {physical=x.lengthM!*x.count;}
    }else if(kind.measure=='each'){
      physical=x.count.toDouble();
    }
    if(kind.measure!='area'&&x.deductionM2!=0){
      issues.add('개구부 면적 공제는 면적 공종에서만 사용');
    }
    if(kind.measure=='each'&&x.directQuantity!=null){
      issues.add('개소 공종은 개소수로만 산출하고 직접 실측수량을 중복 적용하지 않음');
      physical=x.count.toDouble();
    }
    if(kind.measure=='each'&&(x.lengthM!=null||x.widthM!=null)){
      // Window specs are captured as text; they don't become an area charge.
      issues.add('개소 단위 공종은 규격란에 치수를 기록하고 면적으로 중복 산출하지 않음');
    }
  }
  if(physical!=null&&(!physical.isFinite||physical<=0)){
    issues.add('산출수량이 유효하지 않습니다.');physical=null;
  }
  double? removal;
  if(x.operation=='remove'){
    removal=physical;
    if(x.removalQuantity!=null)issues.add('철거만 선택 시 별도 철거수량 중복 입력 금지');
  }else if(x.operation=='replace'){
    if(!_positive(x.removalQuantity)){issues.add('교체 공종의 기존 철거수량 별도 실측 필요');}
    else {removal=x.removalQuantity;}
  }else if(x.removalQuantity!=null){
    issues.add('신규/보수 공종에는 별도 철거수량을 입력하지 않음');
  }
  if(removal!=null&&(!removal.isFinite||removal<=0)){
    issues.add('철거수량 오류');removal=null;
  }
  final rows=<BuildingQuantityRow>[];
  if(kind!=null){
    if(x.operation!='remove'){
      rows.add(BuildingQuantityRow('material','${kind.name} 재료',kind.unit,
        physical,physical==null?'물량 검토 필요':'단가·자재할증 검토 필요'));
      rows.add(BuildingQuantityRow('installation','${kind.name} 설치·보수',kind.unit,
        physical,physical==null?'물량 검토 필요':'표준품셈·노무단가 검토 필요'));
    }
    if(x.operation=='replace'||x.operation=='remove'){
      rows.add(BuildingQuantityRow('removal','기존 ${kind.name} 철거',kind.unit,
        removal,removal==null?'철거 실측량 검토 필요':'철거품·폐기물처리 검토 필요'));
    }
  }
  return BuildingQuantityResult(physical,removal,rows,issues);
}
