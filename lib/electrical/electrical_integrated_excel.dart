import 'dart:io';
import 'dart:typed_data';
import 'package:excel/excel.dart' as xls;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../krc_excel_standard.dart';
import 'panel_catalog.dart';
import 'panel_excel_exporter.dart';
import 'panel_models.dart';
import 'panel_rules.dart';
import 'work_models.dart';
import 'work_rules.dart';

class _UnifiedRow {
  const _UnifiedRow({required this.sourceId,required this.equipment,
    required this.field,required this.category,required this.label,
    required this.spec,required this.unit,required this.quantity,
    required this.status,required this.source,required this.note,
    required this.lineId, this.amount,this.priceCode='',this.priceDate='',
    this.coefficient,this.wage,this.physicalQuantity,this.materialAllowance});
  final String sourceId,equipment,field,category,label,spec,unit,status,source,note,lineId;
  final double? quantity,amount,coefficient,wage,physicalQuantity,materialAllowance;
  final String priceCode,priceDate;
  double? get rate => amount!=null && quantity!=null && quantity!>0 ? amount!/quantity! : null;
}

/// A separate electrical 10-sheet workbook. Mechanical estimates remain untouched.
/// Includes componentized panels and *only* structured BUILD99 work records;
/// BUILD96 notebook drafts are NEVER silently double-counted.
class ElectricalIntegratedExcel {
  static const sheets=PanelExcelExporter.sheets;
  static final _headingStyle=xls.CellStyle(bold:true,
    fontColorHex:xls.ExcelColor.white,
    backgroundColorHex:xls.ExcelColor.fromHexString('#294463'));
  static final _numStyle=xls.CellStyle(
    numberFormat:const xls.CustomNumericNumFormat(formatCode:'#,##0.##'));
  static void _put(xls.Sheet sh,int row,int col,Object? value,{bool header=false}) {
    final cell=sh.cell(xls.CellIndex.indexByColumnRow(rowIndex:row,columnIndex:col));
    if(value is String) cell.value=xls.TextCellValue(value);
    if(value is int) cell.value=xls.IntCellValue(value);
    if(value is double && value.isFinite) cell.value=xls.DoubleCellValue(value);
    if(header) cell.cellStyle=_headingStyle;
    if(value is num) cell.cellStyle=_numStyle;
  }
  static void _formula(xls.Sheet sh,int r,int c,String f) {
    sh.cell(xls.CellIndex.indexByColumnRow(rowIndex:r,columnIndex:c))
      ..value=xls.FormulaCellValue(f)
      ..cellStyle=_numStyle;
  }
  static void _header(xls.Sheet sh,List<String> titles) {
    for(var i=0;i<titles.length;i++) { _put(sh,2,i,titles[i],header:true);
      sh.setColumnWidth(i,i==0?27:(i>=10?36:21)); }
  }
  static void _label(xls.Sheet sh,String name){
    _put(sh,0,0,name);
    _put(sh,1,0,'검토용 · 부분합계는 확정 공사비가 아닙니다. 근거 없는 금액 셀은 공란입니다.');
  }

