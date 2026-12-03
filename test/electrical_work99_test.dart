import 'package:excel/excel.dart' as excel;
import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/electrical/work_models.dart';
import 'package:field_report_mvp/electrical/work_rules.dart';
import 'package:field_report_mvp/electrical/work_pricing.dart';
import 'package:field_report_mvp/electrical/electrical_integrated_excel.dart';
import 'package:field_report_mvp/electrical/panel_models.dart';
import 'package:field_report_mvp/price_catalog.dart';

ElectricalWorkRecord cable({double? allowance=15,double? removal=90,
  double? terminal=2,String action='replace'})=>ElectricalWorkRecord(
    id:'cable1',kindId:'power_cable',name:'배수장 주전원 케이블',
    specification:'CV 4C×16㎟',action:action,physicalQuantity:100,
    allowancePercent:allowance,removalQuantity:removal,
    terminationCount:terminal,lines:defaultWorkLines('power_cable',action));
WorkCostLine cost(WorkCostLine old,double unitPrice)=>old.withPricing(
  unitPrice:unitPrice,source:'승인된 일위대가 / 시험용',note:'시험용 입력값');
void main(){
  test('케이블 자재는 115m, 설치 노무는 100m, 철거는 실측 90m, 단말은 2개소',(){
    final work=cable();
    final result=calculateWorkEstimate(work);
    expect(result.rows.firstWhere((x)=>x.line.id=='material').quantity,115);
    expect(result.rows.firstWhere((x)=>x.line.id=='install').quantity,100);
    expect(result.rows.firstWhere((x)=>x.line.id=='removal').quantity,90);
    expect(result.rows.firstWhere((x)=>x.line.id=='termination').quantity,2);
  });
  test('할증률 미지정 자재금액 미확정·노무량 변동 없음',(){
    final result=calculateWorkEstimate(cable(allowance:null));
    expect(result.rows.firstWhere((x)=>x.line.id=='material').quantity,isNull);
    expect(result.rows.firstWhere((x)=>x.line.id=='install').quantity,100);
    expect(result.complete,isFalse);
  });
  test('단말 개소 0은 시공하지 않음으로 간주, 추정 생성하지 않음',(){
    final result=calculateWorkEstimate(cable(terminal:0));
    expect(result.rows.where((x)=>x.line.id=='termination'),isEmpty);
  });
  test('철거만 선택하면 자재·설치비를 자동 생성하지 않음',(){
    final work=cable(action:'remove');
    expect(work.lines.length,1);
    expect(work.lines.single.stage,'removal');
  });
  test('일위대가와 품셈계수×노임 중복 입력 시 금액 미확정',(){
    final work=cable();
    final lines=[for(final l in work.lines)if(l.id=='install')
      l.withPricing(unitPrice:1000,laborCoefficient:0.2,laborWage:200000,
        source:'임의 중복') else l];
    final result=calculateWorkEstimate(work.withLines(lines));
    final row=result.rows.firstWhere((x)=>x.line.id=='install');
    expect(row.amount,isNull);
    expect(row.reason,contains('중복'));
  });
  test('근거 없는 행은 0원 합산 금지, 근거 있는 행만 잠정 집계',(){
    final work=cable();
    final lines=[for(final l in work.lines)if(l.id=='material')cost(l,2000) else l];
    final result=calculateWorkEstimate(work.withLines(lines));
    expect(result.pricedSubtotal,230000);
    expect(result.complete,isFalse);
  });
  test('프로젝트 독립 저장·버전 검증 및 재복원',(){
    final data=ElectricalWorkCollection(projectId:'A',works:[cable()]).encode();
    final restored=ElectricalWorkCollection.decode(data,'A');
    expect(restored.works.single.terminationCount,2);
    expect(()=>ElectricalWorkCollection.decode(data,'B'),throwsFormatException);
  });
  test('표준 자재단가 후보는 규격·단위·자료 출처가 정확히 같아야 함',(){
    PriceCatalogEntry entry({String spec='CV 4C×16㎟',String unit='m',
      String source='2026 설계단가'})=>PriceCatalogEntry.fromJson({
        'id':'A1','source':source,'domain':'전기','kind':'설계단가',
        'code':'TEST-CABLE','name':'전력케이블 CV','spec':spec,'unit':unit,
        'material':3000,'labor':0,'expense':0,'total':3000,
        'date':'2026-08-01','note':'시험용'});
    final work=cable(); final l=work.lines.first;
    final matched=workMaterialCandidates([entry(),entry(unit:'개'),
      entry(spec:'CV 4C×25㎟'),entry(source:'2026 표준시장단가')],
      work,l,query:'전력케이블');
    expect(matched.length,1);
    final priced=adoptWorkMaterialPrice(work,l,matched.single);
    expect(priced.catalogCode,'TEST-CABLE');
    expect(priced.catalogDate,'2026-08-01');
  });
  test('사용자 추가(2026 품셈·단가 추가) 품목 행 산출 및 미확정 처리',(){
    final base = ElectricalWorkRecord(
      id:'w_custom',kindId:'power_cable',name:'동력간선',
      specification:'FR-CV 3C 35SQ',action:'new',physicalQuantity:10,
      allowancePercent:10,terminationCount:0,
      lines:[
        ...defaultWorkLines('power_cable','new'),
        const WorkCostLine(
          id:'custom_1',stage:'custom',category:'material',
          label:'접지동봉 14×1000',unit:'본',manualQuantity:4,
          unitPrice:12500,source:'2026 설계단가 / E001',
        ),
        const WorkCostLine(
          id:'custom_2',stage:'custom',category:'labor',
          label:'접지극 매설',unit:'개소',manualQuantity:2,
        ),
      ],
    );
    final res = calculateWorkEstimate(base);
    final c1 = res.rows.firstWhere((r) => r.line.id == 'custom_1');
    final c2 = res.rows.firstWhere((r) => r.line.id == 'custom_2');
    expect(c1.status, '산출 가능');
    expect(c1.amount, 50000);
    expect(c2.status, '검토 필요');
    expect(c2.amount, isNull);
  });

  test('배전반과 케이블 통합 Excel 10개 시트 생성·미확정 금액 공란',(){
    final work=cable();
    final priced=work.withLines([for(final l in work.lines)
      if(l.id=='material')cost(l,3000) else l]);
    final panel=ElectricalPanelRecord(id:'p1',panelType:'lv',
      name:'저압반',action:'partial',lines:const []);
    final bytes=ElectricalIntegratedExcel.build(projectId:'p',projectTitle:'시험',
      panels:[panel],works:[priced]);
    final doc=excel.Excel.decodeBytes(bytes);
    expect(doc.tables.keys.toList(),ElectricalIntegratedExcel.sheets);
    final sh=doc['순공사비'];
    final pricedRow=sh.rows.indexWhere((r)=>r.length>15 && (r[15]?.value.toString()??'').contains('산출 가능'))+1;
    final unknownRow=sh.rows.indexWhere((r)=>r.length>15 && (r[15]?.value.toString()??'').contains('검토 필요'))+1;
    expect(pricedRow,greaterThan(0)); expect(unknownRow,greaterThan(0));
    expect(sh.cell(excel.CellIndex.indexByString('I$pricedRow')).value,isA<excel.FormulaCellValue>());
    expect(sh.cell(excel.CellIndex.indexByString('F$pricedRow')).value.toString(),contains('115'));
    expect(sh.cell(excel.CellIndex.indexByString('I$unknownRow')).value,isNull);
    final quantities=doc['물량산출표'];
    expect(quantities.cell(excel.CellIndex.indexByString('I5')).value.toString(),contains('100'));
    expect(doc['총괄표'].cell(excel.CellIndex.indexByString('E6')).value,isA<excel.FormulaCellValue>());
  });
}
