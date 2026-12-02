import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/review/review_engine.dart';
import 'package:field_report_mvp/review/project_backup.dart';
import 'package:field_report_mvp/survey_location_map.dart';
import 'package:field_report_mvp/building/building_models.dart';
import 'package:field_report_mvp/electrical/panel_models.dart';
import 'package:field_report_mvp/electrical/work_models.dart';
import 'package:field_report_mvp/electrical/electrical_models.dart';

void main(){
  test('BUILD112 - 빈 프로젝트 검토 결과 0원 (확정 총공사비로 오인 금지)',(){
    final r=buildReviewSnapshot(buildings:[],panels:[],works:[],electricalDrafts:[]);
    expect(r.surveyed,0);
    expect(r.partialSubtotal,0);
    expect(r.unresolved,0);
  });
  test('BUILD114 - 전기 기초조사는 금액 합산에서 제외',(){
    final survey=ElectricalDraftItem(id:'D1',catalogId:'없는공종',
      specification:'100m',quantity:100);
    final result=buildReviewSnapshot(buildings:[],panels:[],works:[],
      electricalDrafts:[survey]);
    expect(result.partialSubtotal,0);
    expect(result.findings.any((x)=>x.trade=='전기 기초조사'),isTrue);
  });
  test('BUILD115 - 4개 분야별 분리 집계',(){
    final result=buildReviewSnapshot(buildings:[],panels:[],works:[],electricalDrafts:[]);
    expect(result.sections.map((s)=>s.trade).toList(),
      ['건축 보수','전기 배전반','전기 설치','전기 기초조사']);
  });
  test('BUILD116 - 감사 목록은 중복 의심 시설을 검토로 표시',(){
    BuildingSurveyItem b(String id)=>BuildingSurveyItem(id:id,
      kindId:'waterproof_coat',facility:'양수장',position:'옥상',specification:'우레탄',
      defect:'누수·백화',method:'우레탄 도막',scope:'partial',operation:'repair',
      count:1,lengthM:2,widthM:2);
    final data=buildReviewSnapshot(buildings:[b('B1'),b('B2')],
      panels:[],works:[],electricalDrafts:[]);
    expect(data.findings.any((f)=>f.message.contains('중복 조사')),isTrue);
  });
  test('BUILD117 - 백업 스키마/프로젝트 ID 검사',(){
    final raw=BuildingSurveyCollection(projectId:'P1',items:[]).encode();
    final key='building_survey_v1_P1';
    final pack=ProjectReviewBackup.create('P1',{key:raw});
    expect(ProjectReviewBackup.inspect(pack,'P1')[key],raw);
    expect(()=>ProjectReviewBackup.inspect(pack,'P2'),throwsFormatException);
  });
  test('BUILD118 - 변조된 백업 체크섬 거부',(){
    final bundle=ProjectReviewBackup.create('P1',{});
    final damaged=bundle.replaceFirst('"P1"','"PX"');
    expect(()=>ProjectReviewBackup.inspect(damaged,'P1'),throwsFormatException);
  });
  test('BUILD119 - 허용되지 않는 외부 프로젝트 백업 키 차단',(){
    final raw=ElectricalDraft(projectId:'P1',items:[]).encode();
    expect(()=>ProjectReviewBackup.create('P1',{'electrical_draft_v1_OTHER':raw}),
      throwsFormatException);
  });
  test('BUILD128 - 프로젝트별 위치도 메타데이터 백업 및 복원', () {
    final key = SurveyMapStorage.key('P1', 'electrical', 'S3');
    final value = jsonEncode(const SurveyLocationMap(
      address: '전남 무안군', manual: true, photoPath: '/device/map.jpg',
    ).toJson());
    final backup = ProjectReviewBackup.create('P1', {key: value});
    expect(ProjectReviewBackup.inspect(backup, 'P1')[key], value);
    expect(() => ProjectReviewBackup.create('P2', {key: value}),
      throwsFormatException);
    expect(ProjectReviewBackup.isSurveyMapKey('P1', key), isTrue);
    expect(ProjectReviewBackup.isSurveyMapKey('P2', key), isFalse);
  });
  test('BUILD128 - 알 수 없는 위치도 스키마 백업 거부', () {
    final key = SurveyMapStorage.key('P1', 'building', '1');
    expect(() => ProjectReviewBackup.create('P1', {
      key: jsonEncode({'schemaVersion': 999}),
    }), throwsFormatException);
  });
  test('BUILD120 - CSV 수식 인젝션 방지',(){
    final r=ReviewSnapshot(const [TradeReview('건축',1,1,0)],const [
      ReviewFinding('건축','D1','=SUM(A1)','- 위험')]);
    final csv=exportReviewCsv(r);
    expect(csv.contains("'=SUM(A1)"),isTrue);
    expect(csv.contains("'- 위험"),isTrue);
  });
}
