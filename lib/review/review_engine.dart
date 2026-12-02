import '../building/building_models.dart';
import '../building/building_cost.dart';
import '../electrical/panel_models.dart';
import '../electrical/panel_rules.dart';
import '../electrical/work_models.dart';
import '../electrical/work_rules.dart';
import '../electrical/electrical_models.dart';
import '../electrical/electrical_rules.dart';

/// BUILD112-116: cross-trade audit. Totals are always *partial estimates*,
/// not certified / approved construction prices.
class ReviewFinding {
  const ReviewFinding(this.trade,this.recordId,this.title,this.message,
    {this.severity='검토'});
  final String trade,recordId,title,message,severity;
}
class TradeReview {
  const TradeReview(this.trade,this.records,this.unresolved,this.partialSubtotal);
  final String trade;
  final int records,unresolved;
  final double partialSubtotal;
}
class ReviewSnapshot {
  const ReviewSnapshot(this.sections,this.findings);
  final List<TradeReview> sections;
  final List<ReviewFinding> findings;
  int get unresolved=>findings.length;
  double get partialSubtotal=>sections.fold<double>(0,(sum,x)=>sum+x.partialSubtotal);
  bool get hasUnresolved=>unresolved>0;
  int get surveyed=>sections.fold<int>(0,(sum,x)=>sum+x.records);
}

ReviewSnapshot buildReviewSnapshot({
  required List<BuildingSurveyItem> buildings,
  required List<ElectricalPanelRecord> panels,
  required List<ElectricalWorkRecord> works,
  required List<ElectricalDraftItem> electricalDrafts,
}) {
  final findings=<ReviewFinding>[];
  final sections=<TradeReview>[];
  final duplicate=<String>{};
  final buildingKeys=<String>{};
  var before=0;
  var subtotal=0.0;
  for(final item in buildings){
    final key='${item.facility.trim()}|${item.position.trim()}|${item.kindId}';
    if(!buildingKeys.add(key)){
      findings.add(ReviewFinding('건축',item.id,item.facility,'동일 위치·공종 중복 조사 가능성'));
    }
    if(!duplicate.add('B:${item.id}')){
      findings.add(ReviewFinding('건축',item.id,item.facility,'중복 조사 ID'));
    }
    final result=calculateBuildingEstimate(item);
    subtotal+=result.pricedSubtotal;
    for(final issue in result.issues){
      findings.add(ReviewFinding('건축',item.id,item.facility,issue));
    }
    for(final row in result.rows.where((r)=>!r.priced)){
      findings.add(ReviewFinding('건축',item.id,item.facility,
        '${row.label}: ${row.reason}'));
    }
  }
  sections.add(TradeReview('건축 보수',buildings.length,findings.length-before,subtotal));
  before=findings.length;subtotal=0;
  for(final panel in panels){
    if(!duplicate.add('P:${panel.id}')){
      findings.add(ReviewFinding('전기 배전반',panel.id,panel.name,'중복 반 ID'));
    }
    final result=calculatePanelEstimate(panel);
    subtotal+=result.verifiedSubtotal;
    for(final note in result.reviewNotes){
      findings.add(ReviewFinding('전기 배전반',panel.id,panel.name,note));
    }
    for(final row in result.rows.where((r)=>r.line.included&&r.status!='산출 가능')){
      findings.add(ReviewFinding('전기 배전반',panel.id,panel.name,
        '${row.line.label}: ${row.note}'));
    }
  }
  sections.add(TradeReview('전기 배전반',panels.length,findings.length-before,subtotal));
  before=findings.length;subtotal=0;
  for(final work in works){
    if(!duplicate.add('W:${work.id}')){
      findings.add(ReviewFinding('전기 설치',work.id,work.name,'중복 설치공종 ID'));
    }
    final result=calculateWorkEstimate(work);
    subtotal+=result.pricedSubtotal;
    for(final note in result.issues){
      findings.add(ReviewFinding('전기 설치',work.id,work.name,note));
    }
    for(final row in result.rows.where((r)=>r.status!='산출 가능')){
      findings.add(ReviewFinding('전기 설치',work.id,work.name,
        '${row.line.label}: ${row.reason}'));
    }
  }
  sections.add(TradeReview('전기 설치',works.length,findings.length-before,subtotal));
  before=findings.length;
  for(final item in electricalDrafts){
    if(!duplicate.add('D:${item.id}')){
      findings.add(ReviewFinding('전기 기초조사',item.id,item.catalogId,'중복 조사 ID'));
    }
    try{
      final quantity=calculateElectricalQuantity(item);
      findings.add(ReviewFinding('전기 기초조사',item.id,item.catalogId,
        '기초 실측 단계(금액 합산 제외): ${quantity.reason}'));
    }catch(e){
      findings.add(ReviewFinding('전기 기초조사',item.id,item.catalogId,
        '실측 공종/수량 확인 필요: $e'));
    }
    // Preliminary measurements are never silently added to installed works,
    // and these measurements do not have verified cost lines.
  }
  sections.add(TradeReview('전기 기초조사',electricalDrafts.length,
    findings.length-before,0));
  return ReviewSnapshot(sections,findings);
}

/// BUILD118: UTF-8 CSV suitable for opening the review list on a PC.
/// Values beginning with formula introducers are escaped against CSV injection.
String exportReviewCsv(ReviewSnapshot data){
  String safe(String s){
    var value=s.replaceAll('\r',' ').replaceAll('\n',' ');
    if(RegExp(r'^\s*[=+@-]').hasMatch(value))value="'$value";
    return '"' + value.replaceAll('"','""') + '"';
  }
  final rows=<List<String>>[
    ['분야','시설/설비ID','시설/설비명','검토내용','구분'],
    for(final x in data.findings)
      [x.trade,x.recordId,x.title,x.message,x.severity],
  ];
  return '\uFEFF' + rows.map((x)=>x.map(safe).join(',')).join('\r\n') + '\r\n';
}
