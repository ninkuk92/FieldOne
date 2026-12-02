import 'dart:convert';

/// Self-contained, versioned electrical-panel survey data. Existing mechanical
/// projects and BUILD96 electrical_draft_v1_ keys are deliberately untouched.
class ElectricalPanelLine {
  const ElectricalPanelLine({
    required this.id,
    required this.kindId,
    required this.category,
    required this.label,
    required this.unit,
    this.specification = '',
    this.quantity,
    this.unitPrice,
    this.laborCoefficient,
    this.laborWage,
    this.source = '',
    this.catalogEntryId = '',
    this.catalogCode = '',
    this.catalogDate = '',
    this.included = true,
    this.note = '',
  });

  final String id;
  final String kindId;
  /// material / labor / expense; do not infer labor from material quantity.
  final String category;
  final String label;
  final String unit;
  final String specification;
  final double? quantity;
  /// Null = not quoted / not matched. It must NEVER silently become zero.
  final double? unitPrice;
  /// Optional labor basis (인/단위 × 원/인). Both fields must be supplied.
  final double? laborCoefficient;
  final double? laborWage;
  /// Manual quote ID, reviewed price-book code, or approved estimate reference.
  final String source;
  /// BUILD98: exact, explicitly user-selected price catalog reference.
  final String catalogEntryId;
  final String catalogCode;
  final String catalogDate;
  final bool included;
  final String note;

  ElectricalPanelLine copyWith({
    String? specification,
    double? quantity,
    double? unitPrice,
    double? laborCoefficient,
    double? laborWage,
    String? source,
    String? catalogEntryId,
    String? catalogCode,
    String? catalogDate,
    bool? included,
    String? note,
  }) => ElectricalPanelLine(
    id: id, kindId: kindId, category: category, label: label, unit: unit,
    specification: specification ?? this.specification,
    quantity: quantity ?? this.quantity,
    unitPrice: unitPrice ?? this.unitPrice,
    laborCoefficient: laborCoefficient ?? this.laborCoefficient,
    laborWage: laborWage ?? this.laborWage,
    source: source ?? this.source,
    catalogEntryId: catalogEntryId ?? this.catalogEntryId,
    catalogCode: catalogCode ?? this.catalogCode,
    catalogDate: catalogDate ?? this.catalogDate,
    included: included ?? this.included,
    note: note ?? this.note,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id, 'kindId': kindId, 'category': category,
    'label': label, 'unit': unit, 'specification': specification,
    'quantity': quantity, 'unitPrice': unitPrice,
    'laborCoefficient': laborCoefficient, 'laborWage': laborWage,
    'source': source, 'catalogEntryId': catalogEntryId,
    'catalogCode': catalogCode, 'catalogDate': catalogDate,
    'included': included, 'note': note,
  };

  factory ElectricalPanelLine.fromJson(Map<String, dynamic> x) {
    double? optionalNumber(dynamic value) {
      if (value == null) return null;
      if (value is! num) throw const FormatException('산출 수량·단가는 숫자여야 합니다.');
      return value.toDouble();
    }
    return ElectricalPanelLine(
      id: x['id'] as String? ?? '', kindId: x['kindId'] as String? ?? '',
      category: x['category'] as String? ?? '', label: x['label'] as String? ?? '',
      unit: x['unit'] as String? ?? '',
      specification: x['specification'] as String? ?? '',
      quantity: optionalNumber(x['quantity']),
      unitPrice: optionalNumber(x['unitPrice']),
      laborCoefficient: optionalNumber(x['laborCoefficient']),
      laborWage: optionalNumber(x['laborWage']),
      source: x['source'] as String? ?? '',
      catalogEntryId: x['catalogEntryId'] as String? ?? '',
      catalogCode: x['catalogCode'] as String? ?? '',
      catalogDate: x['catalogDate'] as String? ?? '',
      included: x['included'] as bool? ?? true,
      note: x['note'] as String? ?? '',
    );
  }
}

class ElectricalPanelRecord {
  const ElectricalPanelRecord({
    required this.id,
    required this.panelType,
    required this.name,
    required this.action,
    required this.lines,
    this.voltage = '',
    this.location = '',
  });
  final String id;
  /// hv / lv / mcc / control; defined in panel_catalog.dart.
  final String panelType;
  final String name;
  /// full / partial: informational scope, not a package-price shortcut.
  final String action;
  final String voltage;
  final String location;
  final List<ElectricalPanelLine> lines;

  ElectricalPanelRecord withLines(List<ElectricalPanelLine> next) =>
      ElectricalPanelRecord(id: id, panelType: panelType, name: name,
        action: action, voltage: voltage, location: location, lines: next);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id, 'panelType': panelType, 'name': name, 'action': action,
    'voltage': voltage, 'location': location,
    'lines': lines.map((line) => line.toJson()).toList(),
  };
  factory ElectricalPanelRecord.fromJson(Map<String, dynamic> x) =>
    ElectricalPanelRecord(
      id: x['id'] as String? ?? '',
      panelType: x['panelType'] as String? ?? '',
      name: x['name'] as String? ?? '',
      action: x['action'] as String? ?? '',
      voltage: x['voltage'] as String? ?? '',
      location: x['location'] as String? ?? '',
      lines: ((x['lines'] as List<dynamic>?) ?? <dynamic>[])
        .map((line) => ElectricalPanelLine.fromJson(
          Map<String, dynamic>.from(line as Map))).toList(),
    );
}

class ElectricalPanelCollection {
  const ElectricalPanelCollection({required this.projectId, required this.panels});
  static const int schemaVersion = 1;
  final String projectId;
  final List<ElectricalPanelRecord> panels;

  String encode() => jsonEncode(<String, dynamic>{
    'schemaVersion': schemaVersion,
    'projectId': projectId,
    'panels': panels.map((x) => x.toJson()).toList(),
  });

  factory ElectricalPanelCollection.decode(String input, String expectedProjectId) {
    final decoded = jsonDecode(input);
    if (decoded is! Map<String, dynamic> ||
        decoded['schemaVersion'] != schemaVersion ||
        decoded['projectId'] != expectedProjectId) {
      throw const FormatException('배전반 조사자료의 버전 또는 프로젝트가 다릅니다. 원본을 유지합니다.');
    }
    final raw = decoded['panels'];
    if (raw is! List) throw const FormatException('배전반 조사 목록이 유효하지 않습니다.');
    return ElectricalPanelCollection(projectId: expectedProjectId,
      panels: raw.map((x) => ElectricalPanelRecord.fromJson(
        Map<String, dynamic>.from(x as Map))).toList());
  }
}
