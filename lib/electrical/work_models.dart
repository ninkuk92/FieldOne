import 'dart:convert';

/// BUILD99: stand-alone electrical installation estimating records.
/// Do not mix these records with the BUILD96 measurement-only notebook.
const workKinds = <String, String>{
  'motor': '전동기',
  'inverter': '인버터·기동장치',
  'power_cable': '전력케이블',
  'control_cable': '제어케이블',
  'conduit': '전선관',
  'cable_tray': '케이블트레이',
};
const workUnits = <String, String>{
  'motor': '대', 'inverter': '대', 'power_cable': 'm',
  'control_cable': 'm', 'conduit': 'm', 'cable_tray': 'm',
};
const workActions = <String, String>{
  'new': '신설', 'replace': '교체', 'remove': '철거만',
};
const workExpenseStages = <String, ({String label, String unit})>{
  'waste': (label: '폐기물처리', unit: '톤'),
  'freight': (label: '운반·하차', unit: '식'),
  'temporary': (label: '가설·양중', unit: '식'),
};

bool workSupportsAllowance(String kind) =>
  kind == 'power_cable' || kind == 'control_cable';

class WorkCostLine {
  const WorkCostLine({required this.id, required this.stage,
    required this.category, required this.label, required this.unit,
    this.unitPrice, this.laborCoefficient, this.laborWage,
    this.manualQuantity,
    this.source = '', this.catalogId = '', this.catalogCode = '',
    this.catalogDate = '', this.note = '', this.reviewRequired = false,
    this.reviewReason = ''});
  final String id;
  /// material, installation, removal, testing, termination, transport
  final String stage;
  final String category; // material, labor, expense
  final String label;
  final String unit;
  final double? unitPrice;
  final double? laborCoefficient;
  final double? laborWage;
  final double? manualQuantity;
  final String source;
  final String catalogId;
  final String catalogCode;
  final String catalogDate;
  final String note;
  /// Preserved historical prices must not be included until explicitly reviewed.
  final bool reviewRequired;
  final String reviewReason;

  WorkCostLine requiringReview(String reason) => WorkCostLine(
    id:id,stage:stage,category:category,label:label,unit:unit,
    unitPrice:unitPrice,laborCoefficient:laborCoefficient,laborWage:laborWage,
    manualQuantity:manualQuantity,source:source,catalogId:catalogId,
    catalogCode:catalogCode,catalogDate:catalogDate,note:note,
    reviewRequired:true,reviewReason:reason,
  );

  WorkCostLine withPricing({double? unitPrice, double? laborCoefficient,
    double? laborWage, double? manualQuantity, String? source, String? catalogId, String? catalogCode,
    String? catalogDate, String? note}) => WorkCostLine(
      id:id, stage:stage, category:category, label:label, unit:unit,
      unitPrice:unitPrice, laborCoefficient:laborCoefficient,
      laborWage:laborWage,
      manualQuantity:manualQuantity??this.manualQuantity,
      source:source??this.source,
      catalogId:catalogId??'', catalogCode:catalogCode??'',
      catalogDate:catalogDate??'', note:note??this.note,
      reviewRequired:reviewRequired,reviewReason:reviewReason);
  Map<String,dynamic> toJson() => {
    'id':id, 'stage':stage, 'category':category,'label':label,'unit':unit,
    'unitPrice':unitPrice,'laborCoefficient':laborCoefficient,
    'laborWage':laborWage,
    if(manualQuantity!=null)'manualQuantity':manualQuantity,
    'source':source,'catalogId':catalogId,
    'catalogCode':catalogCode,'catalogDate':catalogDate,'note':note,
    if(reviewRequired)'reviewRequired':true,if(reviewReason.isNotEmpty)'reviewReason':reviewReason,
  };
  factory WorkCostLine.fromJson(Map<String,dynamic> v) => WorkCostLine(
    id:v['id'] as String? ?? '', stage:v['stage'] as String? ?? '',
    category:v['category'] as String? ?? '',
    label:v['label'] as String? ?? '', unit:v['unit'] as String? ?? '',
    unitPrice:(v['unitPrice'] as num?)?.toDouble(),
    laborCoefficient:(v['laborCoefficient'] as num?)?.toDouble(),
    laborWage:(v['laborWage'] as num?)?.toDouble(),
    manualQuantity:(v['manualQuantity'] as num?)?.toDouble(),
    source:v['source'] as String? ?? '',
    catalogId:v['catalogId'] as String? ?? '',
    catalogCode:v['catalogCode'] as String? ?? '',
    catalogDate:v['catalogDate'] as String? ?? '',
    note:v['note'] as String? ?? '',
    reviewRequired:v['reviewRequired'] as bool? ?? false,
    reviewReason:v['reviewReason'] as String? ?? '',
  );
}

class ElectricalWorkRecord {
  const ElectricalWorkRecord({required this.id,required this.kindId,
    required this.name,required this.specification,required this.action,
    required this.physicalQuantity,required this.lines,
    this.allowancePercent,this.removalQuantity,this.terminationCount,
    this.location='',this.memo='',this.surveyNo='',
    this.basisHistory=const [],this.revisionSavedAt='',this.quantityUnconfirmed=false});
  final String id;
  final String kindId;
  final String name;
  final String specification;
  final String action;
  /// Measured physical installation length/count, NOT allowance-included.
  final double physicalQuantity;
  /// A missing legacy quantity is not a measured zero. Preserve it as null
  /// on disk until the user explicitly enters a measured quantity.
  final bool quantityUnconfirmed;
  /// Cable-only material surcharge. Null means a basis has not been chosen.
  final double? allowancePercent;
  /// Measured demolition length/count, may differ from new installation.
  final double? removalQuantity;
  /// Number of terminals/joints, never derived from cable length.
  final double? terminationCount;
  final String location;
  final String memo;
  // Optional display number; the stable record ID remains the link identity.
  final String surveyNo;
  final List<WorkCostLine> lines;
  /// Flat, local snapshots of prior pricing bases; never included in estimates.
  final List<ElectricalWorkRecord> basisHistory;
  final String revisionSavedAt;

