import 'dart:convert';
import 'building_catalog.dart';
import 'building_cost_input.dart';

/// Physical measurements are in metres, square metres or locations. They are
/// kept independent from pricing, which is intentionally NOT assigned here.
class BuildingSurveyItem {
  const BuildingSurveyItem({required this.id,required this.kindId,
    required this.facility,required this.position,required this.specification,
    required this.defect,required this.method,required this.scope,
    required this.operation,required this.count,
    this.lengthM,this.widthM,this.deductionM2=0,this.directQuantity,
    this.removalQuantity,this.crackWidthMm,this.memo='',this.measureNote='',
    this.prices=const [],this.surveyNo='',this.photoPaths=const []});
  final String id,kindId,facility,position,specification,defect,method;
  /// Optional display number for linking multiple items to one survey site.
  final String surveyNo;
  final String scope; // partial/full (does not change quantity coefficients)
  final String operation; // repair/replace/remove
  final int count;
  final double? lengthM,widthM;
  /// Total holes / openings deductions per repeated instance, not multiplied
  /// until the quantity formula is applied.
  final double deductionM2;
  /// Direct field measurement for irregular shapes. Requires measurement note.
  /// Quantity is already the TOTAL quantity, never multiplied by count.
  final double? directQuantity;
  /// Separate surveyed removal amount, ONLY for replacement.
  final double? removalQuantity;
  final double? crackWidthMm;
  final String memo,measureNote;
  final List<BuildingCostInput> prices;
  final List<String> photoPaths;

  BuildingSurveyItem withPrices(List<BuildingCostInput> edited)=>BuildingSurveyItem(
    id:id,kindId:kindId,facility:facility,position:position,
    specification:specification,defect:defect,method:method,scope:scope,
    operation:operation,count:count,lengthM:lengthM,widthM:widthM,
    deductionM2:deductionM2,directQuantity:directQuantity,
    removalQuantity:removalQuantity,crackWidthMm:crackWidthMm,
    memo:memo,measureNote:measureNote,prices:edited,surveyNo:surveyNo,photoPaths:photoPaths);

  Map<String,dynamic> toJson()=>{
    'id':id,'kindId':kindId,'surveyNo':surveyNo,
    'facility':facility,'position':position,
    'specification':specification,'defect':defect,'method':method,
    'scope':scope,'operation':operation,'count':count,
    'lengthM':lengthM,'widthM':widthM,'deductionM2':deductionM2,
    'directQuantity':directQuantity,'removalQuantity':removalQuantity,
    'crackWidthMm':crackWidthMm,'memo':memo,'measureNote':measureNote,
    'prices':prices.map((e)=>e.toJson()).toList(),
    if(photoPaths.isNotEmpty)'photoPaths':photoPaths,
  };
  factory BuildingSurveyItem.fromJson(Map<String,dynamic> x)=>BuildingSurveyItem(
    id:x['id'] as String? ?? '',kindId:x['kindId'] as String? ?? '',
    surveyNo:x['surveyNo'] as String? ?? '',
    facility:x['facility'] as String? ?? '',position:x['position'] as String? ?? '',
    specification:x['specification'] as String? ?? '',
    defect:x['defect'] as String? ?? '',method:x['method'] as String? ?? '',
    scope:x['scope'] as String? ?? '',operation:x['operation'] as String? ?? '',
    count:x['count'] is int ? x['count'] as int : 0,
    lengthM:(x['lengthM'] as num?)?.toDouble(),
    widthM:(x['widthM'] as num?)?.toDouble(),
    deductionM2:(x['deductionM2'] as num?)?.toDouble()??double.nan,
    directQuantity:(x['directQuantity'] as num?)?.toDouble(),
    removalQuantity:(x['removalQuantity'] as num?)?.toDouble(),
    crackWidthMm:(x['crackWidthMm'] as num?)?.toDouble(),
    memo:x['memo'] as String? ?? '',measureNote:x['measureNote'] as String? ?? '',
    prices:(x['prices'] as List<dynamic>? ?? const []).map((v)=>
      BuildingCostInput.fromJson(Map<String,dynamic>.from(v as Map))).toList(),
    photoPaths:(x['photoPaths'] as List<dynamic>? ?? const []).whereType<String>().toList(),
  );
}

class BuildingSurveyCollection {
  const BuildingSurveyCollection({required this.projectId,required this.items});
  static const schemaVersion=1;
  final String projectId;
  final List<BuildingSurveyItem> items;
  String encode()=>jsonEncode({
    'schemaVersion':schemaVersion,'projectId':projectId,
    'items':items.map((e)=>e.toJson()).toList(),
  });
  factory BuildingSurveyCollection.decode(String text,String expectedProjectId){
    final x=jsonDecode(text);
    if(x is! Map<String,dynamic>||x['schemaVersion']!=schemaVersion||
       x['projectId']!=expectedProjectId||x['items'] is! List){
      throw const FormatException('건축 조사자료 버전/사업명이 다릅니다. 기존 자료를 보호합니다.');
    }
    final items=<BuildingSurveyItem>[];
    final ids=<String>{};
    for(final raw in x['items'] as List){
      if(raw is! Map)throw const FormatException('건축 조사자료 손상');
      final item=BuildingSurveyItem.fromJson(Map<String,dynamic>.from(raw));
      if(item.id.isEmpty||!ids.add(item.id)){
        throw const FormatException('건축 조사 ID 누락 또는 중복');
      }
      final kind=findBuildingKind(item.kindId);
      if(kind==null||!kind.methods.contains(item.method)||
         !buildingScopes.containsKey(item.scope)||
         !buildingOperations.containsKey(item.operation)||
         !buildingDefects.contains(item.defect)||item.count<=0){
        throw const FormatException('건축 조사 항목/공법/수량이 잘못되었습니다.');
      }
      items.add(item);
    }
    return BuildingSurveyCollection(projectId:expectedProjectId,items:items);
  }
}
