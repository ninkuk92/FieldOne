import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
import 'package:field_report_mvp/main.dart';
import 'package:field_report_mvp/hwpx_exporter.dart';
import 'package:field_report_mvp/electrical/work_rules.dart';
import 'package:field_report_mvp/electrical/work_models.dart';

void main() {
  test('FIX03: all 7 original R02 forms become a valid four-column six-row grid', () {
    for (final key in const ['pump', 'valve_pipe', 'gate', 'screen',
        'weir_gate', 'electric_weir', 'steel']) {
      final rawBytes = File('assets/hwpx/$key.hwpx').readAsBytesSync();
      final archive = ZipDecoder().decodeBytes(rawBytes);
      final source = archive.files.firstWhere((f) => f.name == 'Contents/section0.xml');
      final result = HwpxExporter.simplifyR02InspectionSection(
        utf8.decode(source.content as List<int>),
        SiteRecord(id:'r02-$key', facilityName:'시연시설',address:'시연주소',
          facilityType:'양수장_펌프'),
      );
      final doc = XmlDocument.parse(result);
      final tables = doc.descendants.whereType<XmlElement>()
          .where((x) => x.name.local == 'tbl' &&
              x.getAttribute('rowCnt') == '6' && x.getAttribute('colCnt') == '4');
      expect(tables.length, 1, reason:key);
      final rows = tables.single.childElements.where((x) => x.name.local == 'tr');
      expect(rows.length, 6, reason:key);
      for (final row in rows) {
        final cells = row.childElements.where((x) => x.name.local == 'tc').toList();
        expect(cells.length,4,reason:key);
        for(var col=0;col<cells.length;col++) {
          final addr = cells[col].descendants.whereType<XmlElement>()
              .firstWhere((x) => x.name.local=='cellAddr');
          final span = cells[col].descendants.whereType<XmlElement>()
              .firstWhere((x) => x.name.local=='cellSpan');
          expect(addr.getAttribute('colAddr'),'$col',reason:key);
          expect(span.getAttribute('colSpan'),'1',reason:key);
        }
      }
    }
  });
  test('FIX03: IEEE-754 cable material quantity is normalized', () {
    final record = ElectricalWorkRecord(id:'c1',kindId:'power_cable',
      name:'케이블',specification:'CV 4C',action:'new',
      physicalQuantity:100, allowancePercent:15,terminationCount:0,
      lines:defaultWorkLines('power_cable','new'));
    final estimate=calculateWorkEstimate(record);
    expect(estimate.rows.firstWhere((x)=>x.line.id=='material').quantity,115);
  });
}
