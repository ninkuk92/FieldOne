import 'dart:io';
import 'dart:typed_data';
import 'package:excel/excel.dart' as xls;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../electrical/panel_excel_exporter.dart';
import 'building_models.dart';
import 'building_catalog.dart';
import 'building_rules.dart';
import 'building_cost.dart';

/// Standalone building review workbook. No certified 2026 coefficients,
/// material prices, indirect costs, VAT, or waste treatment rates are assumed.
class BuildingExcelExporter {
  static const sheets=<String>[
    '표지','사업개요','총괄표','순공사비','일위대가',
    '일위대가산출근거','단가대비','물량산출표','운임','견적서',
  ];
  static final _headerStyle=xls.CellStyle(bold:true,
    fontColorHex:xls.ExcelColor.white,
    backgroundColorHex:xls.ExcelColor.fromHexString('#304F70'));
  static final _numberStyle=xls.CellStyle(numberFormat:
    const xls.CustomNumericNumFormat(formatCode:'#,##0.##'));
  static void _cell(xls.Sheet sh,int row,int col,Object? value,{bool header=false}){
    final target=sh.cell(xls.CellIndex.indexByColumnRow(
      rowIndex:row,columnIndex:col));
    if(value is String){target.value=xls.TextCellValue(value);}
    else if(value is int){target.value=xls.IntCellValue(value);}
    else if(value is double&&value.isFinite){target.value=xls.DoubleCellValue(value);}
    if(header){target.cellStyle=_headerStyle;}
    else if(value is num){target.cellStyle=_numberStyle;}
  }
  static void _formula(xls.Sheet sh,int row,int col,String text){
    sh.cell(xls.CellIndex.indexByColumnRow(rowIndex:row,columnIndex:col))
      ..value=xls.FormulaCellValue(text)
      ..cellStyle=_numberStyle;
  }
  static void _head(xls.Sheet sh,String label,List<String> columns){
    _cell(sh,0,0,label);
    _cell(sh,1,0,'검토용: 미확정 금액은 공란 · 잠정 부분합계는 확정 공사비가 아닙니다.');
    for(var i=0;i<columns.length;i++){
      _cell(sh,2,i,columns[i],header:true);
      sh.setColumnWidth(i,i==0?26:(i>=9?35:22));
    }
  }

