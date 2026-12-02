import 'package:excel/excel.dart' as xls;
import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/building/building_models.dart';
import 'package:field_report_mvp/building/building_cost.dart';
import 'package:field_report_mvp/building/building_cost_input.dart';
import 'package:field_report_mvp/building/building_excel.dart';
import 'package:field_report_mvp/building/building_price_match.dart';
import 'package:field_report_mvp/price_catalog.dart';

BuildingSurveyItem example({String operation='replace',double? removed=30,
  List<BuildingCostInput> prices=const [],String spec='우레탄 옥상 방수'})=>
  BuildingSurveyItem(id:'B1',kindId:'waterproof_coat',facility:'○○양수장',
    position:'관리동 옥상',specification:spec,defect:'누수·백화',
    method:'우레탄 도막',scope:'partial',operation:operation,
    count:2,lengthM:5,widthM:4,deductionM2:2,
    removalQuantity:operation=='replace'?removed:null,prices:prices);

BuildingCostInput price(String stage,double value,{String unit='㎡',
  String source='2026 시험용 견적서 A1',String? spec,String method='우레탄 도막'})=>
  BuildingCostInput(stage:stage,label:stage,unit:unit,unitPrice:value,
    source:source,sourceCode:'T-101',sourceDate:'2026-10-01',
    boundSpec:spec??'우레탄 옥상 방수',boundMethod:method);

