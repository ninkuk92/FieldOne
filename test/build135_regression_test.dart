import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/building/building_catalog.dart';
import 'package:field_report_mvp/building/building_models.dart';
import 'package:field_report_mvp/electrical/electrical_catalog.dart';
import 'package:field_report_mvp/electrical/work_models.dart';
import 'package:field_report_mvp/kakao_map_service.dart';

void main() {
  test('BUILD135: every building kind has unique method/defect options', () {
    expect(buildingKinds.length, 20);
    expect(buildingKinds.map((e) => e.id).toSet().length, buildingKinds.length);
    for (final kind in buildingKinds) {
      final defects = buildingDefectsFor(kind.id);
      expect(defects, isNotEmpty, reason: kind.id);
      expect(defects.length, defects.toSet().length, reason: kind.id);
      for (final defect in defects) {
        final methods = buildingMethodsFor(kind.id, defect);
        expect(methods, isNotEmpty, reason: '${kind.id}/$defect');
        expect(methods.length, methods.toSet().length,
            reason: '${kind.id}/$defect');
        for (final method in methods) {
          expect(kind.methods, contains(method), reason: '${kind.id}/$defect');
        }
      }
    }
  });

  test('BUILD135: previously stored custom cable specs survive serialization', () {
    final saved = ElectricalWorkRecord(
      id:'w1',kindId:'power_cable',name:'제1배수장 케이블',
      specification:'F-CV 4C×25㎟ (직접 입력)',action:'replace',
      physicalQuantity:32,allowancePercent:10,removalQuantity:30,
      terminationCount:2,lines:const [],
    );
    final encoded = ElectricalWorkCollection(projectId:'P',works:[saved]).encode();
    final restored = ElectricalWorkCollection.decode(encoded,'P').works.single;
    expect(restored.specification, saved.specification);
    expect(restored.physicalQuantity,32);
    expect(restored.allowancePercent,10);
    expect(restored.removalQuantity,30);
  });

  test('BUILD135: cable selections are nonempty, unique and allow other input', () {
    for (final kind in workKinds.keys) {
      final values = electricalWorkSpecsFor(kind);
      expect(values, isNotEmpty);
      expect(values.length, values.toSet().length);
      expect(values, contains('직접입력'));
    }
    expect(electricalWorkSpecsFor('power_cable'), contains('CV 4C×16㎟'));
    expect(electricalWorkSpecsFor('control_cable'), contains('CVV 10C×1.5㎟'));
  });

  test('BUILD135: Kakao HTML uses official SDK, not Cloud Run', () {
    final html = KakaoMapService.mapHtml(
      javascriptKey:'0123456789abcdef0123456789abcdef',
      address:'전남 무안군', zoomLevel:4, mapStyle:'HYBRID');
    expect(html, contains('dapi.kakao.com/v2/maps/sdk.js'));
    expect(html, contains('new kakao.maps.services.Geocoder()'));
    expect(html, contains('new kakao.maps.services.Places()'));
    expect(html, contains('TILES_PENDING'));
    expect(html, contains('TILES_READY'));
    expect(html, isNot(contains('run.app')));
  });

  test('BUILD135: malformed coordinates never leak NaN into map JavaScript', () {
    final html = KakaoMapService.mapHtml(
      javascriptKey:'0123456789abcdef0123456789abcdef',address:'',
      longitude:double.nan,latitude:91,zoomLevel:99,mapStyle:'SKYVIEW');
    expect(html, contains('var lat=null, lng=null'));
    expect(html, contains('var level=14'));
    expect(html, isNot(contains('var lat=NaN')));
    expect(html, contains("kind='SKYVIEW'"));
  });

  test('BUILD135: building project decode preserves original data', () {
    const old = BuildingSurveyItem(id:'b1',kindId:'window',surveyNo:'2',
      facility:'관리동',position:'출입구',specification:'창호 2개소',
      defect:'개폐 불량',method:'창짝 및 잠금장치 조정',scope:'partial',
      operation:'repair',count:2);
    final data=BuildingSurveyCollection(projectId:'A',items:[old]).encode();
    final restored=BuildingSurveyCollection.decode(data,'A').items.single;
    expect(restored.method,'창짝 및 잠금장치 조정');
    expect(restored.count,2);
    expect(restored.surveyNo,'2');
  });
}