  static Uint8List build({required String projectId,
    required String projectTitle,required List<BuildingSurveyItem> surveys}){
    final ids=<String>{};
    final all=<({BuildingSurveyItem item, BuildingEstimateRow line})>[];
    final warnings=<String>[];
    for(final item in surveys){
      if(!ids.add(item.id)||item.id.isEmpty)throw StateError('건축 조사 ID 중복 또는 누락');
      final estimate=calculateBuildingEstimate(item);
      for(final line in estimate.rows){all.add((item:item,line:line));}
      warnings.addAll(estimate.issues.map((e)=>'${item.facility} / ${item.position}: $e'));
    }
    final unresolved=all.where((e)=>!e.line.priced).length+warnings.length;
    final subtotal=all.fold<double>(0,(sum,e)=>sum+(e.line.priced?e.line.amount??0:0));
    final book=xls.Excel.createExcel();
    book.rename('Sheet1',sheets.first);
    for(final name in sheets.skip(1)){book[name];}
    final cover=book['표지'];
    cover.setColumnWidth(0,29);cover.setColumnWidth(1,80);
    _cell(cover,1,0,'건축 분야 보수공사 내역서 — 검토본');
    _cell(cover,3,0,'사업명');_cell(cover,3,1,projectTitle);
    _cell(cover,4,0,'프로젝트 ID');_cell(cover,4,1,projectId);
    _cell(cover,5,0,'건축 조사건수');_cell(cover,5,1,surveys.length);
    _cell(cover,6,0,'검토 미완료 건수');_cell(cover,6,1,unresolved);
    _cell(cover,7,0,'확정 총공사비');_cell(cover,7,1,'미산출');
    _cell(cover,9,0,'적용 기준');
    _cell(cover,9,1,'사용자 입력 단가·출처 기준 잠정 합계만 산출. 표준품셈 확인, 자재할증, 폐기물, 가설비, 제경비 및 부가세 별도 검토.');
    _cell(cover,11,0,'검토 경고');
    for(var i=0;i<warnings.length;i++){
      _cell(cover,12+i,1,warnings[i]);
    }

    final overview=book['사업개요'];
    _head(overview,'건축 조사 시설 현황',
      ['조사ID','시설','손상 위치','공종','공법','규격·재질','부분/전체','작업구분','검토사항']);
    for(var i=0;i<surveys.length;i++){
      final item=surveys[i], kind=findBuildingKind(item.kindId);
      final estimate=calculateBuildingEstimate(item);
      final values=<Object?>[item.id,item.facility,item.position,kind?.name??item.kindId,
        item.method,item.specification,buildingScopes[item.scope]??item.scope,
        buildingOperations[item.operation]??item.operation,estimate.unresolved];
      for(var j=0;j<values.length;j++)_cell(overview,i+3,j,values[j]);
    }
    final detail=book['순공사비'];
    _head(detail,'순공사비 · 건축 직접공사비 잠정계산',
      ['조사ID','시설','위치','비용구분','항목','규격','단위','수량','단가(원)',
       '금액(원)','산출상태','출처/근거','단계']);
    for(var i=0;i<all.length;i++){
      final it=all[i].item, r=all[i].line, dst=i+3;
      final values=<Object?>[it.id,it.facility,it.position,r.category,r.label,
        it.specification,r.unit,r.quantity,r.priced?r.unitRate:null,null,
        r.status,r.input?.source??'',r.stage];
      for(var j=0;j<values.length;j++)_cell(detail,dst,j,values[j]);
      if(r.priced)_formula(detail,dst,9,'H${dst+1}*I${dst+1}');
    }
    final summary=book['총괄표'];
    _head(summary,'총괄표 · 잠정 입력금액 부분합계',
      ['구분','금액(원)','주의사항']);
    for(var i=0;i<3;i++){
      final cat=['material','labor','expense'][i];
      _cell(summary,i+3,0,['재료비','노무비(시공·철거)','경비(별도 실측)'][i]);
      _formula(summary,i+3,1,all.isEmpty?'0':
        "SUMIF('순공사비'!D4:D${all.length+3},\"$cat\",'순공사비'!J4:J${all.length+3})");
    }
    _cell(summary,6,0,'잠정 직접공사비');_formula(summary,6,1,'SUM(B4:B6)');
    _cell(summary,7,0,'검토 미완료');_cell(summary,7,1,unresolved);
    _cell(summary,8,0,'엔진 검산(잠정)');_cell(summary,8,1,subtotal);
    _cell(summary,9,0,'확정 공사비');_cell(summary,9,2,'미산출: 제경비·VAT 및 미매칭 품셈/자재 검토 필요');
    final unit=book['일위대가'];
    _head(unit,'일위대가 · 인력 및 시공품 확인',
      ['시설','작업명','단위','수량','노무계수(인/단위)','노임(원/인)','직접 일위대가','적용단가','상태']);
    final basis=book['일위대가산출근거'];
    _head(basis,'일위대가 산출 근거',
      ['조사ID','단계','공종','규격/공법','단위','계수','노임','직접단가','출처','기준일','검토사항']);
    var offset=3;
    for(final e in all.where((e)=>e.line.category=='labor')){
      final i=e.item,r=e.line,pr=r.input;
      final values=<Object?>[i.facility,r.label,r.unit,r.quantity,
        pr?.laborCoefficient,pr?.laborWage,pr?.unitPrice,r.priced?r.unitRate:null,r.status];
      for(var j=0;j<values.length;j++)_cell(unit,offset,j,values[j]);
      final origin=<Object?>[i.id,r.stage,r.label,'${i.specification} / ${i.method}',r.unit,
        pr?.laborCoefficient,pr?.laborWage,pr?.unitPrice,pr?.source??'',
        pr?.sourceDate??'',r.reason];
      for(var j=0;j<origin.length;j++)_cell(basis,offset,j,origin[j]);
      offset++;
    }
    final price=book['단가대비'];
    _head(price,'단가대비 · 재료비 출처',
      ['조사ID','시설','자재명','규격','단위','단가(원)','단가코드','기준일','출처','상태']);
    offset=3;
    for(final e in all.where((e)=>e.line.category=='material')){
      final i=e.item,r=e.line,pr=r.input;
      final values=<Object?>[i.id,i.facility,r.label,i.specification,r.unit,
        r.priced?r.unitRate:null,pr?.sourceCode??'',pr?.sourceDate??'',
        pr?.source??'',r.status];
      for(var j=0;j<values.length;j++)_cell(price,offset,j,values[j]);
      offset++;
    }
    final quantity=book['물량산출표'];
    _head(quantity,'물량산출표 · 실측 근거',
      ['조사ID','시설/위치','공종','작업단계','단위','총수량','길이(m)','폭·높이(m)',
        '공제(㎡/개소)','반복 개소','직접실측 총합','철거 별도실측','산출근거','상태',
        '자재명','자재 소비계수(자재단위/시공단위)','자재할증(%)','자재 실소요량',
        '자재단위','자재단가(원/자재단위)']);
    offset=3;
    for(final e in all){
      final i=e.item,r=e.line;
      final fields=<Object?>[i.id,'${i.facility} / ${i.position}',r.label,
        r.stage,r.unit,r.quantity,i.lengthM,i.widthM,i.deductionM2,
        i.count,i.directQuantity,i.removalQuantity,i.measureNote,r.reason,
        r.input?.resourceName??'',r.input?.resourceConsumption,
        r.input?.resourceAllowancePercent,r.resourceQuantity,
        r.resourceUnit??'',r.input?.resourceUnitPrice];
      for(var j=0;j<fields.length;j++)_cell(quantity,offset,j,fields[j]);
      offset++;
    }
    final freight=book['운임'];
    _head(freight,'운임 · 가설 · 폐기물 별도 계상',
      ['조사ID','시설','항목','단위','직접입력수량','단가(원)','금액(원)','출처','상태']);
    offset=3;
    for(final e in all.where((e)=>e.line.category=='expense')){
      final i=e.item,r=e.line;
      final fields=<Object?>[i.id,i.facility,r.label,r.unit,r.quantity,
        r.priced?r.unitRate:null,null,r.input?.source??'',r.status];
      for(var j=0;j<fields.length;j++)_cell(freight,offset,j,fields[j]);
      if(r.priced)_formula(freight,offset,6,'E${offset+1}*F${offset+1}');
      offset++;
    }
    final quote=book['견적서'];
    _head(quote,'견적서 대조 · 별도 첨부 근거',
      ['조사ID','시설','작업명','규격','단위','수량','단가','견적서/출처','상태']);
    offset=3;
    for(final e in all.where((e)=>(e.line.input?.source??'').contains('견적'))){
      final i=e.item,r=e.line;
      final fields=<Object?>[i.id,i.facility,r.label,i.specification,r.unit,
        r.quantity,r.priced?r.unitRate:null,r.input?.source??'',r.status];
      for(var j=0;j<fields.length;j++)_cell(quote,offset,j,fields[j]);
      offset++;
    }
    book.setDefaultSheet('표지');
    final result=book.save();
    if(result==null||result.isEmpty)throw StateError('건축 Excel 생성 실패');
    final bytes=Uint8List.fromList(result);
    final parsed=xls.Excel.decodeBytes(bytes);
    for(final sheet in sheets){
      if(!parsed.tables.containsKey(sheet))throw StateError('Excel 시트 누락: $sheet');
    }
    return bytes;
  }
  static Future<PanelExcelOutput> createLocal({required String projectId,
    required String projectTitle,required List<BuildingSurveyItem> surveys})async{
    final bytes=build(projectId:projectId,projectTitle:projectTitle,surveys:surveys);
    final dir=Directory(p.join((await getApplicationDocumentsDirectory()).path,
      'generated_building_xlsx'));
    await dir.create(recursive:true);
    final safe=projectTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'),'_');
    final filename='${safe.isEmpty?'현장조사':safe}_건축보수_검토내역서_${DateTime.now().millisecondsSinceEpoch}.xlsx';
    final file=File(p.join(dir.path,filename));
    await file.writeAsBytes(bytes,flush:true);
    if(!await file.exists()||await file.length()!=bytes.length)throw StateError('건축 Excel 파일 쓰기 실패');
    return PanelExcelOutput(file.path,filename,bytes);
  }
  static Future<bool> saveCopy(PanelExcelOutput output)=>PanelExcelExporter.saveCopy(output);
}
