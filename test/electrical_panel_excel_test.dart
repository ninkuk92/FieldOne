import 'package:excel/excel.dart' as xls;
import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/electrical/panel_catalog.dart';
import 'package:field_report_mvp/electrical/panel_models.dart';
import 'package:field_report_mvp/electrical/panel_pricing.dart';
import 'package:field_report_mvp/electrical/panel_excel_exporter.dart';
import 'package:field_report_mvp/price_catalog.dart';

PriceCatalogEntry fakePrice({String spec='24㎸ 630A 12.5kA',
  String unit='대', double material=6029000,
  String source='2026 설계단가'}) => PriceCatalogEntry.fromJson({
  'id':'Pvcb01','source':source,'domain':'전기','kind':'설계단가',
  'code':'TEST-VCB','name':'진공차단기(인출형)','spec':spec,
  'unit':unit,'material':material,'labor':0,'expense':0,'total':material,
  'date':'2026-05-27','note':'테스트용',
});

ElectricalPanelLine priceLine({String spec='24㎸ 630A 12.5kA',
  double? quantity=2, double? unitPrice=6029000, String source='단가근거'}) =>
    ElectricalPanelLine(id:'i1',kindId:'hv_breaker',category:'material',
      label:'고압 차단기·개폐기(VCB/LBS 등)',unit:'대',
      specification:spec,quantity:quantity,unitPrice:unitPrice,source:source);

void main() {
  test('catalog filter is strict for source, unit, specification', () {
    final line=priceLine(unitPrice:null, source:'');
    final entries=[fakePrice(),fakePrice(unit:'개'),fakePrice(spec:'다른규격'),
      fakePrice(source:'2026 표준시장단가')];
    final found=panelCatalogCandidates(entries,line,query:'진공차단기');
    expect(found.length,1);
    expect(found.single.entry.unit,'대');
    expect(panelCatalogCandidates(entries,line,query:'없는 품명'),isEmpty);
  });
  test('manual selection retains original catalog code/date', () {
    final selected=panelCatalogCandidates([fakePrice()],
      priceLine(unitPrice:null, source:''),query:'진공차단기');
    final applied=applyPanelCatalogPrice(priceLine(unitPrice:null, source:''),
      selected.single);
    expect(applied.unitPrice,6029000);
    expect(applied.catalogEntryId,'Pvcb01');
    expect(applied.catalogCode,'TEST-VCB');
    expect(applied.catalogDate,'2026-05-27');
    final revived=ElectricalPanelLine.fromJson(applied.toJson());
    expect(revived.catalogCode,applied.catalogCode);
    expect(revived.quantity,2);
  });
  test('catalog selection rejects unit and spec mismatch', () {
    expect(() => applyPanelCatalogPrice(priceLine(spec:'다른규격'),
      PanelPriceCandidate(fakePrice(),6029000)),throwsArgumentError);
  });
  test('legacy BUILD97 JSON remains readable', () {
    final row=priceLine();
    final serialized=row.toJson()..remove('catalogEntryId')
      ..remove('catalogCode')..remove('catalogDate');
    final revived=ElectricalPanelLine.fromJson(serialized);
    expect(revived.catalogEntryId,isEmpty);
  });
  test('Excel contains exactly ten requested sheets and review blank', () {
    final known=priceLine();
    final unknown=ElectricalPanelLine(id:'i2',kindId:'installation',
      category:'labor',label:'반 설치 노무',unit:'면',quantity:1);
    final panel=ElectricalPanelRecord(id:'p1',panelType:'hv',
      name:'1호기 고압반',action:'partial',lines:[known,unknown]);
    final bytes=PanelExcelExporter.build(projectTitle:'시설 개보수',
      projectId:'project1',panels:[panel]);
    final book=xls.Excel.decodeBytes(bytes);
    expect(book.tables.keys.toList(),PanelExcelExporter.sheets);
    final detail=book['순공사비'];
    final priced = detail.rows.indexWhere((r)=>r.length>15 && (r[15]?.value.toString()??'').contains('산출 가능'))+1;
    final unpriced = detail.rows.indexWhere((r)=>r.length>15 && (r[15]?.value.toString()??'').contains('검토 필요'))+1;
    expect(priced,greaterThan(0)); expect(unpriced,greaterThan(0));
    expect(detail.cell(xls.CellIndex.indexByString('I$priced')).value,isA<xls.FormulaCellValue>());
    expect(detail.cell(xls.CellIndex.indexByString('I$unpriced')).value,isNull);
    expect(detail.cell(xls.CellIndex.indexByString('J$unpriced')).value,isNull);
    expect(book['총괄표'].cell(xls.CellIndex.indexByString('E6')).value,isA<xls.FormulaCellValue>());
  });
  test('a totally unpriced panel remains a review-only workbook', () {
    final panel=ElectricalPanelRecord(id:'p1',panelType:'lv',
      name:'배전반',action:'full',lines:buildPanelReviewLines('lv','full'));
    final bytes=PanelExcelExporter.build(projectTitle:'검토',
      projectId:'p',panels:[panel]);
    final doc=xls.Excel.decodeBytes(bytes);
    final sh=doc['순공사비'];
    final unpriced=sh.rows.indexWhere((r)=>r.length>15 && (r[15]?.value.toString()??'').contains('검토 필요'))+1;
    expect(unpriced,greaterThan(0));
    expect(sh.cell(xls.CellIndex.indexByString('I$unpriced')).value,isNull);
    expect(doc['총괄표'].cell(xls.CellIndex.indexByString('I28')).value.toString(),contains('잠정'));
  });
}
