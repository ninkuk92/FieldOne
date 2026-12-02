import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/building/building_catalog.dart';
import 'package:field_report_mvp/building/building_models.dart';

void main() {
  test('기존 건축 공종 보존, 추가 창호·방화문·셔터 분리', () {
    for(final id in ['window','door','fire_door','rolling_shutter','fire_shutter',
      'window_hardware','door_threshold','shutter_housing']) {
      expect(findBuildingKind(id), isNotNull);
    }
    expect(findBuildingKind('fire_door')!.unit, '개소');
    expect(findBuildingKind('shutter_housing')!.unit, 'm');
  });
  test('손상유형에 따라 다른 보수공법을 안내', () {
    final open=buildingMethodsFor('door','경첩·힌지 처짐');
    final close=buildingMethodsFor('door','도어클로저 불량');
    expect(open, contains('경첩·힌지 조정·교체'));
    expect(close, contains('도어클로저 조정·교체'));
    expect(open, isNot(equals(close)));
    expect(buildingMethodsFor('fire_door','자동폐쇄 불량'),
      contains('도어클로저 조정·적합품 교체'));
    expect(buildingMethodsFor('rolling_shutter','셔터 슬랫 변형·파손'),
      contains('슬랫 부분 교체'));
  });
  test('모든 손상별 추천 공법은 해당 공종 목록에 포함', () {
    for(final kind in buildingKinds) {
      for(final defect in buildingDefectsFor(kind.id)) {
        for(final method in buildingMethodsFor(kind.id,defect)) {
          expect(kind.methods,contains(method),reason:'${kind.id} / $defect');
        }
      }
    }
  });
  test('기존 저장 데이터의 손상유형·공법 호환 유지', () {
    const item=BuildingSurveyItem(id:'legacy',kindId:'door',
      facility:'양수장',position:'1층',specification:'철제문',
      defect:'부식·변형',method:'부분 수리',scope:'partial',
      operation:'repair',count:1);
    final raw=BuildingSurveyCollection(projectId:'p1',items:[item]).encode();
    final restored=BuildingSurveyCollection.decode(raw,'p1');
    expect(restored.items.single.method,'부분 수리');
    expect(restored.items.single.defect,'부식·변형');
  });
}
