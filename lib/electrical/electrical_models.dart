import 'dart:convert';

/// Independent from mechanical Project/SiteRecord. Storage uses a dedicated key.
class ElectricalDraftItem {
  const ElectricalDraftItem({required this.id,required this.catalogId,
      required this.specification,required this.quantity,
      this.materialAllowancePercent,this.memo='',this.surveyNo='',
      this.facility='',this.position='',this.condition='',
      this.actionPlan='교체',this.photoPaths=const []});
  final String id;
  final String catalogId;
  final String specification;
  /// Physical installation count/length, not the allowance-included quantity.
  final double quantity;
  /// Null means no verified material allowance is available.
  final double? materialAllowancePercent;
  final String memo;
  /// BUILD121: optional field-survey metadata. Legacy JSON stays readable.
  final String surveyNo,facility,position,condition,actionPlan;
  final List<String> photoPaths;
  Map<String,dynamic> toJson() => <String,dynamic>{
    'id':id,'catalogId':catalogId,'specification':specification,
    'quantity':quantity,'materialAllowancePercent':materialAllowancePercent,
    'memo':memo,'surveyNo':surveyNo,'facility':facility,
    'position':position,'condition':condition,'actionPlan':actionPlan,
    if(photoPaths.isNotEmpty)'photoPaths':photoPaths,
  };
  factory ElectricalDraftItem.fromJson(Map<String,dynamic> json) =>
      ElectricalDraftItem(
        id:(json['id'] as String?)??'',
        catalogId:(json['catalogId'] as String?)??'',
        specification:(json['specification'] as String?)??'',
        quantity:(json['quantity'] as num?)?.toDouble()??0,
        materialAllowancePercent:
            (json['materialAllowancePercent'] as num?)?.toDouble(),
        memo:(json['memo'] as String?)??'',
        surveyNo:(json['surveyNo'] as String?)??'',
        facility:(json['facility'] as String?)??'',
        position:(json['position'] as String?)??'',
        condition:(json['condition'] as String?)??'',
        actionPlan:(json['actionPlan'] as String?)??'교체',
        photoPaths:(json['photoPaths'] as List<dynamic>? ?? const []).whereType<String>().toList(),
      );
}

class ElectricalDraft {
  const ElectricalDraft({required this.projectId,required this.items,
      this.schemaVersion=1});
  final int schemaVersion;
  final String projectId;
  final List<ElectricalDraftItem> items;
  Map<String,dynamic> toJson()=><String,dynamic>{
    'schemaVersion':schemaVersion,'projectId':projectId,
    'items':items.map((item)=>item.toJson()).toList(),
  };
  String encode()=>jsonEncode(toJson());
  factory ElectricalDraft.decode(String encoded,String expectedProjectId) {
    final json=jsonDecode(encoded);
    if (json is! Map<String,dynamic>) {
      throw const FormatException('전기 조사자료 형식이 올바르지 않습니다.');
    }
    if (json['schemaVersion']!=1 || json['projectId']!=expectedProjectId) {
      throw const FormatException('전기 조사자료 버전 또는 프로젝트가 다릅니다.');
    }
    final raw=json['items'];
    if (raw is! List) throw const FormatException('전기 조사 항목이 유효하지 않습니다.');
    return ElectricalDraft(projectId:expectedProjectId,items:raw.map((row)=>
      ElectricalDraftItem.fromJson(Map<String,dynamic>.from(row as Map))).toList());
  }
}
