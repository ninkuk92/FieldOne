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
    this.catalogDate = '', this.note = ''});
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

  WorkCostLine withPricing({double? unitPrice, double? laborCoefficient,
    double? laborWage, double? manualQuantity, String? source, String? catalogId, String? catalogCode,
    String? catalogDate, String? note}) => WorkCostLine(
      id:id, stage:stage, category:category, label:label, unit:unit,
      unitPrice:unitPrice, laborCoefficient:laborCoefficient,
      laborWage:laborWage,
      manualQuantity:manualQuantity??this.manualQuantity,
      source:source??this.source,
      catalogId:catalogId??'', catalogCode:catalogCode??'',
      catalogDate:catalogDate??'', note:note??this.note);
  Map<String,dynamic> toJson() => {
    'id':id, 'stage':stage, 'category':category,'label':label,'unit':unit,
    'unitPrice':unitPrice,'laborCoefficient':laborCoefficient,
    'laborWage':laborWage,
    if(manualQuantity!=null)'manualQuantity':manualQuantity,
    'source':source,'catalogId':catalogId,
    'catalogCode':catalogCode,'catalogDate':catalogDate,'note':note,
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
  );
}

class ElectricalWorkRecord {
  const ElectricalWorkRecord({required this.id,required this.kindId,
    required this.name,required this.specification,required this.action,
    required this.physicalQuantity,required this.lines,
    this.allowancePercent,this.removalQuantity,this.terminationCount,
    this.location='',this.memo=''});
  final String id;
  final String kindId;
  final String name;
  final String specification;
  final String action;
  /// Measured physical installation length/count, NOT allowance-included.
  final double physicalQuantity;
  /// Cable-only material surcharge. Null means a basis has not been chosen.
  final double? allowancePercent;
  /// Measured demolition length/count, may differ from new installation.
  final double? removalQuantity;
  /// Number of terminals/joints, never derived from cable length.
  final double? terminationCount;
  final String location;
  final String memo;
  final List<WorkCostLine> lines;
  ElectricalWorkRecord withLines(List<WorkCostLine> newLines) => ElectricalWorkRecord(
    id:id,kindId:kindId,name:name,specification:specification,
    action:action,physicalQuantity:physicalQuantity,lines:newLines,
    allowancePercent:allowancePercent,removalQuantity:removalQuantity,
    terminationCount:terminationCount,location:location,memo:memo);
  Map<String,dynamic> toJson() => {
    'id':id,'kindId':kindId,'name':name,'specification':specification,
    'action':action,'physicalQuantity':physicalQuantity,
    'allowancePercent':allowancePercent,'removalQuantity':removalQuantity,
    'terminationCount':terminationCount,'location':location,'memo':memo,
    'lines':lines.map((l)=>l.toJson()).toList(),
  };
  factory ElectricalWorkRecord.fromJson(Map<String,dynamic> x) => ElectricalWorkRecord(
    id:x['id'] as String? ?? '',kindId:x['kindId'] as String? ?? '',
    name:x['name'] as String? ?? '',specification:x['specification'] as String? ?? '',
    action:x['action'] as String? ?? '',
    physicalQuantity:(x['physicalQuantity'] as num?)?.toDouble()??double.nan,
    allowancePercent:(x['allowancePercent'] as num?)?.toDouble(),
    removalQuantity:(x['removalQuantity'] as num?)?.toDouble(),
    terminationCount:(x['terminationCount'] as num?)?.toDouble(),
    location:x['location'] as String? ?? '',memo:x['memo'] as String? ?? '',
    lines:(x['lines'] as List<dynamic>? ?? const []).map((l)=>
      WorkCostLine.fromJson(Map<String,dynamic>.from(l as Map))).toList(),
  );
}

class ElectricalWorkCollection {
  const ElectricalWorkCollection({required this.projectId,required this.works});
  static const schemaVersion=1;
  final String projectId;
  final List<ElectricalWorkRecord> works;
  String encode()=>jsonEncode({
    'schemaVersion':schemaVersion,'projectId':projectId,
    'works':works.map((w)=>w.toJson()).toList(),
  });
  factory ElectricalWorkCollection.decode(String s,String expectedProject) {
    final data=jsonDecode(s);
    if(data is! Map<String,dynamic> || data['schemaVersion'] != schemaVersion ||
      data['projectId'] != expectedProject || data['works'] is! List) {
      throw const FormatException('전기 설치 공종 자료가 일치하지 않아 원본을 보호합니다.');
    }
    return ElectricalWorkCollection(projectId:expectedProject,
      works:(data['works'] as List).map((x)=>ElectricalWorkRecord.fromJson(
        Map<String,dynamic>.from(x as Map))).toList());
  }
}
