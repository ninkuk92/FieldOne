import 'facility_catalog.dart';

class FacilitySelection {
  const FacilitySelection({
    required this.category,
    required this.group,
    required this.item,
  });

  final String category;
  final String group;
  final String item;

  String get path => '$category > $group > $item';
}

FacilitySelection normalizeFacilitySelection({
  required String facilityType,
  required String equipmentSubtype,
  required String category,
  required String group,
  required String item,
}) {
  final normalizedCategory = facilityEquipmentCatalog.containsKey(category)
      ? category
      : legacyFacilityCategory(facilityType);
  final groups = facilityEquipmentCatalog[normalizedCategory]!;
  final legacyGroup = legacyEquipmentGroup(facilityType, equipmentSubtype);
  final normalizedGroup = groups.containsKey(group)
      ? group
      : (groups.containsKey(legacyGroup) ? legacyGroup : groups.keys.first);
  final items = groups[normalizedGroup]!;
  final legacyItem = legacyEquipmentItem(facilityType, equipmentSubtype);
  final compactItem = item.trim().replaceAll(' ', '');
  const integratedLegacyItems = <String>{
    '문비',
    '문틀',
    '권양기',
    '랙바(렉크바)',
    '랙바',
    '렉크바',
    '삽자루',
  };
  var migratedItem = item;
  if (normalizedCategory == '용배수로' && normalizedGroup == '수문류') {
    if (compactItem == '삽자루식분수문') {
      migratedItem = '삽자루분수문';
    } else if (integratedLegacyItems.contains(compactItem)) {
      migratedItem = '일체식분수문';
    }
  }
  final normalizedItem = items.contains(migratedItem)
      ? migratedItem
      : (items.contains(legacyItem)
          ? legacyItem
          : (items.contains('기타') ? '기타' : items.first));
  return FacilitySelection(
    category: normalizedCategory,
    group: normalizedGroup,
    item: normalizedItem,
  );
}

bool isStationFacility(String category) =>
    stationCategories.contains(category);

bool isGateFacility(String category) => gateCategories.contains(category);

bool isDredgingFacility(String category) => category == '기계준설';

bool isDimensionEquipment(String category, String item) =>
    (isGateFacility(category) || category == '기타 시설') &&
    dimensionEquipmentItems.contains(item);

bool isLinearEquipment(String group, String item) =>
    group == '배관류' ||
    item.contains('라인') ||
    item.contains('관로') ||
    item.contains('배관');

bool isValveEquipment(String group) => group == '밸브';

bool isHoistEquipment(String item) => item.contains('권양기');

bool isWholeGateItem(String item) {
  final normalized = item.replaceAll(' ', '');
  return normalized == '일체식분수문' ||
      normalized == '삽자루분수문' ||
      normalized == '삽자루식분수문' ||
      normalized == '급수개폐기' ||
      normalized == '기타';
}

bool isGateRepairGroup(String category, String group) =>
    gateCategories.contains(category) &&
    (group.contains('수문') ||
        group == '사통' ||
        group == '비상방류시설' ||
        group == '자동비' ||
        group == '비상비' ||
        group == '배사문' ||
        group == '전동수문');

bool isGateRepairItem(String item) =>
    item == '기타' ||
    item.contains('수문') ||
    item.contains('분수문') ||
    item.contains('문비') ||
    item.contains('문틀') ||
    item.contains('권양기') ||
    item.contains('랙바') ||
    item.contains('렉크바') ||
    item.contains('삽자루') ||
    item.contains('급수개폐기') ||
    item.contains('조봉') ||
    item.contains('각낙판');

String quantityUnitForSelection(FacilitySelection selection) {
  if (isStationFacility(selection.category)) {
    if (selection.group == '기타부속') return '개';
    return '대';
  }
  if (selection.item.contains('문비') ||
      selection.item.contains('삽자루') ||
      selection.item.contains('분수문') ||
      selection.item == '수문' ||
      selection.item.contains('방류수문') ||
      selection.item.contains('배사문') ||
      selection.item.contains('전동수문')) {
    return '문';
  }
  if (isHoistEquipment(selection.item)) return '대';
  return '개';
}