  ElectricalWorkRecord snapshot() => ElectricalWorkRecord(
    id:id,kindId:kindId,name:name,specification:specification,action:action,
    physicalQuantity:physicalQuantity,lines:List.of(lines),
    allowancePercent:allowancePercent,removalQuantity:removalQuantity,
    terminationCount:terminationCount,location:location,memo:memo,surveyNo:surveyNo,
    revisionSavedAt:DateTime.now().toUtc().toIso8601String(),
    quantityUnconfirmed:quantityUnconfirmed,
  );

  /// Restoring a basis keeps current identity and field metadata, and snapshots
  /// the current basis first so the operation is reversible.
  ElectricalWorkRecord restoreBasis(ElectricalWorkRecord previous) =>
    ElectricalWorkRecord(id:id,kindId:previous.kindId,name:name,
      specification:previous.specification,action:previous.action,
      physicalQuantity:previous.physicalQuantity,lines:List.of(previous.lines),
      allowancePercent:previous.allowancePercent,removalQuantity:previous.removalQuantity,
      terminationCount:previous.terminationCount,location:location,memo:memo,surveyNo:surveyNo,
      quantityUnconfirmed:previous.quantityUnconfirmed,
      basisHistory:[...basisHistory,snapshot()]);

  ElectricalWorkRecord withLines(List<WorkCostLine> newLines,{bool saveSnapshot=false}) => ElectricalWorkRecord(
    id:id,kindId:kindId,name:name,specification:specification,
    action:action,physicalQuantity:physicalQuantity,lines:newLines,
    allowancePercent:allowancePercent,removalQuantity:removalQuantity,
    terminationCount:terminationCount,location:location,memo:memo,surveyNo:surveyNo,
    basisHistory:saveSnapshot?[...basisHistory,snapshot()]:basisHistory,revisionSavedAt:revisionSavedAt,quantityUnconfirmed:quantityUnconfirmed);
  Map<String,dynamic> toJson({bool includeHistory=true}) => {
    'id':id,'kindId':kindId,'name':name,'specification':specification,
    'action':action,'physicalQuantity':quantityUnconfirmed?null:physicalQuantity,
    'allowancePercent':allowancePercent,'removalQuantity':removalQuantity,
    'terminationCount':terminationCount,'location':location,'memo':memo,
    if(surveyNo.isNotEmpty)'surveyNo':surveyNo,
    if(revisionSavedAt.isNotEmpty)'revisionSavedAt':revisionSavedAt,
    if(includeHistory && basisHistory.isNotEmpty)
      'basisHistory':basisHistory.map((w)=>w.toJson(includeHistory:false)).toList(),
    'lines':lines.map((l)=>l.toJson()).toList(),
  };
  factory ElectricalWorkRecord.fromJson(Map<String,dynamic> x, {bool readHistory=true}) => ElectricalWorkRecord(
    id:x['id'] as String? ?? '',kindId:x['kindId'] as String? ?? '',
    name:x['name'] as String? ?? '',specification:x['specification'] as String? ?? '',
    action:x['action'] as String? ?? '',
    physicalQuantity:(x['physicalQuantity'] as num?)?.toDouble()??0,
    quantityUnconfirmed:x['physicalQuantity']==null,
    allowancePercent:(x['allowancePercent'] as num?)?.toDouble(),
    removalQuantity:(x['removalQuantity'] as num?)?.toDouble(),
    terminationCount:(x['terminationCount'] as num?)?.toDouble(),
    location:x['location'] as String? ?? '',memo:x['memo'] as String? ?? '',
    surveyNo:x['surveyNo'] as String? ?? '',
    revisionSavedAt:x['revisionSavedAt'] as String? ?? '',
    basisHistory:readHistory ? (x['basisHistory'] as List<dynamic>? ?? const []).map((v)=>
      ElectricalWorkRecord.fromJson(Map<String,dynamic>.from(v as Map),readHistory:false)).toList() : const [],
    lines:(x['lines'] as List<dynamic>? ?? const []).map((l)=>
      WorkCostLine.fromJson(Map<String,dynamic>.from(l as Map))).toList(),
  );
}

class ElectricalWorkCollection {
  const ElectricalWorkCollection({required this.projectId,required this.works});
  static const schemaVersion=2;
  final String projectId;
  final List<ElectricalWorkRecord> works;
  String encode()=>jsonEncode({
    'schemaVersion':schemaVersion,'projectId':projectId,
    'works':works.map((w)=>w.toJson()).toList(),
  });
  factory ElectricalWorkCollection.decode(String s,String expectedProject) {
    final data=jsonDecode(s);
    if(data is! Map<String,dynamic> || (data['schemaVersion'] != 1 && data['schemaVersion'] != schemaVersion) ||
      data['projectId'] != expectedProject || data['works'] is! List) {
      throw const FormatException('전기 설치 공종 자료가 일치하지 않아 원본을 보호합니다.');
    }
    return ElectricalWorkCollection(projectId:expectedProject,
      works:(data['works'] as List).map((x)=>ElectricalWorkRecord.fromJson(
        Map<String,dynamic>.from(x as Map))).toList());
  }
}