  static Uint8List build({required String projectId,required String projectTitle,
    required List<ElectricalPanelRecord> panels,
    required List<ElectricalWorkRecord> works,
    ExcelProjectMeta? meta}) {
    final all=<_UnifiedRow>[];
    final issues=<String>[];
    final ids=<String>{};
    for(final panel in panels) {
      if(!ids.add('panel:${panel.id}'))throw StateError('배전반 ID 중복: ${panel.id}');
      final result=calculatePanelEstimate(panel);
      issues.addAll(result.reviewNotes.map((s)=>'${panel.name}: $s'));
      for(final row in result.rows) {
        final l=row.line;
        all.add(_UnifiedRow(sourceId:'panel:${panel.id}',equipment:panel.name,
          field:'배전반',category:l.category,label:l.label,spec:l.specification,
          unit:l.unit,quantity:l.included?l.quantity:null,
          status:row.status,source:l.source,note:row.note,lineId:l.id,
          amount:row.status=='산출 가능'?row.amount:null,
          coefficient:l.laborCoefficient,wage:l.laborWage,
          priceCode:l.catalogCode,priceDate:l.catalogDate));
      }
    }
    for(final work in works) {
      if(!ids.add('work:${work.id}'))throw StateError('설치·포설공종 ID 중복: ${work.id}');
      final result=calculateWorkEstimate(work);
      issues.addAll(result.issues.map((s)=>'${work.name}: $s'));
      for(final row in result.rows) {
        final l=row.line;
        all.add(_UnifiedRow(sourceId:'work:${work.id}',equipment:work.name,
          field:workKinds[work.kindId]??'기타 전기',category:l.category,
          label:l.label,spec:work.specification,unit:l.unit,quantity:row.quantity,
          status:row.status,source:l.source,note:'${row.reason}${l.note.isEmpty?'':' / ${l.note}'}',
          lineId:l.id,amount:row.status=='산출 가능'?row.amount:null,
          coefficient:l.laborCoefficient,wage:l.laborWage,
          priceCode:l.catalogCode,priceDate:l.catalogDate,
          physicalQuantity:work.physicalQuantity,
          materialAllowance:l.stage=='material'?work.allowancePercent:null));
      }
    }
    if(panels.isNotEmpty && works.any((w)=>w.kindId=='inverter')) {
      issues.add('인버터가 배전반 내부 구성품과 독립 설비로 중복 계상되지 않았는지 확인');
    }
    final unmatched=all.where((x)=>x.status!='산출 가능' && x.status!='제외').length;
    final subtotal=all.fold<double>(0,(s,row)=>s+(row.amount??0));
    final unresolved=unmatched+issues.length;
    final book=xls.Excel.createExcel();
    book.rename('Sheet1',sheets.first);
    for(final name in sheets.skip(1)) {book[name];}
    final effectiveMeta=meta??ExcelProjectMeta(projectId:projectId,projectTitle:projectTitle);
    final cover=book['표지'];
    KrcExcelStandard.buildCover(cover,effectiveMeta,fallbackTitleSuffix:'전기공사');

    final overview=book['사업개요'];
    final overviewItems=<ExcelOverviewItem>[
      for(final panel in panels)
        ExcelOverviewItem(
          category:panelTypeLabels[panel.panelType]??'배전반',
          facilityName:panel.name,
          location:panel.location,
          specification:panel.voltage,
          quantity:1,
          repairContent:panel.action=='full'?'전체교체':'부분교체',
        ),
      for(final work in works)
        ExcelOverviewItem(
          category:workKinds[work.kindId]??work.kindId,
          facilityName:work.name,
          location:work.location,
          specification:work.specification,
          quantity:work.physicalQuantity,
          repairContent:workActions[work.action]??work.action,
          note:workUnits[work.kindId]??'식',
        ),
    ];
    KrcExcelStandard.buildOverview(
      overview,
      effectiveMeta,
      overviewItems,
      unitBasisLabel:'2026 전기 표준품셈 · 사용자 입력 근거',
      materialBasisLabel:'2026 설계단가 · 배전반/케이블 단가',
      laborBasisLabel:'2026 시중노임 · 전기공종 일위대가',
    );
    final detail=book['순공사비'];_label(detail,'순공사비 (재료비·노무비·경비 분리)');
    _header(detail,['설비 ID','설비명','분야','비용구분','자재·작업명','규격','단위','수량','단가(원)','금액(원)','산출상태','근거','행ID','재료비(원)','노무비(원)','경비(원)']);
    for(var i=0;i<all.length;i++) {
      final r=all[i];final dst=i+3;
      final catKr=r.category=='material'?'재료비':(r.category=='labor'?'노무비':'경비');
      final fields=<Object?>[r.sourceId,r.equipment,r.field,catKr,
        r.label,r.spec,r.unit,r.quantity,r.status=='산출 가능'?r.rate:null,
        null,r.status,r.source,r.lineId,null,null,null];
      for(var c=0;c<fields.length;c++){_put(detail,dst,c,fields[c]);}
      if(r.status=='산출 가능'){
        final er=dst+1;
        _formula(detail,dst,9,'H$er*I$er');
        _formula(detail,dst,13,'IF(D$er="재료비",J$er,0)');
        _formula(detail,dst,14,'IF(D$er="노무비",J$er,0)');
        _formula(detail,dst,15,'IF(D$er="경비",J$er,0)');
      }
    }
    final summary=book['총괄표'];
    KrcExcelStandard.buildSummary(
      summary,
      projectTitle:effectiveMeta.projectTitle,
      tradeColumnTitle:'전기공사',
      directCostSheetName:'순공사비',
      categoryColumn:'D',
      amountColumn:'J',
      firstDirectRow:4,
      lastDirectRow:all.length+3,
      materialKey:'재료비',
      laborKey:'노무비',
      expenseKey:'경비',
      hasDirectRows:all.isNotEmpty,
      footerWarning:unresolved>0
        ?'※ 전기 검토 미완료 $unresolved건 (잠정 직접비 검산 ${subtotal.toStringAsFixed(0)}원). 미확정 단가 보완 후 최종 확정하세요.'
        :'',
    );
    final unit=book['일위대가'];_label(unit,'일위대가');
    _header(unit,['설비명','작업명','규격','단위','시공수량','노무계수(인/단위)','노임(원/인)','직접일위대가','적용단가','검토상태']);
    final basis=book['일위대가산출근거'];_label(basis,'일위대가산출근거');
    _header(basis,['설비 ID','행 ID','작업명','단위','수량','노무계수','노임','직접일위대가','증빙·적용근거','상태','비고']);
    var ix=3;
    for(final row in all.where((r)=>r.category=='labor')) {
      final fields=<Object?>[row.equipment,row.label,row.spec,row.unit,row.quantity,
        row.coefficient,row.wage,row.coefficient==null?row.rate:null,
        row.status=='산출 가능'?row.rate:null,row.status];
      for(var j=0;j<fields.length;j++){_put(unit,ix,j,fields[j]);}
      final fieldsBasis=<Object?>[row.sourceId,row.lineId,row.label,row.unit,
        row.quantity,row.coefficient,row.wage,row.coefficient==null?row.rate:null,
        row.source,row.status,row.note];
      for(var j=0;j<fieldsBasis.length;j++){_put(basis,ix,j,fieldsBasis[j]);}
      ix++;
    }
    final match=book['단가대비'];_label(match,'단가대비');
    _header(match,['설비명','자재명','규격','단위','적용단가','자료 코드','기준일','출처','상태']);
    ix=3;
    for(final r in all.where((r)=>r.category=='material')) {
      final fields=<Object?>[r.equipment,r.label,r.spec,r.unit,
        r.status=='산출 가능'?r.rate:null,r.priceCode,r.priceDate,r.source,r.status];
      for(var j=0;j<fields.length;j++)_put(match,ix,j,fields[j]);
      ix++;
    }
    final qty=book['물량산출표'];_label(qty,'물량산출표');
    _header(qty,['설비 ID','설비명','산출행','공종','규격','단위','시공 실측','자재할증(%)','적용수량','산출근거','상태']);
    for(var i=0;i<all.length;i++) {
      final r=all[i];
      final fields=<Object?>[r.sourceId,r.equipment,r.label,r.category,r.spec,r.unit,
        r.physicalQuantity,r.materialAllowance,r.quantity,r.note,r.status];
      for(var j=0;j<fields.length;j++)_put(qty,i+3,j,fields[j]);
    }
    final freight=book['운임'];_label(freight,'운임·양중');
    _header(freight,['설비명','경비 항목','단위','수량','단가','금액','출처','검토상태']);
    ix=3;
    for(final r in all.where((r)=>r.category=='expense')) {
      final fields=<Object?>[r.equipment,r.label,r.unit,r.quantity,r.rate,
        r.status=='산출 가능'?r.amount:null,r.source,r.status];
      for(var j=0;j<fields.length;j++)_put(freight,ix,j,fields[j]);
      ix++;
    }
    final quote=book['견적서'];_label(quote,'견적서 참고내역');
    _header(quote,['설비명','품명','규격','단위','수량','단가','견적서/출처','상태']);
    ix=3;
    for(final r in all.where((r)=>r.source.contains('견적'))) {
      final fields=<Object?>[r.equipment,r.label,r.spec,r.unit,r.quantity,r.rate,
        r.source,r.status];
      for(var j=0;j<fields.length;j++)_put(quote,ix,j,fields[j]);
      ix++;
    }
    book.setDefaultSheet('표지');
    final bytes=book.save();
    if(bytes==null||bytes.isEmpty)throw StateError('통합 전기 Excel 생성 실패');
    final data=Uint8List.fromList(bytes);
    final reopened=xls.Excel.decodeBytes(data);
    for(final name in sheets){if(!reopened.tables.containsKey(name)){
      throw StateError('Excel 시트가 누락되었습니다: $name');
    }}
    return data;
  }

  static Future<PanelExcelOutput> createLocal({required String projectId,
    required String projectTitle,required List<ElectricalPanelRecord> panels,
    required List<ElectricalWorkRecord> works,ExcelProjectMeta? meta}) async {
    final bytes=build(projectId:projectId,projectTitle:projectTitle,panels:panels,works:works,meta:meta);
    final folder=Directory(p.join((await getApplicationDocumentsDirectory()).path,
      'generated_electrical_xlsx'));
    await folder.create(recursive:true);
    final safe=projectTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'),'_');
    final stamp=DateTime.now().millisecondsSinceEpoch;
    final filename='${safe.isEmpty?'현장조사':safe}_전기통합_검토내역서_$stamp.xlsx';
    final file=File(p.join(folder.path,filename));
    await file.writeAsBytes(bytes,flush:true);
    if(!await file.exists() || await file.length()!=bytes.length){
      throw StateError('전기 통합 Excel 저장 오류');
    }
    return PanelExcelOutput(file.path,filename,bytes);
  }
  static Future<bool> saveCopy(PanelExcelOutput output)=>PanelExcelExporter.saveCopy(output);
}
