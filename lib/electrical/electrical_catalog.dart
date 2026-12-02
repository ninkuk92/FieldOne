/// Offline input candidate catalog. These are NOT verified standard-estimate
/// bracket intervals, labor coefficients or material prices. Published standards
/// and approved district design documents must be checked before auto pricing.
class ElectricalCatalogEntry {
  const ElectricalCatalogEntry({required this.id,required this.group,
      required this.name,required this.unit,required this.specExamples,
      this.supportsCableAllowance=false});
  final String id;
  final String group;
  final String name;
  final String unit;
  final List<String> specExamples;
  final bool supportsCableAllowance;
}

const electricalCatalog = <ElectricalCatalogEntry>[
  ElectricalCatalogEntry(id:'hv_panel',group:'수배전',name:'고압반',unit:'면',
    specExamples:['3.3 kV','6.6 kV','22.9 kV','직접입력']),
  ElectricalCatalogEntry(id:'lv_panel',group:'수배전',name:'저압반',unit:'면',
    specExamples:['ACB 인입반','MCCB 분전반','ATS반','직접입력']),
  ElectricalCatalogEntry(id:'mcc_panel',group:'수배전',name:'MCC·기동반',unit:'면',
    specExamples:['직입','Y-Δ','리액터','인버터','직접입력']),
  ElectricalCatalogEntry(id:'control_panel',group:'제어',name:'PLC·제어반',unit:'면',
    specExamples:['PLC','현장제어반','원격제어반','직접입력']),
  ElectricalCatalogEntry(id:'panel_enclosure',group:'배전반 구성품',name:'함체',unit:'개',
    specExamples:['W600','W800','W1000','직접입력']),
  ElectricalCatalogEntry(id:'panel_breaker',group:'배전반 구성품',name:'차단기',unit:'개',
    specExamples:['MCCB','ACB','VCB','직접입력']),
  ElectricalCatalogEntry(id:'panel_transformer',group:'배전반 구성품',name:'CT·PT·MOF',unit:'개',
    specExamples:['CT','PT','MOF','직접입력']),
  ElectricalCatalogEntry(id:'panel_protection',group:'배전반 구성품',name:'보호계전기',unit:'개',
    specExamples:['OCR','OCGR','디지털 계전기','직접입력']),
  ElectricalCatalogEntry(id:'motor',group:'전동기',name:'전동기 설치',unit:'대',
    specExamples:['5.5 kW','15 kW','37 kW','75 kW','직접입력']),
  ElectricalCatalogEntry(id:'inverter',group:'전동기',name:'인버터',unit:'대',
    specExamples:['5.5 kW','15 kW','37 kW','75 kW','직접입력']),
  ElectricalCatalogEntry(id:'power_cable',group:'케이블',name:'전력케이블 포설',unit:'m',
    specExamples:['CV 4C×6㎟','CV 4C×10㎟','CV 4C×16㎟','CV 4C×25㎟','CV 4C×35㎟','CV 4C×50㎟','CV 4C×70㎟','CV 4C×95㎟','CV 4C×120㎟','직접입력'],supportsCableAllowance:true),
  ElectricalCatalogEntry(id:'control_cable',group:'케이블',name:'제어케이블 포설',unit:'m',
    specExamples:['CVV 2C×1.5㎟','CVV 4C×1.5㎟','CVV 6C×1.5㎟','CVV 10C×1.5㎟','CVV 20C×1.5㎟','직접입력'],supportsCableAllowance:true),
  ElectricalCatalogEntry(id:'cable_terminal',group:'케이블',name:'케이블 단말·접속',unit:'개소',
    specExamples:['저압 단말','고압 단말','중간 접속','직접입력']),
  ElectricalCatalogEntry(id:'conduit',group:'배관·트레이',name:'전선관',unit:'m',
    specExamples:['16 mm','22 mm','28 mm','36 mm','직접입력']),
  ElectricalCatalogEntry(id:'cable_tray',group:'배관·트레이',name:'케이블트레이',unit:'m',
    specExamples:['W100','W200','W300','W600','직접입력']),
  ElectricalCatalogEntry(id:'ground_wire',group:'접지',name:'접지선',unit:'m',
    specExamples:['GV 16㎟','GV 25㎟','GV 50㎟','직접입력']),
  ElectricalCatalogEntry(id:'ground_rod',group:'접지',name:'접지봉',unit:'본',
    specExamples:['1.5 m','1.8 m','직접입력']),
  ElectricalCatalogEntry(id:'gauge',group:'계측·통신',name:'계측센서',unit:'대',
    specExamples:['수위계','압력계','유량계','직접입력']),
  ElectricalCatalogEntry(id:'ups',group:'비상전원',name:'UPS',unit:'대',
    specExamples:['3 kVA','5 kVA','10 kVA','직접입력']),
  ElectricalCatalogEntry(id:'generator',group:'비상전원',name:'비상발전기',unit:'대',
    specExamples:['50 kVA','100 kVA','200 kVA','직접입력']),
  ElectricalCatalogEntry(id:'lighting',group:'조명',name:'LED 조명',unit:'등',
    specExamples:['20 W','40 W','60 W','직접입력']),
];

ElectricalCatalogEntry? findElectricalCatalogEntry(String id) {
  for (final entry in electricalCatalog) {
    if (entry.id == id) return entry;
  }
  return null;
}

/// Candidates for the separately priced electrical-work screen. Candidate
/// dimensions are input aids, NOT a price list or certified design standard.
List<String> electricalWorkSpecsFor(String kindId) {
  final examples = findElectricalCatalogEntry(kindId)?.specExamples;
  if (examples == null || examples.isEmpty) return const ['직접입력'];
  return List<String>.unmodifiable({...examples, '직접입력'});
}
