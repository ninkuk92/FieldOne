import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/electrical/electrical_catalog.dart';
import 'package:field_report_mvp/electrical/electrical_models.dart';
import 'package:field_report_mvp/electrical/electrical_rules.dart';

void main(){
  test('electrical entry IDs unique and independent',(){
    expect(electricalCatalog.length,greaterThanOrEqualTo(20));
    expect(electricalCatalog.map((e)=>e.id).toSet().length,electricalCatalog.length);
    expect(findElectricalCatalogEntry('missing'),isNull);
  });
  test('cable material allowance never increases installation labor length',(){
    const item=ElectricalDraftItem(id:'c',catalogId:'power_cable',
      specification:'CV 4C×16㎟',quantity:100,materialAllowancePercent:5);
    final x=calculateElectricalQuantity(item);
    expect(x.materialQuantity,105);
    expect(x.laborQuantity,100);
    expect(x.status,'검토 필요');
  });
  test('missing cable allowance remains unpriced and unquantified material',(){
    const item=ElectricalDraftItem(id:'c',catalogId:'control_cable',
      specification:'CVV 4C×1.5㎟',quantity:50);
    final x=calculateElectricalQuantity(item);
    expect(x.materialQuantity,isNull);
    expect(x.laborQuantity,50);
  });
  test('zero and negative amounts or allowance rejected',(){
    expect(()=>calculateElectricalQuantity(const ElectricalDraftItem(
      id:'x',catalogId:'motor',specification:'5.5kW',quantity:0)),throwsArgumentError);
    expect(()=>calculateElectricalQuantity(const ElectricalDraftItem(
      id:'x',catalogId:'power_cable',specification:'CV',quantity:1,
      materialAllowancePercent:-1)),throwsArgumentError);
  });
  test('draft schema and project ID guard keep project data isolated',(){
    const item=ElectricalDraftItem(id:'1',catalogId:'lv_panel',
      specification:'ACB',quantity:1);
    const draft=ElectricalDraft(projectId:'p1',items:<ElectricalDraftItem>[item]);
    expect(ElectricalDraft.decode(draft.encode(),'p1').items.single.catalogId,'lv_panel');
    expect(()=>ElectricalDraft.decode(draft.encode(),'p2'),throwsFormatException);
  });
}
