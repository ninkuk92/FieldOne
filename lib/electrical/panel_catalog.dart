import 'panel_models.dart';

/// Review slots, not a priced bill of quantities or verified standard item.
/// Never supply fabricated standard labor coefficients or material prices.
class PanelLineTemplate {
  const PanelLineTemplate(this.id, this.category, this.label, this.unit);
  final String id;
  final String category;
  final String label;
  final String unit;
}

const panelComponentCatalog = <PanelLineTemplate>[
  PanelLineTemplate('enclosure', 'material', '함체·도어·베이스', '면'),
  PanelLineTemplate('busbar', 'material', '모선·모선가공', '식'),
  PanelLineTemplate('insulator', 'material', '애자·절연부속', '식'),
  PanelLineTemplate('hv_breaker', 'material', '고압 차단기·개폐기(VCB/LBS 등)', '대'),
  PanelLineTemplate('lv_breaker', 'material', '저압 차단기(ACB 등)', '대'),
  PanelLineTemplate('mccb', 'material', '배선용차단기(MCCB)', '개'),
  PanelLineTemplate('ct_pt_mof', 'material', 'CT·PT·MOF', '식'),
  PanelLineTemplate('meter', 'material', '계기·표시기', '대'),
  PanelLineTemplate('relay', 'material', '보호계전기', '대'),
  PanelLineTemplate('contactor', 'material', '전자접촉기', '대'),
  PanelLineTemplate('overload', 'material', '과부하계전기', '대'),
  PanelLineTemplate('starter', 'material', '리액터·기동장치', '식'),
  PanelLineTemplate('inverter', 'material', '인버터·소프트스타터', '대'),
  PanelLineTemplate('plc', 'material', 'PLC·통신모듈', '식'),
  PanelLineTemplate('terminal', 'material', '단자대·덕트·내부배선', '식'),
  PanelLineTemplate('assembly', 'labor', '제작·조립 노무', '면'),
  PanelLineTemplate('installation', 'labor', '반 설치 노무', '면'),
  PanelLineTemplate('termination', 'labor', '현장 결선 노무', '면'),
  PanelLineTemplate('commissioning', 'labor', '설정·시험·시운전 노무', '면'),
  PanelLineTemplate('removal', 'labor', '기존 설비 철거 노무', '면'),
  PanelLineTemplate('transport', 'expense', '운반·양중 경비', '식'),
];

const panelTypeLabels = <String, String>{
  'hv': '고압반', 'lv': '저압반', 'mcc': 'MCC·기동반', 'control': 'PLC·제어반',
};

const panelRecommendedKinds = <String, List<String>>{
  'hv': <String>['enclosure', 'busbar', 'insulator', 'hv_breaker',
    'ct_pt_mof', 'meter', 'relay', 'terminal'],
  'lv': <String>['enclosure', 'busbar', 'lv_breaker', 'meter',
    'relay', 'terminal'],
  'mcc': <String>['enclosure', 'busbar', 'lv_breaker', 'contactor',
    'overload', 'terminal'],
  'control': <String>['enclosure', 'plc', 'meter', 'terminal'],
};
const panelWorkKinds = <String>[
  'assembly', 'installation', 'termination',
  'commissioning', 'removal', 'transport',
];

PanelLineTemplate? getPanelLineTemplate(String id) {
  for (final t in panelComponentCatalog) {
    if (t.id == id) return t;
  }
  return null;
}

/// All quantities and unit prices remain unset until a field surveyor reviews
/// actual components. Extra starter / inverter lines are added deliberately.
List<ElectricalPanelLine> buildPanelReviewLines(String type, String action) {
  if (!panelTypeLabels.containsKey(type)) throw ArgumentError.value(type, 'type');
  if (action != 'full' && action != 'partial') {
    throw ArgumentError.value(action, 'action');
  }
  if (action == 'partial') return <ElectricalPanelLine>[];
  final ids = <String>[...panelRecommendedKinds[type]!, ...panelWorkKinds];
  return ids.map((kindId) {
    final template = getPanelLineTemplate(kindId)!;
    return ElectricalPanelLine(
      id: 'default_$kindId', kindId: kindId,
      category: template.category, label: template.label, unit: template.unit,
    );
  }).toList();
}

/// Multi-component preset is a checklist only; never a single whole-panel
/// material price, and never a quantity/price coefficient auto-approval.
