/// User supplied estimate basis. No coefficient or 2026 price is pre-certified.
/// Construction-stage price is bound to the surveyed specification and method;
/// editing either invalidates the previously selected basis for review.
class BuildingCostInput {
  const BuildingCostInput({required this.stage,required this.label,
    required this.unit,this.unitPrice,this.laborCoefficient,this.laborWage,
    this.manualQuantity,this.source='',this.sourceCode='',this.sourceDate='',
    this.boundSpec='',this.boundMethod='',this.note='',
    this.resourceName='',this.resourceUnit='',this.resourceConsumption,
    this.resourceAllowancePercent,this.resourceUnitPrice});
  final String stage,label,unit,source,sourceCode,sourceDate,boundSpec,boundMethod,note;
  final double? unitPrice,laborCoefficient,laborWage,manualQuantity;
  /// Optional resource-level pricing. Example: L/m² × (1+allowance%) × 원/L.
  /// Never assume a default consumption coefficient or allowance percentage.
  final String resourceName,resourceUnit;
  final double? resourceConsumption,resourceAllowancePercent,resourceUnitPrice;
  Map<String,dynamic> toJson()=>{
    'stage':stage,'label':label,'unit':unit,'unitPrice':unitPrice,
    'laborCoefficient':laborCoefficient,'laborWage':laborWage,
    'manualQuantity':manualQuantity,'source':source,'sourceCode':sourceCode,
    'sourceDate':sourceDate,'boundSpec':boundSpec,'boundMethod':boundMethod,
    'note':note,'resourceName':resourceName,'resourceUnit':resourceUnit,
    'resourceConsumption':resourceConsumption,
    'resourceAllowancePercent':resourceAllowancePercent,
    'resourceUnitPrice':resourceUnitPrice,
  };
  factory BuildingCostInput.fromJson(Map<String,dynamic> data)=>BuildingCostInput(
    stage:data['stage'] as String? ?? '',label:data['label'] as String? ?? '',
    unit:data['unit'] as String? ?? '',
    unitPrice:(data['unitPrice'] as num?)?.toDouble(),
    laborCoefficient:(data['laborCoefficient'] as num?)?.toDouble(),
    laborWage:(data['laborWage'] as num?)?.toDouble(),
    manualQuantity:(data['manualQuantity'] as num?)?.toDouble(),
    source:data['source'] as String? ?? '',
    sourceCode:data['sourceCode'] as String? ?? '',
    sourceDate:data['sourceDate'] as String? ?? '',
    boundSpec:data['boundSpec'] as String? ?? '',
    boundMethod:data['boundMethod'] as String? ?? '',
    note:data['note'] as String? ?? '',
    resourceName:data['resourceName'] as String? ?? '',
    resourceUnit:data['resourceUnit'] as String? ?? '',
    resourceConsumption:(data['resourceConsumption'] as num?)?.toDouble(),
    resourceAllowancePercent:(data['resourceAllowancePercent'] as num?)?.toDouble(),
    resourceUnitPrice:(data['resourceUnitPrice'] as num?)?.toDouble(),
  );
}

