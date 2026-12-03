import 'building_models.dart';
import 'building_rules.dart';
import 'building_cost_input.dart';

/// Suppress binary floating-point artifacts, while retaining fractional
/// quantities/prices. Legal won rounding is a separate, approved policy.
double _calculationPrecision(double n) =>
    n.isFinite && n.abs() < 1e15 ? double.parse(n.toStringAsFixed(8)) : n;


const buildingExpenseStages=<String,String>{
  'waste':'폐기물처리', 'transport':'운반·하차', 'scaffold':'가설·양중',
};
const buildingExpenseUnits=<String,String>{
  'waste':'톤','transport':'회','scaffold':'식',
};

class BuildingEstimateRow {
  const BuildingEstimateRow({required this.surveyId,required this.stage,
    required this.label,required this.category,required this.unit,
    required this.quantity,required this.input,required this.status,
    required this.reason,this.unitRate,this.amount,
    this.resourceQuantity,this.resourceUnit});
  final String surveyId,stage,label,category,unit,status,reason;
  final double? quantity,unitRate,amount,resourceQuantity;
  final String? resourceUnit;
  final BuildingCostInput? input;
  bool get priced=>status=='입력근거 산출가능';
}
class BuildingEstimate {
  const BuildingEstimate(this.rows,this.issues);
  final List<BuildingEstimateRow> rows;
  final List<String> issues;
  int get unresolved=>rows.where((r)=>!r.priced).length+issues.length;
  double get pricedSubtotal=>rows.fold<double>(0,(sum,r)=>sum+(r.priced?r.amount??0:0));
}

BuildingEstimate calculateBuildingEstimate(BuildingSurveyItem item){
  final measured=calculateBuildingQuantity(item);
  final inputs=<String,BuildingCostInput>{};
  final duplicates=<String>{};
  final issues=<String>[...measured.issues];
  for(final entry in item.prices){
    if(inputs.containsKey(entry.stage)){
      issues.add('같은 공종 단가 중복: ${entry.stage}');duplicates.add(entry.stage);
    }
    else {inputs[entry.stage]=entry;}
    if(!const ['material','installation','removal','waste','transport','scaffold'].contains(entry.stage)){
      issues.add('알 수 없는 건축 단가 단계: ${entry.stage}');
    }
  }
  final rows=<BuildingEstimateRow>[];
  void add(String stage,String label,String category,String unit,double? quantity){
    final input=inputs[stage];
    String? problem;
    double? rate;
    double? resourceQty;
    if(quantity==null||!quantity.isFinite||quantity<=0){
      problem='실측 물량 누락·오류';
    }else if(duplicates.contains(stage)){
      problem='중복된 단가가 있어 금액 산출 제외';
    }else if(measured.issues.isNotEmpty){
      problem='건축 실측·작업구분 검토 필요';
    }else if(input==null){
      problem='단가 미입력';
    }else if(input.unit!=unit){
      problem='수량 단위와 단가 단위 불일치';
    }else if(input.boundSpec!=item.specification||input.boundMethod!=item.method){
      problem='규격·공법 변경: 단가 근거 재확인';
    }else if(input.source.trim().isEmpty){
      problem='단가 출처·품셈 근거 누락';
    }else{
      final hasPrice=input.unitPrice!=null;
      final hasLabor=input.laborCoefficient!=null||input.laborWage!=null;
      final hasResource=input.resourceConsumption!=null||
        input.resourceAllowancePercent!=null||input.resourceUnitPrice!=null||
        input.resourceUnit.trim().isNotEmpty||input.resourceName.trim().isNotEmpty;
      if(category!='labor'&&hasLabor){
        problem='노무계수는 노무비 행에만 입력';
      }else if(hasPrice&&(hasLabor||hasResource)){
        problem='직접 일위대가와 상세 자재/노무 산식을 중복 적용 금지';
      }else if(hasResource){
        final consumption=input.resourceConsumption;
        final allowance=input.resourceAllowancePercent;
        final resourceRate=input.resourceUnitPrice;
        if(category!='material'){
          problem='자재 소비량 산식은 재료비에만 적용';
        }else if(input.resourceName.trim().isEmpty||input.resourceUnit.trim().isEmpty||
          consumption==null||!consumption.isFinite||consumption<=0||
          allowance==null||!allowance.isFinite||allowance<0||allowance>100||
          resourceRate==null||!resourceRate.isFinite||resourceRate<=0){
          problem='자재명·자재단위·소비계수·할증률·자재단가 검토 필요';
        }else{
          // quantity is the work quantity. Resource units are NOT work units.
          resourceQty=_calculationPrecision(quantity*consumption*(1+allowance/100));
          rate=_calculationPrecision(consumption*(1+allowance/100)*resourceRate);
          if(!resourceQty.isFinite||!rate.isFinite||resourceQty<=0){
            problem='자재 실소요량 계산 범위 초과';
            resourceQty=null;rate=null;
          }
        }
      }else if(hasLabor){
        if(category!='labor'||input.laborCoefficient==null||
          input.laborWage==null||!input.laborCoefficient!.isFinite||
          !input.laborWage!.isFinite||input.laborCoefficient!<=0||
          input.laborWage!<=0){
          problem='품셈계수·적용 노임 확인 필요';
        }else{rate=input.laborCoefficient!*input.laborWage!;}
      }else if(!hasPrice){
        problem='단가 미입력';
      }else if(!input.unitPrice!.isFinite||input.unitPrice!<=0){
        problem='단가 유효성 오류';
      }else{rate=input.unitPrice;}
    }
    final amount=rate!=null&&quantity!=null?_calculationPrecision(rate*quantity):null;
    if(amount!=null&&!amount.isFinite){problem='금액 산출 범위 초과';}
    final status=problem==null?'입력근거 산출가능':'검토 필요';
    rows.add(BuildingEstimateRow(surveyId:item.id,stage:stage,label:label,
      category:category,unit:unit,quantity:quantity,input:input,
      status:status,reason:problem??'입력 출처 기준 잠정금액 · 승인 단가 아님',
      unitRate:problem==null?rate:null,amount:problem==null?amount:null,
      resourceQuantity:problem==null?resourceQty:null,
      resourceUnit:problem==null&&resourceQty!=null?input?.resourceUnit:null));
  }
  for(final physical in measured.rows){
    final category=physical.stage=='material'?'material':'labor';
    add(physical.stage,physical.description,category,physical.unit,physical.quantity);
  }
  // Expenses are optional survey-specific records and are never estimated
  // from repair quantities. An entered expense is separate from installation.
  for(final stage in buildingExpenseStages.keys){
    final input=inputs[stage];
    if(input==null)continue;
    add(stage,input.label,'expense',buildingExpenseUnits[stage]!,
      input.manualQuantity);
  }
  // Old prices for a work stage that is no longer applicable must not be billed.
  for(final stage in inputs.keys.where((s)=>!buildingExpenseStages.containsKey(s))){
    if(!measured.rows.any((row)=>row.stage==stage)){
      issues.add('현재 작업 구분과 무관한 잔존 단가 제외: $stage');
    }
  }
  return BuildingEstimate(rows,issues);
}
