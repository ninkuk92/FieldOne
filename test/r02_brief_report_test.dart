import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'package:field_report_mvp/main.dart';
import 'package:field_report_mvp/hwpx_exporter.dart';

void main() {
  final day = DateTime(2026, 10, 12);
  SiteRecord site(String id) => SiteRecord(
    id:id,locationNo:'A',facilityName:'예시시설$id',address:'예시 위치',
    facilityType:'양수장_펌프',
    operationStatus:'가동불가',
  );
  test('R02 stores separately from R01/R03 and batches one site per page', () {
    final p=Project(id:'p',title:'example',tripDate:day,reportTemplateId:'R02',
      sites:[site('a'),site('b')]);
    expect(Project.fromJson(p.toJson()).reportTemplateId,'R02');
    expect(HwpxExporter.planReportGroups(p).map((b)=>b.length).toList(),[1,1]);
    expect(HwpxExporter.fileName(p),contains('R02_간략'));
    final legacy=p.toJson()..remove('reportTemplateId');
    expect(Project.fromJson(legacy).reportTemplateId,'R01');
  });
  test('R02 simplifies each original facility-specific inspection grid to 6 rows', () {
    final files=<String>['pump','valve_pipe','gate','screen',
      'weir_gate','electric_weir','steel'];
    for(final name in files){
      final bytes=File('assets/hwpx/$name.hwpx').readAsBytesSync();
      final archive=ZipDecoder().decodeBytes(bytes);
      final xmlFile=archive.files.firstWhere((f)=>f.name=='Contents/section0.xml');
      final raw=utf8.decode(xmlFile.content as List<int>);
      final transformed=HwpxExporter.simplifyR02InspectionSection(raw,site(name));
      final doc=XmlDocument.parse(transformed);
      final inner=doc.descendants.whereType<XmlElement>().firstWhere((t)=>
        t.name.local=='tbl' && t.getAttribute('rowCnt')=='6' &&
        t.descendants.whereType<XmlElement>().any((text)=>
          text.name.local=='t'&&text.innerText=='점검대상'));
      final rows=inner.childElements.where((r)=>r.name.local=='tr').toList();
      expect(rows.length,6,reason:name);
      for(final row in rows){
        expect(row.childElements.where((c)=>c.name.local=='tc').length,4,
          reason:'$name 4-column layout');
      }
      expect(transformed,contains('긴급여부'));
    }
  });
}
