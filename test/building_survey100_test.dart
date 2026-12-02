import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/building/building_catalog.dart';
import 'package:field_report_mvp/building/building_models.dart';
import 'package:field_report_mvp/building/building_rules.dart';

BuildingSurveyItem survey({String id='b1',String kind='waterproof_coat',
  String scope='partial',String operation='repair',int count=2,
  double? length=5,double? width=4,double deduction=2,
  double? direct,double? removed,String note=''}) {
  final catalog=findBuildingKind(kind)!;
  return BuildingSurveyItem(id:id,kindId:kind,facility:'1배수장',
    position:'관리동 옥상',specification:'시험용 현장재질',defect:'누수·백화',
    method:catalog.methods.first,scope:scope,operation:operation,
    count:count,lengthM:direct==null?length:null,
    widthM:direct==null?width:null,
    deductionM2:direct==null?deduction:0,
    directQuantity:direct,removalQuantity:removed,measureNote:note);
}
void main(){
  test('방수는 (5×4-공제2)×2 = 36㎡',(){
    final result=calculateBuildingQuantity(survey());
    expect(result.quantity,36);
    expect(result.valid,isTrue);
    expect(result.rows.length,2);
    expect(result.rows.every((x)=>x.quantity==36),isTrue);
  });
  test('전체보수는 범위 표시만 다르고 수량 임의 할증 없음',(){
    expect(calculateBuildingQuantity(survey(scope:'full')).quantity,36);
    expect(calculateBuildingQuantity(survey(scope:'partial')).quantity,36);
  });
  test('개구부 공제 면적이 바닥면적 이상이면 수량 미확정',(){
    final result=calculateBuildingQuantity(survey(deduction:20));
    expect(result.quantity,isNull);
    expect(result.issues.any((x)=>x.contains('개구부')),isTrue);
  });
  test('균열 3m×2구간=6m, mm 균열폭은 수량에 곱하지 않음',(){
    final x=survey(kind:'crack_injection',length:3,width:null,deduction:0);
    final result=calculateBuildingQuantity(x);
    expect(result.quantity,6);
    expect(result.rows.first.unit,'m');
  });
  test('창호는 4개소로 계산, 넓이 단위로 중복 계상하지 않음',(){
    final x=survey(kind:'window',count:4,length:null,width:null,deduction:0);
    final result=calculateBuildingQuantity(x);
    expect(result.quantity,4);
    expect(result.rows.first.unit,'개소');
  });
  test('직접 실측수량 27.8㎡는 개소수 2를 다시 곱하지 않음',(){
    final x=survey(direct:27.8,note:'실측 스케치 №3 면적 합산');
    final result=calculateBuildingQuantity(x);
    expect(result.quantity,27.8);
    expect(result.valid,isTrue);
  });
  test('직접 실측수량은 별도 산출근거가 없으면 검토 필요',(){
    final result=calculateBuildingQuantity(survey(direct:27.8));
    expect(result.issues.any((x)=>x.contains('산출근거')),isTrue);
  });
  test('교체 철거량 30㎡는 보수 36㎡와 독립적으로 산출',(){
    final result=calculateBuildingQuantity(survey(operation:'replace',removed:30));
    expect(result.quantity,36);
    expect(result.removalQuantity,30);
    expect(result.rows.length,3);
    expect(result.rows.last.quantity,30);
  });
  test('교체 시 철거량 누락은 0으로 추정하지 않음',(){
    final result=calculateBuildingQuantity(survey(operation:'replace'));
    expect(result.removalQuantity,isNull);
    expect(result.rows.last.quantity,isNull);
    expect(result.issues.any((x)=>x.contains('철거수량')),isTrue);
  });
  test('철거만 선택하면 재료·보수 품 없음',(){
    final result=calculateBuildingQuantity(survey(operation:'remove'));
    expect(result.rows.length,1);
    expect(result.rows.single.stage,'removal');
    expect(result.removalQuantity,36);
  });
  test('누락된 규격, 손상위치, 보수방법은 검토 표시',(){
    final x=BuildingSurveyItem(id:'x',kindId:'paint',facility:'',position:'',
      specification:'',defect:'',method:'',scope:'partial',operation:'repair',
      count:1,lengthM:2,widthM:3);
    expect(calculateBuildingQuantity(x).valid,isFalse);
  });
  test('건축 확장 공종 ID 중복 및 단위 누락 방지',(){
    expect(buildingKinds.length,20);
    // Every one of the 20 registered survey types must have a UNIQUE ID.
    // Do not compare uniqueness to a historical catalog size (14).
    final uniqueIds = buildingKinds.map((x) => x.id).toSet();
    expect(uniqueIds.length, buildingKinds.length,
        reason: '모든 건축 공종은 서로 다른 ID를 가져야 합니다.');
    for(final kind in buildingKinds){
      expect(kind.methods,isNotEmpty);
      expect(['m','㎡','개소'],contains(kind.unit));
    }
  });
  test('독립 프로젝트 저장/로드 및 타 프로젝트 자료 보호',(){
    final encoded=BuildingSurveyCollection(projectId:'P1',items:[survey()]).encode();
    final restored=BuildingSurveyCollection.decode(encoded,'P1');
    expect(restored.items.single.count,2);
    expect(restored.items.single.deductionM2,2);
    expect(()=>BuildingSurveyCollection.decode(encoded,'P2'),throwsFormatException);
  });
  test('중복 ID·미지원 스키마의 덮어쓰기 방지',(){
    final raw=BuildingSurveyCollection(projectId:'P',items:[survey(),survey()]).encode();
    expect(()=>BuildingSurveyCollection.decode(raw,'P'),throwsFormatException);
    expect(()=>BuildingSurveyCollection.decode(
      '{"schemaVersion":20,"projectId":"P","items":[]}', 'P'),throwsFormatException);
  });
}
