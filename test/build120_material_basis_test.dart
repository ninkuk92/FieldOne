import 'package:flutter_test/flutter_test.dart';
import 'package:excel/excel.dart' as xls;
import 'package:field_report_mvp/building/building_models.dart';
import 'package:field_report_mvp/building/building_cost_input.dart';
import 'package:field_report_mvp/building/building_cost.dart';
import 'package:field_report_mvp/building/building_excel.dart';

BuildingSurveyItem sample([List<BuildingCostInput> inputs=const[]])=>BuildingSurveyItem(
  id:'B-120',kindId:'waterproof_coat',facility:'양수장',position:'관리동 옥상',
  specification:'검증용 우레탄 방수',defect:'누수·백화',method:'우레탄 도막',
  scope:'partial',operation:'repair',count:2,lengthM:5,widthM:4,
  deductionM2:2,prices:inputs);
BuildingCostInput basis({double? percent=10,double? coefficient=1.5,
  double? unitPrice=8000,String source='시험용 소비량 근거',
  double? direct, String specification='검증용 우레탄 방수'})=>BuildingCostInput(
  stage:'material',label:'방수재',unit:'㎡',source:source,
  boundSpec:specification,boundMethod:'우레탄 도막',unitPrice:direct,
  resourceName:'방수재',resourceUnit:'L',resourceConsumption:coefficient,
  resourceAllowancePercent:percent,resourceUnitPrice:unitPrice);
void main(){
  test('BUILD102 - 작업수량 36㎡, 소비계수 1.5L/㎡, 자재수량 54L',(){
    final row=calculateBuildingEstimate(sample([basis(percent:0)])).rows.first;
    expect(row.quantity,36);
    expect(row.resourceQuantity,54);
    expect(row.resourceUnit,'L');
  });
  test('BUILD103 - 자재할증 10%만 적용, 자재수량 59.4L',(){
    final row=calculateBuildingEstimate(sample([basis()])).rows.first;
    expect(row.resourceQuantity,closeTo(59.4,0.00001));
    expect(row.unitRate,13200);
    expect(row.amount,closeTo(475200,0.001));
  });
  test('BUILD104 - 직접단가와 소비량 동시 입력 금지',(){
    final row=calculateBuildingEstimate(sample([basis(direct:1000)])).rows.first;
    expect(row.amount,isNull);
    expect(row.reason,contains('중복'));
  });
  test('BUILD105 - 자재명 또는 자재단위 누락 시 산출 금지',(){
    final b=BuildingCostInput(stage:'material',label:'자재',unit:'㎡',
      source:'TEST',boundSpec:'검증용 우레탄 방수',boundMethod:'우레탄 도막',
      resourceConsumption:1,resourceAllowancePercent:0,resourceUnitPrice:100);
    expect(calculateBuildingEstimate(sample([b])).rows.first.amount,isNull);
  });
  test('BUILD106 - 할증률 없음은 0%로 추정하지 않음',(){
    expect(calculateBuildingEstimate(sample([basis(percent:null)])).rows.first.amount,isNull);
  });
  test('BUILD107 - 할증률 100% 초과는 반려',(){
    expect(calculateBuildingEstimate(sample([basis(percent:110)])).rows.first.amount,isNull);
  });
  test('BUILD108 - 자재 소비량계수 0은 반려',(){
    expect(calculateBuildingEstimate(sample([basis(coefficient:0)])).rows.first.amount,isNull);
  });
  test('BUILD109 - 자재 규격 변경은 이전 근거 무효',(){
    expect(calculateBuildingEstimate(sample([basis(specification:'구 규격')])).rows.first.amount,isNull);
  });
  test('BUILD110 - 출처 누락은 금액 확정 금지',(){
    expect(calculateBuildingEstimate(sample([basis(source:'')])).rows.first.amount,isNull);
  });
  test('BUILD111 - 이전 저장 포맷에 신규 자재 필드가 없어도 복원',(){
    final json=sample([const BuildingCostInput(stage:'material',label:'자재',unit:'㎡')]).toJson();
    final restored=BuildingSurveyItem.fromJson(json);
    expect(restored.prices.first.resourceConsumption,isNull);
    expect(restored.prices.first.resourceUnit,'');
  });
  test('BUILD113 - Excel 물량산출표에 자재 실소요량 기록',(){
    final bytes=BuildingExcelExporter.build(projectId:'P1',projectTitle:'시연',surveys:[sample([basis()])]);
    final book=xls.Excel.decodeBytes(bytes);
    expect(book.tables.keys.length,10);
    final sheet=book['물량산출표'];
    expect(sheet.cell(xls.CellIndex.indexByString('P4')).value.toString(),contains('L'));
    expect(sheet.cell(xls.CellIndex.indexByString('Q4')).value,isNull);
    expect(sheet.cell(xls.CellIndex.indexByString('I4')).value,isNotNull);
  });
}
