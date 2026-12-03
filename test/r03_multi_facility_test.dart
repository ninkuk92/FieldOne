import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/main.dart';
import 'package:field_report_mvp/hwpx_exporter.dart';

void main() {
  final date = DateTime(2026, 10, 12);
  SiteRecord site(String id, String location) => SiteRecord(
    id: id,
    locationNo: location,
    facilityName: '시설 $id',
  );

  test('R01 remains default and preserves location grouping', () {
    final p = Project(id: 'p', title: 'test', tripDate: date,
      sites: [site('1','A'), site('2','B'), site('3','A')]);
    expect(p.reportTemplateId, 'R01');
    final groups = HwpxExporter.planReportGroups(p);
    expect(groups.length, 2);
    expect(groups[0].map((s) => s.id).toList(), ['1','3']);
    expect(groups[1].single.id, '2');
  });

  test('R03 combines locations and divides every 6 items', () {
    final p = Project(id: 'p', title: 'test', tripDate: date,
      reportTemplateId: 'R03',
      sites: [for (var i = 0; i < 13; i++) site('$i','loc$i')]);
    final groups = HwpxExporter.planReportGroups(p);
    expect(groups.map((g) => g.length).toList(), [6,5,2]);
    expect(groups.expand((g) => g).map((s) => s.id).toList(),
      [for (var i = 0; i < 13; i++) '$i']);
  });

  test('template selection survives JSON and legacy JSON selects R01', () {
    final p = Project(id: 'p', title: 'test', tripDate: date,
      reportTemplateId: 'R03');
    expect(Project.fromJson(p.toJson()).reportTemplateId, 'R03');
    final raw = p.toJson()..remove('reportTemplateId');
    expect(Project.fromJson(raw).reportTemplateId, 'R01');
    raw['reportTemplateId'] = 'unknown';
    expect(Project.fromJson(raw).reportTemplateId, 'R01');
  });

  test('R03 needs two site records', () {
    final p = Project(id:'p', title:'test', tripDate:date,
      reportTemplateId:'R03', sites:[site('1','A')]);
    expect(() => HwpxExporter.planReportGroups(p), throwsStateError);
  });
}