void main(){
  test('재료 36㎡, 설치 36㎡, 별도 철거 30㎡ × 입력단가만 잠정 합산',(){
    final survey=example(prices:[price('material',10000),price('installation',5000),
      price('removal',2000)]);
    final result=calculateBuildingEstimate(survey);
    expect(result.rows.map((e)=>e.quantity).toList(),[36,36,30]);
    expect(result.rows.every((e)=>e.priced),isTrue);
    expect(result.pricedSubtotal,600000);
  });
  test('근거가 없는 단가나 미입력 단가는 금액 공란',(){
    final result=calculateBuildingEstimate(example(prices:[
      price('material',10000,source:''),price('installation',5000)]));
    expect(result.rows.first.amount,isNull);
    expect(result.rows.last.amount,isNull);
    expect(result.pricedSubtotal,180000);
  });
  test('설치 품셈 노무계수 × 적용 노임과 단가 중복 입력 차단',(){
    final survey=example(operation:'repair',prices:[
      const BuildingCostInput(stage:'installation',label:'설치',unit:'㎡',
        laborCoefficient:0.1,laborWage:200000,unitPrice:1000,
        source:'시험용',boundSpec:'우레탄 옥상 방수',boundMethod:'우레탄 도막')]);
    final row=calculateBuildingEstimate(survey).rows.last;
    expect(row.amount,isNull);
    expect(row.reason,contains('중복'));
  });
  test('품셈 노무계수와 노임만 입력하면 임시 일위대가 산출',(){
    final survey=example(operation:'repair',prices:[
      const BuildingCostInput(stage:'installation',label:'설치',unit:'㎡',
        laborCoefficient:0.1,laborWage:200000,
        source:'승인 전 시험계수',boundSpec:'우레탄 옥상 방수',boundMethod:'우레탄 도막')]);
    final row=calculateBuildingEstimate(survey).rows.last;
    expect(row.unitRate,20000);
    expect(row.amount,720000);
  });
  test('건축 규격 변경은 단가 근거 재확인: 금액 제외',(){
    final item=example(spec:'변경된 지붕 방수규격',prices:[price('material',10000)]);
    final row=calculateBuildingEstimate(item).rows.first;
    expect(row.amount,isNull);
    expect(row.reason,contains('규격·공법 변경'));
  });
  test('별도 철거 실측 누락 시 철거량/철거비를 0원 추정하지 않음',(){
    final rows=calculateBuildingEstimate(example(removed:null,
      prices:[price('removal',3000)])).rows;
    expect(rows.last.quantity,isNull);
    expect(rows.last.amount,isNull);
  });
  test('별도 폐기물처리비는 실측수량을 요구하고 방수면적과 연동하지 않음',(){
    final missing=BuildingCostInput(stage:'waste',label:'폐기물처리',unit:'톤',
      unitPrice:150000,source:'별도 견적서',
      boundSpec:'우레탄 옥상 방수',boundMethod:'우레탄 도막');
    final survey=example(operation:'repair',prices:[missing]);
    expect(calculateBuildingEstimate(survey).rows.last.amount,isNull);
    final fixed=BuildingCostInput(stage:'waste',label:'폐기물처리',unit:'톤',
      unitPrice:150000,source:'별도 견적서',manualQuantity:2,
      boundSpec:'우레탄 옥상 방수',boundMethod:'우레탄 도막');
    expect(calculateBuildingEstimate(example(operation:'repair',prices:[fixed]))
      .rows.last.amount,300000);
  });
  test('중복 자재단가가 있으면 부분합계에서 완전히 제외',(){
    final survey=example(operation:'repair',prices:[
      price('material',10000),price('material',20000)]);
    final result=calculateBuildingEstimate(survey);
    expect(result.rows.first.amount,isNull);
    expect(result.issues.any((s)=>s.contains('중복')),isTrue);
  });
  test('교체에서 보수로 변경하면 오래된 철거단가가 합산되지 않음',(){
    final survey=example(operation:'repair',prices:[price('removal',10000)]);
    final result=calculateBuildingEstimate(survey);
    expect(result.rows.any((r)=>r.stage=='removal'),isFalse);
    expect(result.pricedSubtotal,0);
    expect(result.issues.any((s)=>s.contains('잔존 단가')),isTrue);
  });
  test('BUILD100 기존 JSON을 가격필드 없이 열고 다시 저장 가능',(){
    final original=BuildingSurveyCollection(projectId:'P',items:[example()]).encode();
    final legacy=original.replaceAll(',"prices":[]','');
    // Existing v1 records lacking prices must be accepted.
    expect(BuildingSurveyCollection.decode(legacy,'P').items.first.prices,isEmpty);
    expect(()=>BuildingSurveyCollection.decode(legacy,'X'),throwsFormatException);
  });
  test('건축 Excel 10시트·미확정 행 금액 공란 유지',(){
    final item=example(prices:[price('material',10000)]);
    final file=BuildingExcelExporter.build(projectId:'P',
      projectTitle:'양수장 보수',surveys:[item]);
    final xlsx=xls.Excel.decodeBytes(file);
    expect(xlsx.tables.keys.toList(),BuildingExcelExporter.sheets);
    final detail=xlsx['순공사비'];
    final priced=detail.rows.indexWhere((r)=>r.length>15 && (r[15]?.value.toString()??'').contains('입력근거 산출가능'))+1;
    final unpriced=detail.rows.indexWhere((r)=>r.length>15 && (r[15]?.value.toString()??'').contains('검토 필요'))+1;
    expect(priced,greaterThan(0)); expect(unpriced,greaterThan(0));
    expect(detail.cell(xls.CellIndex.indexByString('I$priced')).value,isA<xls.FormulaCellValue>());
    expect(detail.cell(xls.CellIndex.indexByString('I$unpriced')).value,isNull);
    expect(xlsx['총괄표'].cell(xls.CellIndex.indexByString('E6')).value,isA<xls.FormulaCellValue>());
  });
  test('2026 자재단가 후보는 규격·단위·출처가 완전히 일치한 경우만 조회',(){
    PriceCatalogEntry candidate({String spec='우레탄 옥상 방수',
      String unit='㎡',String source='2026 설계단가'})=>
      PriceCatalogEntry.fromJson({
        'id':'T1','source':source,'domain':'토목','kind':'설계단가',
        'name':'도막방수', 'spec':spec,'unit':unit,'code':'MAT-1',
        'material':10000,'labor':0,'expense':0,'total':10000,
        'date':'2026-10-01','note':'테스트용',
      });
    final found=buildingMaterialCandidates([
      candidate(),candidate(spec:'다른규격'),candidate(unit:'kg'),
      candidate(source:'다른단가')],example(),query:'도막방수');
    expect(found.length,1);
    expect(found.single.code,'MAT-1');
  });

}