String legacySubtypeForSelection(String group, String item) =>
    isLinearEquipment(group, item) ? '배관' : '밸브';

String formatFacilityNumber(double value) {
  if (!value.isFinite) return '';
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value
      .toStringAsFixed(3)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String buildDredgingSpecification({
  required double widthM,
  required double heightM,
  required double lengthM,
}) =>
    'B=${formatFacilityNumber(widthM)}m × '
    'H=${formatFacilityNumber(heightM)}m × '
    'L=${formatFacilityNumber(lengthM)}m';

String buildSelectedEquipmentSpecification({
  required FacilitySelection selection,
  required String diameterSpec,
  required String valveDriveType,
  required double widthM,
  required double heightM,
  required String dimensionSpecification,
  required double pipeLengthM,
  required double channelLengthM,
}) {
  if (isDredgingFacility(selection.category)) {
    return '${selection.item} / '
        '${buildDredgingSpecification(widthM: widthM, heightM: heightM, lengthM: channelLengthM)}';
  }
  if (isStationFacility(selection.category)) {
    if (selection.group == '제진기' || selection.group == '컨베이어') {
      return selection.item;
    }
    final values = <String>[
      selection.item,
      diameterSpec,
      if (isValveEquipment(selection.group)) valveDriveType,
      if (isLinearEquipment(selection.group, selection.item) && pipeLengthM > 0)
        'L=${formatFacilityNumber(pipeLengthM)}m',
    ].where((value) => value.trim().isNotEmpty);
    return values.join(' / ');
  }
  if (isDimensionEquipment(selection.category, selection.item)) {
    return '${selection.item} / $dimensionSpecification';
  }
  return selection.item;
}

String buildSelectedReportSpecification({
  required FacilitySelection selection,
  required String equipmentSpecification,
  required int quantity,
  required double pipeLengthM,
  required double widthM,
  required double heightM,
  required double channelLengthM,
}) {
  if (isDredgingFacility(selection.category)) {
    final specification = buildDredgingSpecification(
      widthM: widthM,
      heightM: heightM,
      lengthM: channelLengthM,
    );
    final volume = widthM * heightM * channelLengthM;
    return volume > 0
        ? '$specification / 준설량 ${formatFacilityNumber(volume)}㎥'
        : specification;
  }
  if (isLinearEquipment(selection.group, selection.item)) {
    return pipeLengthM > 0
        ? equipmentSpecification
        : '$equipmentSpecification / 길이 미입력';
  }
  final unit = quantityUnitForSelection(selection);
  return '$equipmentSpecification / $quantity$unit';
}

String buildSelectedEquipmentNotes({
  required FacilitySelection selection,
  required String equipmentSpecification,
  required double hoistCapacityTon,
  required String notes,
}) {
  final itemPrefix = '${selection.item} / ';
  final details = equipmentSpecification.startsWith(itemPrefix)
      ? equipmentSpecification.substring(itemPrefix.length)
      : equipmentSpecification == selection.item
          ? ''
          : equipmentSpecification;
  return <String>[
    selection.path,
    if (details.isNotEmpty) details,
    if (isHoistEquipment(selection.item) && hoistCapacityTon > 0)
      '렉크형권양기 ${formatFacilityNumber(hoistCapacityTon)}톤',
    if (notes.trim().isNotEmpty) notes.trim(),
  ].join(' / ');
}

String notesLabelForSelection(FacilitySelection selection) {
  if (isDredgingFacility(selection.category)) return '준설 구간·퇴적 상태 / 비고';
  if (isStationFacility(selection.category)) return '설비 형식·재질 / 비고';
  return '시설물 세부사항 / 비고';
}
