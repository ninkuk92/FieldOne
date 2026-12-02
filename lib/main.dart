import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel/excel.dart' as xls;
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as path_util;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xml/xml.dart';

import 'cover_template_logo_asset.dart';
import 'catalog_search_dialog.dart';
import 'discipline_report.dart';
import 'discipline_export_adapter.dart';
import 'estimate_preview_page.dart';
import 'krc_excel_standard.dart';
import 'reference_docs_page.dart';
import 'facility_catalog.dart';
import 'facility_logic.dart';
import 'facility_selection_fields.dart';
import 'electrical/electrical_ui.dart';
import 'building/building_ui.dart';
import 'review/review_ui.dart';
import 'hwpx_exporter.dart';
import 'kakao_satellite_map_page.dart';
import 'kakao_map_service.dart';
import 'photo_storage.dart';
import 'survey_location_map.dart';
import 'android_file_opener.dart';
import 'price_catalog.dart';
import 'pump_repair_catalog.dart';
import 'fieldone_web_page.dart';
import 'update/fieldone_update_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Preserve Flutter's default error report, and add a searchable prefix in
  // Android Logcat for errors that cannot be diagnosed from the red screen.
  final previousFlutterErrorHandler = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    debugPrint('[FIELDONE_RUNTIME_ERROR] ${details.exceptionAsString()}');
    if (details.stack != null) {
      debugPrintStack(
        label: '[FIELDONE_RUNTIME_STACK]',
        stackTrace: details.stack,
        maxFrames: 100,
      );
    }
    if (previousFlutterErrorHandler != null) {
      previousFlutterErrorHandler(details);
    } else {
      FlutterError.presentError(details);
    }
  };
  runApp(const FieldReportApp());
}

class FieldReportApp extends StatelessWidget {
  const FieldReportApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: '필드원 | FieldOne',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF163E68),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          isDense: true,
        ),
      ),
      home: const ProjectListPage(),
    );
  }
}

class EstimateSnapshot {
  EstimateSnapshot({
    required this.id,
    required this.createdAt,
    required this.title,
    required this.items,
  });

  final String id;
  final DateTime createdAt;
  final String title;
  final List<EstimateItem> items;

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'title': title,
        'items': items.map((item) => item.toJson()).toList(),
      };

  factory EstimateSnapshot.fromJson(Map<String, dynamic> json) =>
      EstimateSnapshot(
        id: json['id'] as String? ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
        title: json['title'] as String? ?? '',
        items: (json['items'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map((item) =>
                EstimateItem.fromJson(Map<String, dynamic>.from(item)))
            .toList(),
      );
}

String _branchInputName(String value) {
  var normalized = value.trim();
  if (normalized.endsWith('지사장')) {
    normalized = normalized.substring(0, normalized.length - 3);
  } else if (normalized.endsWith('지사')) {
    normalized = normalized.substring(0, normalized.length - 2);
  }
  return normalized.trim();
}

String _branchRecipientName(String value) {
  final branch = _branchInputName(value);
  return branch.isEmpty ? '○○지사장' : '$branch지사장';
}

class Project {
  Project({
    required this.id,
    required this.title,
    required this.tripDate,
    this.purpose = '시설물 점검 및 민원처리',
    this.area = '',
    this.reporter = '',
    this.department = '',
    this.summary = '',
    this.estimateCoverTitle = '',
    this.reportTemplateId = 'R01',
    this.approvalRole1 = '담당',
    this.approvalRole2 = '부장',
    this.approvalRole3 = '지사장',
    this.approvalRole2Delegated = true,
    this.cooperatorEnabled = false,
    this.cooperatorName = '',
    List<SiteRecord>? sites,
    List<EstimateItem>? estimateItems,
    this.estimateInitialized = false,
    this.estimateEngineVersion = 0,
    this.estimateCreatedAt,
    List<EstimateSnapshot>? estimateHistory,
  })  : sites = sites ?? [],
        estimateItems = estimateItems ?? [],
        estimateHistory = estimateHistory ?? [];

  final String id;
  String title;
  DateTime tripDate;
  String purpose;
  String area;
  String reporter;
  String department;
  String summary;
  String estimateCoverTitle;
  /// R01: original; R02: brief (one facility per page); R03: batch report.
  String reportTemplateId;
  // R01: editable approval titles and an optional cooperation signature line.
  String approvalRole1;
  String approvalRole2;
  String approvalRole3;
  // Existing seven R01 templates mark delegation under the middle (부장) column.
  bool approvalRole2Delegated;
  bool cooperatorEnabled;
  String cooperatorName;
  final List<SiteRecord> sites;
  final List<EstimateItem> estimateItems;
  bool estimateInitialized;
  int estimateEngineVersion;
  DateTime? estimateCreatedAt;
  final List<EstimateSnapshot> estimateHistory;

  String get branchName => _branchInputName(department);
  String get reportRecipient => _branchRecipientName(department);

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'tripDate': tripDate.toIso8601String(),
    'purpose': purpose,
    'area': area,
    'reporter': reporter,
    'department': department,
    'summary': summary,
    'estimateCoverTitle': estimateCoverTitle,
    'reportTemplateId': reportTemplateId,
    'approvalRole1': approvalRole1,
    'approvalRole2': approvalRole2,
    'approvalRole3': approvalRole3,
    'approvalRole2Delegated': approvalRole2Delegated,
    'cooperatorEnabled': cooperatorEnabled,
    'cooperatorName': cooperatorName,
    'sites': sites.map((e) => e.toJson()).toList(),
    'estimateInitialized': estimateInitialized,
    'estimateEngineVersion': estimateEngineVersion,
    'estimateCreatedAt': estimateCreatedAt?.toIso8601String(),
    'estimateHistory': estimateHistory.map((item) => item.toJson()).toList(),
    'estimateItems': estimateItems.map((item) => item.toJson()).toList(),
  };

  factory Project.fromJson(Map<String, dynamic> json) => Project(
    id: json['id'] as String,
    title: json['title'] as String? ?? '',
    tripDate:
        DateTime.tryParse(json['tripDate'] as String? ?? '') ?? DateTime.now(),
    purpose: json['purpose'] as String? ?? '',
    area: json['area'] as String? ?? '',
    reporter: json['reporter'] as String? ?? '',
    department: json['department'] as String? ?? '',
    summary: json['summary'] as String? ?? '',
    estimateCoverTitle: json['estimateCoverTitle'] as String? ?? '',
    reportTemplateId: const <String>{'R01','R02','R03'}.contains(json['reportTemplateId'])
        ? json['reportTemplateId'] as String : 'R01',
    approvalRole1: json['approvalRole1'] as String? ?? '담당',
    approvalRole2: json['approvalRole2'] as String? ?? '부장',
    approvalRole3: json['approvalRole3'] as String? ?? '지사장',
    approvalRole2Delegated: json['approvalRole2Delegated'] as bool? ?? true,
    cooperatorEnabled: json['cooperatorEnabled'] as bool? ?? false,
    cooperatorName: json['cooperatorName'] as String? ?? '',
    sites: (json['sites'] as List<dynamic>? ?? [])
        .map((e) => SiteRecord.fromJson(e as Map<String, dynamic>))
        .toList(),
    estimateInitialized: json['estimateInitialized'] as bool? ?? false,
    estimateEngineVersion:
        (json['estimateEngineVersion'] as num?)?.toInt() ?? 0,
    estimateCreatedAt:
        DateTime.tryParse(json['estimateCreatedAt'] as String? ?? ''),
    estimateHistory: (json['estimateHistory'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) =>
            EstimateSnapshot.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
    estimateItems: (json['estimateItems'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => EstimateItem.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
  );
}

const int _maxPhotoSheetsPerSite = 30;
const int _maxAdditionalPhotosPerSite = (_maxPhotoSheetsPerSite - 1) * 2;

class AdditionalPhoto {
  AdditionalPhoto({
    required this.id,
    this.path = '',
    this.caption = '',
  });

  final String id;
  String path;
  String caption;

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'caption': caption,
  };

  factory AdditionalPhoto.fromJson(Map<String, dynamic> json) =>
      AdditionalPhoto(
        id: json['id'] as String? ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        path: json['path'] as String? ?? '',
        caption: _migratedPhotoCaption(json['caption']),
      );
}

String _migratedPhotoCaption(Object? value) {
  final caption = value?.toString().trim() ?? '';
  return caption == '시설물 상세' ? '' : caption;
}

String _formatCompactNumber(double value) {
  if (!value.isFinite) return '';
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value
      .toStringAsFixed(3)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String _normalizeDiameterSpec(
  String raw, {
  double fallbackMeters = 0,
}) {
  final cleaned = raw
      .trim()
      .toUpperCase()
      .replaceAll(RegExp(r'\s+'), '');
  final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(cleaned);
  if (match != null) {
    final value = double.tryParse(match.group(1) ?? '');
    if (value != null && value > 0) {
      return 'D${_formatCompactNumber(value)}';
    }
  }

  final fallbackMm = fallbackMeters * 1000;
  if (fallbackMm > 0) {
    return 'D${_formatCompactNumber(fallbackMm)}';
  }
  return '';
}

double _diameterSpecToMeters(String value) {
  final match = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(value);
  final millimeters = double.tryParse(match?.group(1) ?? '');
  if (millimeters == null || millimeters <= 0) return 0;
  return millimeters / 1000;
}

const Set<String> _gateDimensionTypes = <String>{
  '용배수로_제수문·방수문',
  '보_배사문',
  '보_전동수문',
};

String _migratedActionPlan(Map<String, dynamic> json) {
  final value = json['actionPlan'] as String? ?? '교체';
  return value == '철거 후 교체' ? '교체' : value;
}

bool _migratedDemolitionOption(Map<String, dynamic> json) {
  if (json.containsKey('includeDemolition')) {
    return json['includeDemolition'] as bool? ?? false;
  }
  return (json['actionPlan'] as String? ?? '').contains('철거');
}

String _migratedHoistType(Map<String, dynamic> json) => '렉크형';

double _migratedHoistCapacity(Map<String, dynamic> json) {
  final value = (json['hoistCapacityTon'] as num?)?.toDouble() ?? 0.5;
  if (value <= 0.5) return 0.5;
  if (value <= 0.8) return 0.8;
  return value < 1 ? 1 : value;
}

String _migratedGateRepairScope(Map<String, dynamic> json) {
  final value = (json['gateRepairScope'] as String? ?? '').trim();
  if (value == '전체교체' || value == '부분보수') return value;
  final legacyItem = (json['equipmentItem'] as String? ?? '')
      .trim()
      .replaceAll(' ', '');
  const legacyPartialComponents = <String>{
    '문비',
    '문틀',
    '권양기',
    '랙바(렉크바)',
    '랙바',
    '렉크바',
    '삽자루',
  };
  if (legacyPartialComponents.contains(legacyItem)) return '부분보수';
  final selection = normalizeFacilitySelection(
    facilityType: json['facilityType'] as String? ?? '용배수로_제수문·방수문',
    equipmentSubtype: json['equipmentSubtype'] as String? ?? '밸브',
    category: json['facilityCategory'] as String? ?? '',
    group: json['equipmentGroup'] as String? ?? '',
    item: json['equipmentItem'] as String? ?? '',
  );
  if (isGateRepairGroup(selection.category, selection.group) &&
      isGateRepairItem(selection.item) &&
      !isWholeGateItem(selection.item)) {
    return '부분보수';
  }
  return '전체교체';
}

String _normalizeGateType(String value) {
  final normalized = value.trim().replaceAll(' ', '');
  if (normalized == '삽자루식분수문' || normalized == '삽자루분수문') {
    return '삽자루분수문';
  }
  return value.trim();
}

String _normalizeGateMaterial(String value) =>
    value.trim().toUpperCase() == 'SS' ? 'SS' : 'STS';

class SiteRecord {
  SiteRecord({
    required this.id,
    this.locationNo = '',
    this.facilityName = '',
    this.address = '',
    this.facilityType = '용배수로_제수문·방수문',
    this.facilityCategory = '',
    this.equipmentGroup = '',
    this.equipmentItem = '',
    this.customEquipmentItem = '',
    this.widthM = 1,
    this.heightM = 1,
    this.channelLengthM = 0,
    this.quantity = 1,
    this.hoistCapacityTon = 0.5,
    this.hoistType = '렉크형',
    this.gateRepairScope = '전체교체',
    this.gateReplacementType = '일체식분수문',
    String gateMaterial = 'STS',
    String? gateSurveyMaterial,
    String? gateRepairMaterial,
    this.gateMaterialCombination = '',
    List<String>? gateRepairComponents,
    this.gateCustomRepairComponent = '',
    List<String>? stationRepairComponents,
    this.stationCustomRepairComponent = '',
    List<String>? pumpRepairProcesses,
    this.useCeilingCrane = false,
    this.operationStatus = '작동불가',
    this.waterTightness = '지수불가',
    this.valveSealStatus = '미점검',
    this.vacuumPumpStatus = '미점검',
    this.urgency = false,
    this.actionPlan = '교체',
    this.includeDemolition = false,
    this.guardian = '',
    this.complainant = '',
    this.repairOpinion = '',
    this.inspectionDetails = '',
    this.notes = '',
    this.photo1Path = '',
    this.photo2Path = '',
    this.photo1Caption = '위치도',
    this.photo2Caption = '',
    this.mapLongitude,
    this.mapLatitude,
    this.mapZoomLevel = 4,
    this.mapMatchedAddress = '',
    this.mapStyle = 'HYBRID',
    this.mapRendererVersion = 0,
    this.dimensionUnit = 'm',
    this.equipmentSubtype = '밸브',
    this.diameterSpec = '',
    this.valveDriveType = '수동식',
    this.valveStageType = '미지정',
    this.valveReplacementScope = '전체 교체',
    this.pipeLengthM = 0,
    this.pumpPowerKw = 0,
    this.pumpPoleCount = 0,
    this.pumpFlowM3h = 0,
    this.pumpHeadM = 0,
    this.pumpStageType = '미지정',
    this.equipmentMaterial = 'SS',
    this.installationLocation = '옥외',
    this.conveyorLengthM = 0,
    this.conveyorPowerKw = 0,
    this.rakeStageType = '미지정',
    this.diverWorkReviewRequired = true,
    this.levelGaugeType = '초음파',
    this.levelGaugeForm = '일체형',
    this.levelGaugeRangeM = 6,
    this.levelGaugeChannels = 1,
    this.gateSealType = 'P형',
    this.gateSealUnitWeightKgM = 0,
    this.equipmentWeightTon = 0,
    this.wireRopeDiameterMm = 0,
    this.wireRopeLengthM = 0,
    List<AdditionalPhoto>? additionalPhotos,
  })  : gateSurveyMaterial = _normalizeGateMaterial(
          gateSurveyMaterial ?? gateMaterial,
        ),
        gateRepairMaterial = _normalizeGateMaterial(
          gateRepairMaterial ?? gateMaterial,
        ),
        gateRepairComponents = gateRepairComponents ?? [],
        stationRepairComponents = stationRepairComponents ?? [],
        pumpRepairProcesses = pumpRepairProcesses ?? [],
        additionalPhotos = additionalPhotos ?? [];

  final String id;
  String locationNo;
  String facilityName;
  String address;
  String facilityType;
  String facilityCategory;
  String equipmentGroup;
  String equipmentItem;
  String customEquipmentItem;
  double widthM;
  double heightM;
  double channelLengthM;
  int quantity;
  double hoistCapacityTon;
  String hoistType;
  String gateRepairScope;
  String gateReplacementType;
  String gateSurveyMaterial;
  String gateRepairMaterial;
  String gateMaterialCombination;

  // BUILD83: gateMaterial은 기존 저장자료/기존 로직 호환용 별칭이다.
  // 자동 내역서는 항상 보수재질(gateRepairMaterial)을 기준으로 산정한다.
  String get gateMaterial => gateRepairMaterial;
  set gateMaterial(String value) {
    gateRepairMaterial = _normalizeGateMaterial(value);
  }
  final List<String> gateRepairComponents;
  String gateCustomRepairComponent;
  final List<String> stationRepairComponents;
  String stationCustomRepairComponent;
  final List<String> pumpRepairProcesses;
  bool useCeilingCrane;
  String operationStatus;
  String waterTightness;
  String valveSealStatus;
  String vacuumPumpStatus;
  bool urgency;
  String actionPlan;
  bool includeDemolition;
  String guardian;
  String complainant;
  String repairOpinion;
  String inspectionDetails;
  String notes;
  String photo1Path;
  String photo2Path;
  String photo1Caption;
  String photo2Caption;
  double? mapLongitude;
  double? mapLatitude;
  int mapZoomLevel;
  String mapMatchedAddress;
  String mapStyle;
  int mapRendererVersion;
  String dimensionUnit;
  String equipmentSubtype;
  String diameterSpec;
  String valveDriveType;
  String valveStageType;
  /// 본체·구동부의 부분교체 여부를 별도로 보존한다.
  String valveReplacementScope;
  double pipeLengthM;
  double pumpPowerKw;
  int pumpPoleCount;
  double pumpFlowM3h;
  double pumpHeadM;
  String pumpStageType;
  String equipmentMaterial;
  String installationLocation;
  double conveyorLengthM;
  double conveyorPowerKw;
  String rakeStageType;
  bool diverWorkReviewRequired;
  String levelGaugeType;
  String levelGaugeForm;
  double levelGaugeRangeM;
  int levelGaugeChannels;
  String gateSealType;
  double gateSealUnitWeightKgM;
  double equipmentWeightTon;
  double wireRopeDiameterMm;
  double wireRopeLengthM;
  final List<AdditionalPhoto> additionalPhotos;

  String get effectiveFacilityCategory => facilityCategory.trim().isNotEmpty
      ? facilityCategory.trim()
      : legacyFacilityCategory(facilityType);

  String get effectiveEquipmentGroup => equipmentGroup.trim().isNotEmpty
      ? equipmentGroup.trim()
      : legacyEquipmentGroup(facilityType, equipmentSubtype);

  String get catalogEquipmentItem => equipmentItem.trim().isNotEmpty
      ? equipmentItem.trim()
      : legacyEquipmentItem(facilityType, equipmentSubtype);

  String get effectiveEquipmentItem =>
      catalogEquipmentItem == '기타' && customEquipmentItem.trim().isNotEmpty
          ? customEquipmentItem.trim()
          : catalogEquipmentItem;

  FacilitySelection get facilitySelection => FacilitySelection(
        category: effectiveFacilityCategory,
        group: effectiveEquipmentGroup,
        item: catalogEquipmentItem,
      );

  String get componentPath => facilitySelection.path;

  bool get usesDredgingDimensions =>
      isDredgingFacility(effectiveFacilityCategory);

  bool get usesGateDimensions =>
      _gateDimensionTypes.contains(facilityType) ||
      isGateFacility(effectiveFacilityCategory);

  bool get usesDiameterSpecification {
    if (facilityType == '양수장_펌프' ||
        facilityType == '양수장_밸브·관로') {
      return true;
    }
    if (!isStationFacility(effectiveFacilityCategory)) return false;
    return const <String>{
      '주펌프',
      '보조펌프',
      '밸브',
      '기타부속',
      '배관류',
    }.contains(effectiveEquipmentGroup);
  }

  bool get usesComponentDimensions {
    if (facilityCategory.trim().isEmpty) return usesGateDimensions;
    return isDimensionEquipment(
      effectiveFacilityCategory,
      effectiveEquipmentItem,
    );
  }

  bool get usesLinearLength => isLinearEquipment(
        effectiveEquipmentGroup,
        effectiveEquipmentItem,
      ) ||
      (facilityCategory.trim().isEmpty && equipmentSubtype == '배관');

  bool get usesValveDrive =>
      isValveEquipment(effectiveEquipmentGroup) ||
      (facilityCategory.trim().isEmpty &&
          facilityType == '양수장_밸브·관로' &&
          equipmentSubtype != '배관');

  bool get usesValveStageSpecification =>
      usesValveDrive &&
      valveDriveType == '전동식' &&
      effectiveEquipmentItem.contains('접형변');

  bool get usesHoistCapacity =>
      isHoistEquipment(effectiveEquipmentItem) ||
      (usesGateRepairScope &&
          _normalizeGateType(gateWorkItem) == '일체식분수문');

  bool get usesGateRepairScope =>
      isGateRepairGroup(
        effectiveFacilityCategory,
        effectiveEquipmentGroup,
      ) &&
      isGateRepairItem(catalogEquipmentItem);

  bool get isWholeGateReplacement =>
      usesGateRepairScope && gateRepairScope == '전체교체';

  String get gateWorkItem => isWholeGateReplacement
      ? _normalizeGateType(gateReplacementType)
      : _normalizeGateType(effectiveEquipmentItem);

  String get effectiveGateMaterialCombination =>
      gateRepairMaterial == 'STS' ? 'STS,STS' : 'SS,STS';

  String get gateMaterialDisplay => gateRepairMaterial;

  bool get isPumpEquipment =>
      effectiveEquipmentItem.contains('펌프') || facilityType == '양수장_펌프';

  bool get isTrashRakeEquipment =>
      effectiveEquipmentGroup == '제진기' ||
      effectiveEquipmentItem.contains('제진기');

  bool get isConveyorEquipment =>
      effectiveEquipmentGroup == '컨베이어' ||
      effectiveEquipmentItem.contains('컨베이어');

  bool get isPipeFittingEquipment => <String>{
        '플랜지', '엘보', '티', '이경티', '레듀샤', '후렌지고무패킹',
      }.any((value) => effectiveEquipmentItem.replaceAll(' ', '').contains(value.replaceAll(' ', '')));

  bool get isAutoDetachmentEquipment =>
      effectiveEquipmentItem.replaceAll(' ', '').contains('자동탈착장치');

  bool get isLevelGaugeEquipment =>
      effectiveEquipmentGroup == '수위계' &&
      (effectiveEquipmentItem.contains('수위계') || effectiveEquipmentItem == '자동수위계');

  bool get isStrainerEquipment =>
      effectiveEquipmentItem.replaceAll(' ', '').contains('스트레이너');

  bool get isServiceSteelPipeEquipment {
    final item = effectiveEquipmentItem.replaceAll(' ', '');
    return item.contains('봉수라인') || item.contains('드레인배관');
  }

  bool get isOverheadCraneEquipment {
    final item = effectiveEquipmentItem.replaceAll(' ', '');
    return item.contains('천장주행크레인') || item.contains('천정주행기중기') ||
        item.contains('천장크레인') || item.contains('천정크레인');
  }

  bool get isReducerEquipment =>
      effectiveEquipmentItem.replaceAll(' ', '').contains('감속기');

  bool get usesStationRepairChecklist =>
      actionPlan == '보수' &&
      isStationFacility(effectiveFacilityCategory) &&
      (isTrashRakeEquipment || isConveyorEquipment || isOverheadCraneEquipment);

  List<String> get stationRepairOptions {
    final item = effectiveEquipmentItem.replaceAll(' ', '');
    if (item.contains('로타리') && item.contains('제진기')) {
      return const <String>[
        '레이크',
        '구동모터',
        '스프라켓',
        '체인류',
        '안전난간 및 발판',
        '기타(직접입력)',
      ];
    }
    if (item.contains('유압') && item.contains('제진기')) {
      return const <String>[
        '유압센서',
        '유압유',
        '제어판넬',
        '자동PLC',
        '기타(직접입력)',
      ];
    }
    if (item.contains('컨베이어')) {
      return const <String>[
        '풀코드스위치',
        '벨트',
        '베어링',
        '가이드앵글',
        '모터풀리',
        '구동모터',
        '감속기',
        '기타(직접입력)',
      ];
    }
    if (isOverheadCraneEquipment) {
      return const <String>[
        '와이어로프',
        '기타(직접입력)',
      ];
    }
    return const <String>[];
  }

  List<String> get effectiveStationRepairComponents {
    if (!usesStationRepairChecklist) return const <String>[];
    final allowed = stationRepairOptions.toSet();
    final result = <String>[];
    for (final raw in stationRepairComponents) {
      final value = raw.trim();
      if (!allowed.contains(value)) continue;
      if (value == '기타(직접입력)') {
        final custom = stationCustomRepairComponent.trim();
        result.add(custom.isEmpty ? '기타' : custom);
      } else {
        result.add(value);
      }
    }
    return result.toSet().toList(growable: false);
  }

  String get stationRepairChecklistText {
    if (!usesStationRepairChecklist) return '';
    final selected = stationRepairComponents.toSet();
    final checks = stationRepairOptions.map((option) {
      final label = option == '기타(직접입력)' &&
              stationCustomRepairComponent.trim().isNotEmpty
          ? '기타(${stationCustomRepairComponent.trim()})'
          : option;
      return '${selected.contains(option) ? '☑' : '☐'} $label';
    }).join(' / ');
    return '보수품목: $checks';
  }

  List<String> get gateRepairOptions {
    final item = _normalizeGateType(catalogEquipmentItem);
    if (item.contains('권양기')) {
      return const <String>['권양기'];
    }
    if (item == '일체식분수문' ||
        item == '문비' ||
        item == '문틀' ||
        item.contains('렉크') ||
        item.contains('랙바')) {
      return const <String>['문비', '문틀', '권양기', '렉크바', '지수고무', '기타(직접입력)'];
    }
    if (item == '삽자루분수문') {
      return const <String>['문비', '손잡이', '기타(직접입력)'];
    }
    if (item == '급수개폐기') {
      return const <String>['급수개폐기', '기타(직접입력)'];
    }
    return const <String>['기타(직접입력)'];
  }

  List<String> get effectiveGateRepairComponents {
    if (!usesGateRepairScope || isWholeGateReplacement) return const <String>[];
    final allowed = gateRepairOptions.toSet();
    final result = <String>[];
    for (final raw in gateRepairComponents) {
      final value = raw.trim();
      if (!allowed.contains(value)) continue;
      if (value == '기타(직접입력)') {
        final custom = gateCustomRepairComponent.trim();
        result.add(custom.isEmpty ? '기타' : custom);
      } else {
        result.add(value);
      }
    }
    if (result.isNotEmpty) return result.toSet().toList(growable: false);

    // 구버전 데이터는 세부품목 자체가 문비·문틀·권양기·렉크바로
    // 저장되어 있다. 부분보수 선택값이 비어 있으면 목록의 첫 항목으로
    // 바꾸지 말고 기존 세부품목을 그대로 보수 대상으로 승계한다.
    final legacyItem = catalogEquipmentItem.trim().replaceAll(' ', '');
    if (legacyItem.contains('문틀')) return const <String>['문틀'];
    if (legacyItem.contains('권양기')) return const <String>['권양기'];
    if (legacyItem.contains('렉크') || legacyItem.contains('랙바')) {
      return const <String>['렉크바'];
    }
    if (legacyItem.contains('손잡이')) return const <String>['손잡이'];
    if (legacyItem.contains('문비') || legacyItem == '삽자루') {
      return const <String>['문비'];
    }
    if (legacyItem.contains('급수개폐기')) {
      return const <String>['급수개폐기'];
    }

    final first = gateRepairOptions.first;
    return <String>[first == '기타(직접입력)' ? '기타' : first];
  }

  String get gateRepairChecklistText {
    if (!usesGateRepairScope) return '';
    if (isWholeGateReplacement) {
      return '조사재질: $gateSurveyMaterial / 보수재질: $gateRepairMaterial / 보수범위: 전체교체 / ☑ ${_normalizeGateType(gateReplacementType)}';
    }
    final selected = gateRepairComponents.toSet();
    final checks = gateRepairOptions.map((option) {
      final label = option == '기타(직접입력)' &&
              gateCustomRepairComponent.trim().isNotEmpty
          ? '기타(${gateCustomRepairComponent.trim()})'
          : option;
      return '${selected.contains(option) ? '☑' : '☐'} $label';
    }).join(' / ');
    return '조사재질: $gateSurveyMaterial / 보수재질: $gateRepairMaterial / 보수범위: 부분보수 / $checks';
  }

  String get reportInspectionTarget {
    if (isPumpEquipment) return '펌프구분: $effectiveEquipmentItem';
    return usesGateRepairScope
        ? _normalizeGateType(gateWorkItem)
        : effectiveEquipmentItem;
  }

  String get reportInspectionResult {
    if (usesGateRepairScope) {
      final scope = isWholeGateReplacement
          ? '전체교체'
          : '부분보수: ${effectiveGateRepairComponents.join(', ')}';
      return <String>[
        '조사재질: $gateSurveyMaterial',
        '보수재질: $gateRepairMaterial',
        scope,
        dimensionSpecification,
        if (usesHoistCapacity)
          '렉크형 ${_formatCompactNumber(hoistCapacityTon)}톤',
      ].where((value) => value.trim().isNotEmpty).join(' / ');
    }
    if (isPumpEquipment) {
      return <String>[
        pumpReportSpecification,
        '$quantity대',
        if (actionPlan == '보수' && effectivePumpRepairProcesses.isNotEmpty)
          '보수: ${effectivePumpRepairProcesses.join(', ')}',
      ].where((value) => value.trim().isNotEmpty).join(' / ');
    }
    if (usesStationRepairChecklist) {
      return '부분보수: ${effectiveStationRepairComponents.join(', ')}';
    }
    if (usesDredgingDimensions) {
      return '$effectiveEquipmentItem / $dredgingSpecification / '
          '${_formatCompactNumber(dredgingVolumeM3)}㎥';
    }
    return reportSpecification;
  }

  String get reportInspectionNotes {
    return <String>[
      if (facilityCategory.trim().isNotEmpty && !isPumpEquipment) componentPath,
      inspectionDetails.trim(),
      if (!usesDredgingDimensions && operationStatus.trim().isNotEmpty)
        '동작: ${operationStatus.trim()}',
      if (!usesDredgingDimensions && waterTightness.trim().isNotEmpty)
        '상태: ${waterTightness.trim()}',
      if ((isPumpEquipment || usesValveDrive) && valveSealStatus != '미점검')
        '밸브 지수: $valveSealStatus',
      if (isPumpEquipment && vacuumPumpStatus != '미점검')
        '진공펌프 진공: $vacuumPumpStatus',
      if (actionPlan.trim().isNotEmpty) '조치: ${actionPlan.trim()}',
      if (urgency) '긴급',
      if (guardian.trim().isNotEmpty) '감시원: ${guardian.trim()}',
      if (complainant.trim().isNotEmpty) '민원인: ${complainant.trim()}',
      if (repairOpinion.trim().isNotEmpty) '보수의견: ${repairOpinion.trim()}',
      if (notes.trim().isNotEmpty) '비고: ${notes.trim()}',
    ].where((value) => value.trim().isNotEmpty).join(' / ');
  }

  double get pumpFlowM3min => pumpFlowM3h / 60;

  set pumpFlowM3min(double value) {
    pumpFlowM3h = value > 0 ? value * 60 : 0;
  }

  String get pumpFlowSpecification {
    if (pumpFlowM3h <= 0) return '';
    return 'Q=${_formatCompactNumber(pumpFlowM3min)}㎥/min '
        '(${_formatCompactNumber(pumpFlowM3h)}㎥/h = '
        '${_formatCompactNumber(pumpFlowM3h)}CMH)';
  }


  /// 출장복명서에 표시하는 펌프 제원은 현장 확인에 필요한 값만 간단히 표기한다.
  /// 적산 내부 계산은 기존처럼 m³/h(CMH) 값을 유지한다.
  String get pumpReportSpecification => <String>[
        normalizedDiameterSpec,
        if (pumpPowerKw > 0) '${_formatCompactNumber(pumpPowerKw)}kW',
        if (pumpPoleCount > 0) '${pumpPoleCount}P',
        if (pumpHeadM > 0) 'H=${_formatCompactNumber(pumpHeadM)}m',
        if (pumpStageType != '미지정') pumpStageType,
        if (pumpFlowM3h > 0)
          'Q=${_formatCompactNumber(pumpFlowM3min)}㎥/min',
      ].where((value) => value.trim().isNotEmpty).join(' / ');

  List<String> get effectivePumpRepairProcesses {
    if (!isPumpEquipment || actionPlan != '보수') return const <String>[];
    final allowed = PumpRepairCatalog.processNamesFor(effectiveEquipmentItem);
    final selected = pumpRepairProcesses
        .where(allowed.contains)
        .toSet()
        .toList(growable: false);
    if (selected.isNotEmpty) return selected;
    return PumpRepairCatalog.defaultProcessesFor(effectiveEquipmentItem);
  }

  bool get usesPumpSpecification =>
      isStationFacility(effectiveFacilityCategory) &&
      effectiveEquipmentItem.contains('펌프');

  double get recordedLengthM =>
      usesDredgingDimensions ? channelLengthM : pipeLengthM;

  double get dredgingVolumeM3 =>
      usesDredgingDimensions ? widthM * heightM * channelLengthM : 0;

  void syncTemplateTypeFromSelection() {
    if (facilityCategory.trim().isEmpty || equipmentGroup.trim().isEmpty) {
      return;
    }
    facilityType = templateTypeForSelection(
      facilityCategory,
      equipmentGroup,
    );
    equipmentSubtype = legacySubtypeForSelection(
      equipmentGroup,
      equipmentItem,
    );
  }

  String get normalizedDiameterSpec => _normalizeDiameterSpec(
        diameterSpec,
        fallbackMeters: widthM,
      );

  String get dimensionSpecification {
    final unit = dimensionUnit == 'mm' ? 'mm' : 'm';
    final factor = unit == 'mm' ? 1000.0 : 1.0;
    return '${_formatCompactNumber(widthM * factor)}$unit × '
        '${_formatCompactNumber(heightM * factor)}$unit';
  }

  String get dredgingSpecification => buildDredgingSpecification(
        widthM: widthM,
        heightM: heightM,
        lengthM: channelLengthM,
      );

  String get equipmentSpecification {
    if (isOverheadCraneEquipment) {
      return <String>[
        effectiveEquipmentItem,
        if (equipmentWeightTon > 0) '적용중량 ${_formatCompactNumber(equipmentWeightTon)}ton',
        if (actionPlan == '보수' && wireRopeDiameterMm > 0)
          '와이어로프 D${_formatCompactNumber(wireRopeDiameterMm)}mm',
        if (actionPlan == '보수' && wireRopeLengthM > 0)
          'L=${_formatCompactNumber(wireRopeLengthM)}m',
      ].where((value) => value.trim().isNotEmpty).join(' / ');
    }
    if (isReducerEquipment) {
      return <String>[
        effectiveEquipmentItem,
        if (equipmentWeightTon > 0)
          '적용중량 ${_formatCompactNumber(equipmentWeightTon * 1000)}kg (${_formatCompactNumber(equipmentWeightTon)}ton)',
      ].join(' / ');
    }
    if (isServiceSteelPipeEquipment) {
      return <String>[
        effectiveEquipmentItem,
        normalizedDiameterSpec,
        equipmentMaterial == 'STS' ? 'STS' : '일반강관(아연도)',
        installationLocation,
        if (pipeLengthM > 0) 'L=${_formatCompactNumber(pipeLengthM)}m',
      ].where((value) => value.trim().isNotEmpty).join(' / ');
    }
    if (isConveyorEquipment) {
      return <String>[
        effectiveEquipmentItem,
        if (conveyorPowerKw > 0) '${_formatCompactNumber(conveyorPowerKw)}kW',
        if (conveyorLengthM > 0) 'L=${_formatCompactNumber(conveyorLengthM)}m',
        '재질 $equipmentMaterial',
      ].join(' / ');
    }
    if (isTrashRakeEquipment) {
      return <String>[
        effectiveEquipmentItem,
        'B=${_formatCompactNumber(widthM)}m',
        'H=${_formatCompactNumber(heightM)}m',
        if (effectiveEquipmentItem.contains('유압') && rakeStageType != '미지정') rakeStageType,
      ].where((value) => value.trim().isNotEmpty).join(' / ');
    }
    if (isLevelGaugeEquipment) {
      return <String>[
        '$levelGaugeType수위계',
        levelGaugeForm,
        'RANGE 0.3~${_formatCompactNumber(levelGaugeRangeM)}m',
        if (levelGaugeForm == '분리형') '${levelGaugeChannels}채널',
      ].join(' / ');
    }
    if (isAutoDetachmentEquipment || isPipeFittingEquipment) {
      return <String>[
        effectiveEquipmentItem,
        normalizedDiameterSpec,
        if (isPipeFittingEquipment) '재질 $equipmentMaterial',
        if (isPipeFittingEquipment) installationLocation,
        if (isAutoDetachmentEquipment && diverWorkReviewRequired) '잠수부 작업 적용검토',
      ].where((value) => value.trim().isNotEmpty).join(' / ');
    }
    if (usesGateRepairScope) {
      final type = _normalizeGateType(gateWorkItem);
      return <String>[
        type,
        '보수재질 $gateRepairMaterial',
        if (usesComponentDimensions) dimensionSpecification,
        if (type == '일체식분수문')
          '렉크형권양기 ${_formatCompactNumber(hoistCapacityTon)}톤',
      ].where((value) => value.trim().isNotEmpty).join(' / ');
    }
    if (usesHoistCapacity) {
      return '렉크형권양기 / ${_formatCompactNumber(hoistCapacityTon)}톤';
    }
    if (facilityCategory.trim().isNotEmpty) {
      final base = buildSelectedEquipmentSpecification(
        selection: facilitySelection,
        diameterSpec: normalizedDiameterSpec,
        valveDriveType: valveDriveType,
        widthM: widthM,
        heightM: heightM,
        dimensionSpecification: dimensionSpecification,
        pipeLengthM: pipeLengthM,
        channelLengthM: channelLengthM,
      );
      final normalizedBase = catalogEquipmentItem == '기타' &&
              customEquipmentItem.trim().isNotEmpty
          ? base.replaceFirst('기타', customEquipmentItem.trim())
          : base;
      if (!usesPumpSpecification) {
        if (usesValveDrive && valveReplacementScope != '전체 교체') {
          return '$normalizedBase / $valveReplacementScope';
        }
        if (usesValveDrive && valveStageType != '미지정') {
          return '$normalizedBase / $valveStageType';
        }
        return normalizedBase;
      }
      return <String>[
        normalizedBase,
        if (pumpPowerKw > 0) '${_formatCompactNumber(pumpPowerKw)}kW',
        if (pumpHeadM > 0) 'H=${_formatCompactNumber(pumpHeadM)}m',
        if (pumpStageType != '미지정') pumpStageType,
        if (pumpFlowM3h > 0) pumpFlowSpecification,
      ].where((value) => value.trim().isNotEmpty).join(' / ');
    }
    if (facilityType == '양수장_펌프') {
      return normalizedDiameterSpec;
    }
    if (facilityType == '양수장_밸브·관로') {
      if (equipmentSubtype == '배관') {
        final length = pipeLengthM > 0
            ? ' / L=${_formatCompactNumber(pipeLengthM)}m'
            : '';
        return '배관 $normalizedDiameterSpec$length'.trim();
      }
      return '밸브 $normalizedDiameterSpec / $valveDriveType${valveStageType == '미지정' ? '' : ' / $valveStageType'} / $valveReplacementScope'.trim();
    }
    return dimensionSpecification;
  }

  String get reportSpecification {
    if (facilityCategory.trim().isNotEmpty) {
      return buildSelectedReportSpecification(
        selection: facilitySelection,
        equipmentSpecification: equipmentSpecification,
        quantity: quantity,
        pipeLengthM: pipeLengthM,
        widthM: widthM,
        heightM: heightM,
        channelLengthM: channelLengthM,
      );
    }
    if (facilityType == '양수장_펌프') {
      return <String>[
        normalizedDiameterSpec,
        if (pumpPowerKw > 0) '${_formatCompactNumber(pumpPowerKw)}kW',
        if (pumpHeadM > 0) 'H=${_formatCompactNumber(pumpHeadM)}m',
        if (pumpStageType != '미지정') pumpStageType,
        if (pumpFlowM3h > 0) pumpFlowSpecification,
        '$quantity대',
      ].join(' / ');
    }
    if (facilityType == '양수장_밸브·관로') {
      if (equipmentSubtype == '배관') {
        final length = pipeLengthM > 0
            ? '${_formatCompactNumber(pipeLengthM)}m'
            : '길이 미입력';
        return '배관 $normalizedDiameterSpec / $length';
      }
      return '밸브 $normalizedDiameterSpec / $valveDriveType${valveStageType == '미지정' ? '' : ' / $valveStageType'} / $quantity대';
    }
    return '$dimensionSpecification / $quantity개';
  }

  String get structuredEquipmentNotes {
    if (facilityCategory.trim().isNotEmpty) {
      final base = buildSelectedEquipmentNotes(
        selection: facilitySelection,
        equipmentSpecification: equipmentSpecification,
        hoistCapacityTon: hoistCapacityTon,
        notes: notes,
      );
      final pumpChecklist = isPumpEquipment && actionPlan == '보수'
          ? '보수공정: ${PumpRepairCatalog.processNamesFor(effectiveEquipmentItem).map((process) => '${effectivePumpRepairProcesses.contains(process) ? '☑' : '☐'} $process').join(' / ')}'
          : '';
      return <String>[
        base,
        if (gateRepairChecklistText.isNotEmpty) gateRepairChecklistText,
        if (stationRepairChecklistText.isNotEmpty) stationRepairChecklistText,
        if (pumpFlowSpecification.isNotEmpty) pumpFlowSpecification,
        if (pumpChecklist.isNotEmpty) pumpChecklist,
        if (isConveyorEquipment && equipmentMaterial == 'STS')
          '적용검토: STS 컨베이어는 현재 설계단가의 재질 조건 확인 및 STS 할증/견적 비교 필요',
        if (isAutoDetachmentEquipment && diverWorkReviewRequired)
          '적용검토: 수중펌프 자동탈착장치 작업 시 수심·접근성에 따라 잠수부 투입 여부 검토',
        if (isPipeFittingEquipment && !<String>{'SS', 'STS'}.contains(equipmentMaterial))
          '적용검토: $equipmentMaterial 배관부속 접합품은 해당 재질 전용 품 확인 필요',
        if (inspectionDetails.trim().isNotEmpty)
          '점검내용: ${inspectionDetails.trim()}',
      ].where((value) => value.trim().isNotEmpty).join('\n');
    }
    final memo = notes.trim();
    if (facilityType == '양수장_펌프') {
      return <String>[
        if (pumpFlowSpecification.isNotEmpty) pumpFlowSpecification,
        if (memo.isNotEmpty) memo,
      ].join(' / ');
    }
    if (facilityType == '양수장_밸브·관로') {
      if (equipmentSubtype == '배관') {
        final length = pipeLengthM > 0
            ? '길이 ${_formatCompactNumber(pipeLengthM)}m'
            : '길이 미입력';
        return [
          '배관',
          normalizedDiameterSpec,
          length,
          if (memo.isNotEmpty) memo,
        ].join(' / ');
      }
      return [
        '밸브',
        normalizedDiameterSpec,
        valveDriveType,
        if (memo.isNotEmpty) memo,
      ].join(' / ');
    }
    return memo;
  }

  bool get hasCurrentSatelliteMap =>
      PhotoStorage.exists(photo1Path) &&
      (mapRendererVersion == 2 ||
          (mapRendererVersion >= 1 &&
              mapLongitude != null &&
              mapLatitude != null));

  int get registeredPhotoCount =>
      (hasCurrentSatelliteMap ? 1 : 0) +
      (PhotoStorage.exists(photo2Path) ? 1 : 0) +
      additionalPhotos.where((photo) => PhotoStorage.exists(photo.path)).length;

  Map<String, dynamic> toJson() => {
    'id': id,
    'locationNo': locationNo,
    'facilityName': facilityName,
    'address': address,
    'facilityType': facilityType,
    'facilityCategory': facilityCategory,
    'equipmentGroup': equipmentGroup,
    'equipmentItem': equipmentItem,
    'customEquipmentItem': customEquipmentItem,
    'widthM': widthM,
    'heightM': heightM,
    'channelLengthM': channelLengthM,
    'quantity': quantity,
    'hoistCapacityTon': hoistCapacityTon,
    'hoistType': '렉크형',
    'gateRepairScope': gateRepairScope,
    'gateReplacementType': gateReplacementType,
    // gateMaterial은 BUILD76 이하 파일 호환용으로 보수재질을 함께 저장한다.
    'gateMaterial': gateRepairMaterial,
    'gateSurveyMaterial': gateSurveyMaterial,
    'gateRepairMaterial': gateRepairMaterial,
    'gateMaterialCombination': effectiveGateMaterialCombination,
    'gateRepairComponents': gateRepairComponents,
    'gateCustomRepairComponent': gateCustomRepairComponent,
    'stationRepairComponents': stationRepairComponents,
    'stationCustomRepairComponent': stationCustomRepairComponent,
    'pumpRepairProcesses': pumpRepairProcesses,
    'useCeilingCrane': useCeilingCrane,
    'operationStatus': operationStatus,
    'waterTightness': waterTightness,
    'valveSealStatus': valveSealStatus,
    'vacuumPumpStatus': vacuumPumpStatus,
    'urgency': urgency,
    'actionPlan': actionPlan,
    'includeDemolition': includeDemolition,
    'guardian': guardian,
    'complainant': complainant,
    'repairOpinion': repairOpinion,
    'inspectionDetails': inspectionDetails,
    'notes': notes,
    'photo1Path': photo1Path,
    'photo2Path': photo2Path,
    'photo1Caption': photo1Caption,
    'photo2Caption': photo2Caption,
    'mapLongitude': mapLongitude,
    'mapLatitude': mapLatitude,
    'mapZoomLevel': mapZoomLevel,
    'mapMatchedAddress': mapMatchedAddress,
    'mapStyle': mapStyle,
    'mapRendererVersion': mapRendererVersion,
    'dimensionUnit': dimensionUnit,
    'equipmentSubtype': equipmentSubtype,
    'diameterSpec': diameterSpec,
    'valveDriveType': valveDriveType,
    'valveStageType': valveStageType,
    'valveReplacementScope': valveReplacementScope,
    'pipeLengthM': pipeLengthM,
    'pumpPowerKw': pumpPowerKw,
    'pumpPoleCount': pumpPoleCount,
    'pumpFlowM3h': pumpFlowM3h,
    'pumpHeadM': pumpHeadM,
    'pumpStageType': pumpStageType,
    'equipmentMaterial': equipmentMaterial,
    'installationLocation': installationLocation,
    'conveyorLengthM': conveyorLengthM,
    'conveyorPowerKw': conveyorPowerKw,
    'rakeStageType': rakeStageType,
    'diverWorkReviewRequired': diverWorkReviewRequired,
    'levelGaugeType': levelGaugeType,
    'levelGaugeForm': levelGaugeForm,
    'levelGaugeRangeM': levelGaugeRangeM,
    'levelGaugeChannels': levelGaugeChannels,
    'gateSealType': gateSealType,
    'gateSealUnitWeightKgM': gateSealUnitWeightKgM,
    'equipmentWeightTon': equipmentWeightTon,
    'wireRopeDiameterMm': wireRopeDiameterMm,
    'wireRopeLengthM': wireRopeLengthM,
    'additionalPhotos': additionalPhotos.map((photo) => photo.toJson()).toList(),
  };

  factory SiteRecord.fromJson(Map<String, dynamic> json) => SiteRecord(
    id: json['id'] as String,
    locationNo: json['locationNo'] as String? ?? '',
    facilityName: json['facilityName'] as String? ?? '',
    address: json['address'] as String? ?? '',
    facilityType: json['facilityType'] as String? ?? '용배수로_제수문·방수문',
    facilityCategory: json['facilityCategory'] as String? ?? '',
    equipmentGroup: json['equipmentGroup'] as String? ?? '',
    equipmentItem: _normalizeGateType(json['equipmentItem'] as String? ?? ''),
    customEquipmentItem: json['customEquipmentItem'] as String? ?? '',
    widthM: (json['widthM'] as num?)?.toDouble() ?? 1,
    heightM: (json['heightM'] as num?)?.toDouble() ?? 1,
    channelLengthM: (json['channelLengthM'] as num?)?.toDouble() ?? 0,
    quantity: (json['quantity'] as num?)?.toInt() ?? 1,
    hoistCapacityTon: _migratedHoistCapacity(json),
    hoistType: _migratedHoistType(json),
    gateRepairScope: _migratedGateRepairScope(json),
    gateReplacementType: _normalizeGateType(
      json['gateReplacementType'] as String? ?? '일체식분수문',
    ).isEmpty
        ? '일체식분수문'
        : _normalizeGateType(
            json['gateReplacementType'] as String? ?? '일체식분수문',
          ),
    gateMaterial: _normalizeGateMaterial(
      (json['gateRepairMaterial'] as String?) ??
          (json['gateMaterial'] as String? ?? 'STS'),
    ),
    gateSurveyMaterial: _normalizeGateMaterial(
      (json['gateSurveyMaterial'] as String?) ??
          (json['gateMaterial'] as String? ?? 'STS'),
    ),
    gateRepairMaterial: _normalizeGateMaterial(
      (json['gateRepairMaterial'] as String?) ??
          (json['gateMaterial'] as String? ?? 'STS'),
    ),
    gateMaterialCombination:
        (json['gateMaterialCombination'] as String? ?? '').replaceAll(' ', ''),
    gateRepairComponents:
        (json['gateRepairComponents'] as List<dynamic>? ?? const [])
        .map((value) => value.toString())
        .where((value) => value.trim().isNotEmpty)
        .toList(),
    gateCustomRepairComponent:
        json['gateCustomRepairComponent'] as String? ?? '',
    stationRepairComponents:
        (json['stationRepairComponents'] as List<dynamic>? ?? const [])
        .map((value) => value.toString())
        .where((value) => value.trim().isNotEmpty)
        .toList(),
    stationCustomRepairComponent:
        json['stationCustomRepairComponent'] as String? ?? '',
    pumpRepairProcesses:
        (json['pumpRepairProcesses'] as List<dynamic>? ?? const [])
        .map((value) => value.toString())
        .where((value) => value.trim().isNotEmpty)
        .toList(),
    useCeilingCrane: json['useCeilingCrane'] as bool? ?? false,
    operationStatus: json['operationStatus'] as String? ?? '',
    waterTightness: json['waterTightness'] as String? ?? '',
    valveSealStatus: json['valveSealStatus'] as String? ?? '미점검',
    vacuumPumpStatus: json['vacuumPumpStatus'] as String? ?? '미점검',
    urgency: json['urgency'] as bool? ?? false,
    actionPlan: _migratedActionPlan(json),
    includeDemolition: _migratedDemolitionOption(json),
    guardian: json['guardian'] as String? ?? '',
    complainant: json['complainant'] as String? ?? '',
    repairOpinion: json['repairOpinion'] as String? ?? '',
    inspectionDetails: json['inspectionDetails'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
    photo1Path: json['photo1Path'] as String? ?? '',
    photo2Path: json['photo2Path'] as String? ?? '',
    photo1Caption: '위치도',
    photo2Caption: _migratedPhotoCaption(json['photo2Caption']),
    mapLongitude: (json['mapLongitude'] as num?)?.toDouble(),
    mapLatitude: (json['mapLatitude'] as num?)?.toDouble(),
    mapZoomLevel: (json['mapZoomLevel'] as num?)?.toInt() ?? 4,
    mapMatchedAddress: json['mapMatchedAddress'] as String? ?? '',
    mapStyle: json['mapStyle'] as String? ?? 'HYBRID',
    mapRendererVersion: (json['mapRendererVersion'] as num?)?.toInt() ?? 0,
    dimensionUnit: json['dimensionUnit'] as String? ?? 'm',
    equipmentSubtype: json['equipmentSubtype'] as String? ?? '밸브',
    diameterSpec: json['diameterSpec'] as String? ?? '',
    valveDriveType: json['valveDriveType'] as String? ?? '수동식',
    valveStageType: json['valveStageType'] as String? ?? '미지정',
    valveReplacementScope: json['valveReplacementScope'] as String? ?? '전체 교체',
    pipeLengthM: (json['pipeLengthM'] as num?)?.toDouble() ?? 0,
    pumpPowerKw: (json['pumpPowerKw'] as num?)?.toDouble() ?? 0,
    pumpPoleCount: (json['pumpPoleCount'] as num?)?.toInt() ?? 0,
    pumpFlowM3h: (json['pumpFlowM3h'] as num?)?.toDouble() ?? 0,
    pumpHeadM: (json['pumpHeadM'] as num?)?.toDouble() ?? 0,
    pumpStageType: json['pumpStageType'] as String? ?? '미지정',
    equipmentMaterial: json['equipmentMaterial'] as String? ?? 'SS',
    installationLocation: json['installationLocation'] as String? ?? '옥외',
    conveyorLengthM: (json['conveyorLengthM'] as num?)?.toDouble() ?? 0,
    conveyorPowerKw: (json['conveyorPowerKw'] as num?)?.toDouble() ?? 0,
    rakeStageType: json['rakeStageType'] as String? ?? '미지정',
    diverWorkReviewRequired: json['diverWorkReviewRequired'] as bool? ?? true,
    levelGaugeType: json['levelGaugeType'] as String? ?? '초음파',
    levelGaugeForm: json['levelGaugeForm'] as String? ?? '일체형',
    levelGaugeRangeM: (json['levelGaugeRangeM'] as num?)?.toDouble() ?? 6,
    levelGaugeChannels: (json['levelGaugeChannels'] as num?)?.toInt() ?? 1,
    gateSealType: json['gateSealType'] as String? ?? 'P형',
    gateSealUnitWeightKgM: (json['gateSealUnitWeightKgM'] as num?)?.toDouble() ?? 0,
    equipmentWeightTon: (json['equipmentWeightTon'] as num?)?.toDouble() ?? 0,
    wireRopeDiameterMm: (json['wireRopeDiameterMm'] as num?)?.toDouble() ?? 0,
    wireRopeLengthM: (json['wireRopeLengthM'] as num?)?.toDouble() ?? 0,
    additionalPhotos: (json['additionalPhotos'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => AdditionalPhoto.fromJson(Map<String, dynamic>.from(item)))
        .take(_maxAdditionalPhotosPerSite)
        .toList(),
  );
}

class EstimateItem {
  EstimateItem({
    required this.id,
    this.siteId = '',
    this.locationNo = '',
    this.category = '',
    this.name = '',
    this.spec = '',
    this.unit = '',
    this.quantity = 1,
    this.unitPrice = 0,
    this.materialUnitPrice = 0,
    this.laborUnitPrice = 0,
    this.expenseUnitPrice = 0,
    this.catalogId = '',
    this.priceCode = '',
    this.priceSource = '',
    this.priceDate = '',
    this.autoMatched = false,
    this.matchScore = 0,
    this.matchReason = '',
    List<PriceMatchBasis>? appliedBases,
    List<PriceMatchBasis>? alternatives,
    this.remark = '',
  })  : appliedBases = appliedBases ?? [],
        alternatives = alternatives ?? [];

  final String id;
  String siteId;
  String locationNo;
  String category;
  String name;
  String spec;
  String unit;
  double quantity;
  double unitPrice;
  double materialUnitPrice;
  double laborUnitPrice;
  double expenseUnitPrice;
  String catalogId;
  String priceCode;
  String priceSource;
  String priceDate;
  bool autoMatched;
  double matchScore;
  String matchReason;
  final List<PriceMatchBasis> appliedBases;
  final List<PriceMatchBasis> alternatives;
  String remark;

  double get componentUnitPrice =>
      materialUnitPrice + laborUnitPrice + expenseUnitPrice;

  bool get hasComponentPrices => componentUnitPrice > 0;

  double get effectiveUnitPrice =>
      hasComponentPrices ? componentUnitPrice : unitPrice;

  double get amount => quantity * effectiveUnitPrice;
  double get materialAmount => quantity * materialUnitPrice;
  double get laborAmount => quantity * laborUnitPrice;
  double get expenseAmount => quantity * expenseUnitPrice;

  void applyCatalogEntry(PriceCatalogEntry entry) {
    catalogId = entry.id;
    priceCode = entry.code;
    priceSource = entry.source;
    priceDate = entry.date;
    name = entry.name;
    spec = entry.spec;
    unit = entry.unit;
    materialUnitPrice = entry.material;
    laborUnitPrice = entry.labor;
    expenseUnitPrice = entry.expense;
    unitPrice = entry.total;
    appliedBases
      ..clear()
      ..add(PriceMatchBasis.fromEntry(entry));
  }

  void applyAutoMatch(AutoPriceMatchResult result) {
    applyCatalogEntry(result.selected);
    autoMatched = true;
    matchScore = result.score;
    matchReason = result.reason;
    alternatives
      ..clear()
      ..addAll(result.alternatives.map(PriceMatchBasis.fromEntry));
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'siteId': siteId,
    'locationNo': locationNo,
    'category': category,
    'name': name,
    'spec': spec,
    'unit': unit,
    'quantity': quantity,
    'unitPrice': unitPrice,
    'materialUnitPrice': materialUnitPrice,
    'laborUnitPrice': laborUnitPrice,
    'expenseUnitPrice': expenseUnitPrice,
    'catalogId': catalogId,
    'priceCode': priceCode,
    'priceSource': priceSource,
    'priceDate': priceDate,
    'autoMatched': autoMatched,
    'matchScore': matchScore,
    'matchReason': matchReason,
    'appliedBases': appliedBases.map((item) => item.toJson()).toList(),
    'alternatives': alternatives.map((item) => item.toJson()).toList(),
    'remark': remark,
  };

  factory EstimateItem.fromJson(Map<String, dynamic> json) => EstimateItem(
    id: json['id'] as String? ??
        DateTime.now().microsecondsSinceEpoch.toString(),
    siteId: json['siteId'] as String? ?? '',
    locationNo: json['locationNo'] as String? ?? '',
    category: json['category'] as String? ?? '',
    name: json['name'] as String? ?? '',
    spec: json['spec'] as String? ?? '',
    unit: json['unit'] as String? ?? '',
    quantity: (json['quantity'] as num?)?.toDouble() ?? 0,
    unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? 0,
    materialUnitPrice:
        (json['materialUnitPrice'] as num?)?.toDouble() ?? 0,
    laborUnitPrice: (json['laborUnitPrice'] as num?)?.toDouble() ?? 0,
    expenseUnitPrice: (json['expenseUnitPrice'] as num?)?.toDouble() ?? 0,
    catalogId: json['catalogId'] as String? ?? '',
    priceCode: json['priceCode'] as String? ?? '',
    priceSource: json['priceSource'] as String? ?? '',
    priceDate: json['priceDate'] as String? ?? '',
    autoMatched: json['autoMatched'] as bool? ?? false,
    matchScore: (json['matchScore'] as num?)?.toDouble() ?? 0,
    matchReason: json['matchReason'] as String? ?? '',
    appliedBases: (json['appliedBases'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => PriceMatchBasis.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
    alternatives: (json['alternatives'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => PriceMatchBasis.fromJson(Map<String, dynamic>.from(item)))
        .toList(),
    remark: json['remark'] as String? ?? '',
  );
}

class EstimateService {
  static const int currentEngineVersion = 23;

  static List<EstimateItem> generate(Project project) {
    final generated = <EstimateItem>[];
    var sequence = 0;
    for (final site in project.sites) {
      for (final rule in BoqRuleEngine.create(site)) {
        sequence++;
        generated.add(
          EstimateItem(
            id: 'auto_${site.id}_$sequence',
            siteId: site.id,
            locationNo: site.locationNo,
            category: rule.category,
            name: rule.name,
            spec: rule.spec,
            unit: rule.unit,
            quantity: rule.qty,
            remark: site.notes,
          ),
        );
      }
    }
    return generated;
  }

  static List<PriceCatalogEntry> _pumpMaterialCatalog(
    List<PriceCatalogEntry> catalog,
    String equipmentName,
  ) {
    final requested = equipmentName.replaceAll(' ', '');
    final keywords = <String>[];
    if (requested.contains('양흡입')) {
      keywords.addAll(const <String>['양흡입', '양흡입볼류트']);
    } else if (requested.contains('입축사류')) {
      keywords.add('입축사류');
    } else if (requested.contains('입축축류')) {
      keywords.add('입축축류');
    } else if (requested.contains('입축')) {
      keywords.addAll(const <String>['입축', '수직축']);
    } else if (requested.contains('횡축')) {
      keywords.addAll(const <String>['횡축', '수평축']);
    } else if (requested.contains('다단')) {
      keywords.add('다단');
    } else if (requested.contains('수중')) {
      keywords.addAll(const <String>['수중모터펌프', '수중펌프']);
    } else if (requested.contains('엔진')) {
      keywords.addAll(const <String>['엔진구동펌프', '엔진펌프']);
    } else if (requested.contains('진공')) {
      keywords.add('진공펌프');
    } else if (requested.contains('봉수')) {
      keywords.add('봉수펌프');
    } else if (requested.contains('배수')) {
      keywords.add('배수펌프');
    }
    if (keywords.isEmpty) return const <PriceCatalogEntry>[];
    return catalog.where((entry) {
      final name = entry.name.replaceAll(' ', '');
      if (name.contains('자동탈착')) return false;
      return keywords.any(name.contains);
    }).toList(growable: false);
  }

  static bool _isValveCostEquipment(SiteRecord site) {
    final item = site.effectiveEquipmentItem.replaceAll(' ', '');
    return site.usesValveDrive ||
        item.contains('밸브') ||
        item.contains('제수변') ||
        item.contains('접형변') ||
        item.contains('체크밸브') ||
        item.contains('볼밸브') ||
        item.contains('공기변') ||
        item.contains('급수개폐기') ||
        item.contains('유동후렌지') ||
        item.contains('유동플랜지') ||
        item.contains('신축관');
  }

  static List<PriceCatalogEntry> _valveMaterialCatalog(
    List<PriceCatalogEntry> catalog,
    SiteRecord site,
  ) {
    final item = site.effectiveEquipmentItem.replaceAll(' ', '');
    bool family(PriceCatalogEntry entry) {
      final name = entry.name.replaceAll(' ', '');
      if (item.contains('플랩밸브')) {
        if (!name.contains('플랩밸브')) return false;
        final sts = name.contains('STS') || entry.spec.toUpperCase().contains('STS');
        return site.equipmentMaterial == 'STS' ? sts : !sts;
      }
      if (item.contains('체크밸브')) return name.contains('체크밸브');
      if (item.contains('볼밸브')) return name.contains('볼밸브');
      if (item.contains('공기변')) return name.contains('공기밸브');
      if (item.contains('급수개폐기')) return name.contains('급수개폐기');
      if (item.contains('신축관')) return name.contains('신축관이음');
      if (item.contains('유동후렌지') || item.contains('유동플랜지')) {
        return name.contains('유동후렌지') || name.contains('유동플랜지');
      }
      if (item.contains('접형변')) return name.contains('버터플라이밸브');
      if (item.contains('제수변') || item.contains('제수밸브')) {
        return name.contains('제수밸브') && !name.contains('부관');
      }
      return true;
    }

    var result = catalog.where(family).toList(growable: false);
    if (site.valveDriveType == '전동식') {
      final driven = result.where((entry) {
        final text = '${entry.name} ${entry.spec}'.replaceAll(' ', '');
        return text.contains('전동') || text.contains('ACTUATOR');
      }).toList(growable: false);
      if (driven.isNotEmpty) result = driven;
    }
    if (site.effectiveEquipmentItem.contains('접형변') &&
        site.valveStageType != '미지정') {
      final staged = result.where((entry) {
        final text = '${entry.name} ${entry.spec}'.replaceAll(' ', '');
        return text.contains(site.valveStageType);
      }).toList(growable: false);
      // 상식이 명시됐는데 해당 상식 단가가 없으면 다른 상식으로 대체하지 않는다.
      if (staged.isEmpty) return const <PriceCatalogEntry>[];
      result = staged;
    }
    return result;
  }

  static double _specDiameterMm(String value) {
    final match = RegExp(
      r'(?:d\s*=?\s*|ф\s*|ø\s*|φ\s*)(\d+(?:\.\d+)?)|'
      r'(\d+(?:\.\d+)?)\s*(?:ф|ø|φ|d\b)',
      caseSensitive: false,
    ).firstMatch(value.replaceAll(',', ''));
    return double.tryParse(match?.group(1) ?? match?.group(2) ?? '') ?? 0;
  }

  static double _specPowerKw(String value) {
    final match = RegExp(r'(\d+(?:\.\d+)?)\s*(?:kw|㎾)', caseSensitive: false)
        .firstMatch(value.replaceAll(',', ''));
    return double.tryParse(match?.group(1) ?? '') ?? 0;
  }

  static double _specHeadM(String value) {
    final normalized = value.replaceAll(' ', '').replaceAll(',', '');
    final labeled = RegExp(r'(?:h\s*=\s*|\*)(\d+(?:\.\d+)?)m', caseSensitive: false)
        .firstMatch(normalized);
    return double.tryParse(labeled?.group(1) ?? '') ?? 0;
  }

  static AutoPriceMatchResult? _doubleSuctionHeadMaterial(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
    String requestedName,
    String requestedSpec,
    String unit,
  ) {
    if (!site.effectiveEquipmentItem.contains('양흡입')) return null;
    final targetDiameter = _specDiameterMm(site.normalizedDiameterSpec);
    final targetHead = site.pumpHeadM;
    if (targetDiameter <= 0 || targetHead <= 0) return null;
    final candidates = catalog.where((entry) {
      if (entry.source != '2026 설계단가' || entry.material <= 0) return false;
      final name = entry.name.replaceAll(' ', '');
      return name.contains('양흡입') &&
          (_specDiameterMm(entry.spec) - targetDiameter).abs() < 0.001 &&
          _specHeadM(entry.spec) > 0;
    }).toList(growable: false)
      ..sort((a, b) => _specHeadM(a.spec).compareTo(_specHeadM(b.spec)));
    if (candidates.isEmpty) return null;

    for (final entry in candidates) {
      if ((_specHeadM(entry.spec) - targetHead).abs() < 0.001) {
        return AutoPriceMatchResult(
          selected: entry,
          alternatives: candidates.where((e) => e.id != entry.id).take(3).toList(),
          score: 100,
          reason: '양흡입펌프 D${targetDiameter.toStringAsFixed(0)} / H=${targetHead.toStringAsFixed(1)}m 정확 일치',
        );
      }
    }
    PriceCatalogEntry? lower;
    PriceCatalogEntry? upper;
    for (final entry in candidates) {
      final head = _specHeadM(entry.spec);
      if (head < targetHead) lower = entry;
      if (head > targetHead) {
        upper = entry;
        break;
      }
    }
    if (lower == null || upper == null) return null; // 범위 밖은 외삽 금지
    final lowHead = _specHeadM(lower.spec);
    final highHead = _specHeadM(upper.spec);
    final ratio = (targetHead - lowHead) / (highHead - lowHead);
    final price = lower.material + (upper.material - lower.material) * ratio;
    final selected = PriceCatalogEntry(
      id: 'HEAD_INTERPOLATED_${lower.id}_${upper.id}_${targetHead.toStringAsFixed(2)}',
      source: '2026 설계단가',
      domain: lower.domain,
      kind: '직선보간',
      code: '직선보간-양정',
      name: requestedName.replaceAll(' 자재', '').trim(),
      spec: '$requestedSpec / H=${_formatCompactNumber(targetHead)}m',
      unit: unit.isNotEmpty ? unit : lower.unit,
      material: price.roundToDouble(),
      labor: 0,
      expense: 0,
      total: price.roundToDouble(),
      date: lower.date,
      note: '양정 직선보간: ${lower.spec} ↔ ${upper.spec} · 외삽 금지 · 시중물가지와 비교할것',
    );
    return AutoPriceMatchResult(
      selected: selected,
      alternatives: <PriceCatalogEntry>[lower, upper],
      score: 98,
      reason: '양흡입펌프 동일구경 양정 사이값 직선보간법 적용',
    );
  }

  static double _conveyorPowerKwFromSpec(String value) {
    final text = value.replaceAll(',', '').replaceAll(' ', '');
    final kw = RegExp(r'(\d+(?:\.\d+)?)kW', caseSensitive: false).firstMatch(text);
    if (kw != null) return double.tryParse(kw.group(1) ?? '') ?? 0;
    final watt = RegExp(r'(\d+(?:\.\d+)?)W', caseSensitive: false).firstMatch(text);
    return (double.tryParse(watt?.group(1) ?? '') ?? 0) / 1000;
  }

  static double _conveyorLengthMFromSpec(String value) {
    final text = value.replaceAll(' ', '');
    final match = RegExp(r'[x×*](\d+(?:\.\d+)?)m', caseSensitive: false).firstMatch(text);
    return double.tryParse(match?.group(1) ?? '') ?? 0;
  }

  static double _conveyorWeightTonFromName(String value) {
    final match = RegExp(r'중량\s*(\d+(?:\.\d+)?)\s*ton', caseSensitive: false)
        .firstMatch(value);
    return double.tryParse(match?.group(1) ?? '') ?? 0;
  }

  static AutoPriceMatchResult? _conveyorMaterialMatch(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
    String requestedName,
    String requestedSpec,
    String unit,
  ) {
    if (!site.isConveyorEquipment || site.conveyorPowerKw <= 0 || site.conveyorLengthM <= 0) {
      return null;
    }
    final horizontal = site.effectiveEquipmentItem.contains('수평');
    final keyword = horizontal ? '수평벨트콘베어' : '경사벨트콘베어';
    final candidates = catalog.where((entry) {
      if (entry.source != '2026 설계단가' || entry.material <= 0) return false;
      if (!entry.name.replaceAll(' ', '').contains(keyword)) return false;
      final power = _conveyorPowerKwFromSpec(entry.spec);
      return (power - site.conveyorPowerKw).abs() < 0.001;
    }).toList(growable: false)
      ..sort((a, b) => _conveyorLengthMFromSpec(a.spec)
          .compareTo(_conveyorLengthMFromSpec(b.spec)));
    if (candidates.isEmpty) return null;

    for (final entry in candidates) {
      if ((_conveyorLengthMFromSpec(entry.spec) - site.conveyorLengthM).abs() < 0.001) {
        return AutoPriceMatchResult(
          selected: entry,
          alternatives: candidates.where((e) => e.id != entry.id).take(3).toList(),
          score: site.equipmentMaterial == 'STS' ? 90 : 100,
          reason: site.equipmentMaterial == 'STS'
              ? '컨베이어 길이·동력 정확 일치 · STS 재질은 설계단가 재질조건/할증 적용검토'
              : '컨베이어 길이·동력 정확 일치',
        );
      }
    }

    // 수평형은 동일 동력에서 6/8/10m 자료가 있어 사이길이를 직선보간한다.
    // 경사형은 현재 6m 자료만 존재하므로 외삽하지 않는다.
    if (!horizontal) return null;
    PriceCatalogEntry? lower;
    PriceCatalogEntry? upper;
    for (final entry in candidates) {
      final length = _conveyorLengthMFromSpec(entry.spec);
      if (length < site.conveyorLengthM) lower = entry;
      if (length > site.conveyorLengthM) {
        upper = entry;
        break;
      }
    }
    if (lower == null || upper == null) return null;
    final lowLength = _conveyorLengthMFromSpec(lower.spec);
    final highLength = _conveyorLengthMFromSpec(upper.spec);
    final ratio = (site.conveyorLengthM - lowLength) / (highLength - lowLength);
    final price = lower.material + (upper.material - lower.material) * ratio;
    final selected = PriceCatalogEntry(
      id: 'CONVEYOR_INTERPOLATED_${lower.id}_${upper.id}_${site.conveyorLengthM.toStringAsFixed(2)}',
      source: '2026 설계단가',
      domain: lower.domain,
      kind: '직선보간',
      code: '직선보간-컨베이어길이',
      name: requestedName.replaceAll(' 자재', '').trim(),
      spec: requestedSpec,
      unit: unit.isNotEmpty ? unit : lower.unit,
      material: price.roundToDouble(),
      labor: 0,
      expense: 0,
      total: price.roundToDouble(),
      date: lower.date,
      note: '동일 동력 길이 직선보간: ${lower.spec} ↔ ${upper.spec} · 외삽 금지'
          '${site.equipmentMaterial == 'STS' ? ' · STS 적용검토' : ''}',
    );
    return AutoPriceMatchResult(
      selected: selected,
      alternatives: <PriceCatalogEntry>[lower, upper],
      score: site.equipmentMaterial == 'STS' ? 88 : 98,
      reason: site.equipmentMaterial == 'STS'
          ? '수평 컨베이어 길이 직선보간 · STS 재질 적용검토'
          : '수평 컨베이어 길이 사이값 직선보간법 적용',
    );
  }

  static List<double> _rakeGridSpec(PriceCatalogEntry entry) {
    final text = entry.spec.replaceAll(' ', '');
    final match = RegExp(r'\(B\*H\)(\d+(?:\.\d+)?)m\*(\d+(?:\.\d+)?)m', caseSensitive: false)
        .firstMatch(text);
    if (match == null) return const <double>[0, 0];
    return <double>[
      double.tryParse(match.group(1) ?? '') ?? 0,
      double.tryParse(match.group(2) ?? '') ?? 0,
    ];
  }

  static AutoPriceMatchResult? _trashRakeMaterialMatch(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
    String requestedName,
    String requestedSpec,
    String unit,
  ) {
    if (!site.isTrashRakeEquipment) return null;
    if (site.effectiveEquipmentItem.contains('유압')) {
      if (site.rakeStageType == '미지정') return null;
      final matches = catalog.where((entry) {
        final text = entry.name.replaceAll(' ', '');
        return entry.source == '2026 설계단가' &&
            entry.material > 0 &&
            text.contains('자동제진기(유압식${site.rakeStageType})');
      }).toList(growable: false);
      if (matches.isEmpty) return null;
      final entry = matches.first;
      return AutoPriceMatchResult(
        selected: entry,
        alternatives: const <PriceCatalogEntry>[],
        score: 100,
        reason: '유압식 제진기 ${site.rakeStageType} 설계단가 정확 적용 · 설치비별도',
      );
    }
    if (!site.effectiveEquipmentItem.contains('로타리') || site.widthM <= 0 || site.heightM <= 0) {
      return null;
    }
    final candidates = catalog.where((entry) {
      return entry.source == '2026 설계단가' &&
          entry.material > 0 &&
          entry.name.replaceAll(' ', '').contains('자동제진기(로타리식,STS제)') &&
          _rakeGridSpec(entry)[0] > 0;
    }).toList(growable: false);
    for (final entry in candidates) {
      final wh = _rakeGridSpec(entry);
      if ((wh[0] - site.widthM).abs() < 0.001 && (wh[1] - site.heightM).abs() < 0.001) {
        return AutoPriceMatchResult(
          selected: entry,
          alternatives: candidates.where((e) => e.id != entry.id).take(3).toList(),
          score: 100,
          reason: '로타리식 STS 제진기 B×H 정확 일치 · 단가에 설치비 포함',
        );
      }
    }
    final widths = candidates.map((e) => _rakeGridSpec(e)[0]).toSet().toList()..sort();
    final heights = candidates.map((e) => _rakeGridSpec(e)[1]).toSet().toList()..sort();
    double? b0, b1, h0, h1;
    for (final v in widths) {
      if (v <= site.widthM) b0 = v;
      if (v >= site.widthM && b1 == null) b1 = v;
    }
    for (final v in heights) {
      if (v <= site.heightM) h0 = v;
      if (v >= site.heightM && h1 == null) h1 = v;
    }
    if (b0 == null || b1 == null || h0 == null || h1 == null) return null;
    PriceCatalogEntry? corner(double b, double h) {
      for (final e in candidates) {
        final wh = _rakeGridSpec(e);
        if ((wh[0] - b).abs() < 0.001 && (wh[1] - h).abs() < 0.001) return e;
      }
      return null;
    }
    final e00 = corner(b0, h0);
    final e10 = corner(b1, h0);
    final e01 = corner(b0, h1);
    final e11 = corner(b1, h1);
    if (e00 == null || e10 == null || e01 == null || e11 == null) return null;
    double lerp(double a, double b, double t) => a + (b - a) * t;
    final tx = (b1 - b0).abs() < 0.001 ? 0.0 : (site.widthM - b0) / (b1 - b0);
    final ty = (h1 - h0).abs() < 0.001 ? 0.0 : (site.heightM - h0) / (h1 - h0);
    final low = lerp(e00.material, e10.material, tx);
    final high = lerp(e01.material, e11.material, tx);
    final price = lerp(low, high, ty);
    final selected = PriceCatalogEntry(
      id: 'RAKE_BILINEAR_${site.widthM.toStringAsFixed(2)}_${site.heightM.toStringAsFixed(2)}',
      source: '2026 설계단가',
      domain: e00.domain,
      kind: '직선보간',
      code: '직선보간-제진기-BH',
      name: requestedName.replaceAll(' 자재', '').trim(),
      spec: requestedSpec,
      unit: unit.isNotEmpty ? unit : e00.unit,
      material: price.roundToDouble(),
      labor: 0,
      expense: 0,
      total: price.roundToDouble(),
      date: e00.date,
      note: '로타리식 STS 제진기 B×H 격자 내 직선보간(2축) · 설치비 포함 · 외삽 금지',
    );
    return AutoPriceMatchResult(
      selected: selected,
      alternatives: <PriceCatalogEntry>[e00, e10, e01, e11],
      score: 96,
      reason: '로타리식 STS 제진기 B×H 설계단가 격자 내 직선보간 적용',
    );
  }

  static double _rangeMaxM(String value) {
    final match = RegExp(r'~\s*(\d+(?:\.\d+)?)\s*m', caseSensitive: false)
        .firstMatch(value.replaceAll(',', ''));
    return double.tryParse(match?.group(1) ?? '') ?? 0;
  }

  static AutoPriceMatchResult? _levelGaugeMaterialMatch(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
  ) {
    if (!site.isLevelGaugeEquipment) return null;
    if (site.levelGaugeType == '오뚜기식') {
      final matches = catalog.where((e) =>
          e.source == '2026 설계단가' && e.material > 0 && e.name.contains('오뚜기식수위계')).toList();
      if (matches.isEmpty) return null;
      return AutoPriceMatchResult(selected: matches.first, alternatives: matches.skip(1).take(3).toList(), score: 100, reason: '오뚜기식수위계 설계단가 적용');
    }
    final typeName = '${site.levelGaugeType}수위계';
    var candidates = catalog.where((e) {
      if (e.source != '2026 설계단가' || e.material <= 0 || !e.name.contains(typeName)) return false;
      if (site.levelGaugeForm == '일체형' && !e.name.contains('일체형')) return false;
      if (site.levelGaugeForm == '분리형' && !e.name.contains('분리형')) return false;
      final text = '${e.name} ${e.spec}';
      if (site.levelGaugeForm == '분리형') {
        if (site.levelGaugeChannels == 2 && !text.contains('2채널')) return false;
        if (site.levelGaugeChannels == 1 && text.contains('2채널')) return false;
      }
      return _rangeMaxM(e.spec) > 0;
    }).toList(growable: false)
      ..sort((a, b) => _rangeMaxM(a.spec).compareTo(_rangeMaxM(b.spec)));
    if (candidates.isEmpty) return null;
    final target = site.levelGaugeRangeM;
    PriceCatalogEntry? selected;
    for (final e in candidates) {
      if (_rangeMaxM(e.spec) + 0.0001 >= target) {
        selected = e;
        break;
      }
    }
    if (selected == null) return null;
    return AutoPriceMatchResult(
      selected: selected,
      alternatives: candidates.where((e) => e.id != selected!.id).take(3).toList(),
      score: (_rangeMaxM(selected.spec) - target).abs() < 0.001 ? 100 : 95,
      reason: '수위계 형식·채널에 맞는 Range ${_formatCompactNumber(_rangeMaxM(selected.spec))}m 설계단가 적용',
    );
  }

  static AutoPriceMatchResult? _autoDetachmentMaterialMatch(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
  ) {
    if (!site.isAutoDetachmentEquipment) return null;
    final target = _specDiameterMm(site.normalizedDiameterSpec);
    if (target <= 0) return null;
    final matches = catalog.where((e) {
      return e.source == '2026 설계단가' &&
          e.material > 0 &&
          e.name.replaceAll(' ', '').contains('수중모터펌프용자동탈착장치') &&
          (_specDiameterMm(e.spec) - target).abs() < 0.001;
    }).toList(growable: false);
    if (matches.isEmpty) return null;
    return AutoPriceMatchResult(
      selected: matches.first,
      alternatives: matches.skip(1).take(3).toList(),
      score: 100,
      reason: '수중펌프 자동탈착장치 구경 정확 일치 설계단가 적용',
    );
  }

  static AutoPriceMatchResult? _pipeFittingMaterialMatch(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
  ) {
    if (!site.isPipeFittingEquipment) return null;
    final item = site.effectiveEquipmentItem.replaceAll(' ', '');
    final target = _specDiameterMm(site.normalizedDiameterSpec);
    if (target <= 0) return null;
    bool matchesFamily(PriceCatalogEntry e) {
      final name = e.name.replaceAll(' ', '');
      final spec = e.spec.replaceAll(' ', '');
      if (e.source != '2026 설계단가' || e.material <= 0) return false;
      if (item.contains('후렌지고무패킹')) return name.contains('후렌지용고무패킹');
      if (item == '엘보') {
        if (site.equipmentMaterial == 'STS') return name.contains('엘보(STS');
        if (site.equipmentMaterial == 'SS') return name == '엘보(백)';
        return false;
      }
      if (item == '티' && site.equipmentMaterial == 'PE') {
        return name.contains('PE조임식이음관') && spec.contains('정티이');
      }
      // 플랜지는 압력등급, 이경티/레듀샤는 2개 구경이 필요하므로 임의 자동선정 금지.
      return false;
    }
    final matches = catalog.where(matchesFamily).where((e) {
      final mm = _specDiameterMm(e.spec);
      return mm > 0 && (mm - target).abs() < 0.001;
    }).toList(growable: false);
    if (matches.length != 1) return null;
    return AutoPriceMatchResult(
      selected: matches.single,
      alternatives: const <PriceCatalogEntry>[],
      score: 100,
      reason: '배관부속 재질·구경 정확 일치 설계단가 적용',
    );
  }

  static AutoPriceMatchResult? _pipeFittingJointMatch(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
  ) {
    if (!site.isPipeFittingEquipment) return null;
    if (!<String>{'SS', 'STS'}.contains(site.equipmentMaterial)) return null;
    final target = _specDiameterMm(site.normalizedDiameterSpec);
    if (target <= 0) return null;
    final targetName = site.equipmentMaterial == 'STS'
        ? '스테인리스강관용접접합(용접개소당)'
        : '강관용접접합(용접개소당)';
    double carriedDiameter = 0;
    final matches = <PriceCatalogEntry>[];
    for (final entry in catalog) {
      if (entry.source != '2026 기계설비 일위대가') continue;
      final name = entry.name.replaceAll(' ', '');
      if (name != targetName) continue;
      final parsed = _specDiameterMm(entry.spec);
      if (parsed > 0) carriedDiameter = parsed;
      if ((carriedDiameter - target).abs() >= 0.001) continue;
      final locationMatches = site.installationLocation == '옥외'
          ? entry.spec.contains('옥외')
          : entry.spec.contains('옥내');
      if (locationMatches) matches.add(entry);
    }
    if (matches.isEmpty) return null;
    final selected = matches.first;
    return AutoPriceMatchResult(
      selected: selected,
      alternatives: matches.skip(1).take(3).toList(),
      score: 100,
      reason: '${site.equipmentMaterial} 배관부속 ${site.installationLocation} 접합품 정확 적용',
    );
  }

  static AutoPriceMatchResult? _strainerInstallMatch(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
  ) {
    final target = _specDiameterMm(site.normalizedDiameterSpec);
    if (target <= 0) return null;
    final matches = <PriceCatalogEntry>[];
    for (final entry in catalog) {
      if (entry.source != '2026 기계설비 일위대가') continue;
      if (entry.name.replaceAll(' ', '') != '밸브및콕류설치') continue;
      final numbers = RegExp(r'(\d+(?:\.\d+)?)')
          .allMatches(entry.spec.replaceAll(',', ''))
          .map((match) => double.tryParse(match.group(1) ?? '') ?? 0)
          .where((value) => value > 0)
          .toList(growable: false);
      if (numbers.isEmpty) continue;
      final lower = numbers.first;
      final upper = numbers.length >= 2 ? numbers[1] : lower;
      if (target + 0.001 < lower || target - 0.001 > upper) continue;
      matches.add(entry);
    }
    if (matches.isEmpty) return null;
    final selected = matches.first;
    return AutoPriceMatchResult(
      selected: selected,
      alternatives: matches.skip(1).take(3).toList(),
      score: 100,
      reason: '스트레이너 ${site.normalizedDiameterSpec} → 기계설비 밸브 및 콕류 설치품 적용',
    );
  }

  static AutoPriceMatchResult? _servicePipeMaterialMatch(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
  ) {
    final target = _specDiameterMm(site.normalizedDiameterSpec);
    if (target <= 0) return null;
    final isSts = site.equipmentMaterial == 'STS';
    final targetName = isSts ? '배관용STS강관(KSD3576)' : '강관(아연도)';
    final normalizedTargetName = targetName.replaceAll(' ', '');
    final matches = catalog.where((entry) {
      if (entry.source != '2026 설계단가' || entry.material <= 0) return false;
      if (entry.name.replaceAll(' ', '') != normalizedTargetName) return false;
      var diameter = _specDiameterMm(entry.spec);
      if (diameter <= 0 && isSts) {
        final mm = RegExp(r'(\d+(?:\.\d+)?)\s*mm', caseSensitive: false)
            .firstMatch(entry.spec.replaceAll(',', ''));
        diameter = double.tryParse(mm?.group(1) ?? '') ?? 0;
      }
      return (diameter - target).abs() < 0.001;
    }).toList(growable: false);
    if (matches.isEmpty) return null;
    return AutoPriceMatchResult(
      selected: matches.first,
      alternatives: matches.skip(1).take(3).toList(),
      score: 100,
      reason: isSts
          ? '${site.effectiveEquipmentItem} ${site.normalizedDiameterSpec} 배관용 STS강관(KSD3576) 설계단가 정확 적용'
          : '${site.effectiveEquipmentItem} ${site.normalizedDiameterSpec} 일반강관(아연도) 설계단가 정확 적용',
    );
  }

  static AutoPriceMatchResult? _servicePipeInstallMatch(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
  ) {
    final target = _specDiameterMm(site.normalizedDiameterSpec);
    if (target <= 0) return null;
    final isSts = site.equipmentMaterial == 'STS';
    if (isSts) {
      final matches = <PriceCatalogEntry>[];
      double activeDiameter = 0;
      for (final entry in catalog) {
        if (entry.source != '2026 기계설비 일위대가' || entry.total <= 0) continue;
        if (entry.name.replaceAll(' ', '') != '스테인리스강관배관(용접식)(M당)') continue;
        final parsedDiameter = _specDiameterMm(entry.spec);
        if (parsedDiameter > 0) activeDiameter = parsedDiameter;
        final location = entry.spec.contains('옥외')
            ? '옥외'
            : entry.spec.contains('옥내')
                ? '옥내'
                : '';
        if (location != site.installationLocation) continue;
        if ((activeDiameter - target).abs() >= 0.001) continue;
        matches.add(entry);
      }
      if (matches.isEmpty) return null;
      return AutoPriceMatchResult(
        selected: matches.first,
        alternatives: matches.skip(1).take(3).toList(),
        score: 100,
        reason: '${site.effectiveEquipmentItem} ${site.normalizedDiameterSpec} ${site.installationLocation} 스테인리스 강관 배관(용접식) 품 정확 적용',
      );
    }

    final targetName = site.installationLocation == '옥외'
        ? '강관옥외일반배관'
        : '강관기계실일반배관';
    final matches = catalog.where((entry) {
      if (entry.source != '2026 표준시장단가' || entry.total <= 0) return false;
      if (entry.name.replaceAll(' ', '') != targetName) return false;
      if (!entry.spec.contains('고소작업대 미사용')) return false;
      return (_specDiameterMm(entry.spec) - target).abs() < 0.001;
    }).toList(growable: false);
    if (matches.isEmpty) return null;
    return AutoPriceMatchResult(
      selected: matches.first,
      alternatives: matches.skip(1).take(3).toList(),
      score: 100,
      reason: '${site.effectiveEquipmentItem} ${site.normalizedDiameterSpec} ${site.installationLocation} 일반강관 배관품 적용(고소작업대 미사용)',
    );
  }

  static AutoPriceMatchResult? _wireRopeMaterialMatch(
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
  ) {
    final target = site.wireRopeDiameterMm;
    if (target <= 0) return null;
    final matches = catalog.where((entry) {
      if (entry.source != '2026 설계단가' || entry.material <= 0) return false;
      if (entry.name.replaceAll(' ', '') != '와이어로프') return false;
      final parsed = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(entry.spec);
      final diameter = double.tryParse(parsed?.group(1) ?? '') ?? 0;
      return (diameter - target).abs() < 0.001;
    }).toList(growable: false);
    if (matches.isEmpty) return null;
    return AutoPriceMatchResult(
      selected: matches.first,
      alternatives: matches.skip(1).take(3).toList(),
      score: 100,
      reason: '천장주행크레인 와이어로프 D${_formatCompactNumber(target)}mm 설계단가 정확 적용',
    );
  }

  static AutoPriceMatchResult? _namedAuxiliaryInstallMatch(
    List<PriceCatalogEntry> catalog,
    String normalizedName,
    String reason,
  ) {
    final matches = catalog.where((entry) =>
        entry.source == '2026 양배수장 일위대가' &&
        entry.total > 0 &&
        entry.name.replaceAll(' ', '') == normalizedName).toList(growable: false);
    if (matches.isEmpty) return null;
    return AutoPriceMatchResult(
      selected: matches.first,
      alternatives: matches.skip(1).take(3).toList(),
      score: 100,
      reason: reason,
    );
  }

  static List<EstimateItem> generatePriced(
    Project project,
    List<PriceCatalogEntry> catalog,
  ) {
    final generated = generate(project);
    final sitesById = <String, SiteRecord>{
      for (final site in project.sites) site.id: site,
    };
    for (final item in generated.where((item) => item.category != '철거')) {
      if (item.name.startsWith('펌프보수 - ')) {
        final site = sitesById[item.siteId];
        if (site != null) {
          _applyPumpRepairBasis(item, site, catalog);
          continue;
        }
      }
      if (item.category == '펌프보수자재견적' ||
          item.category == '설비보수자재견적' ||
          item.category == '스트레이너자재견적' ||
          item.category == '설비자재견적') {
        item
          ..catalogId = 'QUOTE_${item.siteId}_${item.id}'
          ..priceCode = item.category == '펌프보수자재견적'
              ? '펌프보수견적'
              : (item.category == '스트레이너자재견적'
                  ? '스트레이너자재견적'
                  : (item.category == '설비자재견적'
                      ? '설비자재견적'
                      : '설비보수견적'))
          ..priceSource = '견적'
          ..priceDate = '현장견적 필요'
          ..autoMatched = false
          ..matchScore = 0
          ..materialUnitPrice = 0
          ..laborUnitPrice = 0
          ..expenseUnitPrice = 0
          ..unitPrice = 0
          ..matchReason = item.category == '스트레이너자재견적'
              ? '현재 번들자료에는 PVC 스트레나 자재만 있어 양배수장 기계 스트레이너 자재는 견적 적용'
              : (item.category == '설비자재견적'
                  ? '장비 본체 자재단가 미등록 · 견적 적용'
                  : '보수 자재 견적 입력 대상');
        continue;
      }
      final materialOnlyRequest =
          item.category.contains('재료') || item.category.contains('자재');
      final site = sitesById[item.siteId];
      if (<String>{'설치검토', '잠수부검토', '기전보수검토'}.contains(item.category) ||
          item.category == '수문지수고무자재') {
        item
          ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
          ..priceCode = '적용검토'
          ..priceSource = '견적'
          ..priceDate = '적용조건 확인 필요'
          ..autoMatched = false
          ..matchScore = 0
          ..materialUnitPrice = 0
          ..laborUnitPrice = 0
          ..expenseUnitPrice = 0
          ..unitPrice = 0
          ..matchReason = item.category == '수문지수고무자재'
              ? '수문 P/Y형 지수고무 설계단가 미등록 · 문크기(B+2H)와 단위중량으로 물량 산정 후 견적단가 적용'
              : (item.category == '잠수부검토'
                  ? '잠수부 투입은 수심·접근성·수중 체결상태 확인 후 적용검토'
                  : (item.category == '기전보수검토'
                      ? '현재 번들자료에서 해당 기전분야 보수적산품을 특정하지 못함 · 보수적산품 추가 시 적용, 그 전에는 견적'
                      : '전용 설치품 또는 현장조건 확인 후 적용검토'))
          ..remark = item.category == '수문지수고무자재'
              ? '문크기 기준 길이/중량 자동산정 · 단위중량은 도면/제조사 자료 검토'
              : '적용검토 · 필요 시 견적단가 수기입력';
        continue;
      }
      if (site != null && item.category == '스트레이너설치') {
        final match = _strainerInstallMatch(site, catalog);
        if (match != null) {
          item.applyAutoMatch(match);
          item.remark = '스트레이너 전용 설치품 미등록 → 밸브 및 콕류 설치품 적용';
        } else {
          item
            ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
            ..priceCode = '스트레이너설치검토'
            ..priceSource = '견적'
            ..priceDate = '콕류 품 규격 확인 필요'
            ..autoMatched = false
            ..matchScore = 0
            ..materialUnitPrice = 0
            ..laborUnitPrice = 0
            ..expenseUnitPrice = 0
            ..unitPrice = 0
            ..matchReason = '해당 구경의 밸브 및 콕류 설치품 없음'
            ..remark = '콕류 품이 없으면 제수밸브 품 적용 여부 검토';
        }
        continue;
      }
      if (site != null && item.category == '서비스배관자재') {
        final isSts = site.equipmentMaterial == 'STS';
        final match = _servicePipeMaterialMatch(site, catalog);
        if (match != null) {
          item.applyAutoMatch(match);
          item.remark = isSts
              ? '봉수/드레인 라인 STS 선택 → 배관용 STS강관(KSD3576) 적용'
              : '봉수/드레인 라인 일반강관 선택 → 강관(아연도) 적용';
        } else {
          item
            ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
            ..priceCode = isSts ? 'STS강관자재검토' : '일반강관자재검토'
            ..priceSource = '견적'
            ..priceDate = '강관 규격 확인 필요'
            ..autoMatched = false
            ..matchScore = 0
            ..materialUnitPrice = 0
            ..laborUnitPrice = 0
            ..expenseUnitPrice = 0
            ..unitPrice = 0
            ..matchReason = isSts
                ? '해당 구경 배관용 STS강관(KSD3576) 설계단가 없음'
                : '해당 구경 일반강관(아연도) 설계단가 없음'
            ..remark = isSts
                ? 'STS 미등록 구경은 규격/두께 확인 후 자재견적 적용'
                : '일반강관 규격/두께 확인 후 자재견적 적용';
        }
        continue;
      }
      if (site != null && item.category == '서비스배관설치') {
        final isSts = site.equipmentMaterial == 'STS';
        final match = _servicePipeInstallMatch(site, catalog);
        if (match != null) {
          item.applyAutoMatch(match);
          item.remark = isSts
              ? 'STS ${site.installationLocation} 스테인리스 강관 배관(용접식) 품 적용'
              : '일반강관 ${site.installationLocation} 일반배관 품 적용 · 기본 고소작업대 미사용';
        } else {
          item
            ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
            ..priceCode = isSts ? 'STS강관배관품검토' : '일반강관배관품검토'
            ..priceSource = '견적'
            ..priceDate = '배관 품 규격 확인 필요'
            ..autoMatched = false
            ..matchScore = 0
            ..materialUnitPrice = 0
            ..laborUnitPrice = 0
            ..expenseUnitPrice = 0
            ..unitPrice = 0
            ..matchReason = isSts
                ? '해당 구경/위치의 스테인리스 강관 배관(용접식) 품 없음'
                : '해당 구경/위치의 강관 일반배관 품 없음'
            ..remark = isSts
                ? 'STS 용접식 배관품 미등록 규격은 적용검토'
                : '고소작업 필요 시 해당 품으로 재검토';
        }
        continue;
      }
      if (site != null && item.category == '와이어로프자재') {
        final match = _wireRopeMaterialMatch(site, catalog);
        if (match != null) {
          item.applyAutoMatch(match);
          item.remark = '와이어로프 자재만 자동적용 · 교체 작업품은 별도 검토';
        } else {
          item
            ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
            ..priceCode = '와이어로프자재검토'
            ..priceSource = '견적'
            ..priceDate = '로프 직경 확인 필요'
            ..autoMatched = false
            ..matchScore = 0
            ..materialUnitPrice = 0
            ..laborUnitPrice = 0
            ..expenseUnitPrice = 0
            ..unitPrice = 0
            ..matchReason = 'D9/D12/D16/D20 와이어로프 설계단가와 정확 일치하지 않음'
            ..remark = '미등록 직경은 견적';
        }
        continue;
      }
      if (item.category == '천장크레인설치') {
        final match = _namedAuxiliaryInstallMatch(
          catalog,
          '천정주행기중기설치(ton당)',
          '2026 양배수장 일위대가 천정주행 기중기 설치(ton당) 적용',
        );
        if (match != null) {
          item.applyAutoMatch(match);
          item.remark = '신규설치에만 자동적용 · 교체/보수는 견적';
        }
        continue;
      }
      if (item.category == '감속기설치') {
        final match = _namedAuxiliaryInstallMatch(
          catalog,
          '감속기설치(ton당)',
          '2026 양배수장 일위대가 감속기 설치(ton당) 전용품 적용',
        );
        if (match != null) {
          item.applyAutoMatch(match);
          item.remark = '전동기 유사품 대신 감속기 전용 설치품 우선 적용';
        }
        continue;
      }
      if (item.category == '접합' && site != null) {
        final joint = _pipeFittingJointMatch(site, catalog);
        if (joint != null) {
          item.applyAutoMatch(joint);
          item.remark = '${site.equipmentMaterial} ${site.installationLocation} 접합품 적용';
        } else {
          item
            ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
            ..priceCode = '접합품적용검토'
            ..priceSource = '견적'
            ..priceDate = '재질별 접합품 확인 필요'
            ..autoMatched = false
            ..matchScore = 0
            ..materialUnitPrice = 0
            ..laborUnitPrice = 0
            ..expenseUnitPrice = 0
            ..unitPrice = 0
            ..matchReason = '${site.equipmentMaterial} 배관부속의 해당 구경 접합품 자동근거 없음'
            ..remark = 'SS=강관 용접접합, STS=스테인리스 강관 용접접합 / PE·기타는 적용검토';
        }
        continue;
      }
      if (materialOnlyRequest &&
          site != null &&
          site.usesGateRepairScope) {
        if (_applyGateMaterialBasis(item, site, catalog)) {
          continue;
        }
        final gateType = _normalizeGateType(site.gateWorkItem);
        if (gateType == '일체식분수문' || gateType == '삽자루분수문') {
          item
            ..catalogId = 'MANUAL_GATE_${item.siteId}_${item.id}'
            ..priceCode = '수기입력'
            ..priceSource = '수기입력'
            ..priceDate = ''
            ..autoMatched = false
            ..matchScore = 0
            ..materialUnitPrice = 0
            ..laborUnitPrice = 0
            ..expenseUnitPrice = 0
            ..unitPrice = 0
            ..matchReason = item.matchReason.trim().isEmpty
                ? '$gateType 설계단가 미등록 · 수기입력'
                : item.matchReason
            ..remark = item.remark.trim().isEmpty
                ? '수기입력 · 시중물가지와 비교할것'
                : item.remark;
          continue;
        }
      }
      final matchingCatalog = materialOnlyRequest && site != null
          ? (site.isPumpEquipment
              ? _pumpMaterialCatalog(catalog, site.effectiveEquipmentItem)
              : (_isValveCostEquipment(site)
                  ? _valveMaterialCatalog(catalog, site)
                  : catalog))
          : catalog;
      final exactSubmersibleMaterial = materialOnlyRequest &&
          site != null &&
          site.effectiveEquipmentItem.contains('수중펌프') &&
          !site.isAutoDetachmentEquipment;
      final exactAuxiliaryPumpMaterial = materialOnlyRequest &&
          site != null &&
          (site.effectiveEquipmentItem.replaceAll(' ', '').contains('진공펌프') ||
              site.effectiveEquipmentItem.replaceAll(' ', '').contains('봉수펌프') ||
              site.effectiveEquipmentItem.replaceAll(' ', '').contains('배수펌프'));
      final requiresDoubleSuctionHead = materialOnlyRequest &&
          site != null &&
          site.effectiveEquipmentItem.contains('양흡입');
      final requiresVerticalType = materialOnlyRequest &&
          site != null &&
          site.effectiveEquipmentItem == '입축펌프';
      final requiresVerticalStage = materialOnlyRequest &&
          site != null &&
          site.effectiveEquipmentItem.contains('입축') &&
          site.pumpStageType == '미지정';
      final requiresValveStage = materialOnlyRequest &&
          site != null &&
          site.usesValveStageSpecification &&
          site.valveStageType == '미지정';
      final missingSelectedValveStageCatalog = materialOnlyRequest &&
          site != null &&
          site.usesValveStageSpecification &&
          site.valveStageType != '미지정' &&
          matchingCatalog.isEmpty;
      final requiresConveyorMaterial = materialOnlyRequest && site != null && site.isConveyorEquipment;
      final requiresTrashRakeMaterial = materialOnlyRequest && site != null && site.isTrashRakeEquipment;
      final requiresLevelGaugeMaterial = materialOnlyRequest && site != null && site.isLevelGaugeEquipment;
      final requiresAutoDetachmentMaterial = materialOnlyRequest && site != null && site.isAutoDetachmentEquipment;
      final requiresPipeFittingMaterial = materialOnlyRequest && site != null && site.isPipeFittingEquipment;
      AutoPriceMatchResult? result;
      if (item.category == '하차') {
        item
          ..catalogId = 'FREIGHT_UNLOADING_2030'
          ..priceCode = '하차료'
          ..priceSource = '2026 기전분야 운임단가'
          ..priceDate = '2026'
          ..autoMatched = true
          ..matchScore = 100
          ..materialUnitPrice = 0
          ..laborUnitPrice = 0
          ..expenseUnitPrice = FreightCalculator.unloadingRatePerTon
          ..unitPrice = FreightCalculator.unloadingRatePerTon
          ..matchReason = '운반비와 분리한 하차료 2,030원/ton 적용'
          ..appliedBases.clear()
          ..appliedBases.addAll(<PriceMatchBasis>[
            const PriceMatchBasis(
              id: 'FREIGHT_UNLOADING_2030',
              source: '2026 기전분야 운임단가',
              code: '하차료',
              name: '기계 하차료',
              spec: '2,030원/ton',
              unit: 'ton',
              material: 0,
              labor: 0,
              expense: 2030,
              total: 2030,
              date: '2026',
              note: '운반비 별도 계상',
            ),
          ]);
        continue;
      }
      if (requiresConveyorMaterial && site != null) {
        result = _conveyorMaterialMatch(site, catalog, item.name, item.spec, item.unit);
      } else if (requiresTrashRakeMaterial && site != null) {
        result = _trashRakeMaterialMatch(site, catalog, item.name, item.spec, item.unit);
      } else if (requiresLevelGaugeMaterial && site != null) {
        result = _levelGaugeMaterialMatch(site, catalog);
      } else if (requiresAutoDetachmentMaterial && site != null) {
        result = _autoDetachmentMaterialMatch(site, catalog);
      } else if (requiresPipeFittingMaterial && site != null) {
        result = _pipeFittingMaterialMatch(site, catalog);
      }
      if (requiresDoubleSuctionHead && site != null && site.pumpHeadM > 0) {
        result = _doubleSuctionHeadMaterial(
          site,
          matchingCatalog,
          item.name,
          item.spec,
          item.unit,
        );
      }
      if (materialOnlyRequest &&
          !exactSubmersibleMaterial &&
          !exactAuxiliaryPumpMaterial &&
          !requiresDoubleSuctionHead &&
          !requiresVerticalType &&
          !requiresVerticalStage &&
          !requiresValveStage &&
          !requiresConveyorMaterial &&
          !requiresTrashRakeMaterial &&
          !requiresLevelGaugeMaterial &&
          !requiresAutoDetachmentMaterial &&
          !requiresPipeFittingMaterial) {
        result = AutoPriceMatcher.interpolateMaterial(
          matchingCatalog,
          name: item.name,
          spec: item.spec,
          unit: item.unit,
        );
      }
      if (!requiresVerticalType && !requiresVerticalStage && !requiresValveStage &&
          !requiresConveyorMaterial && !requiresTrashRakeMaterial &&
          !requiresLevelGaugeMaterial && !requiresAutoDetachmentMaterial &&
          !requiresPipeFittingMaterial &&
          !(requiresDoubleSuctionHead && result == null)) {
        result ??= AutoPriceMatcher.match(
          matchingCatalog,
          name: item.name,
          spec: item.spec,
          unit: item.unit,
          category: item.category,
        );
      }
      // 기존 2026 설계단가에서 적용 가능한 자재를 찾지 못했을 때만
      // 사용자가 제공한 사급자재 단가대비표를 보조 단가원으로 사용한다.
      // 수중펌프는 기존 원칙대로 직경+동력 정확 일치 설계단가가 없으면 견적이다.
      if (result == null &&
          materialOnlyRequest &&
          !exactSubmersibleMaterial &&
          !exactAuxiliaryPumpMaterial &&
          !requiresDoubleSuctionHead &&
          !requiresVerticalType &&
          !requiresVerticalStage &&
          !requiresValveStage &&
          !requiresConveyorMaterial &&
          !requiresTrashRakeMaterial &&
          !requiresLevelGaugeMaterial &&
          !requiresAutoDetachmentMaterial &&
          !requiresPipeFittingMaterial) {
        final privateCatalog = matchingCatalog
            .where((entry) => entry.source == '사급자재 단가대비표')
            .toList(growable: false);
        result = AutoPriceMatcher.match(
          privateCatalog,
          name: item.name,
          spec: item.spec,
          unit: item.unit,
          category: item.category,
          allowPrivateMaterial: true,
        );
      }
      if (result == null) {
        item
          ..autoMatched = false
          ..matchScore = 0
          ..materialUnitPrice = 0
          ..laborUnitPrice = 0
          ..expenseUnitPrice = 0
          ..unitPrice = 0;
        if (materialOnlyRequest) {
          if (requiresConveyorMaterial) {
            item
              ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
              ..priceCode = '적용검토'
              ..priceSource = '견적'
              ..priceDate = '컨베이어 규격 확인 필요'
              ..matchReason = site?.effectiveEquipmentItem.contains('경사') == true && (site?.conveyorLengthM ?? 0) != 6
                  ? '경사 컨베이어는 현재 동일 동력 6m 단가만 있어 길이 직선보간 불가 · 외삽 금지'
                  : '컨베이어 동력/길이 설계단가 범위 밖 또는 미등록'
              ..remark = '수평형은 6~10m 사이 직선보간 · STS는 재질/할증 적용검토';
          } else if (requiresTrashRakeMaterial) {
            item
              ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
              ..priceCode = '적용검토'
              ..priceSource = '견적'
              ..priceDate = '제진기 규격 확인 필요'
              ..matchReason = site?.effectiveEquipmentItem.contains('유압') == true && site?.rakeStageType == '미지정'
                  ? '유압식 제진기 2단/3단 미지정'
                  : '로타리식 제진기 B×H 설계단가 격자 범위 밖 또는 자료 없음'
              ..remark = '로타리식은 STS·설치비포함 / 유압식은 설치비별도';
          } else if (requiresLevelGaugeMaterial) {
            item
              ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
              ..priceCode = '적용검토'
              ..priceSource = '견적'
              ..priceDate = '수위계 형식 확인 필요'
              ..matchReason = '선택한 방식/형식/Range/채널에 대응하는 2026 설계단가 없음'
              ..remark = '상위 Range 자동적용 범위를 벗어나면 견적';
          } else if (requiresAutoDetachmentMaterial) {
            item
              ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
              ..priceCode = '적용검토'
              ..priceSource = '견적'
              ..priceDate = '자동탈착장치 구경 확인 필요'
              ..matchReason = '수중펌프 자동탈착장치 D150~D350 정확 일치 설계단가 없음'
              ..remark = '구경 확인 후 자재단가 적용 · 잠수부 작업 여부 별도 검토';
          } else if (requiresPipeFittingMaterial) {
            item
              ..catalogId = 'REVIEW_${item.siteId}_${item.id}'
              ..priceCode = '적용검토'
              ..priceSource = '견적'
              ..priceDate = '배관부속 상세규격 확인 필요'
              ..matchReason = '재질/압력등급/이경규격을 하나로 특정할 수 없어 임의 자재단가 적용 금지'
              ..remark = '접합품은 별도 자동적용 · 자재는 상세규격 확인 후 수기/견적';
          } else if (exactSubmersibleMaterial) {
            item
              ..catalogId = 'QUOTE_${item.siteId}_${item.id}'
              ..priceCode = '견적대상'
              ..priceSource = '견적'
              ..priceDate = '현장견적 필요'
              ..matchReason = '수중펌프 직경·동력 정확 일치 설계단가 없음 · 견적 유지'
              ..remark = '자재비 유지 · 견적단가 수기입력';
          } else if (exactAuxiliaryPumpMaterial) {
            item
              ..catalogId = 'QUOTE_${item.siteId}_${item.id}'
              ..priceCode = '견적대상'
              ..priceSource = '견적'
              ..priceDate = '현장견적 필요'
              ..matchReason = '진공/봉수/배수펌프 입력 규격과 정확 일치 설계단가 없음 · 견적 유지'
              ..remark = '구경·동력(kW) 확인 후 자재단가 적용 · 미등록 규격은 견적';
          } else if (requiresDoubleSuctionHead) {
            item
              ..catalogId = 'QUOTE_${item.siteId}_${item.id}'
              ..priceCode = '견적대상'
              ..priceSource = '견적'
              ..priceDate = '양정 확인 필요'
              ..matchReason = site?.pumpHeadM == 0
                  ? '양흡입펌프 양정 H 미입력 · 자동단가 금지'
                  : '동일 구경의 인접 양정 단가 범위 밖 또는 자료 없음 · 외삽 금지'
              ..remark = '양정 사이값은 직선보간 · 범위 밖은 견적';
          } else if (requiresVerticalType) {
            item
              ..catalogId = 'QUOTE_${item.siteId}_${item.id}'
              ..priceCode = '견적대상'
              ..priceSource = '견적'
              ..priceDate = '펌프 형식 확인 필요'
              ..matchReason = '입축펌프 사류/축류 형식 미지정 · 자동단가 금지'
              ..remark = '입축사류펌프 또는 입축축류펌프 선택 후 1상식/2상식 적용';
          } else if (requiresVerticalStage) {
            item
              ..catalogId = 'QUOTE_${item.siteId}_${item.id}'
              ..priceCode = '견적대상'
              ..priceSource = '견적'
              ..priceDate = '상식 확인 필요'
              ..matchReason = '입축펌프 1상식/2상식 미지정 · 자동단가 금지'
              ..remark = '1상식/2상식 확인 후 설계단가 적용';
          } else if (requiresValveStage) {
            item
              ..catalogId = 'QUOTE_${item.siteId}_${item.id}'
              ..priceCode = '견적대상'
              ..priceSource = '견적'
              ..priceDate = '상식 확인 필요'
              ..matchReason = '전동 접형변 1상식/2상식 미지정 · 자동단가 금지'
              ..remark = '밸브 상식 확인 후 설계단가 적용';
          } else if (missingSelectedValveStageCatalog) {
            item
              ..catalogId = 'QUOTE_${item.siteId}_${item.id}'
              ..priceCode = '견적대상'
              ..priceSource = '견적'
              ..priceDate = '설계단가 확인 필요'
              ..matchReason = '${site?.valveStageType ?? ''} 전동 접형변 설계단가 없음 · 다른 상식으로 대체 금지'
              ..remark = '해당 상식 견적단가 확인 후 수기입력';
          } else {
            item
              ..catalogId = 'MANUAL_${item.siteId}_${item.id}'
              ..priceCode = '수기입력'
              ..priceSource = '수기입력'
              ..priceDate = ''
              ..matchReason = '설계단가 미등록 · 수기입력'
              ..remark = '수기입력 · 시중물가지와 비교할것';
          }
        } else {
          item
            ..catalogId = 'QUOTE_${item.siteId}_${item.id}'
            ..priceCode = '견적대상'
            ..priceSource = '견적'
            ..priceDate = '현장견적 필요'
            ..matchReason = '2026 통합 단가자료에 없는 품목으로 견적서 반영';
        }
        continue;
      }
      final inputName = item.name;
      final inputSpec = item.spec;
      item.applyAutoMatch(result);
      if (result.selected.code.startsWith('직선보간')) {
        item.remark = <String>{
          '직선보간법 적용',
          result.selected.note,
          '시중물가지와 비교할것',
        }.join(' · ');
      }
      if (requiresConveyorMaterial && site?.equipmentMaterial == 'STS') {
        item.remark = <String>{
          item.remark,
          'STS 적용검토: 현재 콘베어 설계단가의 재질 명시/STS 할증 여부를 견적과 비교',
        }.where((value) => value.trim().isNotEmpty).join(' · ');
      }
      if (requiresTrashRakeMaterial && site?.effectiveEquipmentItem.contains('로타리') == true) {
        item.remark = <String>{item.remark, '로타리식 STS제 · 자재단가에 설치비 포함'}.where((value) => value.trim().isNotEmpty).join(' · ');
      }
      if (requiresAutoDetachmentMaterial && site?.diverWorkReviewRequired == true) {
        item.remark = <String>{item.remark, '잠수부 작업 적용검토'}.where((value) => value.trim().isNotEmpty).join(' · ');
      }
      if (materialOnlyRequest) {
        item
          ..laborUnitPrice = 0
          ..expenseUnitPrice = 0
          ..unitPrice = item.materialUnitPrice;
        for (var index = 0; index < item.appliedBases.length; index++) {
          final basis = item.appliedBases[index];
          item.appliedBases[index] = PriceMatchBasis(
            id: basis.id,
            source: basis.source,
            code: basis.code,
            name: basis.name,
            spec: basis.spec,
            unit: basis.unit,
            material: basis.material,
            labor: 0,
            expense: 0,
            total: basis.material,
            date: basis.date,
            note: basis.note,
            details: basis.details,
          );
        }
      }
      final keepMatchedMaterial =
          item.priceSource == '2026 설계단가' ||
          item.priceSource == '사급자재 단가대비표' ||
          inputName.contains('잡철물제작설치') ||
          inputName.contains('스크린 제작·설치');
      if (!keepMatchedMaterial && item.materialUnitPrice > 0) {
        // 일반 설치 일위대가에 포함된 자재 성분은 별도 자재비와 중복될 수 있어 제외한다.
        // 단, 잡철물제작설치는 상세 일위대가 자체의 재료비가 구성요소이므로 삭제하지 않는다.
        item
          ..materialUnitPrice = 0
          ..unitPrice = item.laborUnitPrice + item.expenseUnitPrice;
        for (var index = 0; index < item.appliedBases.length; index++) {
          final basis = item.appliedBases[index];
          if (basis.source == '2026 설계단가' ||
              basis.source == '사급자재 단가대비표') {
            continue;
          }
          item.appliedBases[index] = _copyBasis(
            basis,
            material: 0,
            total: basis.labor + basis.expense,
          );
        }
      }
      if (inputName.contains('잡철물제작설치')) {
        final requestedMode = inputSpec.contains('규격철물')
            ? '규격철물설치(일반철재)'
            : inputSpec.contains('제품설치')
                ? '제품설치(일반철재)'
                : '현장제작설치(일반철재)';
        item
          ..name = '잡철물제작설치'
          ..spec = requestedMode
          ..unit = 'ton'
          ..matchReason = '잡철물 제작·설치 ton 물량과 상세 일위대가 자동 적용';
        if (item.appliedBases.isNotEmpty) {
          final basis = item.appliedBases.first;
          item.appliedBases[0] = PriceMatchBasis(
            id: basis.id,
            source: basis.source,
            code: basis.code,
            name: '잡철물제작설치',
            spec: requestedMode,
            unit: 'ton',
            material: basis.material,
            labor: basis.labor,
            expense: basis.expense,
            total: basis.total,
            date: basis.date,
            note: basis.note,
            details: basis.details,
          );
        }
      }
      _normalizeMatchedDisplay(item, inputName, inputSpec);
      item.remark = [
        '자동산출: $inputName / $inputSpec',
        if (item.remark.trim().isNotEmpty) item.remark.trim(),
      ].join(' · ');
    }


    for (final demolition in generated.where((item) => item.category == '철거')) {
      SiteRecord? site;
      for (final candidate in project.sites) {
        if (candidate.id == demolition.siteId ||
            (demolition.siteId.isEmpty &&
                candidate.locationNo == demolition.locationNo)) {
          site = candidate;
          break;
        }
      }
      final baseItems = generated.where(
        (item) =>
            (demolition.siteId.isNotEmpty
                ? item.siteId == demolition.siteId
                : item.locationNo == demolition.locationNo) &&
            item.category != '철거' &&
            (item.category.contains('설치') || item.category.contains('제작')),
      );
      EstimateItem? base = baseItems.isEmpty ? null : baseItems.first;
      if (base == null && site != null) {
        final fallback = AutoPriceMatcher.match(
          catalog,
          name: site.usesGateDimensions
              ? '일체식문비 제작·설치'
              : '${site.effectiveEquipmentItem} 설치',
          spec: site.equipmentSpecification,
          unit: quantityUnitForSelection(site.facilitySelection),
          category: '설치',
        );
        if (fallback != null) {
          base = EstimateItem(
            id: '${demolition.id}_fallback',
            siteId: demolition.siteId,
            locationNo: demolition.locationNo,
          )..applyAutoMatch(fallback);
        }
      }
      _applyDemolition(demolition, site, base, catalog);
    }
    return _splitAndOrder(project, generated);
  }

  static bool _applyGateMaterialBasis(
    EstimateItem item,
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
  ) {
    final gateType = _normalizeGateType(site.gateWorkItem);
    final component = item.name
        .replaceAll(' 자재', '')
        .replaceAll('(자재비)', '')
        .trim();
    if (gateType == '삽자루분수문') {
      final includesWhole = component.contains('삽자루분수문');
      final includesLeaf = component.contains('문비') || includesWhole;
      final includesHandle = component.contains('손잡이') || includesWhole;

      // BUILD84: STS 삽자루 문비는 32,000원/kg(M078200)을 직접 곱하지 않는다.
      // 설계단가에 삽자루 수문 완제품이 있으면 그것을 우선하고, 없으면
      // 사용자 제공 사급자재 '농수로 삽자루 수문 STS' 단가를 사용한다.
      // 부분보수 문비는 완제품 금액에 수문관련 기초자료의 문비 중량비를 곱한다.
      if (site.gateMaterial == 'STS' && includesLeaf) {
        List<({PriceCatalogEntry entry, double areaM2})> collectWholeGate(
          String source,
        ) {
          final found = <({PriceCatalogEntry entry, double areaM2})>[];
          for (final entry in catalog) {
            final name = entry.name.replaceAll(' ', '');
            final spec = entry.spec.replaceAll(' ', '');
            if (entry.source != source || entry.material <= 0) continue;
            if (!name.contains('삽자루') ||
                !(name.contains('수문') || name.contains('문비'))) {
              continue;
            }
            if (!(name.toUpperCase().contains('STS') ||
                spec.toUpperCase().contains('STS'))) {
              continue;
            }
            final match = RegExp(
              r'(\d+(?:\.\d+)?)\s*[xX×*]\s*(\d+(?:\.\d+)?)',
            ).firstMatch(entry.spec);
            final widthMm = double.tryParse(match?.group(1) ?? '');
            final heightMm = double.tryParse(match?.group(2) ?? '');
            if (widthMm == null ||
                heightMm == null ||
                widthMm <= 0 ||
                heightMm <= 0) {
              continue;
            }
            found.add((
              entry: entry,
              areaM2: widthMm * heightMm / 1000000.0,
            ));
          }
          found.sort((a, b) => a.areaM2.compareTo(b.areaM2));
          return found;
        }

        final designWhole = collectWholeGate('2026 설계단가');
        final privateWhole = collectWholeGate('사급자재 단가대비표');
        final wholeCandidates =
            designWhole.isNotEmpty ? designWhole : privateWhole;
        if (wholeCandidates.isNotEmpty) {
          final width = site.widthM > 0 ? site.widthM : 0.6;
          final height = site.heightM > 0 ? site.heightM : 0.3;
          final targetArea = width * height;
          ({PriceCatalogEntry entry, double areaM2})? exact;
          for (final candidate in wholeCandidates) {
            if ((candidate.areaM2 - targetArea).abs() < 0.0000001) {
              exact = candidate;
              break;
            }
          }

          var lower = exact ?? wholeCandidates.first;
          var upper = exact ?? wholeCandidates.last;
          if (exact == null) {
            if (wholeCandidates.length == 1 ||
                targetArea <= wholeCandidates.first.areaM2) {
              lower = upper = wholeCandidates.first;
            } else if (targetArea >= wholeCandidates.last.areaM2) {
              lower = wholeCandidates[wholeCandidates.length - 2];
              upper = wholeCandidates.last;
            } else {
              for (var index = 1; index < wholeCandidates.length; index++) {
                if (targetArea <= wholeCandidates[index].areaM2) {
                  lower = wholeCandidates[index - 1];
                  upper = wholeCandidates[index];
                  break;
                }
              }
            }
          }

          final lowerArea = lower.areaM2;
          final upperArea = upper.areaM2;
          final interpolationRatio = upperArea == lowerArea
              ? targetArea / lowerArea
              : (targetArea - lowerArea) / (upperArea - lowerArea);
          final fullPrice = exact != null
              ? exact.entry.material
              : upperArea == lowerArea
                  ? lower.entry.material * interpolationRatio
                  : lower.entry.material +
                      (upper.entry.material - lower.entry.material) *
                          interpolationRatio;
          final leafWeight = SteelQuantityCalculator.shovelGateLeafKg(site);
          final handleWeight = SteelQuantityCalculator.shovelGateHandleKg(site);
          final wholeWeight = leafWeight + handleWeight;
          final componentWeight = includesWhole ? wholeWeight : leafWeight;
          final weightRatio = wholeWeight <= 0 ? 1.0 : componentWeight / wholeWeight;
          final price = (fullPrice * weightRatio).roundToDouble();
          final bases = <PriceMatchBasis>[
            PriceMatchBasis.fromEntry(lower.entry),
            if (upper.entry.id != lower.entry.id)
              PriceMatchBasis.fromEntry(upper.entry),
          ];
          final isExact = exact != null;
          final source = designWhole.isNotEmpty
              ? '2026 설계단가'
              : '사급자재 단가대비표';
          final methodText = isExact ? '정확규격' : '면적 직선보간';
          item
            ..catalogId = 'GATE_SHOVEL_RATIO_${site.id}_$component'
            ..priceCode = exact?.entry.code ?? '직선보간'
            ..priceSource = source
            ..priceDate = bases
                .map((basis) => basis.date)
                .where((value) => value.isNotEmpty)
                .toSet()
                .join(', ')
            ..autoMatched = true
            ..matchScore = 100
            ..matchReason = includesWhole
                ? '삽자루분수문 STS 완제품 단가 적용'
                : '삽자루분수문 STS 완제품 단가에 문비 중량비 적용'
            ..materialUnitPrice = price
            ..laborUnitPrice = 0
            ..expenseUnitPrice = 0
            ..unitPrice = price
            ..remark = '농수로 삽자루 수문 STS / '
                '${_formatCompactNumber(width)}×${_formatCompactNumber(height)}m / '
                '수문관련 기초자료 삽자루문비 중량계산서 / '
                '문비 ${_formatCompactNumber(leafWeight)}kg / '
                '${includesWhole ? '전체' : '문비'} 중량비 '
                '${_formatCompactNumber(weightRatio * 100)}% / '
                '$methodText · ${source == '사급자재 단가대비표' ? '설계단가 미등록 · 사급자재 대체단가' : '설계단가 적용'}';
          item.appliedBases
            ..clear()
            ..addAll(bases);
          item.alternatives.clear();
          return true;
        }

        item
          ..matchReason = '삽자루분수문 STS 완제품 설계/사급단가 미등록'
          ..remark = '삽자루 문비 자재비는 32,000원/kg 직접 적용 금지 · '
              '완제품 단가 미등록으로 견적 수기입력';
        return false;
      }

      // 손잡이 단독 부분보수는 기존 수문관련 기초자료 기준을 유지한다.
      if (!includesLeaf && includesHandle) {
        final handleBasis = catalog
            .where(
              (entry) =>
                  entry.source == '2026 설계단가' &&
                  entry.material > 0 &&
                  (site.gateMaterial == 'STS'
                      ? entry.code == 'M060238'
                      : entry.code == 'M050656'),
            )
            .toList();
        final handle = handleBasis.isEmpty ? null : handleBasis.first;
        if (handle == null) {
          item
            ..matchReason = '$gateType ${site.gateMaterial} 손잡이 설계단가 미등록'
            ..remark = '${site.gateMaterial} D38급 손잡이 · 재료단가 수기입력';
          return false;
        }
        final price = 1.2 * handle.material;
        item
          ..catalogId = 'GATE_SHOVEL_HANDLE_${site.id}_$component'
          ..priceCode = handle.code
          ..priceSource = '2026 설계단가'
          ..priceDate = handle.date
          ..autoMatched = true
          ..matchScore = 100
          ..matchReason = '삽자루분수문 ${site.gateMaterial} D38급 손잡이 1.2m'
          ..materialUnitPrice = price.roundToDouble()
          ..laborUnitPrice = 0
          ..expenseUnitPrice = 0
          ..unitPrice = price.roundToDouble()
          ..remark = '손잡이 ${site.gateMaterial} D38급 1.2m×'
              '${_formatCompactNumber(handle.material)}원/m';
        item.appliedBases
          ..clear()
          ..add(PriceMatchBasis.fromEntry(handle));
        item.alternatives.clear();
        return true;
      }

      // SS 삽자루 문비는 현재 등록된 완제품 단가가 없으므로 기존 설계재료
      // 기준을 유지한다. STS에는 위의 완제품 중량비 방식만 사용한다.
      final plateBasis = catalog
          .where(
            (entry) =>
                entry.source == '2026 설계단가' &&
                entry.material > 0 &&
                ((entry.name.contains('강판') || entry.name.contains('철판')) &&
                    !entry.name.contains('스테인레스')),
          )
          .toList();
      final plate = plateBasis.isEmpty ? null : plateBasis.first;
      if (includesLeaf && plate == null) {
        item
          ..matchReason = '$gateType SS 설계단가 미등록'
          ..remark = 'SS 삽자루 문비 재료단가 수기입력';
        return false;
      }
      var price = 0.0;
      final bases = <PriceMatchBasis>[];
      final details = <String>[];
      if (includesLeaf && plate != null) {
        final weight = SteelQuantityCalculator.shovelGateLeafKg(site);
        price += weight * plate.material;
        bases.add(PriceMatchBasis.fromEntry(plate));
        details.add(
          '문비 SS · 수문관련 기초자료 삽자루문비 중량계산서 '
          '${_formatCompactNumber(weight)}kg×'
          '${_formatCompactNumber(plate.material)}원/kg',
        );
      }
      if (price <= 0) return false;
      item
        ..catalogId = 'GATE_SHOVEL_SS_${site.id}_$component'
        ..priceCode = bases.map((basis) => basis.code).join('+')
        ..priceSource = '2026 설계단가'
        ..priceDate = bases
            .map((basis) => basis.date)
            .where((value) => value.isNotEmpty)
            .join(', ')
        ..autoMatched = true
        ..matchScore = 100
        ..matchReason = '삽자루분수문 SS 재료중량 자동산출'
        ..materialUnitPrice = price.roundToDouble()
        ..laborUnitPrice = 0
        ..expenseUnitPrice = 0
        ..unitPrice = price.roundToDouble()
        ..remark = '${details.join(' · ')} · 시중물가지와 비교할것';
      item.appliedBases
        ..clear()
        ..addAll(bases);
      item.alternatives.clear();
      return true;
    }

    if (gateType != '일체식분수문') return false;

    final selectedCombination = site.effectiveGateMaterialCombination;

    // 렉크형 권양기는 일체식수문 전체가격의 중량비로 쪼개지 않는다.
    // 동일 용량의 독립 권양기 설계단가가 있으면 우선 적용하고, 없을 때만
    // 사용자가 제공한 사급자재 단가대비표의 동일 용량 가격을 사용한다.
    if (component.contains('권양기')) {
      final targetTon = site.hoistCapacityTon > 0
          ? site.hoistCapacityTon
          : SteelQuantityCalculator.defaultHoistCapacity(site);
      double capacityTon(PriceCatalogEntry entry) {
        final match = RegExp(r'(\d+(?:\.\d+)?)\s*(?:ton|톤)', caseSensitive: false)
            .firstMatch(entry.spec);
        return double.tryParse(match?.group(1) ?? '') ?? 0;
      }
      bool exactCapacity(PriceCatalogEntry entry) =>
          capacityTon(entry) > 0 && (capacityTon(entry) - targetTon).abs() < 0.001;
      bool rackHoist(PriceCatalogEntry entry) {
        final name = entry.name.replaceAll(' ', '');
        return (name.contains('랙크형권양기') || name.contains('렉크형권양기')) &&
            !name.contains('저수지');
      }

      PriceCatalogEntry? selected;
      final design = catalog.where(
        (entry) =>
            entry.source == '2026 설계단가' &&
            entry.material > 0 &&
            rackHoist(entry) &&
            exactCapacity(entry),
      );
      if (design.isNotEmpty) {
        selected = design.first;
      } else {
        final isReservoir = site.facilityCategory.contains('저수지');
        final privateMatches = catalog.where(
          (entry) {
            if (entry.source != '사급자재 단가대비표' ||
                entry.material <= 0 ||
                !exactCapacity(entry)) {
              return false;
            }
            final name = entry.name.replaceAll(' ', '');
            if (!(name.contains('랙크형권양기') || name.contains('렉크형권양기'))) {
              return false;
            }
            return isReservoir ? name.contains('저수지') : !name.contains('저수지');
          },
        );
        if (privateMatches.isNotEmpty) {
          selected = privateMatches.first;
        } else if (isReservoir) {
          final commonPrivate = catalog.where(
            (entry) =>
                entry.source == '사급자재 단가대비표' &&
                entry.material > 0 &&
                rackHoist(entry) &&
                exactCapacity(entry),
          );
          if (commonPrivate.isNotEmpty) selected = commonPrivate.first;
        }
      }
      if (selected != null) {
        item
          ..catalogId = selected.id
          ..priceCode = selected.code
          ..priceSource = selected.source
          ..priceDate = selected.date
          ..autoMatched = true
          ..matchScore = 100
          ..matchReason = selected.source == '2026 설계단가'
              ? '렉크형권양기 ${_formatCompactNumber(targetTon)}톤 설계단가 정확 적용'
              : '설계단가 미등록 · 사급자재 렉크형권양기 ${_formatCompactNumber(targetTon)}톤 적용'
          ..materialUnitPrice = selected.material
          ..laborUnitPrice = 0
          ..expenseUnitPrice = 0
          ..unitPrice = selected.material
          ..remark = '${selected.source} ${selected.code} · 동일 용량 정확 적용'
          ..name = '렉크형권양기'
          ..spec = '${_formatCompactNumber(targetTon)}톤'
          ..unit = '대';
        item.appliedBases
          ..clear()
          ..add(PriceMatchBasis.fromEntry(selected));
        item.alternatives.clear();
        return true;
      }
    }

    // BUILD83: 일체식분수문 부분보수 자재비는 보수재질에 맞는 전체 수문
    // 설계단가를 먼저 잡은 뒤, 수문 기초자료의 구성품 중량비로 배분한다.
    // STS 보수도 kg당 단가(M078200 등)를 직접 곱하지 않는다.
    final candidates = <({PriceCatalogEntry entry, double sizeMm})>[];
    for (final entry in catalog) {
      if (entry.source != '2026 설계단가' ||
          entry.material <= 0 ||
          !(entry.name.replaceAll(' ', '').contains('랙크형일체식분수') &&
              entry.name.replaceAll(' ', '').contains('($selectedCombination)'))) {
        continue;
      }
      final match = RegExp(r'(\d+(?:\.\d+)?)\s*용').firstMatch(entry.spec);
      final size = double.tryParse(match?.group(1) ?? '');
      if (size != null && size > 0) {
        candidates.add((entry: entry, sizeMm: size));
      }
    }
    if (candidates.isEmpty) return false;
    candidates.sort((a, b) => a.sizeMm.compareTo(b.sizeMm));
    final targetSize = SteelQuantityCalculator.gateEquivalentSizeMm(site);
    final targetArea = targetSize * targetSize;
    ({PriceCatalogEntry entry, double sizeMm})? exact;
    for (final candidate in candidates) {
      if ((candidate.sizeMm - targetSize).abs() < 0.001) {
        exact = candidate;
        break;
      }
    }

    var lower = exact ?? candidates.first;
    var upper = exact ?? candidates.last;
    if (exact == null) {
      if (candidates.length == 1 || targetSize <= candidates.first.sizeMm) {
        lower = upper = candidates.first;
      } else if (targetSize >= candidates.last.sizeMm) {
        lower = candidates[candidates.length - 2];
        upper = candidates.last;
      } else {
        for (var index = 1; index < candidates.length; index++) {
          if (targetSize <= candidates[index].sizeMm) {
            lower = candidates[index - 1];
            upper = candidates[index];
            break;
          }
        }
      }
    }
    final lowerArea = lower.sizeMm * lower.sizeMm;
    final upperArea = upper.sizeMm * upper.sizeMm;
    final ratio = upperArea == lowerArea
        ? targetArea / lowerArea
        : (targetArea - lowerArea) / (upperArea - lowerArea);
    final fullPrice = exact != null
        ? exact.entry.material
        : upperArea == lowerArea
            ? lower.entry.material * ratio
            : lower.entry.material +
                (upper.entry.material - lower.entry.material) * ratio;
    final weights = SteelQuantityCalculator.interpolatedGate(site);
    final fullWeight = weights.totalKg;
    double componentWeight;
    if (component.contains('문비')) {
      componentWeight = weights.gateLeafKg;
    } else if (component.contains('문틀')) {
      componentWeight = weights.frameKg;
    } else if (component.contains('렉크') || component.contains('랙')) {
      componentWeight = weights.rackKg;
    } else if (component.contains('권양기')) {
      componentWeight = weights.hoistKg;
    } else if (component.contains('일체식분수문')) {
      componentWeight = fullWeight;
    } else {
      return false;
    }
    final weightRatio = fullWeight <= 0 ? 1.0 : componentWeight / fullWeight;
    final price = (fullPrice * weightRatio).roundToDouble();
    final bases = <PriceMatchBasis>[
      PriceMatchBasis.fromEntry(lower.entry),
      if (upper.entry.id != lower.entry.id)
        PriceMatchBasis.fromEntry(upper.entry),
    ];
    final isExact = exact != null;
    final methodText = isExact ? '설계단가 정확규격' : '직선보간법 적용';
    item
      // 부분보수 구성품은 정확규격 설계단가를 사용하더라도 최종 내역서에서
      // 원 전체수문 품명으로 치환하지 않는다. GATE_ 표식을 유지해 문비/문틀/
      // 렉크바 같은 사용자가 선택한 구성품 행명과 규격을 끝까지 보존한다.
      ..catalogId = isExact
          ? 'GATE_EXACT_${site.id}_$component'
          : 'GATE_INTERPOLATED_${site.id}_$component'
      ..priceCode = exact?.entry.code ?? '직선보간'
      ..priceSource = '2026 설계단가'
      ..priceDate = bases
          .map((basis) => basis.date)
          .where((value) => value.isNotEmpty)
          .toSet()
          .join(', ')
      ..autoMatched = true
      ..matchScore = 100
      ..matchReason = isExact
          ? '랙크형일체식분수비($selectedCombination) 정확규격 단가에 중량비율 적용'
          : '랙크형일체식분수비($selectedCombination) 면적 직선보간 후 중량비율 적용'
      ..materialUnitPrice = price
      ..laborUnitPrice = 0
      ..expenseUnitPrice = 0
      ..unitPrice = price
      ..remark = '랙크형일체식분수비($selectedCombination) / '
          '면적환산 ${_formatCompactNumber(site.widthM)}×'
          '${_formatCompactNumber(site.heightM)}m / '
          '$component 중량비 ${_formatCompactNumber(weightRatio * 100)}% / '
          '$methodText · 시중물가지와 비교할것';
    item.appliedBases
      ..clear()
      ..addAll(bases);
    item.alternatives.clear();
    return true;
  }

  static void _applyPumpRepairBasis(
    EstimateItem item,
    SiteRecord site,
    List<PriceCatalogEntry> catalog,
  ) {
    final process = item.name.replaceFirst('펌프보수 - ', '').trim();
    final basis = PumpRepairCatalog.basisFor(
      equipmentName: site.effectiveEquipmentItem,
      flowM3h: site.pumpFlowM3h,
      process: process,
    );
    if (basis == null) {
      item
        ..priceSource = '수기입력'
        ..priceCode = '수기입력'
        ..matchReason = '펌프보수 공정 기준 미등록 · 수기입력'
        ..remark = '수기입력 · 펌프보수 적산기준과 비교할것';
      return;
    }

    const fallbackRates = <String, double>{
      '플랜트기계설치공': 230376,
      '특별인부': 226122,
      '기계설치공': 241698,
      '배관공': 247897,
    };
    var labor = 0.0;
    var expense = 0.0;
    final details = <PriceCatalogDetail>[];
    for (final entry in basis.laborQuantities.entries) {
      final rate = _laborRate(
        catalog,
        entry.key,
        fallbackRates[entry.key] ?? 0,
      );
      final amount = rate * entry.value;
      labor += amount;
      details.add(
        PriceCatalogDetail(
          name: entry.key,
          spec: basis.capacityLabel,
          quantity: entry.value,
          unit: '인',
          laborUnitPrice: rate,
          laborAmount: amount,
          totalAmount: amount,
          remark: PumpRepairCatalog.reference,
        ),
      );
    }
    if (basis.usesMobileCrane && !site.useCeilingCrane) {
      final rate = _mobileCraneHourlyRate(basis.craneTon);
      final amount = rate * basis.craneHours;
      expense += amount;
      details.add(
        PriceCatalogDetail(
          name: '이동식크레인',
          spec: '${_formatCompactNumber(basis.craneTon)}ton용',
          quantity: basis.craneHours,
          unit: 'hr',
          expenseUnitPrice: rate,
          expenseAmount: amount,
          totalAmount: amount,
          remark: '천장크레인이 있는 경우 제외',
        ),
      );
    }
    details.add(
      PriceCatalogDetail(
        name: '소계',
        laborAmount: labor,
        expenseAmount: expense,
        totalAmount: labor + expense,
        subtotal: true,
      ),
    );
    final normalizedProcess = process
        .replaceAll(' ', '_')
        .replaceAll('/', '_')
        .replaceAll('·', '_');
    final normalizedCapacity = basis.capacityLabel
        .replaceAll(' ', '_')
        .replaceAll('/', '_')
        .replaceAll('~', '_')
        .replaceAll(',', '')
        .replaceAll('㎥', 'm3');
    final basisId =
        'PUMP_REPAIR_${basis.pumpType}_${normalizedCapacity}_$normalizedProcess';
    item
      ..category = '설치'
      ..name = '${basis.pumpType} 보수 - $process'
      ..spec = '${basis.capacityLabel} / ${site.equipmentSpecification}'
      ..unit = '대'
      ..materialUnitPrice = 0
      ..laborUnitPrice = labor
      ..expenseUnitPrice = expense
      ..unitPrice = labor + expense
      ..catalogId = basisId
      ..priceCode = '펌프보수-$normalizedProcess'
      ..priceSource = '펌프보수 적산기준 일위대가'
      ..priceDate = '2020.11 / 2026 노임'
      ..autoMatched = true
      ..matchScore = 100
      ..matchReason = '${basis.pumpType} ${basis.capacityLabel} 선택 공정품 적용'
      ..remark = <String>[
        PumpRepairCatalog.reference,
        '선택공정: $process',
        if (site.useCeilingCrane && basis.usesMobileCrane)
          '천장크레인 사용으로 이동식크레인 제외',
      ].join(' · ');
    item.appliedBases
      ..clear()
      ..add(
        PriceMatchBasis(
          id: basisId,
          source: item.priceSource,
          code: item.priceCode,
          name: item.name,
          spec: item.spec,
          unit: '대',
          material: 0,
          labor: labor,
          expense: expense,
          total: labor + expense,
          date: item.priceDate,
          note: item.remark,
          details: details,
        ),
      );
  }

  static double _mobileCraneHourlyRate(double tons) {
    final rates = <double, double>{
      2: 52000,
      3: 58000,
      5: 69685,
      10: 91326,
      15: 100064,
      18: 102410,
      20: 102582,
      25: 113000,
      35: 132000,
      45: 151000,
      60: 178000,
      80: 215000,
    };
    var nearest = rates.keys.first;
    for (final candidate in rates.keys) {
      if ((candidate - tons).abs() < (nearest - tons).abs()) nearest = candidate;
    }
    return rates[nearest]!;
  }

  static void _normalizeMatchedDisplay(
    EstimateItem item,
    String requestedName,
    String requestedSpec,
  ) {
    final isHoist = requestedName.contains('권양기');
    final isSubmersiblePump = requestedName.contains('수중펌프');
    final isFreight = requestedName.contains('운반비') || requestedName.contains('운임');
    final isPumpMaterial = requestedName.endsWith('펌프 자재');
    final isIntegratedGate = requestedName.contains('일체식문비') ||
        requestedName.contains('일체식분수문');
    if (isIntegratedGate) {
      item
        ..name = requestedName.replaceAll(' 자재', '').trim()
        ..spec = requestedSpec
        ..unit = '조';
    } else if (isPumpMaterial) {
      item
        ..name = requestedName
        ..spec = requestedSpec;
    } else if (isFreight) {
      item
        ..name = requestedName
        ..spec = requestedSpec
        ..unit = 'ton';
    } else if (isHoist) {
      final capacity = RegExp(r'(\d+(?:\.\d+)?)\s*톤')
              .firstMatch(requestedSpec)
              ?.group(1) ??
          '';
      item
        ..name = '렉크형권양기'
        ..spec = capacity.isEmpty ? requestedSpec : '$capacity톤';
    } else if (isSubmersiblePump &&
        (item.priceSource.contains('일위대가') ||
            item.name.contains('집수정 배수펌프'))) {
      item.name = '수중펌프 교체(보수)';
    }
    for (var index = 0; index < item.appliedBases.length; index++) {
      final basis = item.appliedBases[index];
      var name = basis.name;
      var spec = basis.spec;
      if (isIntegratedGate &&
          (basis.name.contains('일체식문비') ||
              basis.name.contains('일체식분수문') ||
              basis.name.contains('일체식분수비'))) {
        name = requestedName.replaceAll(' 자재', '').trim();
        spec = requestedSpec;
      } else if (isHoist && basis.name.contains('권양기')) {
        final capacity = RegExp(r'(\d+(?:\.\d+)?)\s*톤')
                .firstMatch(requestedSpec)
                ?.group(1) ??
            '';
        name = '렉크형권양기';
        spec = capacity.isEmpty ? requestedSpec : '$capacity톤';
      } else if (isSubmersiblePump &&
          basis.source.contains('일위대가') &&
          (basis.name.contains('펌프') || basis.spec.contains('수중펌프'))) {
        name = '수중펌프 교체(보수)';
      }
      if (name != basis.name || spec != basis.spec) {
        item.appliedBases[index] = _copyBasis(
          basis,
          name: name,
          spec: spec,
          unit: isIntegratedGate ? '조' : basis.unit,
        );
      }
    }
  }

  static PriceMatchBasis _copyBasis(
    PriceMatchBasis basis, {
    String? name,
    String? spec,
    String? unit,
    double? material,
    double? labor,
    double? expense,
    double? total,
  }) =>
      PriceMatchBasis(
        id: basis.id,
        source: basis.source,
        code: basis.code,
        name: name ?? basis.name,
        spec: spec ?? basis.spec,
        unit: unit ?? basis.unit,
        material: material ?? basis.material,
        labor: labor ?? basis.labor,
        expense: expense ?? basis.expense,
        total: total ?? basis.total,
        date: basis.date,
        note: basis.note,
        details: basis.details,
      );


  static void _applyDemolition(
    EstimateItem demolition,
    SiteRecord? site,
    EstimateItem? base,
    List<PriceCatalogEntry> catalog,
  ) {
    final equipmentName = site?.effectiveEquipmentItem ?? '시설';
    final pumpBasis = site == null ? null : _pumpDemolitionBasis(site);
    if (pumpBasis != null) {
      final mechanicalRate = _laborRate(catalog, '기계설비공', 241698);
      final commonRate = _laborRate(catalog, '보통인부', 172068);
      final mechanicalAmount = mechanicalRate * pumpBasis[1];
      final commonAmount = commonRate * pumpBasis[2];
      final labor = mechanicalAmount + commonAmount;
      final expense = labor * 0.02;
      final details = <PriceCatalogDetail>[
        PriceCatalogDetail(
          name: '4-1-6 펌프 해체',
          spec: '${_formatCompactNumber(pumpBasis[0])}kW 이하',
        ),
        PriceCatalogDetail(
          name: '기계설비공',
          quantity: pumpBasis[1],
          unit: '인',
          laborUnitPrice: mechanicalRate,
          laborAmount: mechanicalAmount,
          totalAmount: mechanicalAmount,
        ),
        PriceCatalogDetail(
          name: '보통인부',
          quantity: pumpBasis[2],
          unit: '인',
          laborUnitPrice: commonRate,
          laborAmount: commonAmount,
          totalAmount: commonAmount,
        ),
        PriceCatalogDetail(
          name: '공구손료 및 경장비',
          spec: '인력품의 2%',
          quantity: 1,
          unit: '식',
          expenseAmount: expense,
          totalAmount: expense,
        ),
        PriceCatalogDetail(
          name: '소계',
          laborAmount: labor,
          expenseAmount: expense,
          totalAmount: labor + expense,
          subtotal: true,
        ),
      ];
      demolition
        ..name = '$equipmentName 철거비'
        ..spec = '표준품셈 4-1-6 · ${_formatCompactNumber(pumpBasis[0])}kW 이하'
        ..unit = '대'
        ..materialUnitPrice = 0
        ..laborUnitPrice = labor
        ..expenseUnitPrice = expense
        ..unitPrice = labor + expense
        ..catalogId = 'STANDARD_2026_4_1_6_${pumpBasis[0]}'
        ..priceCode = '4-1-6'
        ..priceSource = '2026 건설공사 표준품셈'
        ..priceDate = '2026'
        ..autoMatched = true
        ..matchScore = 100
        ..matchReason = '펌프 해체 kW별 품 우선 적용'
        ..remark = '재사용하지 않는 일반펌프 해체 · 공구손료 2%';
      demolition.appliedBases
        ..clear()
        ..add(
          PriceMatchBasis(
            id: demolition.catalogId,
            source: demolition.priceSource,
            code: demolition.priceCode,
            name: '펌프 해체',
            spec: demolition.spec,
            unit: demolition.unit,
            material: 0,
            labor: labor,
            expense: expense,
            total: labor + expense,
            date: '2026',
            note: '펌프 절단 및 해체 포함 · 폐기물 처리비 별도',
            details: details,
          ),
        );
      return;
    }

    final rate = _demolitionRate(site);
    final rateLabel = _demolitionRateLabel(site);
    final baseMaterial = base?.materialUnitPrice ?? 0;
    final baseLabor = base?.laborUnitPrice ?? 0;
    final baseExpense = base?.expenseUnitPrice ?? 0;
    final baseUnclassified = base == null || base.hasComponentPrices
        ? 0.0
        : base.effectiveUnitPrice;
    final material = baseMaterial * rate;
    final labor = baseMaterial > 0 || baseLabor > 0 || baseExpense > 0
        ? baseLabor * rate
        : baseUnclassified * rate;
    final expense = baseExpense * rate;
    final percentage = (rate * 100).round();
    demolition
      ..name = '$equipmentName 철거비'
      ..spec = '$rateLabel · 설치품의 $percentage% (재사용 고려 안함)'
      ..quantity = base?.unit == 'ton' ? (base?.quantity ?? demolition.quantity) : demolition.quantity
      ..unit = base?.unit ?? demolition.unit
      ..materialUnitPrice = material
      ..laborUnitPrice = labor
      ..expenseUnitPrice = expense
      ..unitPrice = material + labor + expense
      ..catalogId = 'STANDARD_2026_4_1_7_$percentage'
      ..priceCode = '4-1-7'
      ..priceSource = '2026 건설공사 표준품셈'
      ..priceDate = '2026'
      ..autoMatched = true
      ..matchScore = 100
      ..matchReason = '표준품셈 4-1-7 $rateLabel 철거율 $percentage% 자동 적용'
      ..remark = '철거비 선택사항 · $rateLabel 설치품 기준 · 재사용 고려 안함';
    demolition.appliedBases
      ..clear()
      ..add(
        PriceMatchBasis(
          id: demolition.catalogId,
          source: demolition.priceSource,
          code: demolition.priceCode,
          name: '$equipmentName 철거',
          spec: demolition.spec,
          unit: demolition.unit,
          material: material,
          labor: labor,
          expense: expense,
          total: material + labor + expense,
          date: '2026',
          note: '4-1-1~4-1-6 우선 적용, 그 외 유사품목 철거율 적용 · 설치품의 재료·노무·경비 성분별 적용',
          details: <PriceCatalogDetail>[
            PriceCatalogDetail(
              name: base?.name ?? '$equipmentName 설치품',
              spec: '$rateLabel 설치품 × $percentage%',
              quantity: rate,
              unit: '율',
              materialUnitPrice: baseMaterial,
              materialAmount: material,
              laborUnitPrice: baseLabor > 0 ? baseLabor : baseUnclassified,
              laborAmount: labor,
              expenseUnitPrice: baseExpense,
              expenseAmount: expense,
              totalAmount: material + labor + expense,
            ),
            PriceCatalogDetail(
              name: '소계',
              materialAmount: material,
              laborAmount: labor,
              expenseAmount: expense,
              totalAmount: material + labor + expense,
              subtotal: true,
            ),
          ],
        ),
      );
  }

  static List<double>? _pumpDemolitionBasis(SiteRecord site) {
    if (!site.effectiveEquipmentItem.contains('펌프') ||
        site.pumpPowerKw <= 0 ||
        site.pumpPowerKw > 75) {
      return null;
    }
    const table = <List<double>>[
      [0.75, 0.245, 0.163],
      [1.5, 0.271, 0.181],
      [2.2, 0.312, 0.208],
      [3.7, 0.359, 0.239],
      [5.5, 0.432, 0.288],
      [7.5, 0.545, 0.363],
      [11, 0.685, 0.457],
      [15, 0.727, 0.485],
      [22, 1.175, 0.783],
      [37, 1.517, 1.011],
      [55, 2.440, 1.627],
      [75, 2.989, 1.993],
    ];
    return table.firstWhere((basis) => site.pumpPowerKw <= basis[0]);
  }

  static double _laborRate(
    List<PriceCatalogEntry> catalog,
    String name,
    double fallback,
  ) {
    final target = name.replaceAll(' ', '');
    final aliases = <String>{
      target,
      if (target == '기계설치공') '기계설비공',
    };
    for (final entry in catalog) {
      final candidate = entry.name.replaceAll(' ', '');
      if (entry.kind == '노임' && aliases.contains(candidate)) {
        return entry.labor > 0 ? entry.labor : entry.total;
      }
    }
    return fallback;
  }

  static double _demolitionRate(SiteRecord? site) {
    final value = ('${site?.effectiveEquipmentGroup ?? ''} '
            '${site?.effectiveEquipmentItem ?? ''}')
        .replaceAll(' ', '');
    if (value.contains('펌프') || value.contains('팬') || value.contains('송풍기')) {
      return 0.4;
    }
    if (value.contains('배관') || value.contains('보온')) return 0.4;
    if (value.contains('밸브') ||
        value.contains('제수변') ||
        value.contains('접형변') ||
        value.contains('체크밸브')) {
      return 0.5;
    }
    if (value.contains('권양기') || value.contains('크레인')) return 0.5;
    if (value.contains('문비') ||
        value.contains('문틀') ||
        value.contains('수문') ||
        value.contains('랙') ||
        value.contains('렉') ||
        value.contains('스크린')) {
      return 0.5;
    }
    if (value.contains('히터') || value.contains('탱크')) return 0.5;
    return 0.6;
  }

  static String _demolitionRateLabel(SiteRecord? site) {
    final value = ('${site?.effectiveEquipmentGroup ?? ''} '
            '${site?.effectiveEquipmentItem ?? ''}')
        .replaceAll(' ', '');
    if (value.contains('펌프') || value.contains('팬') || value.contains('송풍기')) {
      return '펌프·팬류';
    }
    if (value.contains('배관')) return '배관류';
    if (value.contains('보온')) return '보온재';
    if (value.contains('밸브') ||
        value.contains('제수변') ||
        value.contains('접형변') ||
        value.contains('체크밸브')) {
      return '밸브류';
    }
    if (value.contains('권양기') || value.contains('크레인')) {
      return '크레인·권양기';
    }
    if (value.contains('문비') ||
        value.contains('문틀') ||
        value.contains('수문') ||
        value.contains('랙') ||
        value.contains('렉') ||
        value.contains('스크린')) {
      return '철구조물';
    }
    if (value.contains('히터') || value.contains('탱크')) return '가열기·탱크';
    return '기계류';
  }

  static List<EstimateItem> _splitAndOrder(
    Project project,
    List<EstimateItem> generated,
  ) {
    final result = <EstimateItem>[];
    for (final item in generated) {
      if (item.category == '철거') {
        item.category = '철거비';
        result.add(item);
        continue;
      }
      if (item.category == '운반') {
        item.category = '운반비';
        result.add(item);
        continue;
      }
      if (item.category == '하차') {
        item.category = '하차료';
        result.add(item);
        continue;
      }
      if (item.priceSource == '견적') {
        if (item.category.contains('재료') || item.category.contains('자재')) {
          item.category = '재료비';
        } else if (item.category.contains('운반')) {
          item.category = '운반비';
        } else {
          item.category = '설치비';
        }
        result.add(item);
        continue;
      }
      final hasMaterial = item.materialUnitPrice > 0;
      final hasInstallation =
          item.laborUnitPrice > 0 || item.expenseUnitPrice > 0;
      final detailedUnitCost = item.appliedBases.any(
        (basis) => basis.source.contains('일위대가') && basis.details.isNotEmpty,
      );
      final hasSeparateMaterialBasis = item.appliedBases.any(
        (basis) =>
            basis.material > 0 && basis.labor == 0 && basis.expense == 0,
      );
      final hasSeparateInstallationBasis = item.appliedBases.any(
        (basis) =>
            basis.material == 0 && (basis.labor > 0 || basis.expense > 0),
      );
      final usesSeparateMaterialAndInstallationBases =
          hasSeparateMaterialBasis && hasSeparateInstallationBasis;
      if (item.category == '서비스배관설치' && hasInstallation) {
        // Standard-market rates can contain minor joining materials while
        // explicitly EXCLUDING the separately-priced steel pipe itself.
        // Splitting the installation rate into two rows duplicated its
        // catalog code and obscured the full installation unit price.
        item.category = '설치비';
        result.add(item);
      } else if (hasMaterial &&
          hasInstallation &&
          detailedUnitCost &&
          !usesSeparateMaterialAndInstallationBases) {
        item.category = '설치비';
        _applyInstallationBasisDisplay(item);
        result.add(item);
      } else if (hasMaterial && hasInstallation) {
        result
          ..add(_materialItem(item))
          ..add(_installationItem(item));
      } else if (hasMaterial) {
        item.category = '재료비';
        _applyMaterialBasisDisplay(item);
        result.add(item);
      } else if (hasInstallation) {
        final strainerInstall = item.category == '스트레이너설치';
        item.category = '설치비';
        _applyInstallationBasisDisplay(item);
        if (strainerInstall) {
          // Catalog basis: '밸브 및 콕류 설치'. Survey work: '스트레이너 설치'.
          // Preserve the equipment label; the original basis remains
          // available in appliedBases and matchReason.
          item.name = '스트레이너 설치';
        }
        result.add(item);
      } else {
        if (item.category.contains('재료') || item.category.contains('자재')) {
          item.category = '재료비';
        }
        result.add(item);
      }
    }
    return _sortItems(project, _deduplicateExactItems(result));
  }

  static List<EstimateItem> _deduplicateExactItems(List<EstimateItem> items) {
    final unique = <String, EstimateItem>{};
    for (final item in items) {
      final key = <String>[
        item.siteId.isNotEmpty ? item.siteId : item.locationNo,
        item.category.replaceAll(' ', ''),
        item.name.replaceAll(' ', ''),
        item.spec.replaceAll(' ', ''),
        item.unit,
      ].join('|');
      final previous = unique[key];
      if (previous == null ||
          (previous.appliedBases.isEmpty && item.appliedBases.isNotEmpty)) {
        unique[key] = item;
      }
    }
    return unique.values.toList(growable: false);
  }

  static PriceMatchBasis? _materialBasis(EstimateItem source) {
    for (final basis in source.appliedBases) {
      if (basis.material > 0 && basis.labor == 0 && basis.expense == 0) {
        return basis;
      }
    }
    for (final basis in source.appliedBases) {
      if (basis.material > 0) return basis;
    }
    return null;
  }

  static PriceMatchBasis? _installationBasis(EstimateItem source) {
    for (final basis in source.appliedBases) {
      if (basis.source.contains('일위대가') &&
          (basis.labor > 0 || basis.expense > 0)) {
        return basis;
      }
    }
    for (final basis in source.appliedBases) {
      if (basis.labor > 0 || basis.expense > 0) return basis;
    }
    return null;
  }

  static void _applyMaterialBasisDisplay(EstimateItem item) {
    if (item.catalogId.startsWith('GATE_')) return;
    // 권양기 단가근거에는 '랙크형' 표기도 있으나 내역서 품명은 사용자가 쓰는
    // '렉크형권양기'로 통일한다. 적용근거의 원 품명/코드는 appliedBases에 보존한다.
    final compactName = item.name.replaceAll(' ', '');
    if (compactName.contains('렉크형권양기') || compactName.contains('랙크형권양기')) {
      item.name = '렉크형권양기';
      return;
    }
    // 펌프 자재는 선택 설비명이 내역서 행명으로 유지되어야 한다.
    // 단가 근거의 제품명(예: 양흡입볼류트펌프)은 적용근거에만 표시한다.
    if (item.name.endsWith('펌프 자재')) return;
    final basis = _materialBasis(item);
    if (basis == null) return;
    item
      ..name = basis.name
      ..spec = basis.spec
      ..unit = basis.unit;
  }

  static void _applyInstallationBasisDisplay(EstimateItem item) {
    final basis = _installationBasis(item);
    if (basis == null) return;
    item
      ..name = basis.name
      ..spec = basis.spec
      ..unit = basis.unit;
  }

  static EstimateItem _materialItem(EstimateItem source) {
    final basis = _materialBasis(source);
    final preserveGateDisplay = source.catalogId.startsWith('GATE_');
    return EstimateItem(
      id: '${source.id}_material',
      siteId: source.siteId,
      locationNo: source.locationNo,
      category: '재료비',
      name: preserveGateDisplay ? source.name : basis?.name ?? source.name,
      spec: preserveGateDisplay ? source.spec : basis?.spec ?? source.spec,
      unit: preserveGateDisplay ? source.unit : basis?.unit ?? source.unit,
      quantity: source.quantity,
      unitPrice: source.materialUnitPrice,
      materialUnitPrice: source.materialUnitPrice,
      catalogId: source.catalogId,
      priceCode: source.priceCode,
      priceSource: source.priceSource,
      priceDate: source.priceDate,
      autoMatched: source.autoMatched,
      matchScore: source.matchScore,
      matchReason: source.matchReason,
      appliedBases: source.appliedBases
          .where((basis) => basis.material > 0)
          .map(
            (basis) => _copyBasis(
              basis,
              labor: 0,
              expense: 0,
              total: basis.material,
            ),
          )
          .toList(),
      alternatives: List<PriceMatchBasis>.from(source.alternatives),
      remark: source.remark,
    );
  }

  static EstimateItem _installationItem(EstimateItem source) {
    final basis = _installationBasis(source);
    return EstimateItem(
      id: '${source.id}_installation',
      siteId: source.siteId,
      locationNo: source.locationNo,
      category: '설치비',
      name: basis?.name ?? source.name,
      spec: basis?.spec ?? source.spec,
      unit: basis?.unit ?? source.unit,
      quantity: source.quantity,
      unitPrice: source.laborUnitPrice + source.expenseUnitPrice,
      laborUnitPrice: source.laborUnitPrice,
      expenseUnitPrice: source.expenseUnitPrice,
      catalogId: source.catalogId,
      priceCode: source.priceCode,
      priceSource: source.priceSource,
      priceDate: source.priceDate,
      autoMatched: source.autoMatched,
      matchScore: source.matchScore,
      matchReason: source.matchReason,
      appliedBases: source.appliedBases
          .where((basis) => basis.labor > 0 || basis.expense > 0)
          .map(
            (basis) => _copyBasis(
              basis,
              material: 0,
              total: basis.labor + basis.expense,
            ),
          )
          .toList(),
      alternatives: List<PriceMatchBasis>.from(source.alternatives),
      remark: source.remark,
    );
  }

  static List<EstimateItem> _sortItems(
    Project project,
    Iterable<EstimateItem> source,
  ) {
    final items = source.toList();
    final siteOrder = <String, int>{
      for (var index = 0; index < project.sites.length; index++)
        project.sites[index].id: index,
    };
    final locationOrder = <String, int>{
      for (var index = 0; index < project.sites.length; index++)
        project.sites[index].locationNo: index,
    };
    int rank(EstimateItem item) {
      switch (item.category) {
        case '재료비':
          return 0;
        case '견적':
          return 2;
        case '설치비':
          return 2;
        case '철거비':
        case '철거':
          return 3;
        case '운반비':
        case '운반':
          return 4;
        case '하차료':
        case '하차':
          return 5;
        default:
          return 2;
      }
    }

    items.sort((left, right) {
      final leftSite = siteOrder[left.siteId] ??
          locationOrder[left.locationNo] ??
          project.sites.length;
      final rightSite = siteOrder[right.siteId] ??
          locationOrder[right.locationNo] ??
          project.sites.length;
      final bySite = leftSite.compareTo(rightSite);
      if (bySite != 0) return bySite;
      final byRank = rank(left).compareTo(rank(right));
      if (byRank != 0) return byRank;
      return left.name.compareTo(right.name);
    });
    return items;
  }

  static List<EstimateItem> ordered(Project project) =>
      _sortItems(project, effective(project));

  static List<EstimateItem> effective(Project project) {
    return project.estimateInitialized
        ? project.estimateItems
        : generate(project);
  }

  static void archiveCurrent(Project project) {
    if (!project.estimateInitialized || project.estimateItems.isEmpty) return;
    final createdAt = project.estimateCreatedAt ?? DateTime.now();
    project.estimateHistory.add(
      EstimateSnapshot(
        id: 'estimate_${DateTime.now().microsecondsSinceEpoch}',
        createdAt: createdAt,
        title: project.estimateCoverTitle.trim().isEmpty
            ? project.title
            : project.estimateCoverTitle,
        items: project.estimateItems
            .map((item) => EstimateItem.fromJson(item.toJson()))
            .toList(),
      ),
    );
    project.estimateHistory.sort(
      (a, b) => b.createdAt.compareTo(a.createdAt),
    );
    if (project.estimateHistory.length > 30) {
      project.estimateHistory.removeRange(30, project.estimateHistory.length);
    }
  }

  static void resetFromSites(Project project) {
    archiveCurrent(project);
    project.estimateItems
      ..clear()
      ..addAll(generate(project));
    project
      ..estimateInitialized = true
      ..estimateCreatedAt = DateTime.now();
  }

  static void resetFromSitesWithCatalog(
    Project project,
    List<PriceCatalogEntry> catalog,
  ) {
    archiveCurrent(project);
    project.estimateItems
      ..clear()
      ..addAll(generatePriced(project, catalog));
    project
      ..estimateInitialized = true
      ..estimateEngineVersion = currentEngineVersion
      ..estimateCreatedAt = DateTime.now();
  }

  static double total(Project project) {
    return effective(project).fold<double>(
      0,
      (sum, item) => sum + item.amount,
    );
  }

  static double materialTotal(Project project) => effective(project).fold<double>(
        0,
        (sum, item) => sum + item.materialAmount,
      );

  static double laborTotal(Project project) => effective(project).fold<double>(
        0,
        (sum, item) => sum + item.laborAmount,
      );

  static double expenseTotal(Project project) => effective(project).fold<double>(
        0,
        (sum, item) => sum + item.expenseAmount,
      );
}

class BoqItem {
  const BoqItem(this.category, this.name, this.spec, this.unit, this.qty);
  final String category;
  final String name;
  final String spec;
  final String unit;
  final double qty;
}

class GateWeightBasis {
  const GateWeightBasis({
    required this.sizeMm,
    required this.gateLeafKg,
    required this.frameKg,
    required this.hoistKg,
    required this.rackKg,
  });

  final int sizeMm;
  final double gateLeafKg;
  final double frameKg;
  final double hoistKg;
  final double rackKg;

  double get totalKg => gateLeafKg + frameKg + hoistKg + rackKg;
}

class GateComponentWeights {
  const GateComponentWeights({
    this.gateLeafKg = 0,
    this.frameKg = 0,
    this.hoistKg = 0,
    this.rackKg = 0,
    this.handleKg = 0,
  });

  final double gateLeafKg;
  final double frameKg;
  final double hoistKg;
  final double rackKg;
  final double handleKg;

  double get totalKg =>
      gateLeafKg + frameKg + hoistKg + rackKg + handleKg;
}

class PumpWeightBasis {
  const PumpWeightBasis(this.diameterMm, this.powerKw, this.weightKg);

  final int diameterMm;
  final double powerKw;
  final double weightKg;
}

class EquipmentWeightEstimate {
  const EquipmentWeightEstimate({
    required this.unitWeightKg,
    required this.appliedSpecification,
    required this.basis,
    this.gateComponents = const GateComponentWeights(),
  });

  final double unitWeightKg;
  final String appliedSpecification;
  final String basis;
  final GateComponentWeights gateComponents;
}

class SteelQuantityCalculator {
  const SteelQuantityCalculator._();

  static const List<GateWeightBasis> gateWeights = <GateWeightBasis>[
    GateWeightBasis(sizeMm: 300, gateLeafKg: 21, frameKg: 43, hoistKg: 31, rackKg: 7.7),
    GateWeightBasis(sizeMm: 400, gateLeafKg: 28, frameKg: 50, hoistKg: 31, rackKg: 8.4),
    GateWeightBasis(sizeMm: 500, gateLeafKg: 40, frameKg: 53, hoistKg: 31, rackKg: 9.45),
    GateWeightBasis(sizeMm: 600, gateLeafKg: 50, frameKg: 67, hoistKg: 31, rackKg: 10.15),
    GateWeightBasis(sizeMm: 700, gateLeafKg: 69, frameKg: 82, hoistKg: 31, rackKg: 11.2),
    GateWeightBasis(sizeMm: 800, gateLeafKg: 82, frameKg: 91, hoistKg: 31, rackKg: 11.9),
    GateWeightBasis(sizeMm: 900, gateLeafKg: 100, frameKg: 135, hoistKg: 44, rackKg: 12.6),
    GateWeightBasis(sizeMm: 1000, gateLeafKg: 132, frameKg: 144, hoistKg: 44, rackKg: 13.3),
  ];

  // 첨단기술 스마트 핸드북(기계) 주요자재 중량표.
  static const Map<int, double> _mixedHorizontalPumpKg = <int, double>{
    250: 500, 300: 600, 350: 700, 400: 900, 450: 1100,
    500: 1350, 550: 1670, 600: 2000, 650: 2400, 700: 2800,
    750: 3300, 800: 3900, 850: 4600, 900: 5300, 950: 6000,
    1000: 6800, 1100: 8500, 1200: 9900, 1300: 12000,
    1400: 14000, 1500: 17000, 1600: 20000, 1700: 23000,
    1800: 26000, 1900: 30000, 2000: 33000,
  };
  static const Map<int, double> _mixedVerticalPumpKg = <int, double>{
    250: 550, 300: 660, 350: 770, 400: 990, 450: 1210,
    500: 1480, 550: 1830, 600: 2220, 650: 2640, 700: 3080,
    750: 3630, 800: 4290, 850: 5060, 900: 5830, 950: 6600,
    1000: 7480, 1100: 9350, 1200: 10890, 1300: 13200,
    1400: 15400, 1500: 18700, 1600: 22000, 1700: 25300,
    1800: 28600, 1900: 33000, 2000: 36300,
  };
  static const Map<int, double> _axialHorizontalPumpKg = <int, double>{
    250: 370, 300: 450, 350: 550, 400: 750, 450: 950,
    500: 1200, 550: 1400, 600: 1600, 650: 1900, 700: 2300,
    750: 2600, 800: 3000, 850: 3400, 900: 3800, 950: 4300,
    1000: 4800, 1100: 5800, 1200: 7000, 1300: 8200,
    1400: 9500, 1500: 11000, 1600: 12000, 1700: 14000,
    1800: 16000, 1900: 18000, 2000: 21000,
  };
  static const Map<int, double> _axialVerticalPumpKg = <int, double>{
    250: 400, 300: 490, 350: 600, 400: 820, 450: 1040,
    500: 1320, 550: 1540, 600: 1760, 650: 2090, 700: 2530,
    750: 2860, 800: 3300, 850: 3740, 900: 4180, 950: 4730,
    1000: 5280, 1100: 6380, 1200: 7700, 1300: 9020,
    1400: 10450, 1500: 12100, 1600: 13200, 1700: 15400,
    1800: 17600, 1900: 19800, 2000: 23100,
  };
  static const Map<int, double> _doubleSuctionPumpKg = <int, double>{
    250: 540, 300: 830, 350: 1220, 400: 1350, 450: 1500,
    500: 1660, 550: 2170, 600: 2680, 650: 3100, 700: 3530,
    750: 4170, 800: 4820, 850: 6290, 900: 7760, 950: 8880,
    1000: 10010, 1100: 11500, 1200: 13000, 1300: 17000,
    1400: 20500, 1500: 24000, 1600: 27000, 1700: 30000,
    1800: 33000, 1900: 37000, 2000: 41000,
  };

  static const Map<int, double> _gateValveKg = <int, double>{
    250: 200, 300: 420, 350: 620, 400: 910, 450: 980,
    500: 1200, 550: 1440, 600: 1680, 650: 2000, 700: 2320,
    750: 2770, 800: 3210, 850: 3710, 900: 4220,
  };
  static const Map<int, double> _butterflyValveKg = <int, double>{
    250: 210, 300: 250, 350: 290, 400: 360, 450: 440,
    500: 550, 550: 690, 600: 820, 650: 900, 700: 990,
    750: 1200, 800: 1410, 850: 1600, 900: 1780,
  };
  static const Map<int, double> _checkValveKg = <int, double>{
    250: 290, 300: 380, 350: 460, 400: 520, 450: 610,
    500: 680, 550: 740, 600: 880, 650: 990, 700: 1120,
    750: 1240, 800: 1440, 850: 1690, 900: 1770,
  };
  static const Map<int, double> _flapValveKg = <int, double>{
    250: 50, 300: 60, 350: 70, 400: 80, 450: 100,
    500: 130, 550: 150, 600: 170, 650: 190, 700: 220,
    750: 240, 800: 260, 850: 310, 900: 360,
  };
  static const Map<int, double> _electricGateValveKg = <int, double>{
    75: 118, 100: 143, 125: 197, 150: 263, 200: 319,
    250: 393, 300: 537, 350: 667, 400: 867, 450: 972,
    500: 1152, 600: 1654, 700: 2154, 800: 3197,
    900: 4202, 1000: 5212, 1100: 6950, 1200: 8010,
    1350: 10170, 1500: 12970,
  };
  static const Map<int, double> _steelPipeKgPerMeter = <int, double>{
    250: 38, 300: 45, 350: 52, 400: 60, 450: 68,
    500: 75, 550: 82, 600: 89, 650: 97, 700: 104,
    750: 111, 800: 138, 850: 147, 900: 178, 950: 189,
    1000: 224, 1100: 274, 1200: 329, 1300: 388,
    1400: 418, 1500: 485, 1600: 597, 1700: 634,
    1800: 715, 1900: 756, 2000: 796,
  };
  static const Map<int, double> _waterSealVacuumPumpKg = <int, double>{
    20: 75, 25: 86, 32: 96, 40: 129, 50: 162, 65: 291, 80: 356,
  };

  static double _conveyorWeightKg(SiteRecord site) {
    final p = site.conveyorPowerKw;
    final l = site.conveyorLengthM;
    if (p <= 0 || l <= 0) return 0;
    final table = (p - 0.75).abs() < 0.001
        ? <double, double>{6: 500, 8: 600, 10: 750}
        : ((p - 0.9).abs() < 0.001
            ? <double, double>{6: 600, 8: 700, 10: 900}
            : const <double, double>{});
    if (table.isEmpty) return 0;
    if (site.effectiveEquipmentItem.contains('경사')) {
      // 경사형은 현재 6m 중량자료가 없으므로 동일 동력 수평형 6m를 참고값으로만 사용.
      return (l - 6).abs() < 0.001 ? (table[6] ?? 0) : 0;
    }
    if (l < 6 || l > 10) return 0;
    if (table.containsKey(l)) return table[l] ?? 0;
    final keys = table.keys.toList()..sort();
    for (var i = 1; i < keys.length; i++) {
      if (l < keys[i]) {
        final lo = keys[i - 1], hi = keys[i];
        final t = (l - lo) / (hi - lo);
        return (table[lo] ?? 0) + ((table[hi] ?? 0) - (table[lo] ?? 0)) * t;
      }
    }
    return 0;
  }

  static double _rotaryRakeWeightKg(SiteRecord site) {
    final grid = <double, Map<double, double>>{
      3: {4: 7.1, 5: 7.8, 6: 8.5, 7: 9.0, 8: 9.77},
      4: {4: 8.45, 5: 9.1, 6: 9.94, 7: 10.63, 8: 11.3},
      5: {4: 9.48, 5: 10.33, 6: 11.23, 7: 12.0, 8: 12.93},
      6: {4: 10.6, 5: 11.6, 6: 12.53, 7: 13.55, 8: 14.4},
    };
    final b = site.widthM, h = site.heightM;
    if (b < 3 || b > 6 || h < 4 || h > 8) return 0;
    double lower(Iterable<double> xs, double v) => xs.where((x) => x <= v).reduce((a,b) => a > b ? a : b);
    double upper(Iterable<double> xs, double v) => xs.where((x) => x >= v).reduce((a,b) => a < b ? a : b);
    final bs = grid.keys;
    final b0 = lower(bs,b), b1 = upper(bs,b);
    final hs = grid[b0]!.keys;
    final h0 = lower(hs,h), h1 = upper(hs,h);
    double at(double bb,double hh) => grid[bb]![hh]!;
    double lerp(double a,double z,double t)=>a+(z-a)*t;
    final tx = b1 == b0 ? 0.0 : (b-b0)/(b1-b0);
    final ty = h1 == h0 ? 0.0 : (h-h0)/(h1-h0);
    final ton = lerp(lerp(at(b0,h0),at(b1,h0),tx), lerp(at(b0,h1),at(b1,h1),tx), ty);
    return ton * 1000;
  }

  static const List<PumpWeightBasis> _submersibleAxialPumpWeights =
      <PumpWeightBasis>[
    PumpWeightBasis(300, 7.5, 440), PumpWeightBasis(300, 11, 450),
    PumpWeightBasis(300, 15, 510), PumpWeightBasis(300, 22, 500),
    PumpWeightBasis(300, 30, 520), PumpWeightBasis(350, 7.5, 500),
    PumpWeightBasis(350, 11, 560), PumpWeightBasis(350, 15, 610),
    PumpWeightBasis(350, 18.5, 640), PumpWeightBasis(350, 22, 660),
    PumpWeightBasis(400, 15, 640), PumpWeightBasis(400, 18.5, 690),
    PumpWeightBasis(400, 22, 750), PumpWeightBasis(400, 30, 790),
    PumpWeightBasis(400, 37, 880), PumpWeightBasis(400, 45, 1000),
    PumpWeightBasis(400, 55, 1160), PumpWeightBasis(500, 18.5, 930),
    PumpWeightBasis(500, 22, 950), PumpWeightBasis(500, 30, 970),
    PumpWeightBasis(500, 37, 1120), PumpWeightBasis(500, 55, 1490),
    PumpWeightBasis(600, 30, 1290), PumpWeightBasis(600, 37, 1510),
    PumpWeightBasis(600, 45, 1570), PumpWeightBasis(600, 55, 1740),
    PumpWeightBasis(600, 75, 1960), PumpWeightBasis(700, 45, 1750),
    PumpWeightBasis(700, 55, 1920), PumpWeightBasis(700, 75, 2070),
    PumpWeightBasis(700, 90, 2360), PumpWeightBasis(700, 110, 2420),
    PumpWeightBasis(700, 132, 2460), PumpWeightBasis(800, 55, 2380),
    PumpWeightBasis(800, 75, 2540), PumpWeightBasis(800, 90, 2790),
    PumpWeightBasis(800, 110, 3120), PumpWeightBasis(800, 132, 3480),
    PumpWeightBasis(800, 150, 3780), PumpWeightBasis(800, 185, 4360),
    PumpWeightBasis(900, 75, 3060), PumpWeightBasis(900, 90, 3330),
    PumpWeightBasis(900, 110, 3790), PumpWeightBasis(900, 132, 4260),
    PumpWeightBasis(900, 185, 5390), PumpWeightBasis(900, 200, 5710),
    PumpWeightBasis(900, 220, 6140), PumpWeightBasis(1000, 110, 3900),
    PumpWeightBasis(1000, 132, 4230), PumpWeightBasis(1000, 150, 4610),
    PumpWeightBasis(1000, 185, 5160), PumpWeightBasis(1000, 200, 5400),
    PumpWeightBasis(1000, 220, 5710), PumpWeightBasis(1000, 250, 6180),
    PumpWeightBasis(1000, 270, 6500), PumpWeightBasis(1100, 90, 4710),
    PumpWeightBasis(1100, 110, 4800), PumpWeightBasis(1100, 132, 5080),
    PumpWeightBasis(1100, 150, 5720), PumpWeightBasis(1100, 185, 6400),
    PumpWeightBasis(1100, 220, 6970), PumpWeightBasis(1200, 132, 6100),
    PumpWeightBasis(1200, 150, 6550), PumpWeightBasis(1200, 170, 7220),
    PumpWeightBasis(1200, 210, 7610), PumpWeightBasis(1200, 220, 7710),
    PumpWeightBasis(1200, 250, 8000), PumpWeightBasis(1200, 270, 8500),
    PumpWeightBasis(1200, 300, 9250),
  ];

  static const List<PumpWeightBasis> _submersibleMixedPumpWeights =
      <PumpWeightBasis>[
    PumpWeightBasis(300, 30, 510), PumpWeightBasis(300, 37, 570),
    PumpWeightBasis(300, 45, 590), PumpWeightBasis(350, 30, 710),
    PumpWeightBasis(350, 37, 780), PumpWeightBasis(350, 45, 820),
    PumpWeightBasis(400, 37, 850), PumpWeightBasis(400, 45, 940),
    PumpWeightBasis(400, 55, 1060), PumpWeightBasis(400, 75, 1150),
    PumpWeightBasis(400, 90, 1340), PumpWeightBasis(500, 45, 1210),
    PumpWeightBasis(500, 55, 1380), PumpWeightBasis(500, 75, 1650),
    PumpWeightBasis(500, 90, 1850), PumpWeightBasis(500, 110, 2050),
    PumpWeightBasis(600, 55, 1780), PumpWeightBasis(600, 75, 1950),
    PumpWeightBasis(600, 90, 2110), PumpWeightBasis(600, 110, 2210),
    PumpWeightBasis(600, 132, 2320), PumpWeightBasis(600, 150, 2410),
    PumpWeightBasis(600, 185, 2580), PumpWeightBasis(700, 75, 2070),
    PumpWeightBasis(700, 90, 2260), PumpWeightBasis(700, 110, 2530),
    PumpWeightBasis(700, 132, 2830), PumpWeightBasis(700, 150, 2850),
    PumpWeightBasis(700, 185, 3320), PumpWeightBasis(700, 200, 3520),
    PumpWeightBasis(700, 220, 3790), PumpWeightBasis(800, 110, 2800),
    PumpWeightBasis(800, 132, 3050), PumpWeightBasis(800, 150, 3340),
    PumpWeightBasis(800, 160, 3550), PumpWeightBasis(800, 185, 4070),
    PumpWeightBasis(800, 200, 4390), PumpWeightBasis(800, 250, 5440),
    PumpWeightBasis(800, 270, 5860), PumpWeightBasis(800, 300, 6490),
    PumpWeightBasis(800, 350, 7540), PumpWeightBasis(900, 170, 3970),
    PumpWeightBasis(900, 200, 4420), PumpWeightBasis(900, 220, 4810),
    PumpWeightBasis(900, 250, 5395), PumpWeightBasis(900, 270, 5785),
    PumpWeightBasis(900, 300, 6370), PumpWeightBasis(1000, 170, 5100),
    PumpWeightBasis(1000, 210, 5580), PumpWeightBasis(1000, 240, 6020),
    PumpWeightBasis(1000, 270, 6460), PumpWeightBasis(1000, 300, 6900),
    PumpWeightBasis(1000, 350, 7630), PumpWeightBasis(1000, 400, 8370),
    PumpWeightBasis(1100, 280, 6780), PumpWeightBasis(1100, 320, 7360),
    PumpWeightBasis(1100, 350, 7930), PumpWeightBasis(1100, 400, 8880),
    PumpWeightBasis(1100, 450, 9830), PumpWeightBasis(1100, 500, 10780),
    PumpWeightBasis(1200, 330, 8580), PumpWeightBasis(1200, 370, 9330),
    PumpWeightBasis(1200, 410, 9760),
  ];

  static GateWeightBasis nearestGate(double widthMeters) {
    final target = widthMeters > 0 ? widthMeters * 1000 : 300.0;
    return gateWeights.reduce(
      (current, next) =>
          (next.sizeMm - target).abs() < (current.sizeMm - target).abs()
              ? next
              : current,
    );
  }

  static double gateEquivalentSizeMm(SiteRecord site) {
    final width = site.widthM > 0 ? site.widthM : 0.3;
    final height = site.heightM > 0 ? site.heightM : width;
    return math.sqrt(width * height) * 1000;
  }

  static GateWeightBasis interpolatedGate(SiteRecord site) {
    final target = gateEquivalentSizeMm(site);
    final targetArea = target * target;
    double interpolate(double Function(GateWeightBasis) selector) {
      final firstArea = (gateWeights.first.sizeMm *
              gateWeights.first.sizeMm)
          .toDouble();
      if (target <= gateWeights.first.sizeMm) {
        return selector(gateWeights.first) * targetArea / firstArea;
      }
      if (target >= gateWeights.last.sizeMm) {
        final lower = gateWeights[gateWeights.length - 2];
        final upper = gateWeights.last;
        final lowerArea = (lower.sizeMm * lower.sizeMm).toDouble();
        final upperArea = (upper.sizeMm * upper.sizeMm).toDouble();
        final ratio = (targetArea - lowerArea) / (upperArea - lowerArea);
        return selector(lower) + (selector(upper) - selector(lower)) * ratio;
      }
      for (var index = 1; index < gateWeights.length; index++) {
        final upper = gateWeights[index];
        if (target <= upper.sizeMm) {
          final lower = gateWeights[index - 1];
          final lowerArea = (lower.sizeMm * lower.sizeMm).toDouble();
          final upperArea = (upper.sizeMm * upper.sizeMm).toDouble();
          final ratio = (targetArea - lowerArea) / (upperArea - lowerArea);
          return selector(lower) + (selector(upper) - selector(lower)) * ratio;
        }
      }
      return selector(gateWeights.last);
    }

    return GateWeightBasis(
      sizeMm: target.round(),
      gateLeafKg: interpolate((basis) => basis.gateLeafKg),
      frameKg: interpolate((basis) => basis.frameKg),
      hoistKg: interpolate((basis) => basis.hoistKg),
      rackKg: interpolate((basis) => basis.rackKg),
    );
  }

  static double defaultHoistCapacity(SiteRecord site) {
    final width = site.widthM;
    final height = site.heightM;
    if (width >= 0.8 && width <= 0.9 && height >= 0.8 && height <= 0.9) {
      return 0.8;
    }
    final maximum = width > height ? width : height;
    if (maximum <= 0.7) return 0.5;
    if (maximum <= 0.9) return 0.8;
    return 1.0;
  }

  static double shovelGateLeafKg(SiteRecord site) {
    // 수문관련 기초자료 > '삽자루문비 중량계산서'의
    // 일체식 삽자루 문비(SUS,SUS) 표준중량을 면적 기준으로 직선보간한다.
    // 원본 계산서가 적용중량에 INT()를 사용하므로 kg 단위로 버림한다.
    const areasM2 = <double>[0.09, 0.16, 0.25, 0.36, 0.49];
    const weightsKg = <double>[16.1792, 22.0312, 30.5794, 36.1142, 44.3452];
    final width = site.widthM > 0 ? site.widthM : 0.6;
    final height = site.heightM > 0 ? site.heightM : 0.3;
    final area = width * height;

    double interpolateSegment(int lowerIndex, int upperIndex) {
      final lowerArea = areasM2[lowerIndex];
      final upperArea = areasM2[upperIndex];
      final lowerWeight = weightsKg[lowerIndex];
      final upperWeight = weightsKg[upperIndex];
      final ratio = (area - lowerArea) / (upperArea - lowerArea);
      return lowerWeight + (upperWeight - lowerWeight) * ratio;
    }

    double calculated;
    if (area <= areasM2.first) {
      calculated = interpolateSegment(0, 1);
    } else if (area >= areasM2.last) {
      calculated = interpolateSegment(areasM2.length - 2, areasM2.length - 1);
    } else {
      calculated = weightsKg.last;
      for (var index = 1; index < areasM2.length; index++) {
        if (area <= areasM2[index]) {
          calculated = interpolateSegment(index - 1, index);
          break;
        }
      }
    }
    final floored = calculated.floorToDouble();
    return floored < 1 ? 1.0 : floored;
  }

  static double shovelGateHandleKg(SiteRecord site) {
    const outerDiameterM = 0.0381;
    const thicknessM = 0.0015;
    const lengthM = 1.2;
    final density = site.gateMaterial == 'STS' ? 7930.0 : 7850.0;
    final innerDiameterM = outerDiameterM - thicknessM * 2;
    final area = math.pi / 4 *
        (outerDiameterM * outerDiameterM - innerDiameterM * innerDiameterM);
    return area * lengthM * density;
  }

  static double _diameterMillimeters(SiteRecord site) {
    final match = RegExp(r'(\d+(?:\.\d+)?)')
        .firstMatch(site.normalizedDiameterSpec);
    final parsed = double.tryParse(match?.group(1) ?? '');
    if (parsed != null && parsed > 0) return parsed;
    return site.widthM > 0 ? site.widthM * 1000 : 0.0;
  }

  static double _interpolateWeight(
    Map<int, double> table,
    double target, {
    bool scaleBelow = true,
  }) {
    if (table.isEmpty || target <= 0) return 0;
    final keys = table.keys.toList()..sort();
    final first = keys.first;
    final last = keys.last;
    if (target <= first) {
      if (!scaleBelow) return table[first] ?? 0.0;
      final ratio = target / first;
      final scaled = (table[first] ?? 0.0) * ratio * ratio;
      return scaled < 1 ? 1.0 : scaled;
    }
    if (target >= last) {
      if (keys.length < 2) return table[last] ?? 0.0;
      final previous = keys[keys.length - 2];
      final slope = ((table[last] ?? 0.0) - (table[previous] ?? 0.0)) /
          (last - previous);
      return (table[last] ?? 0.0) + slope * (target - last);
    }
    for (var index = 1; index < keys.length; index++) {
      final upper = keys[index];
      if (target <= upper) {
        final lower = keys[index - 1];
        final lowerWeight = table[lower] ?? 0.0;
        final upperWeight = table[upper] ?? lowerWeight;
        final ratio = (target - lower) / (upper - lower);
        return lowerWeight + (upperWeight - lowerWeight) * ratio;
      }
    }
    return table[last] ?? 0.0;
  }

  static PumpWeightBasis _nearestSubmersibleBasis(
    List<PumpWeightBasis> table,
    double diameterMm,
    double powerKw,
  ) {
    final targetDiameter = diameterMm > 0 ? diameterMm : 300.0;
    final targetPower = powerKw > 0 ? powerKw : table.first.powerKw;
    var best = table.first;
    var bestScore = double.infinity;
    for (final basis in table) {
      final diameterScore = (basis.diameterMm - targetDiameter).abs() / 100;
      final powerScale = targetPower * 0.25 + 1;
      final powerScore = (basis.powerKw - targetPower).abs() / powerScale;
      final score = diameterScore + powerScore;
      if (score < bestScore) {
        best = basis;
        bestScore = score;
      }
    }
    return best;
  }

  static GateComponentWeights gateComponentWeights(SiteRecord site) {
    final gateType = _normalizeGateType(site.gateWorkItem);
    if (gateType == '삽자루분수문') {
      final selected = site.isWholeGateReplacement
          ? const <String>['문비', '손잡이']
          : site.effectiveGateRepairComponents;
      return GateComponentWeights(
        gateLeafKg: selected.any((item) => item.contains('문비'))
            ? shovelGateLeafKg(site)
            : 0,
        handleKg: selected.any((item) => item.contains('손잡이'))
            ? shovelGateHandleKg(site)
            : 0,
      );
    }

    final basis = nearestGate(site.widthM);
    if (site.isWholeGateReplacement) {
      return GateComponentWeights(
        gateLeafKg: basis.gateLeafKg,
        frameKg: basis.frameKg,
        hoistKg: basis.hoistKg,
        rackKg: basis.rackKg,
      );
    }
    final components = site.usesGateRepairScope
        ? site.effectiveGateRepairComponents
        : <String>[site.effectiveEquipmentItem];
    var gateLeafKg = 0.0;
    var frameKg = 0.0;
    var hoistKg = 0.0;
    var rackKg = 0.0;
    for (final raw in components) {
      final item = raw.replaceAll(' ', '');
      if (item.contains('일체식') || item == '분수문') {
        gateLeafKg = basis.gateLeafKg;
        frameKg = basis.frameKg;
        hoistKg = basis.hoistKg;
        rackKg = basis.rackKg;
      } else if (item.contains('문틀')) {
        frameKg = basis.frameKg;
      } else if (item.contains('권양기')) {
        hoistKg = basis.hoistKg;
      } else if (item.contains('랙') ||
          item.contains('렉크') ||
          item.contains('조봉') ||
          item.contains('조봉너트')) {
        rackKg = basis.rackKg;
      } else if (item.contains('문비') ||
          item.contains('수문') ||
          item.contains('자동비') ||
          item.contains('비상비')) {
        gateLeafKg = basis.gateLeafKg;
      }
    }
    if (gateLeafKg + frameKg + hoistKg + rackKg == 0 &&
        !site.usesGateRepairScope) {
      gateLeafKg = basis.gateLeafKg;
    }
    return GateComponentWeights(
      gateLeafKg: gateLeafKg,
      frameKg: frameKg,
      hoistKg: hoistKg,
      rackKg: rackKg,
    );
  }

  static EquipmentWeightEstimate estimate(SiteRecord site) {
    final item = site.effectiveEquipmentItem.replaceAll(' ', '');
    final diameterMm = _diameterMillimeters(site);

    if (site.isOverheadCraneEquipment || site.isReducerEquipment) {
      final weight = site.equipmentWeightTon > 0 ? site.equipmentWeightTon * 1000 : 100.0;
      return EquipmentWeightEstimate(
        unitWeightKg: weight,
        appliedSpecification: site.equipmentSpecification,
        basis: site.equipmentWeightTon > 0
            ? '현장 입력 장비중량 × 수량으로 운반중량 적용'
            : '장비중량 미입력 · 100kg 임시값 및 적용검토',
      );
    }

    if (site.isConveyorEquipment) {
      final weight = _conveyorWeightKg(site);
      return EquipmentWeightEstimate(
        unitWeightKg: weight > 0 ? weight : 100,
        appliedSpecification: site.equipmentSpecification,
        basis: weight > 0
            ? (site.effectiveEquipmentItem.contains('경사')
                ? '동일 동력 수평형 6m 중량 참고 · 경사형 중량 적용검토'
                : '2026 설계단가 콘베어 표기중량 길이 직선보간')
            : '컨베이어 중량 적용검토 · 100kg 임시값',
      );
    }

    if (site.isTrashRakeEquipment && site.effectiveEquipmentItem.contains('로타리')) {
      final weight = _rotaryRakeWeightKg(site);
      return EquipmentWeightEstimate(
        unitWeightKg: weight > 0 ? weight : 100,
        appliedSpecification: site.dimensionSpecification,
        basis: weight > 0
            ? '2026 설계단가 로타리식 STS 제진기 표기중량 B×H 2축 직선보간'
            : '로타리식 제진기 중량 격자 범위 밖 · 적용검토',
      );
    }

    if (site.isAutoDetachmentEquipment) {
      return EquipmentWeightEstimate(
        unitWeightKg: 100,
        appliedSpecification: site.equipmentSpecification,
        basis: '자동탈착장치 중량자료 미등록 · 100kg 임시값 및 적용검토',
      );
    }

    final gateRelated = site.usesGateRepairScope ||
        item.contains('문비') ||
        item.contains('문틀') ||
        item.contains('수문') ||
        item.contains('분수문') ||
        item.contains('삽자루') ||
        item.contains('권양기') ||
        item.contains('랙') ||
        item.contains('렉크');
    if (gateRelated) {
      final gate = gateComponentWeights(site);
      final reference = interpolatedGate(site);
      final sealSelected = site.usesGateRepairScope &&
          site.effectiveGateRepairComponents.contains('지수고무') &&
          site.gateSealUnitWeightKgM > 0;
      final sealLength = sealSelected
          ? (site.widthM + 2 * site.heightM).clamp(0.0, double.infinity)
          : 0.0;
      final sealKg = sealLength * site.gateSealUnitWeightKgM;
      return EquipmentWeightEstimate(
        unitWeightKg: gate.totalKg + sealKg,
        appliedSpecification: sealSelected
            ? '${reference.sizeMm}용(면적 환산) / ${site.gateSealType} 지수고무 ${_formatCompactNumber(sealLength)}m'
            : '${reference.sizeMm}용(면적 환산)',
        basis: (_normalizeGateType(site.gateWorkItem) == '삽자루분수문'
                ? '수문관련 기초자료 삽자루문비 중량계산서 면적 직선보간 및 D38 손잡이 1.2m'
                : '수문 기초자료 일체식수문 중량표 · 면적 직선보간') +
            (sealSelected ? ' + 지수고무 3면(B+2H)×단위중량' : ''),
        gateComponents: gate,
      );
    }

    if (item.contains('펌프')) {
      if (item.contains('진공') || item.contains('봉수')) {
        final weight = _interpolateWeight(
          _waterSealVacuumPumpKg,
          diameterMm > 0 ? diameterMm : 50.0,
        );
        return EquipmentWeightEstimate(
          unitWeightKg: weight,
          appliedSpecification: 'D${_formatCompactNumber(diameterMm > 0 ? diameterMm : 50.0)}',
          basis: '기계 핸드북 수봉식 진공펌프 중량표',
        );
      }
      if (item.contains('배수펌프') && diameterMm <= 100) {
        final weight = diameterMm <= 50 ? 90.0 : 150.0;
        return EquipmentWeightEstimate(
          unitWeightKg: weight,
          appliedSpecification: diameterMm <= 50 ? 'D50 이하' : 'D50~D100',
          basis: '기계 핸드북 보조 배수펌프 중량표',
        );
      }
      if (item.contains('수중')) {
        if (diameterMm < 250) {
          final weight = 80.0 + (site.pumpPowerKw > 0 ? site.pumpPowerKw * 18.0 : 100.0);
          return EquipmentWeightEstimate(
            unitWeightKg: weight,
            appliedSpecification:
                'D${_formatCompactNumber(diameterMm)} / ${_formatCompactNumber(site.pumpPowerKw)}kW',
            basis: '기계 핸드북 수중펌프 표 범위 외 · 동력 비례 보간',
          );
        }
        final mixed = item.contains('사류');
        final basis = _nearestSubmersibleBasis(
          mixed ? _submersibleMixedPumpWeights : _submersibleAxialPumpWeights,
          diameterMm,
          site.pumpPowerKw,
        );
        return EquipmentWeightEstimate(
          unitWeightKg: basis.weightKg,
          appliedSpecification:
              'D${basis.diameterMm} / ${_formatCompactNumber(basis.powerKw)}kW',
          basis: mixed
              ? '기계 핸드북 수중사류펌프 중량표 최근접 규격'
              : '기계 핸드북 수중축류펌프 중량표 최근접 규격',
        );
      }

      Map<int, double> table = _mixedHorizontalPumpKg;
      var basisName = '사류펌프 횡축';
      if (item.contains('양흡입')) {
        table = _doubleSuctionPumpKg;
        basisName = '양흡입 볼류트펌프';
      } else if (item.contains('축류') && item.contains('입축')) {
        table = _axialVerticalPumpKg;
        basisName = '축류펌프 입축';
      } else if (item.contains('축류')) {
        table = _axialHorizontalPumpKg;
        basisName = '축류펌프 횡축';
      } else if (item.contains('입축')) {
        table = _mixedVerticalPumpKg;
        basisName = '사류펌프 입축';
      }
      final target = diameterMm > 0 ? diameterMm : 300.0;
      final weight = _interpolateWeight(table, target);
      return EquipmentWeightEstimate(
        unitWeightKg: weight,
        appliedSpecification: 'D${_formatCompactNumber(target)}',
        basis: '기계 핸드북 $basisName 중량표 보간',
      );
    }

    if (site.usesValveDrive ||
        item.contains('밸브') ||
        item.contains('제수변') ||
        item.contains('접형변') ||
        item.contains('체크') ||
        item.contains('플랩')) {
      final target = diameterMm > 0 ? diameterMm : 250.0;
      Map<int, double> table = _gateValveKg;
      var basisName = '제수변';
      if ((item.contains('제수') || item.contains('급수개폐기')) &&
          site.valveDriveType.contains('전동')) {
        table = _electricGateValveKg;
        basisName = '전동제수밸브';
      } else if (item.contains('접형') || item.contains('버터플라이')) {
        table = _butterflyValveKg;
        basisName = '버터플라이밸브';
      } else if (item.contains('체크')) {
        table = _checkValveKg;
        basisName = '체크밸브(철판제)';
      } else if (item.contains('플랩')) {
        table = _flapValveKg;
        basisName = '플랩밸브';
      }
      final weight = _interpolateWeight(table, target);
      return EquipmentWeightEstimate(
        unitWeightKg: weight,
        appliedSpecification: 'D${_formatCompactNumber(target)}',
        basis: '기계 핸드북 $basisName 중량표 보간',
      );
    }

    if (site.usesLinearLength) {
      final target = diameterMm > 0 ? diameterMm : 250.0;
      final kgPerMeter = _interpolateWeight(_steelPipeKgPerMeter, target);
      final length = site.pipeLengthM > 0 ? site.pipeLengthM : 1.0;
      return EquipmentWeightEstimate(
        unitWeightKg: kgPerMeter * length,
        appliedSpecification:
            'D${_formatCompactNumber(target)} / L=${_formatCompactNumber(length)}m',
        basis: '기계 핸드북 철관 단위중량표 보간',
      );
    }

    if (item.contains('스크린')) {
      final weight = site.widthM * site.heightM * 35;
      return EquipmentWeightEstimate(
        unitWeightKg: weight,
        appliedSpecification: site.dimensionSpecification,
        basis: '스크린 면적×35kg/㎡ 개략중량',
      );
    }
    if (site.usesComponentDimensions) {
      final weight = site.widthM * site.heightM * 45;
      return EquipmentWeightEstimate(
        unitWeightKg: weight,
        appliedSpecification: site.dimensionSpecification,
        basis: '철구조물 면적×45kg/㎡ 개략중량',
      );
    }
    return EquipmentWeightEstimate(
      unitWeightKg: 100,
      appliedSpecification: site.equipmentSpecification,
      basis: '중량자료 미등록 · 100kg 임시값',
    );
  }

  static double gateTotalTons(SiteRecord site) {
    final quantity = site.quantity <= 0 ? 1 : site.quantity;
    return gateComponentWeights(site).totalKg * quantity / 1000;
  }

  static double gateComponentTons(SiteRecord site) {
    final quantity = site.quantity <= 0 ? 1 : site.quantity;
    return gateComponentWeights(site).totalKg * quantity / 1000;
  }

  static double transportTons(SiteRecord site) {
    final quantity = site.quantity <= 0 ? 1 : site.quantity;
    final kilograms = estimate(site).unitWeightKg * quantity;
    final tons = kilograms / 1000;
    return tons < 0.001 ? 0.001 : tons;
  }
}

class FreightBasis {
  const FreightBasis({
    required this.estimatedDistanceKm,
    required this.appliedDistanceKm,
    required this.ratePerTon,
    required this.basis,
  });

  final double estimatedDistanceKm;
  final int appliedDistanceKm;
  final double ratePerTon;
  final String basis;
}

class FreightCalculator {
  static const double unloadingRatePerTon = 2030;
  static const double _gwangjuLatitude = 35.1595;
  static const double _gwangjuLongitude = 126.8526;
  static const double _roadFactor = 1.20;

  static const List<List<num>> rates = <List<num>>[
    [10, 19842],
    [20, 25028],
    [30, 30215],
    [40, 35401],
    [50, 40588],
    [60, 45774],
    [70, 50960],
    [80, 56147],
    [90, 61333],
    [100, 66520],
    [120, 76892],
    [150, 92452],
    [170, 102825],
    [200, 118384],
  ];

  // 좌표가 없는 구버전/주소만 입력된 현장용 광주 기준 시군 대표 적용거리.
  // 좌표가 있으면 아래 표보다 현장 좌표 계산을 우선한다.
  static const Map<String, int> _regionalFallbackKm = <String, int>{
    '광주': 10,
    '나주': 30, '담양': 30, '화순': 30, '장성': 30,
    '함평': 50, '영광': 60, '곡성': 60,
    '영암': 70, '무안': 80, '보성': 80,
    '목포': 90, '장흥': 90, '강진': 90,
    '순천': 100, '구례': 100,
    '고흥': 120, '해남': 120, '광양': 120,
    '여수': 150, '완도': 150, '진도': 150,
    '신안': 170,
  };

  static FreightBasis basisFor(SiteRecord site) {
    final lat = site.mapLatitude;
    final lon = site.mapLongitude;
    if (lat != null && lon != null && lat.abs() <= 90 && lon.abs() <= 180) {
      final straight = _haversineKm(
        _gwangjuLatitude,
        _gwangjuLongitude,
        lat,
        lon,
      );
      final estimatedRoad = math.max(10.0, straight * _roadFactor);
      final applied = _ceilingBand(estimatedRoad);
      return FreightBasis(
        estimatedDistanceKm: estimatedRoad,
        appliedDistanceKm: applied,
        ratePerTon: _rateForBand(applied),
        basis: '광주 기준 현장좌표 직선거리×1.20 도로보정 → 상위 운임구간',
      );
    }
    final address = '${site.mapMatchedAddress} ${site.address}';
    for (final entry in _regionalFallbackKm.entries) {
      if (address.contains(entry.key)) {
        final applied = _ceilingBand(entry.value.toDouble());
        return FreightBasis(
          estimatedDistanceKm: entry.value.toDouble(),
          appliedDistanceKm: applied,
          ratePerTon: _rateForBand(applied),
          basis: '광주 기준 ${entry.key} 시군 대표거리 → 상위 운임구간',
        );
      }
    }
    const fallback = 50;
    return FreightBasis(
      estimatedDistanceKm: fallback.toDouble(),
      appliedDistanceKm: fallback,
      ratePerTon: 40588,
      basis: '현장좌표·지역 미확인 → 기존 50km 임시 적용(주소 확인 필요)',
    );
  }

  static int _ceilingBand(double distanceKm) {
    for (final row in rates) {
      if (distanceKm <= row[0].toDouble() + 0.0001) return row[0].toInt();
    }
    return 200;
  }

  static double _rateForBand(int distanceKm) {
    for (final row in rates) {
      if (row[0].toInt() == distanceKm) return row[1].toDouble();
    }
    return rates.last[1].toDouble();
  }

  static double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusKm = 6371.0088;
    double rad(double value) => value * math.pi / 180.0;
    final dLat = rad(lat2 - lat1);
    final dLon = rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(rad(lat1)) * math.cos(rad(lat2)) *
            math.sin(dLon / 2) * math.sin(dLon / 2);
    return earthRadiusKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}

class BoqRuleEngine {
  static List<BoqItem> create(SiteRecord s) {
    final spec = s.usesGateRepairScope
        ? s.equipmentSpecification
        : s.usesHoistCapacity
            ? '렉크형권양기 / ${_formatCompactNumber(s.hoistCapacityTon)}톤'
            : s.usesDredgingDimensions ||
                    s.usesDiameterSpecification ||
                    s.usesComponentDimensions
                ? s.equipmentSpecification
                : s.dimensionSpecification;
    final q = s.quantity.toDouble();
    final items = <BoqItem>[];

    if (!s.usesDredgingDimensions &&
        (s.includeDemolition || s.actionPlan == '철거만')) {
      if (s.isOverheadCraneEquipment) {
        items.add(
          BoqItem(
            '설치검토',
            '기존 천장주행크레인 철거',
            '신규 설치품 외 철거·교체는 견적 적용',
            '식',
            1,
          ),
        );
      } else {
        final name = s.facilityCategory.trim().isNotEmpty
            ? '기존 ${s.gateWorkItem} 철거'
            : '기존 시설 철거';
        items.add(BoqItem('철거', name, spec, '개', q));
      }
    }

    final valveTarget = s.effectiveEquipmentItem.contains('밸브') ||
        s.effectiveEquipmentItem.contains('제수변') ||
        s.effectiveEquipmentItem.contains('접형변') ||
        s.effectiveEquipmentItem.contains('체크변') ||
        (s.facilityType == '양수장_밸브·관로' && s.equipmentSubtype == '밸브');
    if (valveTarget && s.actionPlan.contains('교체') &&
        s.valveReplacementScope != '전체 교체') {
      // 기존 복합 밸브 설계단가를 부분 교체에 그대로 사용하면 과다계상된다.
      // 본체·액추에이터별 자재 및 조립/시운전 견적행만 제공한다.
      final part = s.valveReplacementScope == '액추에이터만 교체'
          ? '액추에이터' : '밸브 본체';
      final partialSpec = '$spec / ${s.valveDriveType} / ${s.valveReplacementScope}';
      items.clear(); // 부품 교체에 기존 밸브 전체 철거비 자동 적용 방지
      if (s.includeDemolition) {
        items.add(BoqItem('기전보수검토', '$part 분해·철거(견적)', partialSpec, '대', q));
      }
      items.add(BoqItem('설비보수자재견적', '$part 자재(견적)', partialSpec, '대', q));
      items.add(BoqItem('기전보수검토', '$part 교체·조립·시험(견적)', partialSpec, '대', q));
      return items;
    }

    if (s.actionPlan == '보수' && s.isPumpEquipment) {
      final repairSpec = <String>[
        s.effectiveEquipmentItem,
        s.normalizedDiameterSpec,
        if (s.pumpPowerKw > 0) '${_formatCompactNumber(s.pumpPowerKw)}kW',
        if (s.pumpHeadM > 0) 'H=${_formatCompactNumber(s.pumpHeadM)}m',
        if (s.pumpStageType != '미지정') s.pumpStageType,
        if (s.pumpFlowM3h > 0) s.pumpFlowSpecification,
      ].where((value) => value.trim().isNotEmpty).toSet().join(' / ');
      for (final process in s.effectivePumpRepairProcesses) {
        items.add(
          BoqItem(
            '펌프보수',
            '펌프보수 - $process',
            repairSpec,
            '대',
            q,
          ),
        );
      }
      // 모든 펌프 보수에는 자재비 입력 여유행을 유지한다.
      // 설계단가가 없는 베어링·케이블·임펠러 등은 현장 견적을 수기로
      // 입력할 수 있도록 견적 5행을 항상 남긴다.
      for (var quoteIndex = 1; quoteIndex <= 5; quoteIndex++) {
        items.add(
          BoqItem(
            '펌프보수자재견적',
            '견적$quoteIndex',
            '$repairSpec / 펌프 보수자재 직접입력',
            '식',
            1,
          ),
        );
      }
      return items;
    }

    if (s.usesStationRepairChecklist) {
      final repairComponents = s.effectiveStationRepairComponents;
      for (final component in repairComponents) {
        if (s.isOverheadCraneEquipment && component == '와이어로프') {
          final ropeSpec = <String>[
            if (s.wireRopeDiameterMm > 0)
              'D${_formatCompactNumber(s.wireRopeDiameterMm)}mm',
            if (s.wireRopeLengthM > 0)
              'L=${_formatCompactNumber(s.wireRopeLengthM)}m',
          ].join(' / ');
          items.add(
            BoqItem(
              '와이어로프자재',
              '와이어로프 자재',
              ropeSpec.isEmpty ? '규격 적용검토' : ropeSpec,
              'm',
              s.wireRopeLengthM > 0 ? s.wireRopeLengthM : 1,
            ),
          );
          items.add(
            BoqItem(
              '기전보수검토',
              '천장주행크레인 와이어로프 교체',
              ropeSpec.isEmpty ? '작업품 적용검토' : ropeSpec,
              '식',
              1,
            ),
          );
          continue;
        }
        items.add(
          BoqItem(
            '설비보수자재견적',
            '$component 자재',
            '${s.effectiveEquipmentItem} / $component',
            '식',
            1,
          ),
        );
      }
      if (repairComponents.isNotEmpty && !s.isOverheadCraneEquipment) {
        items.add(
          BoqItem(
            '기전보수검토',
            '${s.effectiveEquipmentItem} 부분보수',
            repairComponents.join(', '),
            '식',
            1,
          ),
        );
      } else if (repairComponents.isNotEmpty &&
          s.isOverheadCraneEquipment &&
          repairComponents.any((component) => component != '와이어로프')) {
        items.add(
          BoqItem(
            '기전보수검토',
            '${s.effectiveEquipmentItem} 기타 보수',
            repairComponents.where((component) => component != '와이어로프').join(', '),
            '식',
            1,
          ),
        );
      }
      return items;
    }

    if (s.actionPlan == '보수' && s.isReducerEquipment) {
      items.add(
        BoqItem(
          '설비보수자재견적',
          '감속기 보수자재',
          s.equipmentSpecification,
          '식',
          1,
        ),
      );
      items.add(
        BoqItem(
          '기전보수검토',
          '감속기 보수',
          '기전분야 보수적산품 확인 후 적용 · 미등록 시 견적',
          '식',
          1,
        ),
      );
      return items;
    }

    if (s.actionPlan.contains('교체') ||
        s.actionPlan == '신설' ||
        s.actionPlan == '준설' ||
        (s.actionPlan == '보수' &&
            (s.usesGateRepairScope || s.isServiceSteelPipeEquipment))) {
      if (s.facilityCategory.trim().isNotEmpty) {
        if (s.usesGateRepairScope) {
          if (s.isWholeGateReplacement) {
            items.add(
              BoqItem(
                '재료',
                '${s.gateReplacementType} 자재',
                _normalizeGateType(s.gateReplacementType) == '일체식분수문'
                    ? '$spec / 랙크형일체식분수비(${s.effectiveGateMaterialCombination})'
                    : spec,
                '조',
                q,
              ),
            );
            final replacementGateType =
                _normalizeGateType(s.gateReplacementType);
            items.add(
              BoqItem(
                '설치',
                '잡철물제작설치',
                replacementGateType == '삽자루분수문'
                    ? '현장제작설치(일반철재)'
                    : '제품설치(일반철재)',
                'ton',
                SteelQuantityCalculator.gateTotalTons(s),
              ),
            );
          } else {
            for (final component in s.effectiveGateRepairComponents) {
              final gateType = _normalizeGateType(s.gateWorkItem);
              if (component.contains('지수고무')) {
                final sealLengthPerGate = s.widthM + 2 * s.heightM;
                final totalLength = sealLengthPerGate * q;
                final totalWeightKg = s.gateSealUnitWeightKgM > 0
                    ? totalLength * s.gateSealUnitWeightKgM
                    : 0.0;
                items.add(
                  BoqItem(
                    '수문지수고무자재',
                    '수문 지수고무 자재',
                    '${s.gateSealType} / B+2H=${_formatCompactNumber(sealLengthPerGate)}m/문'
                    '${s.gateSealUnitWeightKgM > 0 ? ' / ${_formatCompactNumber(s.gateSealUnitWeightKgM)}kg/m / 총 ${_formatCompactNumber(totalWeightKg)}kg' : ' / 단위중량 적용검토'}',
                    s.gateSealUnitWeightKgM > 0 ? 'kg' : 'm',
                    s.gateSealUnitWeightKgM > 0 ? totalWeightKg : totalLength,
                  ),
                );
                items.add(
                  BoqItem(
                    '설치검토',
                    '수문 지수고무 교체',
                    '${s.gateSealType} / 적용길이 ${_formatCompactNumber(totalLength)}m / 문크기 기준',
                    '식',
                    1,
                  ),
                );
                continue;
              }
              final componentSpec = component.contains('권양기')
                  ? '렉크형 / ${_formatCompactNumber(s.hoistCapacityTon)}톤'
                  : gateType == '삽자루분수문'
                      ? (component.contains('손잡이')
                          ? '${s.gateMaterial} D38급 / L=1.2m'
                          : component.contains('문비')
                              ? '${s.gateMaterial} 강판 t=3mm / ${s.dimensionSpecification}'
                              : '${s.gateMaterial} / ${s.dimensionSpecification} / 직접입력')
                      : '${s.dimensionSpecification} / 랙크형일체식분수비(${s.effectiveGateMaterialCombination}) / 일체식수문 중량비율';
              final componentUnit = component.contains('문비') ||
                      component.contains('문틀')
                  ? '문'
                  : component.contains('권양기')
                      ? '대'
                      : '개';
              final materialName = component.contains('권양기')
                  ? '렉크형권양기'
                  : '$component 자재';
              items.add(
                BoqItem(
                  '재료',
                  materialName,
                  componentSpec,
                  componentUnit,
                  q,
                ),
              );
            }
            final componentTons = SteelQuantityCalculator.gateComponentTons(s);
            if (componentTons > 0) {
              final gateType = _normalizeGateType(s.gateWorkItem);
              items.add(
                BoqItem(
                  '설치',
                  '잡철물제작설치',
                  gateType == '삽자루분수문'
                      ? '현장제작설치(일반철재)'
                      : '규격철물설치(일반철재)',
                  'ton',
                  componentTons,
                ),
              );
            }
          }
        } else if (s.usesDredgingDimensions) {
          items.add(
            BoqItem(
              '준설',
              s.effectiveEquipmentItem,
              s.dredgingSpecification,
              '㎥',
              s.dredgingVolumeM3,
            ),
          );
          items.add(BoqItem('정리', '준설토 상차 및 정리', '현장조건', '식', 1));
        } else if (s.isStrainerEquipment) {
          items.add(
            BoqItem(
              '스트레이너자재견적',
              '스트레이너 자재',
              s.equipmentSpecification,
              '대',
              q,
            ),
          );
          items.add(
            BoqItem(
              '스트레이너설치',
              '스트레이너 설치',
              '${s.normalizedDiameterSpec} / 밸브 및 콕류 설치품 적용',
              '대',
              q,
            ),
          );
        } else if (s.isServiceSteelPipeEquipment) {
          final pipeQuantity = s.pipeLengthM > 0 ? s.pipeLengthM : q;
          final isSts = s.equipmentMaterial == 'STS';
          items.add(
            BoqItem(
              '서비스배관자재',
              isSts ? '배관용 STS강관 자재' : '일반강관(아연도) 자재',
              s.normalizedDiameterSpec,
              'm',
              pipeQuantity,
            ),
          );
          items.add(
            BoqItem(
              '서비스배관설치',
              isSts ? '스테인리스 강관 배관(용접식)' : '강관 일반배관',
              isSts
                  ? '${s.normalizedDiameterSpec} / ${s.installationLocation} / STS 용접식'
                  : '${s.normalizedDiameterSpec} / ${s.installationLocation} / 고소작업대 미사용',
              'm',
              pipeQuantity,
            ),
          );
        } else if (s.isOverheadCraneEquipment) {
          items.add(
            BoqItem(
              '설비자재견적',
              '천장주행크레인 자재',
              s.equipmentSpecification,
              '대',
              q,
            ),
          );
          if (s.actionPlan == '신설' && s.equipmentWeightTon > 0) {
            items.add(
              BoqItem(
                '천장크레인설치',
                '천정주행 기중기 설치',
                '${_formatCompactNumber(s.equipmentWeightTon)}ton/대',
                'ton',
                s.equipmentWeightTon * q,
              ),
            );
          } else {
            items.add(
              BoqItem(
                '설치검토',
                '${s.effectiveEquipmentItem} ${s.actionPlan}',
                '신규설치 외 작업은 견적 적용',
                '식',
                1,
              ),
            );
          }
        } else if (s.isReducerEquipment) {
          items.add(
            BoqItem(
              '설비자재견적',
              '감속기 자재',
              s.equipmentSpecification,
              '대',
              q,
            ),
          );
          if (s.equipmentWeightTon > 0) {
            items.add(
              BoqItem(
                '감속기설치',
                '감속기 설치(ton당)',
                '${_formatCompactNumber(s.equipmentWeightTon * 1000)}kg/대 (${_formatCompactNumber(s.equipmentWeightTon)}ton/대)',
                'ton',
                s.equipmentWeightTon * q,
              ),
            );
          } else {
            items.add(
              BoqItem(
                '설치검토',
                '감속기 설치',
                '감속기 중량 미입력 · ton당 설치품 적용검토',
                '식',
                1,
              ),
            );
          }
        } else if (s.isConveyorEquipment) {
          items.add(
            BoqItem(
              '재료',
              '${s.effectiveEquipmentItem} 자재',
              s.equipmentSpecification,
              '대',
              q,
            ),
          );
          items.add(
            BoqItem(
              '설치검토',
              '${s.effectiveEquipmentItem} 설치',
              '${s.equipmentSpecification} / 설계단가 설치비별도',
              '식',
              q,
            ),
          );
        } else if (s.isTrashRakeEquipment) {
          final rotary = s.effectiveEquipmentItem.contains('로타리');
          items.add(
            BoqItem(
              '재료',
              '${s.effectiveEquipmentItem} 자재',
              s.equipmentSpecification,
              '대',
              q,
            ),
          );
          if (!rotary) {
            items.add(
              BoqItem(
                '설치검토',
                '${s.effectiveEquipmentItem} 설치',
                '${s.equipmentSpecification} / 설계단가 설치비별도',
                '식',
                q,
              ),
            );
          }
        } else if (s.isLevelGaugeEquipment) {
          items.add(
            BoqItem(
              '재료',
              '${s.levelGaugeType}수위계 자재',
              s.equipmentSpecification,
              'SET',
              q,
            ),
          );
          items.add(
            BoqItem(
              '설치검토',
              '${s.levelGaugeType}수위계 설치',
              '${s.equipmentSpecification} / 설치품 별도 확인',
              '식',
              q,
            ),
          );
        } else if (s.isAutoDetachmentEquipment) {
          items.add(
            BoqItem(
              '재료',
              '수중펌프 자동탈착장치 자재',
              s.equipmentSpecification,
              '대',
              q,
            ),
          );
          items.add(
            BoqItem(
              '설치검토',
              '수중펌프 자동탈착장치 설치',
              '${s.equipmentSpecification} / 현장 인양·수중작업 조건 검토',
              '식',
              q,
            ),
          );
          if (s.diverWorkReviewRequired) {
            items.add(
              BoqItem(
                '잠수부검토',
                '잠수부 작업 적용검토',
                '수심·접근성·수중 체결상태 확인 후 필요 시 잠수부 품 적용',
                '식',
                1,
              ),
            );
          }
        } else if (s.isPipeFittingEquipment) {
          items.add(
            BoqItem(
              '재료',
              '${s.effectiveEquipmentItem} 자재',
              s.equipmentSpecification,
              '개',
              q,
            ),
          );
          items.add(
            BoqItem(
              '접합',
              '${s.effectiveEquipmentItem} 접합',
              '${s.normalizedDiameterSpec} / ${s.equipmentMaterial} / ${s.installationLocation}',
              '개소',
              q,
            ),
          );
        } else if (s.usesLinearLength) {
          final pipeQuantity = s.pipeLengthM > 0 ? s.pipeLengthM : q;
          items.add(
            BoqItem(
              '재료',
              '${s.effectiveEquipmentItem} 자재',
              s.normalizedDiameterSpec,
              'm',
              pipeQuantity,
            ),
          );
          items.add(
            BoqItem(
              '설치',
              '${s.effectiveEquipmentItem} 교체 및 설치',
              s.normalizedDiameterSpec,
              'm',
              pipeQuantity,
            ),
          );
        } else if (s.usesComponentDimensions &&
            (s.effectiveEquipmentItem.contains('문비') ||
                s.effectiveEquipmentItem.contains('수문') ||
                s.effectiveEquipmentItem.contains('삽자루'))) {
          items.add(
            BoqItem(
              '재료',
              '일체식문비 자재',
              spec,
              '조',
              q,
            ),
          );
          items.add(
            BoqItem(
              '설치',
              '잡철물제작설치',
              '제품설치(일반철재)',
              'ton',
              SteelQuantityCalculator.gateTotalTons(s),
            ),
          );
        } else if (s.effectiveEquipmentItem.contains('철구조물')) {
          final steelTons = SteelQuantityCalculator.transportTons(s);
          items.add(
            BoqItem(
              '재료',
              '철구조물 자재',
              s.equipmentSpecification,
              'ton',
              steelTons,
            ),
          );
          items.add(
            BoqItem(
              '설치',
              '잡철물제작설치',
              '현장제작설치(일반철재)',
              'ton',
              steelTons,
            ),
          );
        } else if (s.usesComponentDimensions) {
          if (s.effectiveEquipmentItem.contains('스크린')) {
            items.add(
              BoqItem(
                '제작·설치',
                '스크린 제작·설치',
                spec,
                quantityUnitForSelection(s.facilitySelection),
                q,
              ),
            );
          } else {
            items.add(
              BoqItem(
                '제작',
                '${s.effectiveEquipmentItem} 제작',
                spec,
                quantityUnitForSelection(s.facilitySelection),
                q,
              ),
            );
            items.add(
              BoqItem(
                '설치',
                '${s.effectiveEquipmentItem} 설치',
                spec,
                quantityUnitForSelection(s.facilitySelection),
                q,
              ),
            );
          }
        } else {
          final equipmentUnit = quantityUnitForSelection(s.facilitySelection);
          final isPumpOrValve = s.effectiveEquipmentItem.contains('펌프') ||
              s.usesValveDrive ||
              s.effectiveEquipmentItem.contains('밸브') ||
              s.effectiveEquipmentItem.contains('제수변') ||
              s.effectiveEquipmentItem.contains('접형변') ||
              s.effectiveEquipmentItem.contains('체크밸브') ||
              s.effectiveEquipmentItem.contains('급수개폐기') ||
              s.effectiveEquipmentItem.contains('유동후렌지') ||
              s.effectiveEquipmentItem.contains('유동플랜지') ||
              s.effectiveEquipmentItem.contains('신축관');
          if (isPumpOrValve) {
            items.add(
              BoqItem(
                '재료',
                '${s.effectiveEquipmentItem} 자재',
                spec,
                equipmentUnit,
                q,
              ),
            );
          }
          items.add(
            BoqItem(
              '설치',
              s.effectiveEquipmentItem.contains('수중펌프')
                  ? '수중펌프 교체(보수)'
                  : '${s.effectiveEquipmentItem} 교체 및 설치',
              spec,
              equipmentUnit,
              q,
            ),
          );
        }
        final freightBasis = FreightCalculator.basisFor(s);
        final freightTons = SteelQuantityCalculator.transportTons(s);
        items.add(
          BoqItem(
            '운반',
            '기계 운반비',
            '${freightBasis.appliedDistanceKm} km / ${freightBasis.basis}',
            'ton',
            freightTons,
          ),
        );
        items.add(
          BoqItem(
            '하차',
            '기계 하차료',
            '2,030원/ton / 운반비와 별도 계상',
            'ton',
            freightTons,
          ),
        );
      } else {
        switch (s.facilityType) {
          case '용배수로_제수문·방수문':
          case '보_배사문':
            items.add(BoqItem('재료', '일체식문비 자재', spec, '조', q));
            items.add(
              BoqItem(
                '제작·설치',
                '잡철물제작설치',
                '제품설치(일반철재)',
                'ton',
                SteelQuantityCalculator.gateTotalTons(s),
              ),
            );
            break;
          case '용배수로_스크린':
            items.add(BoqItem('제작·설치', '스크린 제작·설치', spec, '개소', q));
            break;
          case '양수장_펌프':
            final pumpSpec = [
              s.normalizedDiameterSpec,
              if (s.pumpPowerKw > 0)
                '${_formatCompactNumber(s.pumpPowerKw)}kW',
              if (s.pumpHeadM > 0) 'H=${_formatCompactNumber(s.pumpHeadM)}m',
              if (s.pumpStageType != '미지정') s.pumpStageType,
              if (s.pumpFlowM3h > 0) s.pumpFlowSpecification,
              if (s.notes.trim().isNotEmpty) s.notes.trim(),
            ].join(' / ');
            items.add(
              BoqItem(
                '재료',
                '${s.effectiveEquipmentItem} 자재',
                pumpSpec,
                '대',
                q,
              ),
            );
            items.add(
              BoqItem(
                '설치',
                s.effectiveEquipmentItem.contains('수중펌프')
                    ? '수중펌프 교체(보수)'
                    : '펌프 교체 및 설치',
                pumpSpec,
                '대',
                q,
              ),
            );
            break;
          case '양수장_밸브·관로':
            if (s.equipmentSubtype == '배관') {
              final pipeQuantity = s.pipeLengthM > 0 ? s.pipeLengthM : q;
              items.add(
                BoqItem(
                  '재료',
                  '배관 자재',
                  s.normalizedDiameterSpec,
                  'm',
                  pipeQuantity,
                ),
              );
              items.add(
                BoqItem(
                  '설치',
                  '배관 교체 및 설치',
                  s.normalizedDiameterSpec,
                  'm',
                  pipeQuantity,
                ),
              );
            } else {
              final valveSpec = <String>[
                s.normalizedDiameterSpec,
                s.valveDriveType,
                if (s.valveStageType != '미지정') s.valveStageType,
              ].join(' / ');
              items.add(
                BoqItem(
                  '재료',
                  '밸브 자재',
                  valveSpec,
                  '대',
                  q,
                ),
              );
              items.add(
                BoqItem(
                  '설치',
                  '밸브 교체 및 설치',
                  valveSpec,
                  '대',
                  q,
                ),
              );
            }
            break;
          default:
            items.add(
              BoqItem(
                '제작·설치',
                '잡철물제작설치',
                '현장제작설치(일반철재)',
                'ton',
                SteelQuantityCalculator.transportTons(s),
              ),
            );
        }
        final freightBasis = FreightCalculator.basisFor(s);
        final freightTons = SteelQuantityCalculator.transportTons(s);
        items.add(
          BoqItem(
            '운반',
            '기계 운반비',
            '${freightBasis.appliedDistanceKm} km / ${freightBasis.basis}',
            'ton',
            freightTons,
          ),
        );
        items.add(
          BoqItem(
            '하차',
            '기계 하차료',
            '2,030원/ton / 운반비와 별도 계상',
            'ton',
            freightTons,
          ),
        );
        items.add(BoqItem('공통', '현장 보수도장', '손상부 포함', '식', 1));
      }
    }

    if ((s.actionPlan == '보수' && !s.usesGateRepairScope) ||
        s.actionPlan == '재도장') {
      items.add(BoqItem('보수', '부식부 및 변형부 보수', spec, '개소', q));
      items.add(BoqItem('도장', '바탕처리 및 보수도장', spec, '개소', q));
    }
    return items;
  }
}

class Store {
  static const _key = 'projects_v1';

  static Future<List<Project>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    return _decode(raw);
  }

  static Future<void> save(List<Project> projects) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(
      projects.map((project) => project.toJson()).toList(),
    );
    await prefs.setString(_key, raw);
  }

  static List<Project> _decode(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) {
        throw const FormatException('Invalid project data');
      }
      return decoded
          .map(
            (item) => Project.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Invalid project data');
    }
  }
}

class GeneratedExcelFile {
  const GeneratedExcelFile({
    required this.path,
    required this.fileName,
    required this.bytes,
  });

  final String path;
  final String fileName;
  final Uint8List bytes;
}

class LegacyExcelExporter {
  static const String mimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static Uint8List build(Project project) {
    final workbook = xls.Excel.createExcel();
    workbook.rename('Sheet1', '통합 내역서');
    final boqSheet = workbook['통합 내역서'];
    final summarySheet = workbook['공사비 요약'];
    final basisSheet = workbook['단가근거'];
    final siteSheet = workbook['현장정보'];

    final thinBorder = xls.Border(
      borderStyle: xls.BorderStyle.Thin,
      borderColorHex: xls.ExcelColor.blueGrey100,
    );
    final titleStyle = xls.CellStyle(
      bold: true,
      fontSize: 18,
      fontColorHex: xls.ExcelColor.white,
      backgroundColorHex: xls.ExcelColor.indigo900,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
    );
    final labelStyle = xls.CellStyle(
      bold: true,
      backgroundColorHex: xls.ExcelColor.blue100,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );
    final headerStyle = xls.CellStyle(
      bold: true,
      fontColorHex: xls.ExcelColor.white,
      backgroundColorHex: xls.ExcelColor.blue700,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );
    final textStyle = xls.CellStyle(
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );
    final centeredStyle = xls.CellStyle(
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );
    final quantityStyle = xls.CellStyle(
      horizontalAlign: xls.HorizontalAlign.Right,
      verticalAlign: xls.VerticalAlign.Center,
      numberFormat: const xls.CustomNumericNumFormat(formatCode: '#,##0.##'),
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );
    final moneyStyle = xls.CellStyle(
      horizontalAlign: xls.HorizontalAlign.Right,
      verticalAlign: xls.VerticalAlign.Center,
      numberFormat: const xls.CustomNumericNumFormat(formatCode: _accountingNumberFormat),
      leftBorder: thinBorder,
      rightBorder: thinBorder,
      topBorder: thinBorder,
      bottomBorder: thinBorder,
    );

    _buildBoqSheet(
      boqSheet,
      project,
      titleStyle: titleStyle,
      labelStyle: labelStyle,
      headerStyle: headerStyle,
      textStyle: textStyle,
      centeredStyle: centeredStyle,
      quantityStyle: quantityStyle,
      moneyStyle: moneyStyle,
    );
    _buildSiteSheet(
      siteSheet,
      project,
      titleStyle: titleStyle,
      headerStyle: headerStyle,
      textStyle: textStyle,
      centeredStyle: centeredStyle,
      quantityStyle: quantityStyle,
    );
    _buildSummarySheet(
      summarySheet,
      project,
      titleStyle: titleStyle,
      labelStyle: labelStyle,
      headerStyle: headerStyle,
      textStyle: textStyle,
      moneyStyle: moneyStyle,
    );
    _buildPriceBasisSheet(
      basisSheet,
      project,
      titleStyle: titleStyle,
      headerStyle: headerStyle,
      textStyle: textStyle,
      centeredStyle: centeredStyle,
      moneyStyle: moneyStyle,
    );

    workbook.setDefaultSheet('통합 내역서');
    final bytes = workbook.save();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('엑셀 파일을 만들지 못했습니다.');
    }
    return _applyA4Landscape(Uint8List.fromList(bytes));
  }

  static Uint8List _applyA4Landscape(
    Uint8List bytes, {
    Map<int, List<int>> horizontalPageBreaks = const <int, List<int>>{},
    bool fitEachSheetToOnePage = true,
    String organizationName = '한국농어촌공사',
    bool forceFormulaRecalculation = false,
  }) {
    // Windows Excel 호환성을 최우선으로 한다.
    // excel 패키지가 생성한 OOXML에는 데이터/서식만 맡기고,
    // 여기서는 워크시트의 보기/인쇄 설정만 최소한으로 보정한다.
    // BUILD66까지 사용하던 drawing, media, Content_Types, workbook definedName
    // 직접 주입은 제거했다. 모바일 뷰어가 허용해도 데스크톱 Excel은 해당
    // 관계가 조금만 어긋나면 파일 복구를 요구할 수 있기 때문이다.
    final input = ZipDecoder().decodeBytes(bytes, verify: true);
    final hasCoverSheetRels = input.files.any(
      (entry) => entry.isFile && entry.name == 'xl/worksheets/_rels/sheet1.xml.rels',
    );
    final output = Archive();
    for (final file in input.files.where((entry) => entry.isFile)) {
      final raw = file.content;
      final original = raw is Uint8List
          ? raw
          : Uint8List.fromList(List<int>.from(raw as List));
      var updated = original;
      if (forceFormulaRecalculation && file.name == 'xl/workbook.xml') {
        final doc = XmlDocument.parse(utf8.decode(original));
        final root = doc.rootElement;
        final existing = root.childElements.where((e) => e.name.local == 'calcPr').toList();
        if (existing.isEmpty) {
          root.children.add(XmlElement(XmlName('calcPr',root.name.prefix), [XmlAttribute(XmlName('calcMode'),'auto'),XmlAttribute(XmlName('fullCalcOnLoad'),'1'),XmlAttribute(XmlName('forceFullCalc'),'1')]));
        } else {
          existing.first.setAttribute('calcMode','auto');
          existing.first.setAttribute('fullCalcOnLoad','1');
          existing.first.setAttribute('forceFullCalc','1');
        }
        updated = Uint8List.fromList(utf8.encode(doc.toXmlString()));
      } else if (file.name == 'xl/worksheets/_rels/sheet1.xml.rels') {
        var xml = utf8.decode(original);
        if (!xml.contains('Id="rIdKrcLogo"')) {
          xml = xml.replaceFirst(
            '</Relationships>',
            '<Relationship Id="rIdKrcLogo" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing1.xml"/></Relationships>',
          );
        }
        XmlDocument.parse(xml);
        updated = Uint8List.fromList(utf8.encode(xml));
      } else if (file.name == '[Content_Types].xml') {
        var xml = utf8.decode(original);
        if (!xml.contains('Extension="png"')) {
          xml = xml.replaceFirst('</Types>', '<Default Extension="png" ContentType="image/png"/></Types>');
        }
        if (!xml.contains('/xl/drawings/drawing1.xml')) {
          xml = xml.replaceFirst('</Types>', '<Override PartName="/xl/drawings/drawing1.xml" ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/></Types>');
        }
        XmlDocument.parse(xml);
        updated = Uint8List.fromList(utf8.encode(xml));
      } else if (file.name == 'xl/styles.xml') {
        var xml = utf8.decode(original);
        // Windows Excel에서도 글꼴이 임의 대체되지 않도록 전체 통합문서
        // 폰트 이름만 굴림으로 통일한다. 크기/굵기/테두리/숫자서식은 유지한다.
        xml = xml.replaceAll(
          RegExp(r'<name\s+val="[^"]*"\s*/>'),
          '<name val="Gulim"/>',
        );
        XmlDocument.parse(xml);
        updated = Uint8List.fromList(utf8.encode(xml));
      } else if (file.name.startsWith('xl/worksheets/sheet') &&
          file.name.endsWith('.xml')) {
        var xml = utf8.decode(original);
        final sheetIndex = int.tryParse(
          RegExp(r'sheet(\d+)\.xml$').firstMatch(file.name)?.group(1) ?? '',
        );

        // 패키지가 기본으로 넣은 인쇄 설정만 제거하고 동일 위치에 하나씩
        // 다시 넣는다. 데이터, 열너비, 행높이, 병합, 도면 관계는 건드리지 않는다.
        xml = xml
            .replaceAll(RegExp(r'<pageMargins\b[^>]*/>'), '')
            .replaceAll(RegExp(r'<pageSetup\b[^>]*/>'), '')
            .replaceAll(RegExp(r'<printOptions\b[^>]*/>'), '')
            .replaceAll(RegExp(r'<rowBreaks\b[\s\S]*?</rowBreaks>'), '');

        // fitToWidth/fitToHeight가 Windows Excel에서 실제로 동작하려면
        // 모든 시트(표지 포함)에 pageSetUpPr fitToPage=1이 있어야 한다.
        // scale과 fitToPage를 섞으면 Excel이 인쇄 설정을 복구할 수 있으므로
        // BUILD69부터 scale은 사용하지 않고 fit 방식으로만 통일한다.
        if (RegExp(r'<sheetPr\b[^>]*/>').hasMatch(xml)) {
          xml = xml.replaceFirst(
            RegExp(r'<sheetPr\b[^>]*/>'),
            '<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>',
          );
        } else if (xml.contains('</sheetPr>')) {
          if (!xml.contains('<pageSetUpPr')) {
            xml = xml.replaceFirst(
              '</sheetPr>',
              '<pageSetUpPr fitToPage="1"/></sheetPr>',
            );
          }
        } else {
          final worksheetStart = xml.indexOf('<worksheet');
          final openingEnd = xml.indexOf('>', worksheetStart);
          if (worksheetStart < 0 || openingEnd < 0) {
            throw StateError('XLSX 워크시트 구조를 확인할 수 없습니다: ${file.name}');
          }
          xml = '${xml.substring(0, openingEnd + 1)}'
              '<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>'
              '${xml.substring(openingEnd + 1)}';
        }

        final isCoverSheet = sheetIndex == 1;
        final activeCell = isCoverSheet ? 'B3' : 'A1';
        final previewZoom = isCoverSheet ? 115 : 90;
        final pageBreakPreview = '<sheetViews><sheetView showGridLines="0" '
            'view="pageBreakPreview" zoomScale="$previewZoom" '
            'zoomScaleNormal="100" zoomScaleSheetLayoutView="$previewZoom" '
            'workbookViewId="0"><selection activeCell="$activeCell" '
            'sqref="$activeCell"/></sheetView></sheetViews>';
        xml = _upsertSheetViewsInSchemaOrder(xml, pageBreakPreview);

        final breaks = <int>{
          if (sheetIndex != null)
            ...?horizontalPageBreaks[sheetIndex]?.where((row) => row > 0),
        }.toList()
          ..sort();
        final rowBreaks = breaks.isEmpty
            ? ''
            : '<rowBreaks count="${breaks.length}" '
                'manualBreakCount="${breaks.length}">'
                '${breaks.map((row) => '<brk id="$row" min="0" max="16383" man="1"/>').join()}'
                '</rowBreaks>';
        final fitToHeight =
            (fitEachSheetToOnePage || const <int>{1, 2, 3}.contains(sheetIndex))
                ? 1
                : 0;
        final pageSetup = isCoverSheet
            ? '<printOptions horizontalCentered="1" verticalCentered="1"/>'
                '<pageMargins left="0.23622047244094491" right="0.23622047244094491" top="0.74803149606299213" bottom="0.74803149606299213" header="0.31496062992125984" footer="0.31496062992125984"/>'
                '<pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="1"/>'
            : sheetIndex == 2
                ? '<printOptions horizontalCentered="1" verticalCentered="1"/>'
                    '<pageMargins left="0.98425196850393704" right="0.23622047244094491" top="0.55118110236220474" bottom="0.55118110236220474" header="0" footer="0"/>'
                    '<pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="1"/>'
                : sheetIndex == 3
                    ? '<printOptions horizontalCentered="1"/>'
                        '<pageMargins left="0.98425196850393704" right="0.23622047244094491" top="0.74803149606299213" bottom="0.35433070866141736" header="0.11811023622047245" footer="0.11811023622047245"/>'
                        '<pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="1"/>'
                    : sheetIndex == 4
                        ? '<printOptions horizontalCentered="1"/>'
                            '<pageMargins left="0.39370078740157483" right="0" top="0.74803149606299213" bottom="0.35433070866141736" header="0.11811023622047245" footer="0.11811023622047245"/>'
                            '<pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="0"/>$rowBreaks'
                        : '<printOptions horizontalCentered="1"/>'
                            '<pageMargins left="0.25" right="0.25" top="0.35" bottom="0.35" header="0.1" footer="0.1"/>'
                            '<pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="$fitToHeight"/>$rowBreaks';
        xml = _insertWorksheetPageSetup(xml, pageSetup);
        if (sheetIndex == 1 && !xml.contains('<drawing ')) {
          final drawingTag = '<drawing xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" r:id="rIdKrcLogo"/>';
          xml = xml.replaceFirst('</worksheet>', '$drawingTag</worksheet>');
        }
        XmlDocument.parse(xml);
        updated = Uint8List.fromList(utf8.encode(xml));
      }
      output.addFile(ArchiveFile(file.name, updated.length, updated));
    }

    // 지사명 길이에 맞춰 한국농어촌공사(B24:R25) 바로 왼쪽에 CI 마크를 배치한다.
    final orgTrimmed = organizationName.trim();
    final int logoCol;
    final int logoColOff;
    if (orgTrimmed.length <= 7) {
      logoCol = 5;
      logoColOff = 120000;
    } else if (orgTrimmed.length <= 12) {
      logoCol = 4;
      logoColOff = 180000;
    } else {
      logoCol = 3;
      logoColOff = 180000;
    }
    final logoBytes = Uint8List.fromList(base64Decode(kCoverTemplateLogoPngBase64));
    final drawingXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
        '<xdr:oneCellAnchor><xdr:from><xdr:col>$logoCol</xdr:col><xdr:colOff>$logoColOff</xdr:colOff><xdr:row>23</xdr:row><xdr:rowOff>63500</xdr:rowOff></xdr:from>'
        '<xdr:ext cx="581025" cy="533400"/><xdr:pic><xdr:nvPicPr><xdr:cNvPr id="2" name="KRC Mark"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>'
        '<xdr:blipFill><a:blip xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>'
        '<xdr:spPr><a:xfrm><a:off x="600000" y="5300000"/><a:ext cx="581025" cy="533400"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/><a:ln><a:noFill/></a:ln></xdr:spPr>'
        '</xdr:pic><xdr:clientData/></xdr:oneCellAnchor></xdr:wsDr>';
    const drawingRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/krc_cover_logo.png"/>'
        '</Relationships>';
    const sheetRels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rIdKrcLogo" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" Target="../drawings/drawing1.xml"/>'
        '</Relationships>';
    output.addFile(ArchiveFile('xl/media/krc_cover_logo.png', logoBytes.length, logoBytes));
    final drawingBytes = Uint8List.fromList(utf8.encode(drawingXml));
    final drawingRelBytes = Uint8List.fromList(utf8.encode(drawingRels));
    final sheetRelBytes = Uint8List.fromList(utf8.encode(sheetRels));
    output.addFile(ArchiveFile('xl/drawings/drawing1.xml', drawingBytes.length, drawingBytes));
    output.addFile(ArchiveFile('xl/drawings/_rels/drawing1.xml.rels', drawingRelBytes.length, drawingRelBytes));
    if (!hasCoverSheetRels) {
      output.addFile(ArchiveFile('xl/worksheets/_rels/sheet1.xml.rels', sheetRelBytes.length, sheetRelBytes));
    }

    final encoded = ZipEncoder().encode(output);
    if (encoded == null || encoded.isEmpty) {
      throw StateError('A4 가로형 엑셀 파일을 만들지 못했습니다.');
    }
    final result = Uint8List.fromList(encoded);
    _validateWindowsCompatibleXlsx(result);
    return result;
  }

  static String _upsertSheetViewsInSchemaOrder(
    String xml,
    String sheetViews,
  ) {
    final existing = RegExp(r'<sheetViews\b[\s\S]*?</sheetViews>');
    // 기존 sheetViews가 있더라도 그 자리에 두지 않고 제거 후 정식 위치에
    // 다시 넣는다. 일부 Android 뷰어는 잘못된 순서를 허용하지만 Windows
    // Excel은 SpreadsheetML 자식 순서를 엄격하게 검사한다.
    var normalized = xml.replaceFirst(existing, '');

    // SpreadsheetML 순서: sheetPr? -> dimension? -> sheetViews? -> sheetFormatPr?...
    final dimension = RegExp(r'<dimension\b[^>]*/>');
    final dimensionMatch = dimension.firstMatch(normalized);
    if (dimensionMatch != null) {
      final insertAt = dimensionMatch.end;
      return '${normalized.substring(0, insertAt)}'
          '$sheetViews${normalized.substring(insertAt)}';
    }
    if (normalized.contains('</sheetPr>')) {
      return normalized.replaceFirst(
        '</sheetPr>',
        '</sheetPr>$sheetViews',
      );
    }
    final worksheetStart = normalized.indexOf('<worksheet');
    final openingEnd = normalized.indexOf('>', worksheetStart);
    if (worksheetStart < 0 || openingEnd < 0) {
      throw StateError('워크시트 페이지 미리보기를 설정할 수 없습니다.');
    }
    return '${normalized.substring(0, openingEnd + 1)}'
        '$sheetViews${normalized.substring(openingEnd + 1)}';
  }

  static String _insertWorksheetPageSetup(String xml, String pageSetup) {
    const tailTags = <String>[
      '<headerFooter',
      '<rowBreaks',
      '<colBreaks',
      '<customProperties',
      '<cellWatches',
      '<ignoredErrors',
      '<smartTags',
      '<drawing',
      '<legacyDrawing',
      '<legacyDrawingHF',
      '<picture',
      '<oleObjects',
      '<controls',
      '<webPublishItems',
      '<tableParts',
      '<extLst',
      '</worksheet>',
    ];
    var insertAt = xml.length;
    for (final tag in tailTags) {
      final index = xml.indexOf(tag);
      if (index >= 0 && index < insertAt) insertAt = index;
    }
    if (insertAt >= xml.length) {
      throw StateError('XLSX 워크시트 페이지 설정 위치를 찾을 수 없습니다.');
    }
    return '${xml.substring(0, insertAt)}$pageSetup${xml.substring(insertAt)}';
  }

  static void _validateWindowsCompatibleXlsx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    final files = <String, ArchiveFile>{};
    for (final entry in archive.files.where((file) => file.isFile)) {
      if (files.containsKey(entry.name)) {
        throw StateError('XLSX 내부에 중복 파일이 있습니다: ${entry.name}');
      }
      files[entry.name] = entry;
    }
    const required = <String>{
      '[Content_Types].xml',
      '_rels/.rels',
      'xl/workbook.xml',
      'xl/_rels/workbook.xml.rels',
    };
    for (final name in required) {
      if (!files.containsKey(name)) {
        throw StateError('XLSX 필수 구성 파일이 없습니다: $name');
      }
    }
    for (final entry in files.entries) {
      if (!entry.key.endsWith('.xml') && !entry.key.endsWith('.rels')) continue;
      final raw = entry.value.content;
      final data = raw is Uint8List
          ? raw
          : Uint8List.fromList(List<int>.from(raw as List));
      try {
        XmlDocument.parse(utf8.decode(data));
      } catch (error) {
        throw StateError('XLSX XML 손상: ${entry.key} ($error)');
      }
    }
    // The excel package re-open check catches broken shared strings, styles,
    // worksheet relationships and formulas before the file is copied to Windows.
    try {
      xls.Excel.decodeBytes(bytes);
    } catch (error) {
      throw StateError('Windows Excel 호환성 검사 실패: $error');
    }
    for (final entry in files.entries.where(
      (item) => item.key.startsWith('xl/worksheets/sheet') &&
          item.key.endsWith('.xml'),
    )) {
      final raw = entry.value.content;
      final data = raw is Uint8List
          ? raw
          : Uint8List.fromList(List<int>.from(raw as List));
      final document = XmlDocument.parse(utf8.decode(data));
      final worksheet = document.rootElement;
      final names = worksheet.children
          .whereType<XmlElement>()
          .map((element) => element.name.local)
          .toList();
      const orderedChildren = <String>[
        'sheetPr',
        'dimension',
        'sheetViews',
        'sheetFormatPr',
        'cols',
        'sheetData',
        'sheetCalcPr',
        'sheetProtection',
        'protectedRanges',
        'scenarios',
        'autoFilter',
        'sortState',
        'dataConsolidate',
        'customSheetViews',
        'mergeCells',
        'phoneticPr',
        'conditionalFormatting',
        'dataValidations',
        'hyperlinks',
        'printOptions',
        'pageMargins',
        'pageSetup',
        'headerFooter',
        'rowBreaks',
        'colBreaks',
        'customProperties',
        'cellWatches',
        'ignoredErrors',
        'smartTags',
        'drawing',
        'legacyDrawing',
        'legacyDrawingHF',
        'picture',
        'oleObjects',
        'controls',
        'webPublishItems',
        'tableParts',
        'extLst',
      ];
      var previous = -1;
      for (final name in orderedChildren) {
        final index = names.indexOf(name);
        if (index < 0) continue;
        if (index < previous) {
          throw StateError(
            'Windows Excel용 워크시트 요소 순서 오류: ${entry.key} ($name)',
          );
        }
        previous = index;
      }
      final sheetViews = worksheet.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'sheetView')
          .toList();
      final sheetView = sheetViews.isEmpty ? null : sheetViews.first;
      if (sheetView == null || sheetView.getAttribute('view') != 'pageBreakPreview') {
        throw StateError('페이지 미리보기가 적용되지 않았습니다: ${entry.key}');
      }
    }
  }

  static String fileName(Project project) {
    final safeTitle = project.title
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final date = DateFormat('yyyyMMdd').format(project.tripDate);
    return '${safeTitle.isEmpty ? '현장조사' : safeTitle}_내역서_$date.xlsx';
  }

  static Future<GeneratedExcelFile> createLocal(Project project) async {
    final bytes = build(project);
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(
      path_util.join(documents.path, 'generated_xlsx'),
    );
    await directory.create(recursive: true);
    final name = fileName(project);
    final file = File(path_util.join(directory.path, name));
    await file.writeAsBytes(bytes, flush: true);
    if (!await file.exists() || await file.length() != bytes.length) {
      throw StateError('열기·전송용 내역서 파일을 저장하지 못했습니다.');
    }
    final writtenBytes = await file.readAsBytes();
    _validateWindowsCompatibleXlsx(writtenBytes);
    if (!_sameBytes(bytes, writtenBytes)) {
      throw StateError('저장된 내역서의 바이트가 생성본과 다릅니다. 다시 저장해 주세요.');
    }
    return GeneratedExcelFile(
      path: file.path,
      fileName: name,
      bytes: writtenBytes,
    );
  }

  static Future<void> saveCopy(GeneratedExcelFile generated) async {
    // 네이티브에서는 메모리 bytes를 다시 감싸 저장하지 않고, 검증이 끝난
    // 로컬 XLSX 파일을 그대로 복사한다. PC로 옮겨도 동일한 ZIP 바이트를 유지한다.
    final savedPath = await FileSaver.instance.saveAs(
      name: path_util.basenameWithoutExtension(generated.fileName),
      filePath: generated.path,
      fileExtension: 'xlsx',
      mimeType: MimeType.microsoftExcel,
    );
    if (savedPath == null || savedPath.startsWith('content://')) return;
    final savedFile = File(savedPath);
    if (!await savedFile.exists()) return;
    final copiedBytes = await savedFile.readAsBytes();
    _validateWindowsCompatibleXlsx(copiedBytes);
    if (!_sameBytes(generated.bytes, copiedBytes)) {
      throw StateError('내보낸 XLSX가 원본과 달라졌습니다. 다른 위치에 다시 저장해 주세요.');
    }
  }

  static bool _sameBytes(List<int> first, List<int> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) return false;
    }
    return true;
  }

  static Future<GeneratedExcelFile> createAndSave(Project project) async {
    final generated = await createLocal(project);
    await saveCopy(generated);
    return generated;
  }

  static Future<void> save(Project project) async {
    await createAndSave(project);
  }

  static void _buildBoqSheet(
    xls.Sheet sheet,
    Project project, {
    required xls.CellStyle titleStyle,
    required xls.CellStyle labelStyle,
    required xls.CellStyle headerStyle,
    required xls.CellStyle textStyle,
    required xls.CellStyle centeredStyle,
    required xls.CellStyle quantityStyle,
    required xls.CellStyle moneyStyle,
  }) {
    sheet.merge(
      xls.CellIndex.indexByString('A1'),
      xls.CellIndex.indexByString('R1'),
    );
    _text(sheet, 'A1', '공 사 비 내 역 서', titleStyle);

    _text(sheet, 'A3', '사업명', labelStyle);
    sheet.merge(
      xls.CellIndex.indexByString('B3'),
      xls.CellIndex.indexByString('R3'),
    );
    _text(sheet, 'B3', project.title, textStyle);

    _text(sheet, 'A4', '출장일', labelStyle);
    sheet.merge(
      xls.CellIndex.indexByString('B4'),
      xls.CellIndex.indexByString('C4'),
    );
    _date(sheet, 'B4', project.tripDate, centeredStyle);
    _text(sheet, 'D4', '출장지', labelStyle);
    sheet.merge(
      xls.CellIndex.indexByString('E4'),
      xls.CellIndex.indexByString('R4'),
    );
    _text(sheet, 'E4', project.area, textStyle);

    _text(sheet, 'A5', '수신처', labelStyle);
    sheet.merge(
      xls.CellIndex.indexByString('B5'),
      xls.CellIndex.indexByString('C5'),
    );
    _text(sheet, 'B5', project.reportRecipient, textStyle);
    _text(sheet, 'D5', '작성자', labelStyle);
    sheet.merge(
      xls.CellIndex.indexByString('E5'),
      xls.CellIndex.indexByString('R5'),
    );
    _text(sheet, 'E5', project.reporter, textStyle);

    const headers = [
      '번호',
      '위치',
      '구분',
      '공종명',
      '규격',
      '수량',
      '단위',
      '합계 단가',
      '합계 금액',
      '재료비 단가',
      '재료비 금액',
      '노무비 단가',
      '노무비 금액',
      '경비 단가',
      '경비 금액',
      '단가코드',
      '단가근거',
      '비고',
    ];
    for (var column = 0; column < headers.length; column++) {
      final cell = sheet.cell(
        xls.CellIndex.indexByColumnRow(columnIndex: column, rowIndex: 6),
      );
      cell
        ..value = xls.TextCellValue(headers[column])
        ..cellStyle = headerStyle;
    }

    final items = EstimateService.effective(project);
    var row = 7;
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final values = <xls.CellValue>[
        xls.IntCellValue(index + 1),
        xls.TextCellValue(item.locationNo),
        xls.TextCellValue(item.category),
        xls.TextCellValue(item.name),
        xls.TextCellValue(item.spec),
        _numberValue(item.quantity),
        xls.TextCellValue(item.unit),
        _numberValue(item.effectiveUnitPrice),
        _numberValue(item.amount),
        _numberValue(item.materialUnitPrice),
        _numberValue(item.materialAmount),
        _numberValue(item.laborUnitPrice),
        _numberValue(item.laborAmount),
        _numberValue(item.expenseUnitPrice),
        _numberValue(item.expenseAmount),
        xls.TextCellValue(item.priceCode),
        xls.TextCellValue(
          [item.priceSource, item.priceDate]
              .where((value) => value.trim().isNotEmpty)
              .join(' / '),
        ),
        xls.TextCellValue(item.remark),
      ];
      for (var column = 0; column < values.length; column++) {
        final cell = sheet.cell(
          xls.CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row),
        );
        cell
          ..value = values[column]
          ..cellStyle = column == 5
              ? quantityStyle
              : (column >= 7 && column <= 14)
              ? moneyStyle
              : (column == 0 ||
                    column == 1 ||
                    column == 2 ||
                    column == 6 ||
                    column == 15)
              ? centeredStyle
              : textStyle;
      }
      row++;
    }

    final totalRow = row + 1;
    sheet.merge(
      xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: totalRow),
      xls.CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: totalRow),
    );
    final totalLabel = sheet.cell(
      xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: totalRow),
    );
    totalLabel
      ..value = xls.TextCellValue('합 계')
      ..cellStyle = labelStyle;
    final totalAmount = sheet.cell(
      xls.CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: totalRow),
    );
    totalAmount
      ..value = _numberValue(EstimateService.total(project))
      ..cellStyle = moneyStyle;
    final totalCells = <int, double>{
      10: EstimateService.materialTotal(project),
      12: EstimateService.laborTotal(project),
      14: EstimateService.expenseTotal(project),
    };
    for (final entry in totalCells.entries) {
      final cell = sheet.cell(
        xls.CellIndex.indexByColumnRow(
          columnIndex: entry.key,
          rowIndex: totalRow,
        ),
      );
      cell
        ..value = _numberValue(entry.value)
        ..cellStyle = moneyStyle;
    }
    for (var column = 9; column < headers.length; column++) {
      final cell = sheet.cell(
        xls.CellIndex.indexByColumnRow(columnIndex: column, rowIndex: totalRow),
      );
      cell.cellStyle = column <= 14 ? moneyStyle : textStyle;
    }

    const widths = [
      7.0,
      11.0,
      11.0,
      27.0,
      24.0,
      9.0,
      8.0,
      14.0,
      16.0,
      14.0,
      16.0,
      14.0,
      16.0,
      14.0,
      16.0,
      18.0,
      24.0,
      25.0,
    ];
    for (var column = 0; column < widths.length; column++) {
      sheet.setColumnWidth(column, widths[column]);
    }
  }

  static void _buildSummarySheet(
    xls.Sheet sheet,
    Project project, {
    required xls.CellStyle titleStyle,
    required xls.CellStyle labelStyle,
    required xls.CellStyle headerStyle,
    required xls.CellStyle textStyle,
    required xls.CellStyle moneyStyle,
  }) {
    sheet.merge(
      xls.CellIndex.indexByString('A1'),
      xls.CellIndex.indexByString('E1'),
    );
    _text(sheet, 'A1', '공 사 비 요 약', titleStyle);

    const headers = ['구분', '재료비', '노무비', '경비', '합계'];
    for (var column = 0; column < headers.length; column++) {
      final cell = sheet.cell(
        xls.CellIndex.indexByColumnRow(columnIndex: column, rowIndex: 2),
      );
      cell
        ..value = xls.TextCellValue(headers[column])
        ..cellStyle = headerStyle;
    }

    final material = EstimateService.materialTotal(project);
    final labor = EstimateService.laborTotal(project);
    final expense = EstimateService.expenseTotal(project);
    final total = EstimateService.total(project);
    final componentTotal = material + labor + expense;
    final unclassified =
        (total - componentTotal).clamp(0, double.infinity).toDouble();
    final rows = <List<xls.CellValue>>[
      [
        xls.TextCellValue('구성단가 항목'),
        _numberValue(material),
        _numberValue(labor),
        _numberValue(expense),
        _numberValue(componentTotal),
      ],
      [
        xls.TextCellValue('미분류 직접단가'),
        _numberValue(0),
        _numberValue(0),
        _numberValue(0),
        _numberValue(unclassified),
      ],
      [
        xls.TextCellValue('직접공사비 합계'),
        _numberValue(material),
        _numberValue(labor),
        _numberValue(expense),
        _numberValue(total),
      ],
    ];
    for (var row = 0; row < rows.length; row++) {
      for (var column = 0; column < rows[row].length; column++) {
        final cell = sheet.cell(
          xls.CellIndex.indexByColumnRow(
            columnIndex: column,
            rowIndex: row + 3,
          ),
        );
        cell
          ..value = rows[row][column]
          ..cellStyle = column == 0 ? labelStyle : moneyStyle;
      }
    }
    sheet.merge(
      xls.CellIndex.indexByString('A7'),
      xls.CellIndex.indexByString('E8'),
    );
    _text(
      sheet,
      'A7',
      '※ 본 요약은 등록한 직접공사비 항목의 합계입니다. 간접노무비, 보험료, 일반관리비, 이윤, 부가가치세 등은 사업 조건별 적용 요율을 확인하여 별도 계상하세요.',
      textStyle,
    );
    const widths = [25.0, 18.0, 18.0, 18.0, 20.0];
    for (var column = 0; column < widths.length; column++) {
      sheet.setColumnWidth(column, widths[column]);
    }
  }

  static void _buildPriceBasisSheet(
    xls.Sheet sheet,
    Project project, {
    required xls.CellStyle titleStyle,
    required xls.CellStyle headerStyle,
    required xls.CellStyle textStyle,
    required xls.CellStyle centeredStyle,
    required xls.CellStyle moneyStyle,
  }) {
    sheet.merge(
      xls.CellIndex.indexByString('A1'),
      xls.CellIndex.indexByString('L1'),
    );
    _text(sheet, 'A1', '단 가 적 용 근 거', titleStyle);

    const headers = [
      '번호',
      '공종명',
      '규격',
      '단위',
      '재료비',
      '노무비',
      '경비',
      '합계',
      '단가코드',
      '근거자료',
      '기준일',
      '비고',
    ];
    for (var column = 0; column < headers.length; column++) {
      final cell = sheet.cell(
        xls.CellIndex.indexByColumnRow(columnIndex: column, rowIndex: 2),
      );
      cell
        ..value = xls.TextCellValue(headers[column])
        ..cellStyle = headerStyle;
    }

    final seen = <String>{};
    final items = <EstimateItem>[];
    for (final item in EstimateService.ordered(project)) {
      if (item.priceSource.isEmpty && item.priceCode.isEmpty) continue;
      final key = '${item.priceSource}|${item.priceCode}|${item.name}|${item.spec}';
      if (seen.add(key)) items.add(item);
    }
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final values = <xls.CellValue>[
        xls.IntCellValue(index + 1),
        xls.TextCellValue(item.name),
        xls.TextCellValue(item.spec),
        xls.TextCellValue(item.unit),
        _numberValue(item.materialUnitPrice),
        _numberValue(item.laborUnitPrice),
        _numberValue(item.expenseUnitPrice),
        _numberValue(item.effectiveUnitPrice),
        xls.TextCellValue(item.priceCode),
        xls.TextCellValue(item.priceSource),
        xls.TextCellValue(item.priceDate),
        xls.TextCellValue(item.remark),
      ];
      for (var column = 0; column < values.length; column++) {
        final cell = sheet.cell(
          xls.CellIndex.indexByColumnRow(
            columnIndex: column,
            rowIndex: index + 3,
          ),
        );
        cell
          ..value = values[column]
          ..cellStyle = column >= 4 && column <= 7
              ? moneyStyle
              : (column == 0 || column == 3 || column == 8 || column == 10)
                  ? centeredStyle
                  : textStyle;
      }
    }
    if (items.isEmpty) {
      sheet.merge(
        xls.CellIndex.indexByString('A4'),
        xls.CellIndex.indexByString('L4'),
      );
      _text(sheet, 'A4', '단가자료를 적용한 항목이 없습니다.', textStyle);
    }
    const widths = [
      7.0,
      28.0,
      30.0,
      8.0,
      14.0,
      14.0,
      14.0,
      16.0,
      20.0,
      24.0,
      14.0,
      28.0,
    ];
    for (var column = 0; column < widths.length; column++) {
      sheet.setColumnWidth(column, widths[column]);
    }
  }

  static void _buildSiteSheet(
    xls.Sheet sheet,
    Project project, {
    required xls.CellStyle titleStyle,
    required xls.CellStyle headerStyle,
    required xls.CellStyle textStyle,
    required xls.CellStyle centeredStyle,
    required xls.CellStyle quantityStyle,
  }) {
    const headers = [
      '위치',
      '시설명',
      '주소',
      '시설 분류',
      '설비 분류',
      '세부 품목',
      '규격/구경',
      'B/가로(m)',
      'H/세로(m)',
      'L/배관길이(m)',
      '수량/대수',
      '권양기(톤)',
      '동작상태',
      '지수·진공·전원 상태',
      '긴급',
      '조치계획',
      '보수의견',
      '비고',
    ];
    sheet.merge(
      xls.CellIndex.indexByString('A1'),
      xls.CellIndex.indexByString('R1'),
    );
    _text(sheet, 'A1', '현 장 조 사 정 보', titleStyle);

    for (var column = 0; column < headers.length; column++) {
      final cell = sheet.cell(
        xls.CellIndex.indexByColumnRow(columnIndex: column, rowIndex: 2),
      );
      cell
        ..value = xls.TextCellValue(headers[column])
        ..cellStyle = headerStyle;
    }

    for (var row = 0; row < project.sites.length; row++) {
      final site = project.sites[row];
      final values = <xls.CellValue>[
        xls.TextCellValue(site.locationNo),
        xls.TextCellValue(site.facilityName),
        xls.TextCellValue(site.address),
        xls.TextCellValue(site.effectiveFacilityCategory),
        xls.TextCellValue(site.effectiveEquipmentGroup),
        xls.TextCellValue(site.effectiveEquipmentItem),
        xls.TextCellValue(site.equipmentSpecification),
        _numberValue(site.widthM),
        _numberValue(site.heightM),
        _numberValue(site.recordedLengthM),
        xls.IntCellValue(site.quantity),
        _numberValue(site.hoistCapacityTon),
        xls.TextCellValue(site.operationStatus),
        xls.TextCellValue([
          site.waterTightness,
          if ((site.isPumpEquipment || site.usesValveDrive) &&
              site.valveSealStatus != '미점검')
            '밸브 지수: ${site.valveSealStatus}',
          if (site.isPumpEquipment && site.vacuumPumpStatus != '미점검')
            '진공펌프 진공: ${site.vacuumPumpStatus}',
        ].join(' / ')),
        xls.TextCellValue(site.urgency ? '긴급' : ''),
        xls.TextCellValue(site.actionPlan),
        xls.TextCellValue(site.repairOpinion),
        xls.TextCellValue(site.notes),
      ];
      for (var column = 0; column < values.length; column++) {
        final cell = sheet.cell(
          xls.CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row + 3),
        );
        cell
          ..value = values[column]
          ..cellStyle = column >= 7 && column <= 11
              ? quantityStyle
              : (column == 0 || (column >= 12 && column <= 15)
                    ? centeredStyle
                    : textStyle);
      }
    }

    const widths = [
      10.0,
      18.0,
      30.0,
      14.0,
      14.0,
      18.0,
      30.0,
      10.0,
      10.0,
      13.0,
      11.0,
      12.0,
      12.0,
      18.0,
      9.0,
      14.0,
      30.0,
      28.0,
    ];
    for (var column = 0; column < widths.length; column++) {
      sheet.setColumnWidth(column, widths[column]);
    }
  }

  static void _text(
    xls.Sheet sheet,
    String address,
    String value,
    xls.CellStyle style,
  ) {
    sheet.cell(xls.CellIndex.indexByString(address))
      ..value = xls.TextCellValue(value)
      ..cellStyle = style;
  }

  static void _date(
    xls.Sheet sheet,
    String address,
    DateTime value,
    xls.CellStyle style,
  ) {
    sheet.cell(xls.CellIndex.indexByString(address))
      ..value = xls.DateCellValue(
        year: value.year,
        month: value.month,
        day: value.day,
      )
      ..cellStyle = style.copyWith(
        numberFormat: const xls.CustomDateTimeNumFormat(
          formatCode: 'yyyy-mm-dd',
        ),
      );
  }

  static xls.CellValue _numberValue(double value) {
    if (value == value.roundToDouble()) {
      return xls.IntCellValue(value.toInt());
    }
    return xls.DoubleCellValue(value);
  }
}

class _DirectCostGroup {
  const _DirectCostGroup({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.items,
  });

  final String key;
  final String title;
  final String subtitle;
  final List<EstimateItem> items;
}

const String _accountingNumberFormat =
    '_(* #,##0_);_(* (#,##0);_(* "-"_);_(@_)';

class ExcelExporter {
  static const String mimeType =
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static const num _unloadingRatePerTon = FreightCalculator.unloadingRatePerTon;
  static const List<List<num>> _freightRates = FreightCalculator.rates;

  static Uint8List build(Project project) {
    final workbook = xls.Excel.createExcel();
    workbook.rename('Sheet1', '표지');
    final cover = workbook['표지'];
    final overview = workbook['사업개요'];
    final summary = workbook['총괄표'];
    final direct = workbook['순공사비'];
    final unitCost = workbook['일위대가'];
    final unitCostBasis = workbook['일위대가산출근거'];
    final comparison = workbook['단가대비'];
    final quantity = workbook['물량산출표'];
    final freight = workbook['운임'];
    final quote = workbook['견적서'];

    final border = xls.Border(
      borderStyle: xls.BorderStyle.Thin,
      borderColorHex: xls.ExcelColor.fromHexString('#000000'),
    );
    final titleStyle = xls.CellStyle(
      bold: true,
      fontSize: 20,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
    );
    final sectionStyle = xls.CellStyle(
      bold: true,
      backgroundColorHex: xls.ExcelColor.fromHexString('#D9EAD3'),
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
      bottomBorder: border,
    );
    final headerStyle = xls.CellStyle(
      bold: true,
      backgroundColorHex: xls.ExcelColor.fromHexString('#E2F0D9'),
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
      bottomBorder: border,
    );
    final textStyle = xls.CellStyle(
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
      bottomBorder: border,
    );
    final centerStyle = textStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Center,
    );
    final moneyStyle = textStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Right,
      numberFormat: const xls.CustomNumericNumFormat(formatCode: _accountingNumberFormat),
    );
    final quantityStyle = textStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Center,
      numberFormat: const xls.CustomNumericNumFormat(formatCode: '#,##0'),
    );
    final rateStyle = textStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Right,
      backgroundColorHexVal: xls.ExcelColor.fromHexString('#FFF2CC'),
      numberFormat: const xls.CustomNumericNumFormat(formatCode: '0.000%'),
    );
    final appliedStyle = moneyStyle.copyWith(
      boldVal: true,
      backgroundColorHexVal: xls.ExcelColor.fromHexString('#FFF2CC'),
    );

    _buildCover(cover, project);
    _buildOverview(
      overview,
      project,
      titleStyle,
      sectionStyle,
      headerStyle,
      textStyle,
      centerStyle,
      quantityStyle,
    );
    final quoteRows = _buildQuote(
      quote,
      project,
      titleStyle,
      headerStyle,
      textStyle,
      centerStyle,
      quantityStyle,
      moneyStyle,
      appliedStyle,
    );
    final unitCostRows = _buildUnitCost(
      unitCost,
      project,
      titleStyle,
      headerStyle,
      textStyle,
      centerStyle,
      moneyStyle,
    );
    final comparisonRows = _buildComparison(
      comparison,
      project,
      titleStyle,
      headerStyle,
      textStyle,
      centerStyle,
      moneyStyle,
      appliedStyle,
    );
    final directPageBreakRows = <int>[];
    final directTotalRow = _buildDirectCost(
      direct,
      project,
      titleStyle,
      quoteRows,
      unitCostRows,
      comparisonRows,
      directPageBreakRows,
    );
    _buildSummary(
      summary,
      project,
      headerStyle,
      textStyle,
      moneyStyle,
      rateStyle,
      directTotalRow,
    );
    _buildUnitCostBasis(
      unitCostBasis,
      project,
      titleStyle,
    );
    _buildQuantity(
      quantity,
      project,
      titleStyle,
      headerStyle,
      textStyle,
      centerStyle,
      quantityStyle,
    );
    _buildFreight(
      freight,
      titleStyle,
      headerStyle,
      textStyle,
      centerStyle,
      moneyStyle,
      appliedStyle,
    );

    workbook.setDefaultSheet('표지');
    final bytes = workbook.save();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('엑셀 파일을 만들지 못했습니다.');
    }
    final orgName = project.branchName.trim().isEmpty
        ? '한국농어촌공사'
        : '한국농어촌공사 ${project.branchName.trim()}지사';
    return LegacyExcelExporter._applyA4Landscape(
      Uint8List.fromList(bytes),
      horizontalPageBreaks: <int, List<int>>{4: directPageBreakRows},
      fitEachSheetToOnePage: false,
      organizationName: orgName,
      forceFormulaRecalculation: project is DisciplineExportProject,
    );
  }

  static String fileName(Project project) {
    final safeTitle = project.title
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final date = DateFormat('yyyyMMdd').format(project.tripDate);
    return '${safeTitle.isEmpty ? '현장조사' : safeTitle}_설계내역서_$date.xlsx';
  }

  static Future<GeneratedExcelFile> createLocal(Project project) async {
    final bytes = build(project);
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(path_util.join(documents.path, 'generated_xlsx'));
    await directory.create(recursive: true);
    final name = fileName(project);
    final file = File(path_util.join(directory.path, name));
    await file.writeAsBytes(bytes, flush: true);
    if (!await file.exists() || await file.length() != bytes.length) {
      throw StateError('열기·전송용 내역서 파일을 저장하지 못했습니다.');
    }
    final writtenBytes = await file.readAsBytes();
    LegacyExcelExporter._validateWindowsCompatibleXlsx(writtenBytes);
    if (!_sameBytes(bytes, writtenBytes)) {
      throw StateError('저장된 내역서의 바이트가 생성본과 다릅니다. 다시 저장해 주세요.');
    }
    return GeneratedExcelFile(
      path: file.path,
      fileName: name,
      bytes: writtenBytes,
    );
  }

  static Future<void> saveCopy(GeneratedExcelFile generated) async {
    // Android SAF(content://)에서도 내부 파일 경로 복사 결과를 검증할 수 없었던
    // 문제를 피하기 위해 검증 완료된 XLSX 바이트 자체를 저장한다.
    final savedPath = await FileSaver.instance.saveAs(
      name: path_util.basenameWithoutExtension(generated.fileName),
      bytes: generated.bytes,
      fileExtension: 'xlsx',
      includeExtension: true,
      mimeType: MimeType.microsoftExcel,
    );
    if (savedPath == null || savedPath.startsWith('content://')) return;
    final savedFile = File(savedPath);
    if (!await savedFile.exists()) return;
    final copiedBytes = await savedFile.readAsBytes();
    LegacyExcelExporter._validateWindowsCompatibleXlsx(copiedBytes);
    if (!_sameBytes(generated.bytes, copiedBytes)) {
      throw StateError('내보낸 XLSX가 원본과 달라졌습니다. 다른 위치에 다시 저장해 주세요.');
    }
  }

  static bool _sameBytes(List<int> first, List<int> second) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (first[index] != second[index]) return false;
    }
    return true;
  }

  static Future<GeneratedExcelFile> createAndSave(Project project) async {
    final generated = await createLocal(project);
    await saveCopy(generated);
    return generated;
  }

  static Future<void> save(Project project) async {
    await createAndSave(project);
  }

  static void _buildCover(
    xls.Sheet sheet,
    Project project,
  ) {
    final border = xls.Border(
      borderStyle: xls.BorderStyle.Thin,
      borderColorHex: xls.ExcelColor.fromHexString('#000000'),
    );
    final locationStyle = xls.CellStyle(
      fontSize: 20,
      verticalAlign: xls.VerticalAlign.Center,
    );
    final dateStyle = xls.CellStyle(
      fontSize: 20,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
    );
    final titleStyle = xls.CellStyle(
      fontSize: 30,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
    );
    final approvalTopLeft = xls.CellStyle(
      fontSize: 12,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
      topBorder: border,
    );
    final approvalTopRight = xls.CellStyle(
      fontSize: 12,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      rightBorder: border,
      topBorder: border,
    );
    final approvalBottomLeft = xls.CellStyle(
      fontSize: 12,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
      bottomBorder: border,
    );
    final approvalBottomRight = xls.CellStyle(
      fontSize: 12,
      textWrapping: xls.TextWrapping.WrapText,
      rightBorder: border,
      bottomBorder: border,
    );
    final approvalLeft = xls.CellStyle(
      fontSize: 12,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
    );
    final approvalRight = xls.CellStyle(
      fontSize: 12,
      textWrapping: xls.TextWrapping.WrapText,
      rightBorder: border,
    );
    final approvalBoxTop = xls.CellStyle(
      fontSize: 12,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
    );
    final approvalBoxMiddle = xls.CellStyle(
      fontSize: 12,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
    );
    final approvalBoxBottom = xls.CellStyle(
      fontSize: 12,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      bottomBorder: border,
    );
    final corporationStyle = xls.CellStyle(
      bold: true,
      fontSize: 25,
      horizontalAlign: xls.HorizontalAlign.Center,
      verticalAlign: xls.VerticalAlign.Center,
    );
    final compatibilityStyle = xls.CellStyle(
      fontSize: 1,
      fontColorHex: xls.ExcelColor.white,
    );

    final areaText = project.area.trim();
    final areaParts = areaText
        .split(RegExp(r'[\n,/]+'))
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    if (areaParts.length < 2 && areaText.contains(' ')) {
      final tokens = areaText
          .split(RegExp(r'\s+'))
          .where((value) => value.trim().isNotEmpty)
          .toList();
      if (tokens.length >= 2) {
        areaParts
          ..clear()
          ..add(tokens.first)
          ..add(tokens.sublist(1).join(' '));
      }
    }
    const upperArea = '전남광주통합특별시';
    final countyMatch = RegExp(r'([가-힣]+(?:군|구|시))').firstMatch(areaText);
    final lowerArea = countyMatch?.group(1) ??
        (areaParts.isEmpty ? '' : areaParts.last);
    final coverTitle = project.estimateCoverTitle.trim().isNotEmpty
        ? project.estimateCoverTitle.trim()
        : (project.title.trim().isEmpty ? '공사명 입력' : project.title.trim());
    final organization = project.branchName.isEmpty
        ? '한국농어촌공사'
        : '한국농어촌공사 ${project.branchName}지사';

    // 사용자가 제공한 8.12 표지 원본 열너비를 그대로 따른다.
    _setWidths(sheet, const <num>[
      9,
      10.5703125,
      8.28515625,
      12.7109375,
      10.5703125,
      5.5703125,
      5.5703125,
      5.5703125,
      5.5703125,
      5.5703125,
      5.5703125,
      5.5703125,
      5.5703125,
      5.5703125,
      5.5703125,
      9.5703125,
      13.5703125,
      9,
    ]);

    // 표지 행높이는 OOXML 문자열 치환이 아니라 excel 패키지 API로 설정한다.
    const coverRowHeights = <int, double>{
      1: 14.25,
      2: 26.25,
      3: 26.25,
      7: 16.5,
      8: 38.25,
      14: 12.95,
      15: 12.95,
      16: 12.95,
      17: 12.95,
      18: 12.95,
      19: 12.95,
      23: 16.5,
      24: 31.5,
    };
    for (final entry in coverRowHeights.entries) {
      sheet.setRowHeight(entry.key, entry.value);
    }

    _text(sheet, 'B3', upperArea, locationStyle);
    _text(sheet, 'B4', lowerArea, locationStyle);
    _text(
      sheet,
      'Q3',
      DateFormat('yyyy. MM.').format(project.tripDate),
      dateStyle,
    );

    _styleRectangle(sheet, 1, 17, 7, 8, titleStyle);
    sheet.merge(
      xls.CellIndex.indexByString('B8'),
      xls.CellIndex.indexByString('R9'),
    );
    _text(sheet, 'B8', coverTitle, titleStyle);

    for (final pairStart in const <int>[5, 7, 9]) {
      _value(sheet, pairStart, 12, '', approvalTopLeft);
      _value(sheet, pairStart + 1, 12, '', approvalTopRight);
      _value(sheet, pairStart, 13, '', approvalBottomLeft);
      _value(sheet, pairStart + 1, 13, '', approvalBottomRight);
      _value(sheet, pairStart, 14, '', approvalTopLeft);
      _value(sheet, pairStart + 1, 14, '', approvalTopRight);
      for (var row = 15; row <= 18; row++) {
        _value(sheet, pairStart, row, '', approvalLeft);
        _value(sheet, pairStart + 1, row, '', approvalRight);
      }
      _value(sheet, pairStart, 19, '', approvalBottomLeft);
      _value(sheet, pairStart + 1, 19, '', approvalBottomRight);
    }
    for (final column in const <int>[11, 12]) {
      _value(sheet, column, 12, '', approvalBoxTop);
      for (var row = 13; row <= 18; row++) {
        _value(sheet, column, row, '', approvalBoxMiddle);
      }
      _value(sheet, column, 19, '', approvalBoxBottom);
    }
    for (final range in const <List<String>>[
      <String>['F13', 'G14'],
      <String>['H13', 'I14'],
      <String>['J13', 'K14'],
      <String>['L13', 'L20'],
      <String>['M13', 'M20'],
    ]) {
      sheet.merge(
        xls.CellIndex.indexByString(range.first),
        xls.CellIndex.indexByString(range.last),
      );
    }
    _text(sheet, 'F13', '담   당', approvalTopLeft);
    _text(sheet, 'H13', '부  장', approvalTopLeft);
    _text(sheet, 'J13', '지사장', approvalTopLeft);
    _text(sheet, 'L13', '\n월\n\n일', approvalBoxTop);
    _text(sheet, 'M13', '결\n\n\n재', approvalBoxTop);
    sheet.cell(xls.CellIndex.indexByString('L20')).cellStyle = approvalBoxBottom;
    sheet.cell(xls.CellIndex.indexByString('M20')).cellStyle = approvalBoxBottom;

    _styleRectangle(sheet, 1, 17, 23, 24, corporationStyle);
    sheet.merge(
      xls.CellIndex.indexByString('B24'),
      xls.CellIndex.indexByString('R25'),
    );
    _text(sheet, 'B24', organization, corporationStyle);
    sheet.setRowHeight(25, 30); // CI 로고는 이 행 왼쪽에 배치하여 글자와 분리
    _text(sheet, 'N26', '', compatibilityStyle);

    // BUILD51까지의 저장파일 및 자동검증과의 호환용 비표시 셀이다.
    _text(sheet, 'C5', coverTitle, compatibilityStyle);
    _text(sheet, 'C17', '한국농어촌공사', compatibilityStyle);
    _text(sheet, 'C18', '설계내역서', compatibilityStyle);
  }

  static void _buildOverview(
    xls.Sheet sheet,
    Project project,
    xls.CellStyle titleStyle,
    xls.CellStyle sectionStyle,
    xls.CellStyle headerStyle,
    xls.CellStyle textStyle,
    xls.CellStyle centerStyle,
    xls.CellStyle quantityStyle,
  ) {
    // 사용자 기준 양식: 사업개요의 외곽 설명부는 테두리/자동 줄바꿈 없이
    // 한 줄로 이어지고, 가운데 '4. 공사내용' 표에만 셀 테두리를 둔다.
    final overviewTextStyle = xls.CellStyle(
      horizontalAlign: xls.HorizontalAlign.Left,
      verticalAlign: xls.VerticalAlign.Center,
    );
    final overviewSectionStyle = overviewTextStyle.copyWith(boldVal: true);

    _mergedTitle(sheet, 'A1', 'G1', '공 사 개 요', titleStyle);
    _writeStyledRow(
      sheet,
      3,
      ['1. 사 업 명', project.title],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );
    _writeStyledRow(
      sheet,
      4,
      ['2. 위     치', project.area],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );
    _writeStyledRow(
      sheet,
      5,
      ['3. 공사목적', project.purpose],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );

    // 공사내용 영역만 기존 표 테두리/정렬을 유지한다.
    _writeStyledRow(
      sheet,
      8,
      const ['4. 공사내용', '', '', '', '', '', ''],
      sectionStyle,
      const <int, xls.CellStyle>{},
    );
    _writeRow(
      sheet,
      9,
      const ['구분', '시설명', '위치', '규  격', '수량', '보수내용', '비고'],
      headerStyle,
    );
    for (var index = 0; index < project.sites.length; index++) {
      final site = project.sites[index];
      final facilityName = site.facilityName.trim().isEmpty
          ? site.effectiveEquipmentItem
          : site.facilityName.trim();
      _writeStyledRow(
        sheet,
        index + 10,
        [
          site.effectiveFacilityCategory,
          facilityName,
          '${site.locationNo} ${site.address}'.trim(),
          site is DisciplineExportSite ? '${site.exactSpec} / ${site.measuredUnit}' : _estimateOverviewSpecification(site),
          site is DisciplineExportSite ? site.measuredQuantity : site.quantity,
          site.actionPlan.trim().isEmpty
              ? site.repairOpinion
              : site.actionPlan.trim(),
          '',
        ],
        textStyle,
        <int, xls.CellStyle>{
          0: centerStyle,
          4: quantityStyle,
          6: centerStyle,
        },
      );
    }

    final periodRow = math.max(14, 10 + project.sites.length + 2);
    _writeStyledRow(
      sheet,
      periodRow,
      const ['5. 공사기간', '착공일로부터 29일'],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );
    _writeStyledRow(
      sheet,
      periodRow + 1,
      const ['    가. 품셈', '2026 통합 단가자료 자동 적용'],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );
    _writeStyledRow(
      sheet,
      periodRow + 2,
      const ['    나. 자재단가', '2026 설계단가·사급자재 단가대비표'],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );
    _writeStyledRow(
      sheet,
      periodRow + 3,
      const ['    다. 노무·경비', '2026 표준시장단가·전문 일위대가'],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );

    _setWidths(
      sheet,
      const <num>[
        18,
        18.42578125,
        31.5703125,
        54.5703125,
        5.42578125,
        29.5703125,
        22.7109375,
      ],
    );
    sheet.setRowHeight(0, 31.5);
    for (final row in <int>[2, 3, 4, 7, 8]) {
      sheet.setRowHeight(row, 26.25);
    }
    for (var row = 9; row < 9 + project.sites.length; row++) {
      sheet.setRowHeight(row, 26.25);
    }
    for (var row = periodRow - 1; row <= periodRow + 2; row++) {
      sheet.setRowHeight(row, 26.25);
    }
  }

  static String _estimateOverviewSpecification(SiteRecord site) {
    if (!site.isPumpEquipment) return site.equipmentSpecification;
    return <String>[
      site.effectiveEquipmentItem,
      site.normalizedDiameterSpec,
      if (site.pumpPowerKw > 0) '${_formatCompactNumber(site.pumpPowerKw)}kW',
      if (site.pumpFlowM3h > 0) 'Q=${_formatCompactNumber(site.pumpFlowM3min)}㎥/min',
    ].where((value) => value.trim().isNotEmpty).join(' / ');
  }

  static void _buildSummary(
    xls.Sheet sheet,
    Project project,
    xls.CellStyle headerStyle,
    xls.CellStyle textStyle,
    xls.CellStyle moneyStyle,
    xls.CellStyle rateStyle,
    int directTotalRow,
  ) {
    final title = textStyle.copyWith(
      boldVal: true,
      fontSizeVal: 20,
      horizontalAlignVal: xls.HorizontalAlign.Center,
    );
    final summaryNoWrapStyle = textStyle.copyWith(
      textWrappingVal: xls.TextWrapping.Clip,
    );
    final verticalGroupStyle = textStyle.copyWith(
      boldVal: true,
      horizontalAlignVal: xls.HorizontalAlign.Center,
      verticalAlignVal: xls.VerticalAlign.Center,
      textWrappingVal: xls.TextWrapping.WrapText,
    );
    _mergedTitle(sheet, 'A1', 'I1', '공  사  비  총  괄  표', title);
    _writeStyledRow(
      sheet,
      2,
      ['공 사 명 :', '', project.title, '', '', '', '', '', ''],
      textStyle,
      <int, xls.CellStyle>{0: summaryNoWrapStyle, 1: summaryNoWrapStyle},
    );
    _writeStyledRow(
      sheet,
      3,
      ['공 사 비 :', '', '최종금액(천원 미만 절사)', '', null, '', '', '', ''],
      textStyle,
      <int, xls.CellStyle>{
        0: summaryNoWrapStyle,
        1: summaryNoWrapStyle,
        4: moneyStyle,
      },
    );
    for (var r = 2; r <= 3; r++) {
      for (var c = 0; c <= 2; c++) {
        sheet.cell(xls.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r - 1))
            .cellStyle = xls.CellStyle(
              verticalAlign: xls.VerticalAlign.Center,
              textWrapping: xls.TextWrapping.Clip,
            );
      }
    }
    _writeRow(sheet, 4, ['구     분', '', '', '요율', project is DisciplineExportProject ? project.trade : '기계공사', '0', '0', '계', '비 고'], headerStyle);

    final rows = <List<Object?>>[
      ['순\n공\n사\n비', '견적·미분류 직접비', '', null, null, 0, 0, null, '총액-재료비-직접노무비-직접경비'],
      ['', '재     료     비', '', null, null, 0, 0, null, '순공사비 재료비금액 합계'],
      ['', '노\n무\n비', '직접노무비', null, null, 0, 0, null, '순공사비 노무비금액 합계'],
      ['', '', '간접노무비', 0.191, null, 0, 0, null, '직접노무비 × 19.100%'],
      ['', '', '소    계', null, null, 0, 0, null, '직접노무비+간접노무비'],
      ['', '경\n비', '직접경비', null, null, 0, 0, null, '순공사비 경비금액 합계'],
      ['', '', '산재보험료', 0.0356, null, 0, 0, null, '노무비소계 × 3.560%'],
      ['', '', '고용보험료', 0.0101, null, 0, 0, null, '노무비소계 × 1.010%'],
      ['', '', '건강보험료', 0.03595, null, 0, 0, null, '노무비소계 × 3.595%'],
      ['', '', '연금보험료', 0.0475, null, 0, 0, null, '노무비소계 × 4.750%'],
      ['', '', '노인장기요양보험료', 0.1314, null, 0, 0, null, '건강보험료 × 13.140%'],
      ['', '', '퇴직공제부금비', 0.023, null, 0, 0, null, '노무비소계 × 2.300%'],
      ['', '', '산업안전보건관리비', 0.0311, null, 0, 0, null, '(재료비+직접노무비) × 3.110%'],
      ['', '', '석면분담금', 0.00006, null, 0, 0, null, '직접공사비 × 0.006%'],
      ['', '', '임금채권부담금', 0.0009, null, 0, 0, null, '노무비소계 × 0.090%'],
      ['', '', '기타경비', 0.055, null, 0, 0, null, '(재료비+노무비소계) × 5.500%'],
      ['', '', '소    계', null, null, 0, 0, null, '직접경비+보험료·부담금+기타경비'],
      ['', '순 공 사 비  합 계', '', null, null, 0, 0, null, '직접공사비+간접비'],
      ['일반관리비', '', '', 0.08, null, 0, 0, null, '순공사비 × 8.000%'],
      ['합      계', '', '', null, null, 0, 0, null, '순공사비+일반관리비'],
      ['이      윤', '', '', 0.15, null, 0, 0, null, '(노무비+경비+일반관리비) × 15.000%'],
      ['총  원  가', '', '', null, null, 0, 0, null, '합계+이윤'],
      ['부가가치세', '', '', 0.1, null, 0, 0, null, '총원가 × 10.000%'],
      ['총      계', '', '', null, null, 0, 0, null, '총원가+부가가치세 후 천원 미만 절사'],
    ];
    for (var i = 0; i < rows.length; i++) {
      final r = 5 + i;
      _writeStyledRow(sheet, r, rows[i], textStyle, <int, xls.CellStyle>{if (rows[i][3] != null) 3: rateStyle, 4: moneyStyle, 5: moneyStyle, 6: moneyStyle, 7: moneyStyle});
    }

    _formula(sheet, 'E5', "MAX(0,'순공사비'!I$directTotalRow-'순공사비'!M$directTotalRow-'순공사비'!K$directTotalRow-'순공사비'!O$directTotalRow)", moneyStyle);
    _formula(sheet, 'E6', "'순공사비'!M$directTotalRow", moneyStyle);
    _formula(sheet, 'E7', "'순공사비'!K$directTotalRow", moneyStyle);
    _formula(sheet, 'E8', 'ROUND(E7*D8,0)', moneyStyle);
    _formula(sheet, 'E9', 'SUM(E7:E8)', moneyStyle.copyWith(boldVal: true));
    _formula(sheet, 'E10', "'순공사비'!O$directTotalRow", moneyStyle);
    _formula(sheet, 'E11', 'ROUND(E9*D11,0)', moneyStyle);
    _formula(sheet, 'E12', 'ROUND(E9*D12,0)', moneyStyle);
    _formula(sheet, 'E13', 'ROUND(E9*D13,0)', moneyStyle);
    _formula(sheet, 'E14', 'ROUND(E9*D14,0)', moneyStyle);
    _formula(sheet, 'E15', 'ROUND(E13*D15,0)', moneyStyle);
    _formula(sheet, 'E16', 'ROUND(E9*D16,0)', moneyStyle);
    _formula(sheet, 'E17', 'ROUND((E6+E7)*D17,0)', moneyStyle);
    _formula(sheet, 'E18', "ROUND('순공사비'!I$directTotalRow*D18,0)", moneyStyle);
    _formula(sheet, 'E19', 'ROUND(E9*D19,0)', moneyStyle);
    _formula(sheet, 'E20', 'ROUND((E6+E9)*D20,0)', moneyStyle);
    _formula(sheet, 'E21', 'SUM(E10:E20)', moneyStyle.copyWith(boldVal: true));
    _formula(sheet, 'E22', 'SUM(E5,E6,E9,E21)', moneyStyle.copyWith(boldVal: true));
    _formula(sheet, 'E23', 'ROUND(E22*D23,0)', moneyStyle);
    _formula(sheet, 'E24', 'E22+E23', moneyStyle.copyWith(boldVal: true));
    _formula(sheet, 'E25', 'ROUND((E9+E21+E23)*D25,0)', moneyStyle);
    _formula(sheet, 'E26', 'E24+E25', moneyStyle.copyWith(boldVal: true));
    _formula(sheet, 'E27', 'ROUND(E26*D27,0)', moneyStyle);
    _formula(sheet, 'E28', 'ROUNDDOWN((E26+E27)/1000,0)*1000', moneyStyle.copyWith(boldVal: true));
    for (var r = 5; r <= 28; r++) {
      _formula(sheet, 'H$r', 'E$r', moneyStyle);
    }
    // 비고란은 사용자가 D열 요율을 수정하면 자동 갱신한다.
    _formula(sheet, 'I8', '"직접노무비 × "&TEXT(D8,"0.000%")', textStyle);
    _formula(sheet, 'I11', '"노무비소계 × "&TEXT(D11,"0.000%")', textStyle);
    _formula(sheet, 'I12', '"노무비소계 × "&TEXT(D12,"0.000%")', textStyle);
    _formula(sheet, 'I13', '"노무비소계 × "&TEXT(D13,"0.000%")', textStyle);
    _formula(sheet, 'I14', '"노무비소계 × "&TEXT(D14,"0.000%")', textStyle);
    _formula(sheet, 'I15', '"건강보험료 × "&TEXT(D15,"0.000%")', textStyle);
    _formula(sheet, 'I16', '"노무비소계 × "&TEXT(D16,"0.000%")', textStyle);
    _formula(sheet, 'I17', '"재료비+직접노무비 × "&TEXT(D17,"0.000%")', textStyle);
    _formula(sheet, 'I18', '"직접공사비 × "&TEXT(D18,"0.000%")', textStyle);
    _formula(sheet, 'I19', '"노무비소계 × "&TEXT(D19,"0.000%")', textStyle);
    _formula(sheet, 'I20', '"재료비+노무비소계 × "&TEXT(D20,"0.000%")', textStyle);
    _formula(sheet, 'I23', '"순공사비 × "&TEXT(D23,"0.000%")', textStyle);
    _formula(sheet, 'I25', '"노무비+경비+일반관리비 × "&TEXT(D25,"0.000%")', textStyle);
    _formula(sheet, 'I27', '"총원가 × "&TEXT(D27,"0.000%")', textStyle);
    _formula(sheet, 'E3', 'H28', moneyStyle.copyWith(boldVal: true));
    if (project is DisciplineExportProject && project.unresolved > 0) {
      _text(sheet, 'I28', '잠정 합계 · 미확정 ${project.unresolved}건 제외', textStyle);
    }

    for (final range in const <List<String>>[
      ['A1','I1'], ['C2','I2'], ['E3','I3'], ['A4','C4'], ['A5','A22'],
      ['B5','D5'], ['B6','D6'], ['B7','B9'], ['B10','B21'], ['B22','D22'],
      ['A23','C23'], ['A24','C24'], ['A25','C25'], ['A26','C26'], ['A27','C27'], ['A28','C28'],
    ]) {
      sheet.merge(
        xls.CellIndex.indexByString(range.first),
        xls.CellIndex.indexByString(range.last),
      );
    }
    // 병합된 '구분'의 마지막 열 경계가 누락되지 않도록 외곽선 적용.
    for (final columnIndex in [0, 1, 2]) {
      sheet.cell(xls.CellIndex.indexByColumnRow(
        columnIndex: columnIndex, rowIndex: 3)).cellStyle =
          headerStyle; // headerStyle 자체에 하단 실선 포함
    }
    // 사용자가 만든 총괄표처럼 주요 묶음 제목은 세로 방향으로 표시한다.
    sheet.cell(xls.CellIndex.indexByString('A5')).cellStyle = verticalGroupStyle;
    sheet.cell(xls.CellIndex.indexByString('B7')).cellStyle = verticalGroupStyle;
    sheet.cell(xls.CellIndex.indexByString('B10')).cellStyle = verticalGroupStyle;
    _setWidths(sheet, const <num>[5.7109375, 15, 25, 8.5703125, 16, 16, 16, 16, 42]);
    sheet.setRowHeight(0, 41.25);
    sheet.setRowHeight(1, 31.5);
    sheet.setRowHeight(2, 31.5);
    sheet.setRowHeight(3, 24.75);
    for (var r = 4; r < 28; r++) {
      sheet.setRowHeight(r, 16.5);
    }
  }

  static int _buildDirectCost(
    xls.Sheet sheet,
    Project project,
    xls.CellStyle titleStyle,
    Map<String, int> quoteRows,
    Map<String, int> unitCostRows,
    Map<String, int> comparisonRows,
    List<int> pageBreakRows,
  ) {
    final border = xls.Border(
      borderStyle: xls.BorderStyle.Thin,
      borderColorHex: xls.ExcelColor.fromHexString('#000000'),
    );
    final formTextStyle = xls.CellStyle(
      fontSize: 9,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
      bottomBorder: border,
    );
    final formCenterStyle = formTextStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Center,
    );
    final formHeaderStyle = formCenterStyle.copyWith(boldVal: true);
    final formSectionStyle = formTextStyle.copyWith(
      boldVal: true,
      horizontalAlignVal: xls.HorizontalAlign.Left,
    );
    final formMoneyStyle = formTextStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Right,
      numberFormat: const xls.CustomNumericNumFormat(formatCode: _accountingNumberFormat),
    );
    final formQuantityStyle = formTextStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Center,
      numberFormat: const xls.CustomNumericNumFormat(formatCode: '#,##0'),
    );
    final groups = _directCostGroups(project);

    _mergedTitle(sheet, 'A1', 'P1', '총  괄  공  사  비  명  세  서', titleStyle);
    _writeStyledRow(
      sheet,
      2,
      const ['일  금 : ￦', '', '', null, '원', '', '', '', '', '', '', '', '', '', '', ''],
      formTextStyle,
      <int, xls.CellStyle>{2: formMoneyStyle, 3: formMoneyStyle},
    );
    sheet.merge(
      xls.CellIndex.indexByString('A2'),
      xls.CellIndex.indexByString('B2'),
    );
    sheet.merge(
      xls.CellIndex.indexByString('C2'),
      xls.CellIndex.indexByString('D2'),
    );
    _writeCostFormHeader(sheet, 3, formHeaderStyle);
    sheet.setRowHeight(0, 51);
    sheet.setRowHeight(1, 20.25);
    sheet.setRowHeight(2, 15.75);
    sheet.setRowHeight(3, 15.75);

    final summaryFirstRow = 5;
    final summaryTotalRow = math.max(29, summaryFirstRow + groups.length);
    final detailTotalRows = <int>[];
    for (var r = summaryFirstRow - 1; r <= summaryTotalRow - 1; r++) {
      sheet.setRowHeight(r, 15.4);
    }
    var detailRow = summaryTotalRow + 3;

    for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) {
      final group = groups[groupIndex];
      final groupPageStartRow = detailRow;
      pageBreakRows.add(detailRow - 1);
      sheet.setRowHeight(detailRow - 1, 12.75);
      _writeStyledRow(
        sheet,
        detailRow,
        [
          '${groupIndex + 1}. ${group.title}', '', '', '', '', '', '', '',
          '', '', '', '', '', '', '',
        ],
        formTextStyle.copyWith(boldVal: true),
        const <int, xls.CellStyle>{},
      );
      sheet.merge(
        xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: detailRow - 1),
        xls.CellIndex.indexByColumnRow(columnIndex: 15, rowIndex: detailRow - 1),
      );
      detailRow++;
      sheet.setRowHeight(detailRow - 1, 12.75);
      _writeStyledRow(
        sheet,
        detailRow,
        [group.subtitle.isEmpty ? '' : '(${group.subtitle})', '', '', '', '', '', '', '', '', '', '', '', '', '', '', ''],
        formTextStyle,
        const <int, xls.CellStyle>{},
      );
      sheet.merge(
        xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: detailRow - 1),
        xls.CellIndex.indexByColumnRow(columnIndex: 15, rowIndex: detailRow - 1),
      );
      detailRow++;
      sheet.setRowHeight(detailRow - 1, 23.25);
      _mergedTitle(
        sheet,
        'A$detailRow',
        'P$detailRow',
        '공  사  비  명  세  서',
        titleStyle.copyWith(fontSizeVal: 18),
      );
      detailRow++;
      final amountRow = detailRow;
      sheet.setRowHeight(amountRow - 1, 20.25);
      _writeStyledRow(
        sheet,
        amountRow,
        const ['일  금 : ￦', '', '', null, '원', '', '', '', '', '', '', '', '', '', '', ''],
        formTextStyle,
        <int, xls.CellStyle>{2: formMoneyStyle, 3: formMoneyStyle},
      );
      sheet.merge(
        xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: amountRow - 1),
        xls.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: amountRow - 1),
      );
      sheet.merge(
        xls.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: amountRow - 1),
        xls.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: amountRow - 1),
      );
      detailRow++;
      sheet.setRowHeight(detailRow - 1, 15.75);
      sheet.setRowHeight(detailRow, 15.75);
      _writeCostFormHeader(sheet, detailRow, formHeaderStyle);
      detailRow += 2;

      final firstItemRow = detailRow;
      for (final category in const ['재료비', '설치비', '철거비', '운반비', '하차료']) {
        final categoryItems = group.items
            .where((item) => _normalizedDirectCategory(item.category) == category)
            .toList(growable: false);
        if (categoryItems.isEmpty) continue;
        sheet.setRowHeight(detailRow - 1, 18.75);
        _writeStyledRow(
          sheet,
          detailRow,
          [_directCategoryTitle(category), '', '', '', '', '', '', '', '', '', '', '', '', '', '', ''],
          formSectionStyle,
          const <int, xls.CellStyle>{},
        );
        sheet.merge(
          xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: detailRow - 1),
          xls.CellIndex.indexByColumnRow(columnIndex: 15, rowIndex: detailRow - 1),
        );
        detailRow++;
        for (final item in categoryItems) {
          sheet.setRowHeight(detailRow - 1, 40.5);
          _writeDirectCostItem(
            sheet,
            detailRow,
            item,
            quoteRows,
            unitCostRows,
            comparisonRows,
            formTextStyle,
            formCenterStyle,
            formQuantityStyle,
            formMoneyStyle,
          );
          detailRow++;
        }
      }
      final otherItems = group.items
          .where(
            (item) => !const ['재료비', '설치비', '철거비', '운반비', '하차료']
                .contains(_normalizedDirectCategory(item.category)),
          )
          .toList(growable: false);
      for (final item in otherItems) {
        sheet.setRowHeight(detailRow - 1, 40.5);
        _writeDirectCostItem(
          sheet,
          detailRow,
          item,
          quoteRows,
          unitCostRows,
          comparisonRows,
          formTextStyle,
          formCenterStyle,
          formQuantityStyle,
          formMoneyStyle,
        );
        detailRow++;
      }

      // 짧은 공종은 A4 한 장 안에서 표가 위쪽에만 몰리지 않도록
      // 빈 공백행(테두리 포함)을 채운 뒤 '계' 행을 둔다.
      final minimumTotalRow = groupPageStartRow + 16;
      while (detailRow < minimumTotalRow) {
        sheet.setRowHeight(detailRow - 1, 40.5);
        _writeStyledRow(
          sheet,
          detailRow,
          const ['', '', '', '', '', '', '', '', '', '', '', '', '', '', '', ''],
          formTextStyle,
          const <int, xls.CellStyle>{},
        );
        sheet.merge(
          xls.CellIndex.indexByString('C$detailRow'),
          xls.CellIndex.indexByString('E$detailRow'),
        );
        detailRow++;
      }

      final siteTotalRow = detailRow;
      sheet.setRowHeight(siteTotalRow - 1, 20.25);
      detailTotalRows.add(siteTotalRow);
      _writeStyledRow(
        sheet,
        siteTotalRow,
        const ['계', '', '', '', '', '', '', '', null, '', null, '', null, '', null, ''],
        formHeaderStyle,
        <int, xls.CellStyle>{
          8: formMoneyStyle,
          10: formMoneyStyle,
          12: formMoneyStyle,
          14: formMoneyStyle,
        },
      );
      sheet.merge(
        xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: siteTotalRow - 1),
        xls.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: siteTotalRow - 1),
      );
      if (group.items.isEmpty) {
        for (final column in [8, 10, 12, 14]) {
          _value(sheet, column, siteTotalRow - 1, 0, formMoneyStyle);
        }
      } else {
        _formula(sheet, 'I$siteTotalRow', 'SUM(I$firstItemRow:I${siteTotalRow - 1})', formMoneyStyle.copyWith(boldVal: true));
        _formula(sheet, 'K$siteTotalRow', 'SUM(K$firstItemRow:K${siteTotalRow - 1})', formMoneyStyle.copyWith(boldVal: true));
        _formula(sheet, 'M$siteTotalRow', 'SUM(M$firstItemRow:M${siteTotalRow - 1})', formMoneyStyle.copyWith(boldVal: true));
        _formula(sheet, 'O$siteTotalRow', 'SUM(O$firstItemRow:O${siteTotalRow - 1})', formMoneyStyle.copyWith(boldVal: true));
      }
      _formula(sheet, 'C$amountRow', 'I$siteTotalRow', formMoneyStyle.copyWith(boldVal: true));
      sheet.setRowHeight(detailRow, 12.75);
      sheet.setRowHeight(detailRow + 1, 12.75);
      detailRow += 3;
    }

    for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) {
      final row = summaryFirstRow + groupIndex;
      final group = groups[groupIndex];
      final detailTotalRow = detailTotalRows[groupIndex];
      _writeStyledRow(
        sheet,
        row,
        [
          groupIndex + 1,
          group.title,
          '', '', '',
          1,
          '식',
          null,
          null,
          null,
          null,
          null,
          null,
          null,
          null,
          '',
        ],
        formTextStyle,
        <int, xls.CellStyle>{
          0: formCenterStyle,
          5: formQuantityStyle,
          6: formCenterStyle,
          7: formMoneyStyle,
          8: formMoneyStyle,
          9: formMoneyStyle,
          10: formMoneyStyle,
          11: formMoneyStyle,
          12: formMoneyStyle,
          13: formMoneyStyle,
          14: formMoneyStyle,
        },
      );
      sheet.merge(
        xls.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row - 1),
        xls.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row - 1),
      );
      _formula(sheet, 'H$row', 'I$detailTotalRow', formMoneyStyle);
      _formula(sheet, 'I$row', 'I$detailTotalRow', formMoneyStyle);
      _formula(sheet, 'K$row', 'K$detailTotalRow', formMoneyStyle);
      _formula(sheet, 'M$row', 'M$detailTotalRow', formMoneyStyle);
      _formula(sheet, 'O$row', 'O$detailTotalRow', formMoneyStyle);
    }

    for (var row = summaryFirstRow + groups.length; row < summaryTotalRow; row++) {
      sheet.setRowHeight(row - 1, 15.4);
      _writeStyledRow(
        sheet,
        row,
        const ['', '', '', '', '', '', '', '', '', '', '', '', '', '', '', ''],
        formTextStyle,
        const <int, xls.CellStyle>{},
      );
      sheet.merge(
        xls.CellIndex.indexByString('C$row'),
        xls.CellIndex.indexByString('E$row'),
      );
    }

    _writeStyledRow(
      sheet,
      summaryTotalRow,
      const ['총  계', '', '', '', '', '', '', '', null, '', null, '', null, '', null, ''],
      formHeaderStyle,
      <int, xls.CellStyle>{
        8: formMoneyStyle,
        10: formMoneyStyle,
        12: formMoneyStyle,
        14: formMoneyStyle,
      },
    );
    sheet.merge(
      xls.CellIndex.indexByString('A$summaryTotalRow'),
      xls.CellIndex.indexByString('E$summaryTotalRow'),
    );
    if (groups.isEmpty) {
      for (final column in [8, 10, 12, 14]) {
        _value(sheet, column, summaryTotalRow - 1, 0, formMoneyStyle);
      }
    } else {
      final lastSummaryRow = summaryTotalRow - 1;
      _formula(sheet, 'I$summaryTotalRow', 'SUM(I$summaryFirstRow:I$lastSummaryRow)', formMoneyStyle.copyWith(boldVal: true));
      _formula(sheet, 'K$summaryTotalRow', 'SUM(K$summaryFirstRow:K$lastSummaryRow)', formMoneyStyle.copyWith(boldVal: true));
      _formula(sheet, 'M$summaryTotalRow', 'SUM(M$summaryFirstRow:M$lastSummaryRow)', formMoneyStyle.copyWith(boldVal: true));
      _formula(sheet, 'O$summaryTotalRow', 'SUM(O$summaryFirstRow:O$lastSummaryRow)', formMoneyStyle.copyWith(boldVal: true));
    }
    _formula(sheet, 'C2', 'I$summaryTotalRow', formMoneyStyle.copyWith(boldVal: true));
    // 각 상세명세 B열의 선이 일부 빠지는 현상을 방지한다.
    for (var r = 3; r <= summaryTotalRow; r++) {
      final cell = sheet.cell(xls.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r - 1));
      if (cell.value == null) cell.cellStyle = formTextStyle;
    }
    _setWidths(sheet, const <num>[2.7109375, 18.28515625, 9.85546875, 9.85546875, 3.42578125, 4.0, 4.0, 10.42578125, 11, 8.5, 11, 8.5, 11, 8.5, 11, 9.0]);
    return summaryTotalRow;
  }

  static List<_DirectCostGroup> _directCostGroups(Project project) {
    final ordered = EstimateService.ordered(project);
    final assigned = <String>{};
    final groups = <_DirectCostGroup>[];
    for (final site in project.sites) {
      final items = ordered
          .where(
            (item) => !assigned.contains(item.id) &&
                ((site.id.isNotEmpty && item.siteId == site.id) ||
                    (item.siteId.isEmpty && item.locationNo == site.locationNo)),
          )
          .toList(growable: false);
      assigned.addAll(items.map((item) => item.id));
      final facility = site.facilityName.trim().isEmpty
          ? site.effectiveEquipmentItem
          : site.facilityName.trim();
      groups.add(
        _DirectCostGroup(
          key: site.id.isEmpty ? site.locationNo : site.id,
          title: facility,
          subtitle: site.address.trim(),
          items: items,
        ),
      );
    }
    final leftovers = ordered.where((item) => !assigned.contains(item.id));
    final byLocation = <String, List<EstimateItem>>{};
    for (final item in leftovers) {
      final key = item.locationNo.trim().isEmpty ? '기타' : item.locationNo.trim();
      byLocation.putIfAbsent(key, () => <EstimateItem>[]).add(item);
    }
    for (final entry in byLocation.entries) {
      groups.add(
        _DirectCostGroup(
          key: entry.key,
          title: '${entry.key} 사용자 추가 내역',
          subtitle: '내역서에서 직접 추가한 항목',
          items: entry.value,
        ),
      );
    }
    return groups;
  }

  static void _writeCostFormHeader(
    xls.Sheet sheet,
    int row,
    xls.CellStyle style,
  ) {
    _writeStyledRow(
      sheet,
      row,
      const [
        '종      별', '', '재료 또는 치수', '', '', '원수', '단위',
        '총      액', '', '노   무   비', '', '재   료   비', '',
        '경      비', '', '비고',
      ],
      style,
      const <int, xls.CellStyle>{},
    );
    _writeStyledRow(
      sheet,
      row + 1,
      const [
        '', '', '', '', '', '', '', '단가', '금액', '단가', '금액',
        '단가', '금액', '단가', '금액', '',
      ],
      style,
      const <int, xls.CellStyle>{},
    );
    for (final range in [
      ['A$row', 'B${row + 1}'],
      ['C$row', 'E${row + 1}'],
      ['F$row', 'F${row + 1}'],
      ['G$row', 'G${row + 1}'],
      ['H$row', 'I$row'],
      ['J$row', 'K$row'],
      ['L$row', 'M$row'],
      ['N$row', 'O$row'],
      ['P$row', 'P${row + 1}'],
    ]) {
      sheet.merge(
        xls.CellIndex.indexByString(range[0]),
        xls.CellIndex.indexByString(range[1]),
      );
    }
  }

  static void _writeDirectCostItem(
    xls.Sheet sheet,
    int row,
    EstimateItem item,
    Map<String, int> quoteRows,
    Map<String, int> unitCostRows,
    Map<String, int> comparisonRows,
    xls.CellStyle textStyle,
    xls.CellStyle centerStyle,
    xls.CellStyle quantityStyle,
    xls.CellStyle moneyStyle,
  ) {
    final displayName = item.name
        .replaceFirst(RegExp(r' \((?:자재비|설치비)\)$'), '')
        .replaceFirst(RegExp(r'^수중펌프\s*'), '')
        .replaceAll('(보수)', '')
        .replaceAll('보수적산품', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    _writeStyledRow(
      sheet,
      row,
      [
        displayName,
        '',
        _directCostSpec(item),
        '',
        '',
        item.quantity,
        item.unit,
        item.hasComponentPrices ? null : item.effectiveUnitPrice,
        null,
        item.laborUnitPrice,
        null,
        item.materialUnitPrice,
        null,
        item.expenseUnitPrice,
        null,
        '',
      ],
      textStyle,
      <int, xls.CellStyle>{
        5: (item.unit.toLowerCase().contains('ton') ||
                item.unit.toLowerCase().contains('kg') ||
                item.unit == 't')
            ? quantityStyle.copyWith(numberFormat:
                const xls.CustomNumericNumFormat(formatCode: '0.0'))
            : quantityStyle.copyWith(numberFormat:
                const xls.CustomNumericNumFormat(formatCode: '#,##0')),
        6: centerStyle,
        7: moneyStyle,
        8: moneyStyle,
        9: moneyStyle,
        10: moneyStyle,
        11: moneyStyle,
        12: moneyStyle,
        13: moneyStyle,
        14: moneyStyle,
      },
    );
    sheet.merge(
      xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row - 1),
      xls.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row - 1),
    );
    sheet.merge(
      xls.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row - 1),
      xls.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row - 1),
    );
    if (item is DisciplineExportCost) {
      // Same 16-column mechanical row and merges, discipline data only.
      _value(sheet, 0, row - 1, item.name, textStyle);
      _value(sheet, 2, row - 1, item.spec, textStyle);
      sheet.cell(xls.CellIndex.indexByString('F$row')).value = null;
      _value(sheet, 5, row - 1, item.measuredQuantity, quantityStyle);
      _value(sheet, 15, row - 1, item.remark, textStyle);
      for (final column in [7,8,9,10,11,12,13,14]) {
        sheet.cell(xls.CellIndex.indexByColumnRow(columnIndex:column,rowIndex:row-1))
          ..value = null
          ..cellStyle = moneyStyle;
      }
      if (!item.priced) return; // unresolved is blank, not a false zero price
      final rate = item.rate!;
      final component = item.costKind == 'material' ? 'L' : item.costKind == 'labor' ? 'J' : 'N';
      final componentAmount = item.costKind == 'material' ? 'M' : item.costKind == 'labor' ? 'K' : 'O';
      final comparison = comparisonRows[item.id];
      final unitCost = unitCostRows[item.id];
      if (item.costKind == 'material' && comparison != null && rate > 0) {
        _formula(sheet, '$component$row', "'단가대비'!K$comparison", moneyStyle);
      } else if (unitCost != null) {
        final sourceColumn = item.costKind == 'material' ? 'F' : item.costKind == 'labor' ? 'G' : 'H';
        _formula(sheet, '$component$row', "'일위대가'!$sourceColumn$unitCost", moneyStyle);
      } else {
        _value(sheet, component.codeUnitAt(0) - 65, row - 1, rate, moneyStyle);
      }
      _formula(sheet, 'H$row', '$component$row', moneyStyle);
      _formula(sheet, 'I$row', 'F$row*H$row', moneyStyle);
      _formula(sheet, '$componentAmount$row', 'F$row*$component$row', moneyStyle);
      return;
    }
    final quoteRow = quoteRows[item.id];
    final unitCostRow = unitCostRows[item.id];
    final siteUnitCostRow = unitCostRows[_unitCostSiteKey(item)];
    final comparisonRow = comparisonRows[item.id];
    if (_normalizedDirectCategory(item.category) == '재료비' &&
        comparisonRow != null) {
      _formula(sheet, 'H$row', "'단가대비'!K$comparisonRow", moneyStyle);
      _formula(sheet, 'L$row', "'단가대비'!K$comparisonRow", moneyStyle);
    } else if (quoteRow != null) {
      _formula(sheet, 'H$row', "'견적서'!H$quoteRow", moneyStyle);
      if (_normalizedDirectCategory(item.category) == '재료비') {
        _formula(sheet, 'L$row', "'견적서'!H$quoteRow", moneyStyle);
      }
    } else if (_normalizedDirectCategory(item.category) == '운반비') {
      final freightRow = _freightSheetRow(item.spec);
      _formula(sheet, 'H$row', "'운임'!C$freightRow", moneyStyle);
      _formula(sheet, 'N$row', "'운임'!C$freightRow", moneyStyle);
    } else if (_normalizedDirectCategory(item.category) == '하차료') {
      _formula(sheet, 'H$row', "'운임'!D4", moneyStyle);
      _formula(sheet, 'N$row', "'운임'!D4", moneyStyle);
    } else if (unitCostRow != null) {
      _formula(sheet, 'H$row', "'일위대가'!I$unitCostRow", moneyStyle);
      _formula(sheet, 'J$row', "'일위대가'!G$unitCostRow", moneyStyle);
      _formula(sheet, 'L$row', "'일위대가'!F$unitCostRow", moneyStyle);
      _formula(sheet, 'N$row', "'일위대가'!H$unitCostRow", moneyStyle);
    } else if (_normalizedDirectCategory(item.category) == '철거비' &&
        item.priceCode == '4-1-7' &&
        siteUnitCostRow != null) {
      final percentage = double.tryParse(
            RegExp(r'(\d+(?:\.\d+)?)%').firstMatch(item.spec)?.group(1) ?? '',
          ) ??
          0;
      final rate = percentage / 100;
      _formula(
        sheet,
        'J$row',
        "ROUND('일위대가'!G$siteUnitCostRow*$rate,0)",
        moneyStyle,
      );
      _formula(
        sheet,
        'N$row',
        "ROUND('일위대가'!H$siteUnitCostRow*$rate,0)",
        moneyStyle,
      );
      _formula(sheet, 'H$row', 'SUM(J$row,L$row,N$row)', moneyStyle);
    } else if (item.hasComponentPrices) {
      _formula(sheet, 'H$row', 'SUM(J$row,L$row,N$row)', moneyStyle);
    }
    _formula(sheet, 'I$row', 'F$row*H$row', moneyStyle);
    _formula(sheet, 'K$row', 'F$row*J$row', moneyStyle);

    final isPump = item.name.contains('펌프');
    final category = _normalizedDirectCategory(item.category);
    final hasMaterial = item.materialUnitPrice > 0 ||
        comparisonRow != null ||
        (_normalizedDirectCategory(item.category) == '재료비' &&
            item.effectiveUnitPrice > 0);
    if (hasMaterial || (category == '재료비' && quoteRow != null)) {
      // 설계단가 정확 일치 또는 견적 입력값은 반드시 재료비 칸에 남긴다.
      _formula(sheet, 'M$row', 'F$row*L$row', moneyStyle);
    } else if (category == '재료비') {
      // 근거단가가 없더라도 자재비 행과 입력 칸은 삭제하지 않는다.
      _value(sheet, 11, row - 1, '견적', centerStyle);
      _value(sheet, 12, row - 1, '', moneyStyle);
    } else if (isPump) {
      _value(sheet, 11, row - 1, '', moneyStyle);
      _value(sheet, 12, row - 1, '', moneyStyle);
    } else if (quoteRow != null) {
      _value(sheet, 11, row - 1, '견적', centerStyle);
      _value(sheet, 12, row - 1, '', moneyStyle);
    } else {
      _value(sheet, 11, row - 1, '해당없음', centerStyle);
      _value(sheet, 12, row - 1, '해당없음', centerStyle);
    }

    _formula(sheet, 'O$row', 'F$row*N$row', moneyStyle);
  }

  static String _directCostSpec(EstimateItem item) {
    final raw = item.spec.trim();
    if (!item.name.contains('펌프') && !raw.contains('㎥/min') && !raw.contains('CMH')) {
      return raw;
    }
    // 제원은 D / kW / Q(m3/min)까지만 표기하고 시간유량·CMH 환산은 숨긴다.
    var compact = raw.replaceAll(RegExp(r'\s*\([^)]*(?:㎥/h|CMH)[^)]*\)'), '');
    compact = compact.replaceAll(RegExp(r'\s*=\s*\d+(?:\.\d+)?\s*CMH'), '');
    compact = compact.replaceAll(RegExp(r'\s*/\s*\d+(?:\.\d+)?\s*㎥/h'), '');
    return compact.trim();
  }

  static String _normalizedDirectCategory(String category) {
    if (category.contains('재료') || category.contains('자재')) return '재료비';
    if (category.contains('철거')) return '철거비';
    if (category.contains('운반') || category.contains('운임')) return '운반비';
    if (category.contains('하차')) return '하차료';
    return '설치비';
  }

  static String _directCategoryTitle(String category) {
    switch (category) {
      case '재료비':
        return '① 자 재 비';
      case '설치비':
        return '② 설 치 비';
      case '철거비':
        return '③ 철 거 비';
      case '운반비':
        return '④ 운 반 비';
      case '하차료':
        return '⑤ 하 차 료';
    }
    return category;
  }

  static Map<String, int> _buildUnitCost(
    xls.Sheet sheet,
    Project project,
    xls.CellStyle titleStyle,
    xls.CellStyle headerStyle,
    xls.CellStyle textStyle,
    xls.CellStyle centerStyle,
    xls.CellStyle moneyStyle,
  ) {
    _mergedTitle(sheet, 'A1', 'J1', '일 위 대 가', titleStyle);
    const headers = [
      '번호', '단가코드', '품명', '규격', '단위', '재료비', '노무비', '경비',
      '합계', '근거자료',
    ];
    _writeRow(sheet, 3, headers, headerStyle);
    final items = _unitCostItems(project);
    final rowsById = <String, int>{};
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final row = index + 4;
      final dedupKey = _unitCostDedupKey(item);
      for (final candidate in EstimateService.ordered(project)) {
        if (_unitCostDedupKey(candidate) == dedupKey) {
          rowsById[candidate.id] = row;
          rowsById.putIfAbsent(_unitCostSiteKey(candidate), () => row);
        }
      }
      _writeStyledRow(
        sheet,
        row,
        [
          index + 1, item.priceCode, item.name, item.spec, item.unit,
          item.materialUnitPrice, item.laborUnitPrice, item.expenseUnitPrice,
          item.effectiveUnitPrice, item.priceSource,
        ],
        textStyle,
        <int, xls.CellStyle>{
          0: centerStyle, 1: centerStyle, 4: centerStyle, 5: moneyStyle,
          6: moneyStyle, 7: moneyStyle, 8: moneyStyle,
        },
      );
    }
    _setWidths(sheet, const [7, 18, 30, 28, 8, 14, 14, 14, 16, 26]);
    for (var row = 2; row < items.length + 4; row++) {
      sheet.setRowHeight(row, 27);
    }
    return rowsById;
  }

  static Map<String, int> _buildComparison(
    xls.Sheet sheet,
    Project project,
    xls.CellStyle titleStyle,
    xls.CellStyle headerStyle,
    xls.CellStyle textStyle,
    xls.CellStyle centerStyle,
    xls.CellStyle moneyStyle,
    xls.CellStyle appliedStyle,
  ) {
    _mergedTitle(sheet, 'A1', 'M1', '자 재 단 가 대 비 표', titleStyle);
    const headers = [
      '번호', '품명', '규격', '단위', '거래가격', '물가정보', '유통물가',
      '물가자료', '조달단가', '설계/사급자재 단가', '적용단가', '적용자료', '비고',
    ];
    _writeRow(sheet, 3, headers, headerStyle);
    final rowsById = <String, int>{};
    final items = _materialComparisonItems(project);
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final row = index + 4;
      rowsById[item.id] = row;

      // 자동 자재단가 후보는 2026 설계단가를 우선하고, 설계단가가 없는 경우에만
      // 사용자가 제공한 사급자재 단가대비표를 허용한다. 일위대가/표준단가표는 제외한다.
      final bases = <PriceMatchBasis>[];
      final seen = <String>{};
      void addDesignBasis(PriceMatchBasis basis) {
        final approved = basis.source == '2026 설계단가' ||
            basis.source == '사급자재 단가대비표';
        if (!approved || basis.material <= 0) return;
        final key = '${basis.source}|${basis.code}|${basis.name}|${basis.spec}';
        if (seen.add(key)) bases.add(basis);
      }

      for (final basis in item.appliedBases) {
        addDesignBasis(basis);
      }
      for (final basis in item.alternatives) {
        addDesignBasis(basis);
      }
      final fallbackMaterialPrice = item.materialUnitPrice > 0
          ? item.materialUnitPrice
          : (_normalizedDirectCategory(item.category) == '재료비'
              ? item.effectiveUnitPrice
              : 0.0);
      if (bases.isEmpty && fallbackMaterialPrice > 0) {
        final basis = PriceMatchBasis(
          id: item.catalogId,
          source: item.priceSource.isEmpty ? '사용자 입력' : item.priceSource,
          code: item.priceCode,
          name: item.name,
          spec: item.spec,
          unit: item.unit,
          material: fallbackMaterialPrice,
          labor: 0,
          expense: 0,
          total: fallbackMaterialPrice,
          date: item.priceDate,
          note: item.matchReason,
        );
        bases.add(basis);
      }

      final sourcePrices = <int, double>{};
      for (final basis in bases) {
        final column = _comparisonSourceColumn(basis);
        sourcePrices.putIfAbsent(column, () => basis.material);
      }
      final appliedBasis = bases.isEmpty ? null : bases.first;
      final appliedSourceColumn =
          appliedBasis == null ? null : _comparisonSourceColumn(appliedBasis);
      _writeStyledRow(
        sheet,
        row,
        [
          index + 1,
          item.name.replaceFirst(RegExp(r' \(자재비\)$'), ''),
          item.spec,
          item.unit,
          sourcePrices[4],
          sourcePrices[5],
          sourcePrices[6],
          sourcePrices[7],
          sourcePrices[8],
          sourcePrices[9],
          null,
          appliedBasis == null
              ? '수기입력'
              : '${appliedBasis.source} ${appliedBasis.code}'.trim(),
          <String>[
            item.matchReason,
            item.remark,
            if (appliedBasis == null) '시중물가지와 비교할것',
          ].where((value) => value.trim().isNotEmpty).toSet().join(' · '),
        ],
        textStyle,
        <int, xls.CellStyle>{
          0: centerStyle,
          3: centerStyle,
          4: moneyStyle,
          5: moneyStyle,
          6: moneyStyle,
          7: moneyStyle,
          8: moneyStyle,
          9: moneyStyle,
          10: appliedStyle,
        },
      );
      if (appliedSourceColumn != null) {
        final sourceLetter =
            String.fromCharCode('A'.codeUnitAt(0) + appliedSourceColumn);
        _formula(sheet, 'K$row', '$sourceLetter$row', appliedStyle);
      }
    }
    _setWidths(sheet, const [7, 30, 32, 9, 15, 15, 15, 15, 15, 17, 16, 28, 38]);
    return rowsById;
  }

  static int _comparisonSourceColumn(PriceMatchBasis basis) {
    final source = '${basis.source} ${basis.spec} ${basis.note}'.replaceAll(' ', '');
    if (source.contains('거래가격')) return 4;
    if (source.contains('물가정보')) return 5;
    if (source.contains('유통물가')) return 6;
    if (source.contains('물가자료')) return 7;
    if (source.contains('조달')) return 8;
    return 9;
  }

  static void _buildUnitCostBasis(
    xls.Sheet sheet,
    Project project,
    xls.CellStyle titleStyle,
  ) {
    final border = xls.Border(
      borderStyle: xls.BorderStyle.Thin,
      borderColorHex: xls.ExcelColor.fromHexString('#000000'),
    );
    final formTextStyle = xls.CellStyle(
      fontSize: 9,
      verticalAlign: xls.VerticalAlign.Center,
      textWrapping: xls.TextWrapping.WrapText,
      leftBorder: border,
      rightBorder: border,
      topBorder: border,
      bottomBorder: border,
    );
    final formCenterStyle = formTextStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Center,
    );
    final formHeaderStyle = formCenterStyle.copyWith(boldVal: true);
    final formMoneyStyle = formTextStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Right,
      numberFormat: const xls.CustomNumericNumFormat(formatCode: _accountingNumberFormat),
    );
    final formQuantityStyle = formTextStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Center,
      numberFormat: const xls.CustomNumericNumFormat(formatCode: '#,##0.##'),
    );

    _mergedTitle(sheet, 'A1', 'M1', '일  위  대  가  표', titleStyle);
    _writeStyledRow(
      sheet,
      3,
      const [
        '종     별', '재료 또는 치수', '원수', '단위', '총     액', '',
        '노  무  비', '', '재  료  비', '', '경     비', '', '비고',
      ],
      formHeaderStyle,
      const <int, xls.CellStyle>{},
    );
    _writeStyledRow(
      sheet,
      4,
      const ['', '', '', '', '단가', '금액', '단가', '금액', '단가', '금액', '단가', '금액', ''],
      formHeaderStyle,
      const <int, xls.CellStyle>{},
    );
    for (final range in const [
      ['A3', 'A4'],
      ['B3', 'B4'],
      ['C3', 'C4'],
      ['D3', 'D4'],
      ['E3', 'F3'],
      ['G3', 'H3'],
      ['I3', 'J3'],
      ['K3', 'L3'],
      ['M3', 'M4'],
    ]) {
      sheet.merge(
        xls.CellIndex.indexByString(range[0]),
        xls.CellIndex.indexByString(range[1]),
      );
    }

    final bases = _appliedUnitCostBases(project);
    final subtotalRows = <int>[];
    var row = 5;
    for (var basisIndex = 0; basisIndex < bases.length; basisIndex++) {
      final basis = bases[basisIndex];
      _writeStyledRow(
        sheet,
        row,
        [
          '${basisIndex + 1}. ${basis.name}${basis.spec.isEmpty ? '' : ' / ${basis.spec}'}',
          '', '', '', '', '', '', '', '', '', '', '', basis.code,
        ],
        formTextStyle.copyWith(boldVal: true),
        <int, xls.CellStyle>{12: formCenterStyle},
      );
      sheet.merge(
        xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row - 1),
        xls.CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: row - 1),
      );
      row++;
      final firstDetailRow = row;

      if (basis.details.isNotEmpty) {
        for (final detail in basis.details.where((detail) => !detail.subtotal)) {
          final componentAmount = detail.laborAmount +
              detail.materialAmount +
              detail.expenseAmount;
          final unclassifiedAmount = componentAmount == 0
              ? detail.totalAmount
              : 0.0;
          _writeStyledRow(
            sheet,
            row,
            [
              detail.name,
              detail.spec,
              detail.quantity == 0 ? null : detail.quantity,
              detail.unit,
              null,
              unclassifiedAmount == 0 ? null : unclassifiedAmount,
              detail.laborUnitPrice == 0 ? null : detail.laborUnitPrice,
              detail.laborAmount == 0 ? null : detail.laborAmount,
              detail.materialUnitPrice == 0 ? null : detail.materialUnitPrice,
              detail.materialAmount == 0 ? null : detail.materialAmount,
              detail.expenseUnitPrice == 0 ? null : detail.expenseUnitPrice,
              detail.expenseAmount == 0 ? null : detail.expenseAmount,
              '${detail.remark}${detail.sourceRow <= 0 ? '' : ' / 원문 ${detail.sourceRow}행'}',
            ],
            formTextStyle,
            <int, xls.CellStyle>{
              2: formQuantityStyle,
              3: formCenterStyle,
              4: formMoneyStyle,
              5: formMoneyStyle,
              6: formMoneyStyle,
              7: formMoneyStyle,
              8: formMoneyStyle,
              9: formMoneyStyle,
              10: formMoneyStyle,
              11: formMoneyStyle,
            },
          );
          row++;
        }
      } else {
        final components = <List<Object>>[
          if (basis.labor > 0) ['노무비', basis.labor],
          if (basis.material > 0) ['재료비', basis.material],
          if (basis.expense > 0) ['경비', basis.expense],
        ];
        for (final component in components) {
          final label = component[0] as String;
          final amount = component[1] as double;
          _writeStyledRow(
            sheet,
            row,
            [
              label,
              basis.note,
              1,
              basis.unit,
              null,
              null,
              label == '노무비' ? amount : null,
              label == '노무비' ? amount : null,
              label == '재료비' ? amount : null,
              label == '재료비' ? amount : null,
              label == '경비' ? amount : null,
              label == '경비' ? amount : null,
              '${basis.source} ${basis.date}',
            ],
            formTextStyle,
            <int, xls.CellStyle>{
              2: formQuantityStyle,
              3: formCenterStyle,
              4: formMoneyStyle,
              5: formMoneyStyle,
              6: formMoneyStyle,
              7: formMoneyStyle,
              8: formMoneyStyle,
              9: formMoneyStyle,
              10: formMoneyStyle,
              11: formMoneyStyle,
            },
          );
          row++;
        }
      }
      if (row == firstDetailRow) {
        _writeStyledRow(
          sheet,
          row,
          const ['견적단가 입력 필요', '', null, '', null, null, null, null, null, null, null, null, '견적서 참조'],
          formTextStyle,
          const <int, xls.CellStyle>{},
        );
        row++;
      }

      final subtotalRow = row;
      subtotalRows.add(subtotalRow);
      _writeStyledRow(
        sheet,
        subtotalRow,
        const ['소      계', '', null, '', null, null, null, null, null, null, null, null, ''],
        formHeaderStyle,
        <int, xls.CellStyle>{
          4: formMoneyStyle,
          5: formMoneyStyle,
          6: formMoneyStyle,
          7: formMoneyStyle,
          8: formMoneyStyle,
          9: formMoneyStyle,
          10: formMoneyStyle,
          11: formMoneyStyle,
        },
      );
      sheet.merge(
        xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: subtotalRow - 1),
        xls.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: subtotalRow - 1),
      );
      final lastDetailRow = subtotalRow - 1;
      _formula(sheet, 'H$subtotalRow', 'SUM(H$firstDetailRow:H$lastDetailRow)', formMoneyStyle.copyWith(boldVal: true));
      _formula(sheet, 'J$subtotalRow', 'SUM(J$firstDetailRow:J$lastDetailRow)', formMoneyStyle.copyWith(boldVal: true));
      _formula(sheet, 'L$subtotalRow', 'SUM(L$firstDetailRow:L$lastDetailRow)', formMoneyStyle.copyWith(boldVal: true));
      _formula(
        sheet,
        'F$subtotalRow',
        'SUM(F$firstDetailRow:F$lastDetailRow,H$subtotalRow,J$subtotalRow,L$subtotalRow)',
        formMoneyStyle.copyWith(boldVal: true),
      );
      row += 2;
    }

    _writeStyledRow(
      sheet,
      row,
      const ['적용 일위대가 요약', '', '', '', '', '', '', '', '', '', '', '', ''],
      formHeaderStyle,
      const <int, xls.CellStyle>{},
    );
    sheet.merge(
      xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row - 1),
      xls.CellIndex.indexByColumnRow(columnIndex: 12, rowIndex: row - 1),
    );
    row++;
    for (var index = 0; index < bases.length; index++) {
      final basis = bases[index];
      final subtotalRow = subtotalRows[index];
      _writeStyledRow(
        sheet,
        row,
        [
          '${index + 1}. ${basis.name}', '', null, basis.unit,
          null, null, null, null, null, null, null, null,
          '${basis.source} ${basis.code}',
        ],
        formTextStyle.copyWith(boldVal: true),
        <int, xls.CellStyle>{
          3: formCenterStyle,
          5: formMoneyStyle,
          7: formMoneyStyle,
          9: formMoneyStyle,
          11: formMoneyStyle,
        },
      );
      sheet.merge(
        xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row - 1),
        xls.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row - 1),
      );
      _formula(sheet, 'F$row', 'F$subtotalRow', formMoneyStyle.copyWith(boldVal: true));
      _formula(sheet, 'H$row', 'H$subtotalRow', formMoneyStyle.copyWith(boldVal: true));
      _formula(sheet, 'J$row', 'J$subtotalRow', formMoneyStyle.copyWith(boldVal: true));
      _formula(sheet, 'L$row', 'L$subtotalRow', formMoneyStyle.copyWith(boldVal: true));
      row++;
    }
    _setWidths(sheet, const [24, 30, 10, 9, 13, 15, 13, 15, 13, 15, 13, 15, 34]);
  }

  static List<PriceMatchBasis> _appliedUnitCostBases(Project project) {
    final buckets = <String, List<PriceMatchBasis>>{};
    for (final item in _unitCostItems(project)) {
      if (item is DisciplineExportCost) {
        buckets[item.id] = [PriceMatchBasis(id: item.id, source:item.priceSource,
          code:item.priceCode,name:item.name,spec:item.spec,unit:item.unit,
          material:item.materialUnitPrice,labor:item.laborUnitPrice,expense:item.expenseUnitPrice,
          total:item.effectiveUnitPrice,date:item.priceDate,note:item.remark)];
        continue;
      }
      final bases = item.appliedBases.isNotEmpty
          ? item.appliedBases
          : <PriceMatchBasis>[
              PriceMatchBasis(
                id: item.catalogId,
                source: item.priceSource,
                code: item.priceCode,
                name: item.name,
                spec: item.spec,
                unit: item.unit,
                material: item.materialUnitPrice,
                labor: item.laborUnitPrice,
                expense: item.expenseUnitPrice,
                total: item.effectiveUnitPrice,
                date: item.priceDate,
                note: item.matchReason,
              ),
            ];
      for (final basis in bases.where(
        (basis) =>
            basis.source.contains('일위대가') && basis.details.isNotEmpty,
      )) {
        final key = basis.id.trim().isNotEmpty
            ? basis.id
            : '${basis.source}|${basis.code}|${basis.name}|${basis.spec}|${basis.unit}';
        buckets.putIfAbsent(key, () => <PriceMatchBasis>[]).add(basis);
      }
    }
    return buckets.entries.map((entry) {
      final group = entry.value;
      final first = group.first;
      double maximum(Iterable<double> values) {
        var result = 0.0;
        for (final value in values) {
          if (value > result) result = value;
        }
        return result;
      }
      final material = maximum(group.map((basis) => basis.material));
      final labor = maximum(group.map((basis) => basis.labor));
      final expense = maximum(group.map((basis) => basis.expense));
      final details = group
          .map((basis) => basis.details)
          .firstWhere(
            (details) => details.isNotEmpty,
            orElse: () => const <PriceCatalogDetail>[],
          );
      return PriceMatchBasis(
        id: first.id,
        source: first.source,
        code: first.code,
        name: first.name,
        spec: first.spec,
        unit: first.unit,
        material: material,
        labor: labor,
        expense: expense,
        total: material + labor + expense,
        date: first.date,
        note: first.note,
        details: details,
      );
    }).toList(growable: false);
  }

  static void _buildQuantity(
    xls.Sheet sheet,
    Project project,
    xls.CellStyle titleStyle,
    xls.CellStyle headerStyle,
    xls.CellStyle textStyle,
    xls.CellStyle centerStyle,
    xls.CellStyle quantityStyle,
  ) {
    final oneDecimalStyle = quantityStyle.copyWith(numberFormat:
        const xls.CustomNumericNumFormat(formatCode: '#,##0.0'));
    _mergedTitle(sheet, 'A1', 'P1', '물 량 산 출 표', titleStyle);
    const headers = [
      '번호', '위치', '시설명', '품목', '입력규격', '적용규격', 'B(m)', 'H(m)',
      '수량', '문비(kg)', '문틀(kg)', '권양기(kg)', '랙크바(kg)', '단위중량(kg)',
      '총중량(t)', '비고',
    ];
    _writeRow(sheet, 3, headers, headerStyle);
    for (var index = 0; index < project.sites.length; index++) {
      final site = project.sites[index];
      if (site is DisciplineExportSite) {
        _writeStyledRow(sheet,index+4,[index+1,site.locationNo,site.facilityName,
          site.effectiveEquipmentItem,site.exactSpec,site.measuredUnit,
          site.length,site.width,site.measuredQuantity,null,null,null,null,null,null,
          site.measureBasis],textStyle,<int,xls.CellStyle>{0:centerStyle,1:centerStyle,
          6:oneDecimalStyle,7:oneDecimalStyle,8:oneDecimalStyle});
        continue;
      }
      final estimate = SteelQuantityCalculator.estimate(site);
      final unitWeight = estimate.unitWeightKg;
      final quantity = site.quantity <= 0 ? 1 : site.quantity;
      final totalTon = unitWeight * quantity / 1000;
      final gate = estimate.gateComponents;
      _writeStyledRow(
        sheet,
        index + 4,
        [
          index + 1,
          site.locationNo,
          site.facilityName,
          site.effectiveEquipmentItem,
          site.equipmentSpecification,
          estimate.appliedSpecification,
          site.widthM,
          site.heightM,
          quantity,
          gate.gateLeafKg,
          gate.frameKg,
          gate.hoistKg,
          gate.rackKg,
          unitWeight,
          totalTon,
          estimate.basis,
        ],
        textStyle,
        <int, xls.CellStyle>{
          0: centerStyle, 1: centerStyle, 6: oneDecimalStyle, 7: oneDecimalStyle,
          8: oneDecimalStyle, 9: oneDecimalStyle, 10: oneDecimalStyle, 11: oneDecimalStyle,
          12: oneDecimalStyle, 13: oneDecimalStyle, 14: oneDecimalStyle,
        },
      );
    }
    _setWidths(sheet, const [7, 11, 20, 18, 30, 13, 10, 10, 9, 12, 12, 12, 12, 15, 14, 38]);
  }

  static Map<String, int> _buildQuote(
    xls.Sheet sheet,
    Project project,
    xls.CellStyle titleStyle,
    xls.CellStyle headerStyle,
    xls.CellStyle textStyle,
    xls.CellStyle centerStyle,
    xls.CellStyle quantityStyle,
    xls.CellStyle moneyStyle,
    xls.CellStyle appliedStyle,
  ) {
    _mergedTitle(sheet, 'A1', 'L1', '견 적 서', titleStyle);
    _writeRow(
      sheet,
      3,
      const [
        '번호', '위치', '품명', '규격', '수량', '단위', '견적업체',
        '견적단가', '금액', '견적일', '유효기간', '비고',
      ],
      headerStyle,
    );
    final editableTextStyle = textStyle.copyWith(
      backgroundColorHexVal: xls.ExcelColor.fromHexString('#FFF2CC'),
    );
    final items = EstimateService.ordered(project)
        .where(
          (item) => item.priceSource == '견적' || item.priceCode == '견적대상',
        )
        .toList(growable: false);
    final rowsById = <String, int>{};
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      final row = index + 4;
      rowsById[item.id] = row;
      _writeStyledRow(
        sheet,
        row,
        [
          index + 1,
          item.locationNo,
          item.name,
          item.spec,
          item.quantity,
          item.unit,
          '',
          item.effectiveUnitPrice,
          null,
          '',
          '',
          '${item.matchReason}\n${item.remark}'.trim(),
        ],
        textStyle,
        <int, xls.CellStyle>{
          0: centerStyle,
          1: centerStyle,
          4: quantityStyle,
          5: centerStyle,
          6: editableTextStyle,
          7: appliedStyle,
          8: moneyStyle,
          9: editableTextStyle,
          10: editableTextStyle,
        },
      );
      _formula(sheet, 'I$row', 'E$row*H$row', moneyStyle);
    }
    if (items.isEmpty) {
      sheet.merge(
        xls.CellIndex.indexByString('A4'),
        xls.CellIndex.indexByString('L4'),
      );
      _text(
        sheet,
        'A4',
        '견적 입력 대상 품목이 없습니다.',
        textStyle.copyWith(horizontalAlignVal: xls.HorizontalAlign.Center),
      );
    }
    final noteRow = items.length + 6;
    sheet.merge(
      xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: noteRow - 1),
      xls.CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: noteRow - 1),
    );
    _text(
      sheet,
      'A$noteRow',
      '※ 노란색 셀에 업체명·견적단가·견적일·유효기간을 입력하면 순공사비에 자동 반영됩니다.',
      textStyle,
    );
    _setWidths(sheet, const [7, 13, 32, 32, 10, 9, 22, 16, 18, 14, 14, 42]);
    return rowsById;
  }

  static void _buildFreight(
    xls.Sheet sheet,
    xls.CellStyle titleStyle,
    xls.CellStyle headerStyle,
    xls.CellStyle textStyle,
    xls.CellStyle centerStyle,
    xls.CellStyle moneyStyle,
    xls.CellStyle appliedStyle,
  ) {
    _mergedTitle(sheet, 'A1', 'G1', '운 임', titleStyle);
    _writeRow(
      sheet,
      3,
      const ['거리(km)', '단위', '운반비(원/ton)', '하차료(원/ton)', '합계 참고(원)', '적용', '근거'],
      headerStyle,
    );
    for (var index = 0; index < _freightRates.length; index++) {
      final rate = _freightRates[index];
      final row = index + 4;
      const selected = false;
      _writeStyledRow(
        sheet,
        row,
        [
          rate[0],
          'ton',
          rate[1],
          _unloadingRatePerTon,
          null,
          '',
          '운반비와 하차료 별도 계상',
        ],
        textStyle,
        <int, xls.CellStyle>{
          0: centerStyle,
          1: centerStyle,
          2: moneyStyle,
          3: moneyStyle,
          4: selected ? appliedStyle : moneyStyle,
          5: centerStyle,
        },
      );
      _formula(sheet, 'E$row', 'C$row+D$row', selected ? appliedStyle : moneyStyle);
    }
    final noteRow = _freightRates.length + 6;
    sheet.merge(
      xls.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: noteRow - 1),
      xls.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: noteRow - 1),
    );
    _text(
      sheet,
      'A$noteRow',
      '※ 운반비와 하차료를 순공사비에서 별도 공종으로 계상합니다. 운반거리는 광주 기준 현장좌표(직선거리×1.20) 또는 시군 대표거리로 산정 후 상위 운임구간을 적용합니다.',
      textStyle,
    );
    _setWidths(sheet, const [15, 12, 20, 19, 20, 15, 38]);
  }

  static List<EstimateItem> _unitCostItems(Project project) {
    final unique = <String, EstimateItem>{};
    for (final item in EstimateService.ordered(project)) {
      if (item is DisciplineExportCost) {
        if (item.priced && item.costKind != 'material') unique[item.id] = item;
        continue;
      }
      final eligible = _normalizedDirectCategory(item.category) != '재료비' &&
          item.priceSource != '견적' &&
          item.priceCode != '견적대상' &&
          item.appliedBases.any(
            (basis) => basis.source.contains('일위대가') && basis.details.isNotEmpty,
          );
      if (!eligible) continue;
      unique.putIfAbsent(_unitCostDedupKey(item), () => item);
    }
    return unique.values.toList(growable: false);
  }

  static String _unitCostDedupKey(EstimateItem item) {
    if (item is DisciplineExportCost) return item.id;
    for (final basis in item.appliedBases) {
      if (basis.source.contains('일위대가') && basis.details.isNotEmpty) {
        return basis.id.isNotEmpty
            ? basis.id
            : '${basis.source}|${basis.code}|${basis.name}|${basis.spec}|${basis.unit}';
      }
    }
    return '${item.priceSource}|${item.priceCode}|${item.name}|${item.spec}|${item.unit}';
  }

  static List<EstimateItem> _materialComparisonItems(Project project) =>
      EstimateService.ordered(project)
          .where(
            (item) => _normalizedDirectCategory(item.category) == '재료비',
          )
          .toList(growable: false);

  static int _freightSheetRow(String specification) {
    final match = RegExp(
      r'(\d+(?:\.\d+)?)\s*km',
      caseSensitive: false,
    ).firstMatch(specification);
    final target = double.tryParse(match?.group(1) ?? '') ?? 50;
    for (var index = 0; index < _freightRates.length; index++) {
      if (target <= _freightRates[index][0].toDouble() + 0.0001) {
        return index + 4;
      }
    }
    return _freightRates.length + 3;
  }

  static String _unitCostSiteKey(EstimateItem item) {
    final site = item.siteId.trim().isNotEmpty
        ? 'id:${item.siteId.trim()}'
        : 'location:${item.locationNo.trim()}';
    return 'site-unit-cost:$site';
  }

  static void _mergedTitle(
    xls.Sheet sheet,
    String start,
    String end,
    String title,
    xls.CellStyle style,
  ) {
    sheet.merge(xls.CellIndex.indexByString(start), xls.CellIndex.indexByString(end));
    _text(sheet, start, title, style);
  }

  static void _writeRow(
    xls.Sheet sheet,
    int row,
    List<Object?> values,
    xls.CellStyle style,
  ) {
    _writeStyledRow(sheet, row, values, style, const <int, xls.CellStyle>{});
  }

  static void _styleRectangle(
    xls.Sheet sheet,
    int firstColumn,
    int lastColumn,
    int firstRow,
    int lastRow,
    xls.CellStyle style,
  ) {
    for (var row = firstRow; row <= lastRow; row++) {
      for (var column = firstColumn; column <= lastColumn; column++) {
        sheet
            .cell(
              xls.CellIndex.indexByColumnRow(
                columnIndex: column,
                rowIndex: row,
              ),
            )
            .cellStyle = style;
      }
    }
  }

  static void _writeStyledRow(
    xls.Sheet sheet,
    int row,
    List<Object?> values,
    xls.CellStyle defaultStyle,
    Map<int, xls.CellStyle> overrides,
  ) {
    for (var column = 0; column < values.length; column++) {
      _value(
        sheet,
        column,
        row - 1,
        values[column],
        overrides[column] ?? defaultStyle,
      );
    }
  }

  static void _value(
    xls.Sheet sheet,
    int column,
    int row,
    Object? value,
    xls.CellStyle style,
  ) {
    final cell = sheet.cell(
      xls.CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row),
    );
    if (value is int) {
      cell.value = xls.IntCellValue(value);
    } else if (value is num) {
      cell.value = value.toDouble() == value.toDouble().roundToDouble()
          ? xls.IntCellValue(value.toInt())
          : xls.DoubleCellValue(value.toDouble());
    } else if (value != null) {
      cell.value = xls.TextCellValue(value.toString());
    }
    cell.cellStyle = style;
  }

  static void _text(
    xls.Sheet sheet,
    String address,
    String value,
    xls.CellStyle style,
  ) {
    sheet.cell(xls.CellIndex.indexByString(address))
      ..value = xls.TextCellValue(value)
      ..cellStyle = style;
  }

  static void _formula(
    xls.Sheet sheet,
    String address,
    String formula,
    xls.CellStyle style,
  ) {
    sheet.cell(xls.CellIndex.indexByString(address))
      ..value = xls.FormulaCellValue(formula)
      ..cellStyle = style;
  }

  static void _setWidths(xls.Sheet sheet, List<num> widths) {
    for (var index = 0; index < widths.length; index++) {
      sheet.setColumnWidth(index, widths[index].toDouble());
    }
  }
}

class ProjectListPage extends StatefulWidget {
  const ProjectListPage({super.key});

  @override
  State<ProjectListPage> createState() => _ProjectListPageState();
}

class _ProjectListPageState extends State<ProjectListPage>
    with WidgetsBindingObserver {
  final projects = <Project>[];
  bool loading = true;
  String? loadError;
  bool _checkingUpdates = false;
  bool _installingUpdate = false;
  bool _foreground = true;
  Timer? _updateTimer;
  DateTime? _lastUpdateCheck;
  FieldOneRelease? _availableUpdate;
  String _updateStatus = '최신 버전 확인 중';
  int? _notifiedVersion;
  bool _stableUpdateChannel = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _updateTimer = Timer.periodic(const Duration(hours: 1), (_) {
      if (_foreground && mounted) unawaited(_checkUpdates(silent: true));
    });
    // The update lookup never blocks loading local survey data.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_checkUpdates(silent: true));
    });
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground && mounted && !_installingUpdate &&
        (_lastUpdateCheck == null || DateTime.now().difference(_lastUpdateCheck!) >= const Duration(minutes: 5))) {
      unawaited(_checkUpdates(silent: true));
    }
    if (!loading &&
        loadError == null &&
        (state == AppLifecycleState.inactive ||
            state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached ||
            state == AppLifecycleState.hidden)) {
      unawaited(_persistSilently());
    }
  }

  Future<void> _persistSilently() async {
    try {
      await Store.save(projects);
    } catch (_) {
      // The visible save path reports errors. Lifecycle saves must not throw.
    }
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        loading = true;
        loadError = null;
      });
    }
    try {
      final value = await Store.load();
      if (!mounted) return;
      projects
        ..clear()
        ..addAll(value);
      setState(() => loading = false);
    } on FormatException {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = '저장된 자료 형식이 올바르지 않습니다.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = '자료를 불러오지 못했습니다. 다시 시도해 주세요.';
      });
    }
  }

  Future<void> persist() async {
    try {
      await Store.save(projects);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('저장하지 못했습니다. 저장 공간을 확인하세요.')),
      );
      rethrow;
    }
  }

  Future<bool> _confirmDelete(String title) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('출장 삭제'),
            content: Text('“$title”과 여기에 포함된 모든 현장자료를 삭제하시겠습니까?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('취소'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('삭제'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> addProject() async {
    final title = await _textDialog(context, '새 출장 생성', '출장명 또는 사업명');
    if (!mounted) return;
    if (title == null || title.trim().isEmpty) return;
    final p = Project(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title.trim(),
      tripDate: DateTime.now(),
    );
    setState(() => projects.insert(0, p));
    await persist();
  }

  Future<void> _checkUpdates({required bool silent}) async {
    if (_checkingUpdates || _installingUpdate || !mounted) return;
    if (!Platform.isAndroid) {
      setState(() => _updateStatus = 'Android 앱 전용 업데이트');
      return;
    }
    setState(() => _checkingUpdates = true);
    _lastUpdateCheck = DateTime.now();
    try {
      final info = await FieldOneUpdateService.appInfo();
      if (!mounted) return;
      final stable = info['packageName'] == 'com.example.field_report_mvp';
      setState(() => _stableUpdateChannel = stable);
      if (!stable) {
        setState(() => _updateStatus = '테스트 버전 · GitHub Actions에서 별도 다운로드');
        return;
      }
      final release = await FieldOneUpdateService.checkForUpdate();
      if (!mounted) return;
      setState(() {
        _availableUpdate = release;
        _updateStatus = release == null ? '현재 최신 정식 버전입니다.' : '새 정식 버전 ${release.versionName}';
      });
      if (release != null && _foreground && ModalRoute.of(context)?.isCurrent == true &&
          (!silent || _notifiedVersion != release.versionCode)) {
        _notifiedVersion = release.versionCode;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('필드원 ${release.versionName} 업데이트가 있습니다.'),
          action: SnackBarAction(label: '확인', onPressed: _openUpdatePage),
        ));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _availableUpdate = null;
        _updateStatus = '배포 서버 연결 실패 · 다시 확인 가능';
      });
    } finally {
      if (mounted) setState(() => _checkingUpdates = false);
    }
  }

  Future<void> _openUpdatePage() async {
    if (!mounted || _installingUpdate || ModalRoute.of(context)?.isCurrent != true) return;
    final release = _availableUpdate;
    if (release == null) {
      await _checkUpdates(silent: false);
      if (!mounted) return;
      if (_availableUpdate == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_updateStatus)));
        return;
      }
    }
    if (!mounted || _installingUpdate || !_stableUpdateChannel || ModalRoute.of(context)?.isCurrent != true) return;
    final next = _availableUpdate!;
    final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text('필드원 ${next.versionName} 업데이트'),
      content: SingleChildScrollView(child: Text(
        '${next.notes}\n\nAPK ${(next.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB\n'
        '설치 전에 조사자료 및 사진을 앱 내부에 백업합니다. '
        '기존 앱을 삭제하지 마세요. 설치는 Android에서 직접 승인해야 합니다.',
      )),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('나중에')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('다운로드 및 설치'))],
    ));
    if (accepted != true || !mounted) return;
    await _downloadAndInstall(next);
  }

  Future<void> _downloadAndInstall(FieldOneRelease release) async {
    if (_installingUpdate || loading || loadError != null || ModalRoute.of(context)?.isCurrent != true) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('첫 화면에서 자료를 정상적으로 불러온 후 다시 시도하세요.')));
      return;
    }
    setState(() => _installingUpdate = true);
    final progress = ValueNotifier<(String, double?)>(('APK 다운로드 준비', null));
    // Do not allow survey editing during the snapshot or installation request.
    final dialog = showDialog<void>(context: context, barrierDismissible: false,
      builder: (_) => PopScope(canPop: false, child: AlertDialog(
        title: const Text('필드원 업데이트'),
        content: ValueListenableBuilder<(String, double?)>(valueListenable: progress,
          builder: (_, value, __) => Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: value.$2), const SizedBox(height: 12), Text(value.$1),
          ])),
      )));
    String message;
    try {
      final apk = await FieldOneUpdateService.download(release, (received, total, attempt) {
        progress.value = ('다운로드 $attempt/3 · ${(received / total * 100).floor()}%', received / total);
      });
      progress.value = ('조사자료 및 사진 백업 중', null);
      await Store.save(projects);
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      if (prefs.getString('projects_v1') != jsonEncode(projects.map((p) => p.toJson()).toList())) {
        throw StateError('기계 조사 저장 결과 확인 실패');
      }
      final snapshot = jsonEncode({for (final key in prefs.getKeys()) key: prefs.get(key)});
      final backupPath = await FieldOneUpdateService.backup(snapshot);
      progress.value = ('APK 서명 및 설치 확인 중', null);
      final status = await FieldOneUpdateService.install(apk, release);
      message = status == 'permission_required'
          ? '백업 완료. 이 앱의 설치 허용을 켜고 돌아와 다운로드 및 설치를 다시 누르세요.'
          : status == 'installer_opened' ? '백업 완료. Android 설치 화면에서 업데이트를 승인하세요.'
          : '설치 화면을 확인하지 못했습니다. 다시 시도하세요.';
      debugPrint('[FieldOne backup] $backupPath');
    } catch (e) {
      message = '업데이트 중단: $e\n기존 앱과 자료는 유지됩니다. 다시 시도하세요.';
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      await dialog;
      progress.dispose();
      if (mounted) setState(() => _installingUpdate = false);
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 8)));
  }

  Future<void> _exportUpdateBackup() async {
    try {
      final path = await FieldOneUpdateService.latestBackup();
      if (!mounted) return;
      if (path == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('설치 전 자동 백업이 아직 없습니다.')));
        return;
      }
      await SharePlus.instance.share(ShareParams(files: [XFile(path)],
        text: '필드원 조사자료 백업 (개인정보 포함 가능 · 승인된 위치에만 저장)'));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('백업 파일을 열지 못했습니다.')));
    }
  }

  Widget _buildUpdateEntry() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
    child: Card(child: Column(mainAxisSize: MainAxisSize.min, children: [ListTile(
      leading: Icon(_availableUpdate == null ? Icons.system_update_alt : Icons.new_releases),
      title: const Text('앱 업데이트 · 현재 버전: 0.9.6+146', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      subtitle: Text(_checkingUpdates ? '최신 버전 확인 중…' : _updateStatus, style: const TextStyle(fontSize: 11)),
      trailing: TextButton(onPressed: _checkingUpdates || _installingUpdate ? null : _openUpdatePage,
        child: Text(_availableUpdate == null ? '확인' : '업데이트')),
      onTap: _checkingUpdates || _installingUpdate ? null : _openUpdatePage,
    ), Align(alignment: Alignment.centerRight, child: TextButton.icon(
      onPressed: _installingUpdate ? null : _exportUpdateBackup,
      icon: const Icon(Icons.save_alt, size: 16), label: const Text('백업 내보내기'),
    ))])),
  );

  // BUILD124: Flutter native survey is the main product. The web is an optional footer.
  // Existing native project storage and mechanical/electrical/building logic are untouched.
  Widget _buildWebEntry(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Card(
          color: const Color(0xFFF6F8FA),
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.language, color: Color(0xFF46617A)),
            title: const Text('웹 현장조사 (별도 연결)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            subtitle: const Text('보조 웹사이트 열기 · 앱 자료와 자동 동기화 안 됨',
                style: TextStyle(fontSize: 11)),
            trailing: const Icon(Icons.open_in_new, size: 19),
            onTap: () => FieldOneWebPage.openInExternalBrowser(context),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('필드원 · 현장조사 및 설계내역'),
        actions: [
          IconButton(
            tooltip: '새 버전 확인',
            onPressed: _checkingUpdates ? null : () => _checkUpdates(silent: false),
            icon: _checkingUpdates
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.system_update_alt),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addProject,
        icon: const Icon(Icons.add),
        label: const Text('새 출장'),
      ),
      body: Column(children: [
        _buildUpdateEntry(),
        Expanded(child: loading
          ? const Center(child: CircularProgressIndicator())
          : loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline, size: 56),
                    const SizedBox(height: 16),
                    Text(loadError!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('다시 시도'),
                    ),
                  ],
                ),
              ),
            )
          : projects.isEmpty
          ? const Center(child: Text('새 출장을 만들어 현장조사를 시작하세요.'))
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 92),
              itemCount: projects.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final p = projects[index];
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.assignment)),
                    title: Text(p.title),
                    subtitle: Text(
                      '${DateFormat('yyyy.MM.dd').format(p.tripDate)} · ${p.sites.map((site) => site.locationNo).toSet().length}건 조사',
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'delete' && await _confirmDelete(p.title)) {
                          if (!mounted) return;
                          for (final site in p.sites) {
                            await PhotoStorage.deleteManaged(site.photo1Path);
                            await PhotoStorage.deleteManaged(site.photo2Path);
                            for (final photo in site.additionalPhotos) {
                              await PhotoStorage.deleteManaged(photo.path);
                            }
                          }
                          if (!mounted) return;
                          setState(() => projects.removeAt(index));
                          await persist();
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'delete', child: Text('삭제')),
                      ],
                    ),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              ProjectPage(project: p, onChanged: persist),
                        ),
                      );
                      if (!mounted) return;
                      await persist();
                      if (!mounted) return;
                      setState(() {});
                    },
                  ),
                );
              },
            ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 140),
          child: _buildWebEntry(context),
        ),
      ]),
    );
  }
}

enum _GeneratedFileAction { open, share }

class ProjectPage extends StatefulWidget {
  const ProjectPage({
    super.key,
    required this.project,
    required this.onChanged,
    this.surveyOnly = false,
    this.autoStartNewSurvey = false,
    this.initialSiteSection = 'mechanical',
  });

  final Project project;
  final Future<void> Function() onChanged;
  final bool surveyOnly;
  final bool autoStartNewSurvey;
  final String initialSiteSection;

  @override
  State<ProjectPage> createState() => _ProjectPageState();
}

class _ProjectMapTarget {
  const _ProjectMapTarget({required this.title, required this.subtitle,
    this.site, this.discipline, this.surveyId});
  final String title;
  final String subtitle;
  final SiteRecord? site;
  final String? discipline;
  final String? surveyId;
}

class _ProjectPageState extends State<ProjectPage> {
  // Mechanical and dredging/steel work share the original SiteRecord format.
  // Never migrate existing data: the selected tab only filters what is shown.
  late String _activeSiteSection;

  @override
  void initState() {
    super.initState();
    _activeSiteSection = widget.initialSiteSection == 'other' ? 'other' : 'mechanical';
    if(widget.surveyOnly && widget.autoStartNewSurvey) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if(mounted)addSite(other:_activeSiteSection=='other');
      });
    }
  }

  // Every discipline has a map entry without manufacturing mechanical records.
  // Mechanical/other still use SiteRecord so existing HWPX export stays intact;
  // electrical and building survey maps use independent versioned storage keys.
  Future<void> _openProjectMap() async {
    final targets = <_ProjectMapTarget>[];
    for (final site in widget.project.sites) {
      targets.add(_ProjectMapTarget(
        title: '${site.effectiveFacilityCategory} · '
            '${site.facilityName.trim().isEmpty ? site.effectiveEquipmentItem : site.facilityName}',
        subtitle: '${site.locationNo.isEmpty ? '조사번호 미입력' : site.locationNo} · '
            '위치도 ${site.hasCurrentSatelliteMap ? '등록됨' : '미등록'}',
        site: site,
      ));
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      void addStored(String storageKey, String field, String discipline,
          String sectionLabel) {
        final raw = prefs.getString('$storageKey${widget.project.id}');
        if (raw == null) return;
        final decoded = jsonDecode(raw);
        if (decoded is! Map || decoded['projectId'] != widget.project.id) return;
        final items = decoded[field];
        if (items is! List) return;
        final seen = <String>{};
        for (final item in items) {
          if (item is! Map) continue;
          final id = (item['id'] ?? '').toString();
          if (id.isEmpty) continue;
          final surveyNumber = (item['surveyNo'] ?? '').toString().trim();
          final groupId = surveyNumber.isEmpty ? id : surveyNumber;
          if (!seen.add(groupId)) continue;
          final facility = (item['facility'] ?? item['name'] ?? '').toString();
          final loc = (item['position'] ?? item['location'] ?? '').toString();
          targets.add(_ProjectMapTarget(
            title: '$sectionLabel · ${facility.isEmpty ? '시설명 미입력' : facility}',
            subtitle: '조사 $groupId${loc.isEmpty ? '' : ' · $loc'}',
            discipline: discipline,
            surveyId: groupId,
          ));
        }
      }
      addStored('electrical_draft_v1_', 'items', 'electrical', '전기설비');
      addStored('electrical_panel_v1_', 'panels', 'panel', '수배전반');
      addStored('electrical_work_v1_', 'works', 'electrical_work', '전기 시공공종');
      addStored('building_survey_v1_', 'items', 'building', '건축');
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('일부 조사 위치도 목록을 읽지 못했습니다. 기존 자료는 유지됩니다: $error')));
    }
    if (!mounted) return;
    if (targets.isEmpty) {
      await showDialog<void>(context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('위치도 등록'),
          content: const Text('먼저 기계·전기·건축·준설 중 원하는 분야의 조사건을 등록해 주세요. '
              '지도는 각 조사건마다 독립적으로 저장되며 다른 분야의 조사를 만들 필요가 없습니다.'),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext),
            child: const Text('확인'))],
        ));
      return;
    }
    final selected = await showModalBottomSheet<_ProjectMapTarget>(
      context: context, showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        minimum: const EdgeInsets.only(bottom: 72),
        child: FractionallySizedBox(heightFactor: 0.72,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              const ListTile(title: Text('위치도를 등록할 조사건 선택'),
                subtitle: Text('기계 · 전기 · 건축 · 준설 · 배전반 · 전기공종 모두 선택 가능')),
              for (final item in targets)
                ListTile(
                  leading: const Icon(Icons.map_outlined),
                  title: Text(item.title),
                  subtitle: Text(item.subtitle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(sheetContext, item),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    if (selected.site != null) {
      await Navigator.push<bool>(context, MaterialPageRoute<bool>(
        builder: (_) => SiteEditPage(site: selected.site!, focusMap: true)));
      if (!mounted) return;
      widget.project.estimateEngineVersion = 0;
      setState(() {});
      await widget.onChanged();
    } else {
      await Navigator.push<void>(context, MaterialPageRoute<void>(
        builder: (_) => SurveyLocationMapPage(
          projectId: widget.project.id,
          discipline: selected.discipline!,
          surveyId: selected.surveyId!,
          title: selected.title,
        )));
      if (mounted) setState(() {});
    }
  }

  Future<void> _openSurveySection(String section) async {
    await Navigator.push<void>(context,MaterialPageRoute<void>(builder:(_)=>
      ProjectPage(project:widget.project,onChanged:widget.onChanged,
        surveyOnly:true,autoStartNewSurvey:true,initialSiteSection:section)));
    if(mounted)setState(() {});
  }

  bool _belongsToSelectedSection(SiteRecord site) {
    final category = site.effectiveFacilityCategory;
    final isOther = category == '기계준설' || category == '기타 시설';
    return _activeSiteSection == 'other' ? isOther : !isOther;
  }

  List<MapEntry<String, List<SiteRecord>>> get _surveyGroups {
    final groups = <String, List<SiteRecord>>{};
    for (final site in widget.project.sites.where(_belongsToSelectedSection)) {
      final key = site.locationNo.trim().isEmpty ? site.id : site.locationNo.trim();
      groups.putIfAbsent(key, () => <SiteRecord>[]).add(site);
    }
    return groups.entries.toList(growable: false);
  }


  Future<void> _discardUnsavedSite(SiteRecord site) async {
    widget.project.sites.remove(site);
    await PhotoStorage.deleteManaged(site.photo1Path);
    await PhotoStorage.deleteManaged(site.photo2Path);
    for (final photo in site.additionalPhotos) {
      await PhotoStorage.deleteManaged(photo.path);
    }
  }

  Future<void> addSite({bool other = false, bool focusMap = false}) async {
    final site = SiteRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      locationNo: '',
      // Starting categories help users enter the right discipline quickly.
      // The original facility picker remains available for older records.
      facilityCategory: other ? '기계준설' : '양수장',
      equipmentGroup: other ? '준설 방식' : '주펌프',
      equipmentItem: other ? '기계준설' : '양흡입펌프',
      gateMaterialCombination: 'STS,STS',
    );
    site.syncTemplateTypeFromSelection();
    widget.project.sites.add(site);
    await widget.onChanged();
    if (!mounted) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (_) => SiteEditPage(site: site, focusMap: focusMap)),
    );
    if (!mounted) return;
    if (saved != true) {
      await _discardUnsavedSite(site);
    }
    widget.project.estimateEngineVersion = 0;
    setState(() {});
    await widget.onChanged();
  }

  Future<void> _addEquipmentToSurvey(SiteRecord source) async {
    final clone = SiteRecord.fromJson({
      ...source.toJson(),
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
    });
    clone
      ..widthM = 1
      ..heightM = 1
      ..channelLengthM = 0
      ..quantity = 1
      ..hoistCapacityTon = 0.5
      ..hoistType = '렉크형'
      ..customEquipmentItem = ''
      ..diameterSpec = ''
      ..pipeLengthM = 0
      ..pumpPowerKw = 0
      ..pumpPoleCount = 0
      ..pumpFlowM3h = 0
      ..actionPlan = '교체'
      ..includeDemolition = false
      ..photo1Path = ''
      ..photo2Path = ''
      ..photo1Caption = '위치도'
      ..photo2Caption = ''
      ..mapRendererVersion = 0
      ..operationStatus = '작동불가'
      ..waterTightness = '지수불가'
      ..valveSealStatus = '미점검'
      ..valveReplacementScope = '전체 교체'
      ..vacuumPumpStatus = '미점검'
      ..urgency = false
      ..guardian = ''
      ..complainant = ''
      ..repairOpinion = ''
      ..inspectionDetails = ''
      ..stationCustomRepairComponent = ''
      ..notes = '';
    clone.gateRepairComponents.clear();
    clone.pumpRepairProcesses.clear();
    clone.stationRepairComponents.clear();
    clone.additionalPhotos.clear();
    widget.project.sites.add(clone);
    await widget.onChanged();
    if (!mounted) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (_) => SiteEditPage(site: clone)),
    );
    if (!mounted) return;
    if (saved != true) {
      await _discardUnsavedSite(clone);
    }
    widget.project.estimateEngineVersion = 0;
    setState(() {});
    await widget.onChanged();
  }

  Future<void> _deleteSurveyGroup(List<SiteRecord> group) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('조사 전체 삭제'),
            content: Text('이 조사에 등록된 설비 ${group.length}건을 모두 삭제하시겠습니까?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('취소'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('전체 삭제'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    for (final site in group) {
      await PhotoStorage.deleteManaged(site.photo1Path);
      await PhotoStorage.deleteManaged(site.photo2Path);
      for (final photo in site.additionalPhotos) {
        await PhotoStorage.deleteManaged(photo.path);
      }
    }
    widget.project.sites.removeWhere(group.contains);
    widget.project.estimateEngineVersion = 0;
    setState(() {});
    await widget.onChanged();
  }

  Future<String?> _askEstimateTitle() async {
    final controller = TextEditingController(
      text: widget.project.estimateCoverTitle.trim().isNotEmpty
          ? widget.project.estimateCoverTitle
          : widget.project.title,
    );
    final title = await showDialog<String>(
      context: context,
      builder: (context) => _OwnedControllersScope(
        controllers: [controller],
        child: AlertDialog(
        title: const Text('공사 제목 입력'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '자동내역서 및 Excel 표지 공사 제목',
            hintText: '예: ○○저수지 수리시설 개보수공사',
          ),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('확인'),
          ),
        ],
      ),
      ),
    );
    return title;
  }

  Future<void> _openAutoEstimate() async {
    final hasCurrent = widget.project.estimateInitialized &&
        widget.project.estimateItems.isNotEmpty;
    final history = List<EstimateSnapshot>.from(widget.project.estimateHistory)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    String? choice;
    if (hasCurrent || history.isNotEmpty) {
      choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('자동내역서 선택'),
          content: SizedBox(
            width: 520,
            child: ListView(
              shrinkWrap: true,
              children: [
                if (hasCurrent)
                  ListTile(
                    leading: const Icon(Icons.edit_document),
                    title: Text(
                      widget.project.estimateCoverTitle.trim().isEmpty
                          ? widget.project.title
                          : widget.project.estimateCoverTitle,
                    ),
                    subtitle: Text(
                      '현재 내역 · ${widget.project.estimateItems.length}개 · '
                      '${DateFormat('yyyy.MM.dd HH:mm:ss').format(widget.project.estimateCreatedAt ?? DateTime.now())}',
                    ),
                    onTap: () => Navigator.pop(context, 'current'),
                  ),
                for (final snapshot in history)
                  ListTile(
                    leading: const Icon(Icons.history),
                    title: Text(snapshot.title.trim().isEmpty
                        ? '이전 자동내역서'
                        : snapshot.title),
                    subtitle: Text(
                      '${snapshot.items.length}개 · '
                      '${DateFormat('yyyy.MM.dd HH:mm:ss').format(snapshot.createdAt)}',
                    ),
                    onTap: () => Navigator.pop(context, snapshot.id),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소'),
            ),
            FilledButton.tonalIcon(
              onPressed: () => Navigator.pop(context, 'new'),
              icon: const Icon(Icons.add),
              label: const Text('새로 만들기'),
            ),
          ],
        ),
      );
      if (choice == null || !mounted) return;
    } else {
      choice = 'new';
    }

    if (choice == 'new') {
      final title = await _askEstimateTitle();
      if (title == null || !mounted) return;
      EstimateService.archiveCurrent(widget.project);
      widget.project
        ..estimateCoverTitle = title.isEmpty ? widget.project.title : title
        ..estimateInitialized = false
        ..estimateEngineVersion = 0
        ..estimateCreatedAt = null;
      widget.project.estimateItems.clear();
      await widget.onChanged();
      if (!mounted) return;
    } else if (choice != 'current') {
      EstimateSnapshot? selected;
      for (final snapshot in widget.project.estimateHistory) {
        if (snapshot.id == choice) {
          selected = snapshot;
          break;
        }
      }
      if (selected == null) return;
      EstimateService.archiveCurrent(widget.project);
      widget.project
        ..estimateCoverTitle = selected.title
        ..estimateInitialized = true
        ..estimateEngineVersion = EstimateService.currentEngineVersion
        ..estimateCreatedAt = selected.createdAt;
      widget.project.estimateItems
        ..clear()
        ..addAll(
          selected.items.map((item) => EstimateItem.fromJson(item.toJson())),
        );
      await widget.onChanged();
      if (!mounted) return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EstimateEditorPage(
          project: widget.project,
          onChanged: widget.onChanged,
          onExport: exportExcel,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
  }

  Future<bool> _confirmSiteDelete(SiteRecord site) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('설비 삭제'),
            content: Text('${site.effectiveEquipmentItem} 설비자료를 삭제하시겠습니까?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('취소'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('삭제'),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _showMapRecoveryGuide() {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('카카오 위성 위치도 연결'),
      content: const SingleChildScrollView(child: Text(
        '1. Kakao Developers에서 카카오맵 API 사용 ON 및 무료 쿼터 대상 앱 확인\n'
        '2. [앱] → [플랫폼 키] → [JavaScript 키] 선택\n'
        '3. JavaScript SDK 도메인에 https://fieldon-survey.vercel.app 등록\n'
        '4. 필드원 조사건 → 주소로 위치도 만들기 → JavaScript 키 최초 1회 입력\n'
        '5. 지도 조정 → 위성도 저장·적용 → 조사 저장\n'
        '6. 캡처 실패 시 휴대전화 기본 스크린샷으로 저장 후 갤러리에서 위치도 등록\n\n'
        'Google Cloud Run·유료 서버는 사용하지 않습니다.\n'
        '주의: REST API 키나 Admin 키는 입력하지 마세요. 지도 출처·저작권 표시를 유지하세요.'
      )),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx),
        child: const Text('확인'))],
    ));
  }

  Future<void> exportHwpx() async {
    if (widget.project.sites.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('먼저 조사 위치를 한 곳 이상 등록하세요.')),
      );
      return;
    }
    try {
      final generated = await HwpxExporter.createAndSave(widget.project);
      if (!mounted) return;

      final action = await showDialog<_GeneratedFileAction>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('출장복명서 생성 완료'),
          content: Text(
            '${generated.fileName}\n\n'
            '설치된 앱을 직접 선택해 열거나 이메일·메신저로 보낼 수 있습니다.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('닫기'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(
                dialogContext,
                _GeneratedFileAction.share,
              ),
              icon: const Icon(Icons.email_outlined),
              label: const Text('이메일·공유'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(
                dialogContext,
                _GeneratedFileAction.open,
              ),
              icon: const Icon(Icons.open_in_new),
              label: const Text('다른 앱으로 열기'),
            ),
          ],
        ),
      );

      if (!mounted || action == null) return;
      switch (action) {
        case _GeneratedFileAction.open:
          await _openGeneratedHwpx(generated);
        case _GeneratedFileAction.share:
          await _shareGeneratedHwpx(generated);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('HWPX 파일 생성 실패: $error')),
      );
    }
  }

  Future<void> _openGeneratedHwpx(GeneratedHwpxFile generated) async {
    try {
      final chooserError = await AndroidFileOpener.openWithChooser(
        path: generated.path,
        mimeType: HwpxExporter.mimeType,
        title: 'HWPX 파일을 열 앱 선택',
      );
      if (chooserError == null) return;

      final fallback = await OpenFilex.open(
        generated.path,
        type: HwpxExporter.mimeType,
      );
      if (!mounted || fallback.type == ResultType.done) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(chooserError)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('파일 열기 실패: $error')),
      );
    }
  }

  /// 이미 생성한 문서를 다시 이메일로 보낸다. 재생성/다운로드 여부와 무관하다.
  Future<void> _emailSavedDocuments() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final paths = <String>[];
      final hwpx = File(path_util.join(docs.path, 'generated_hwpx',
          HwpxExporter.fileName(widget.project)));
      final xlsx = File(path_util.join(docs.path, 'generated_xlsx',
          ExcelExporter.fileName(widget.project)));
      if (await hwpx.exists() && await hwpx.length() > 0) paths.add(hwpx.path);
      if (await xlsx.exists() && await xlsx.length() > 0) paths.add(xlsx.path);
      if (paths.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('저장된 첨부파일이 없습니다. 복명서·Excel을 먼저 생성하세요.')));
        return;
      }
      await _shareFilesAsEmail(paths,
        '${widget.project.title} 현장조사 자료',
        '출장복명서 및 공사내역서 파일을 첨부합니다.');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('이메일 앱 연결 실패: $e')));
    }
  }

  Future<void> _shareFilesAsEmail(List<String> paths, String subject, String body) async {
    if (Platform.isAndroid) {
      final error = await AndroidFileOpener.shareAttachments(
        paths: paths, subject: subject, text: body,
        title: '이메일 앱을 선택하세요',
      );
      if (error == null) return;
      // 기기별 제조사 공유 메뉴 문제에 대비해 share_plus도 시도한다.
      debugPrint('[FIELDONE_SHARE_FALLBACK] $error');
    }
    await SharePlus.instance.share(ShareParams(
      files: [for (final path in paths) XFile(path)],
      subject: subject, text: body,
      title: '이메일 앱을 선택하세요',
    ));
  }

  Future<void> _shareGeneratedHwpx(GeneratedHwpxFile generated) async {
    try {
      await _shareFilesAsEmail([generated.path],
        '${widget.project.title} 출장복명서', '출장복명서 HWPX 파일을 첨부합니다.');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('이메일 연결 실패: $e')));
    }
  }

  Future<void> exportExcel() async {
    try {
      if (!widget.project.estimateInitialized ||
          widget.project.estimateItems.isEmpty) {
        final catalog = await PriceCatalogRepository.instance.load();
        EstimateService.resetFromSitesWithCatalog(widget.project, catalog);
        await widget.onChanged();
      }
      final items = EstimateService.effective(widget.project);
      if (items.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('규격을 입력한 조사 위치를 한 개 이상 등록하세요.')),
        );
        return;
      }
      final generated = await ExcelExporter.createAndSave(widget.project);
      if (!mounted) return;
      final action = await showDialog<_GeneratedFileAction>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('내역서 생성 완료'),
          content: Text(
            '${generated.fileName}\n\n'
            '설치된 앱을 직접 선택해 열거나 이메일·메신저로 보낼 수 있습니다.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('닫기'),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(
                dialogContext,
                _GeneratedFileAction.share,
              ),
              icon: const Icon(Icons.share_outlined),
              label: const Text('이메일·공유'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(
                dialogContext,
                _GeneratedFileAction.open,
              ),
              icon: const Icon(Icons.apps_outlined),
              label: const Text('다른 앱으로 열기'),
            ),
          ],
        ),
      );
      if (!mounted || action == null) return;
      switch (action) {
        case _GeneratedFileAction.open:
          await _openGeneratedExcel(generated);
        case _GeneratedFileAction.share:
          await _shareGeneratedExcel(generated);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('엑셀 내역서 생성 실패: $error')),
      );
    }
  }

  Future<void> _openGeneratedExcel(GeneratedExcelFile generated) async {
    try {
      final chooserError = await AndroidFileOpener.openWithChooser(
        path: generated.path,
        mimeType: ExcelExporter.mimeType,
        title: '내역서를 열 앱 선택',
      );
      if (chooserError == null) return;
      final fallback = await OpenFilex.open(
        generated.path,
        type: ExcelExporter.mimeType,
      );
      if (!mounted || fallback.type == ResultType.done) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(chooserError)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('내역서 열기 실패: $error')),
      );
    }
  }

  Future<void> _shareGeneratedExcel(GeneratedExcelFile generated) async {
    try {
      await _shareFilesAsEmail([generated.path],
        '${widget.project.title} 공사내역서', '공사내역서 Excel 파일을 첨부합니다.');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('이메일 연결 실패: $e')));
    }
  }

  List<Widget> _surveySectionWidgets() {
    final p = widget.project;
    return [
          Row(children: [
            Expanded(child: Text(
              _activeSiteSection == 'other' ? '준설·구조물 현장조사 (${_surveyGroups.length}건)'
                : '기계설비 현장조사 (${_surveyGroups.length}건)',
              style: Theme.of(context).textTheme.titleMedium,
            )),
            OutlinedButton.icon(
              onPressed: () => addSite(other: _activeSiteSection == 'other'),
              icon: const Icon(Icons.add),
              label: const Text('조사 추가'),
            ),
          ]),
          const SizedBox(height: 6),
          if (_surveyGroups.isEmpty)
            const Card(child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: Text('이 분야에 등록된 조사가 없습니다. 위의 조사 추가를 눌러주세요.')),
            )),
          ..._surveyGroups.asMap().entries.map((groupEntry) {
            final surveyIndex = groupEntry.key;
            final group = groupEntry.value.value;
            final first = group.first;
            return Card(
              child: ExpansionTile(
                initiallyExpanded: true,
                leading: CircleAvatar(child: Text('${surveyIndex + 1}')),
                title: Text('조사 ${surveyIndex + 1}번'),
                subtitle: Text(
                  '${first.locationNo}${first.address.trim().isEmpty ? '' : ' · ${first.address}'}\n'
                  '등록 설비 ${group.length}건',
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'delete') _deleteSurveyGroup(group);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'delete', child: Text('조사 전체 삭제')),
                  ],
                ),
                children: [
                  for (var equipmentIndex = 0;
                      equipmentIndex < group.length;
                      equipmentIndex++) ...[
                    ListTile(
                      contentPadding: const EdgeInsets.only(left: 28, right: 12),
                      leading: const Icon(Icons.build_outlined),
                      title: Text(
                        group[equipmentIndex].facilityName.trim().isEmpty
                            ? group[equipmentIndex].effectiveEquipmentItem
                            : '${group[equipmentIndex].facilityName} · '
                                '${group[equipmentIndex].effectiveEquipmentItem}',
                      ),
                      subtitle: Text(
                        '${group[equipmentIndex].componentPath}\n'
                        '${group[equipmentIndex].reportSpecification} · '
                        '${group[equipmentIndex].actionPlan} · '
                        '사진 ${group[equipmentIndex].registeredPhotoCount}장',
                      ),
                      trailing: IconButton(
                        tooltip: '이 설비 삭제',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final site = group[equipmentIndex];
                          if (!await _confirmSiteDelete(site) || !mounted) return;
                          await PhotoStorage.deleteManaged(site.photo1Path);
                          await PhotoStorage.deleteManaged(site.photo2Path);
                          for (final photo in site.additionalPhotos) {
                            await PhotoStorage.deleteManaged(photo.path);
                          }
                          p.sites.remove(site);
                          p.estimateEngineVersion = 0;
                          setState(() {});
                          await widget.onChanged();
                        },
                      ),
                      onTap: () async {
                        final site = group[equipmentIndex];
                        await Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => SiteEditPage(site: site)),
                        );
                        if (!mounted) return;
                        p.estimateEngineVersion = 0;
                        setState(() {});
                        await widget.onChanged();
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 0, 12, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final site = group[equipmentIndex];
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => SiteEditPage(site: site),
                                    ),
                                  );
                                  if (!mounted) return;
                                  p.estimateEngineVersion = 0;
                                  setState(() {});
                                  await widget.onChanged();
                                },
                                icon: const Icon(Icons.edit_outlined, size: 17),
                                label: const Text('수정하기'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final site = group[equipmentIndex];
                                  await _addCostCategoryItemIntoProject(
                                    context: context,
                                    project: p,
                                    locationNo: site.locationNo,
                                    siteId: site.id,
                                    initialQuery: site.effectiveEquipmentItem,
                                    mode: CatalogSearchMode.material,
                                    costCategory: '재료비',
                                    onSaved: () async {
                                      if (mounted) setState(() {});
                                      await widget.onChanged();
                                    },
                                  );
                                },
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('재료비'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final site = group[equipmentIndex];
                                  await _addCostCategoryItemIntoProject(
                                    context: context,
                                    project: p,
                                    locationNo: site.locationNo,
                                    siteId: site.id,
                                    initialQuery: site.effectiveEquipmentItem,
                                    mode: CatalogSearchMode.labor,
                                    costCategory: '노무비',
                                    onSaved: () async {
                                      if (mounted) setState(() {});
                                      await widget.onChanged();
                                    },
                                  );
                                },
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('노무비(품셈)'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final site = group[equipmentIndex];
                                  await _addCostCategoryItemIntoProject(
                                    context: context,
                                    project: p,
                                    locationNo: site.locationNo,
                                    siteId: site.id,
                                    initialQuery: '',
                                    mode: CatalogSearchMode.expense,
                                    costCategory: '경비',
                                    onSaved: () async {
                                      if (mounted) setState(() {});
                                      await widget.onChanged();
                                    },
                                  );
                                },
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('경비(중장비)'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final site = group[equipmentIndex];
                                  await _addDirectCostItemIntoProject(
                                    context: context,
                                    project: p,
                                    locationNo: site.locationNo,
                                    siteId: site.id,
                                    costCategory: '기타',
                                    onSaved: () async {
                                      if (mounted) setState(() {});
                                      await widget.onChanged();
                                    },
                                  );
                                },
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('기타'),
                              ),
                            ],
                          ),
                          ...(() {
                            final site = group[equipmentIndex];
                            final added = p.estimateItems.where(
                              (e) =>
                                  e.siteId == site.id ||
                                  (e.siteId.isEmpty &&
                                      e.locationNo == site.locationNo),
                            ).toList();
                            if (added.isEmpty) return <Widget>[];
                            final won = NumberFormat('#,##0', 'ko_KR');
                            return <Widget>[
                              const SizedBox(height: 8),
                              Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF6F9FC),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.black12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
                                      child: Text(
                                        '입력된 내역 항목 (${added.length}건)',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.black87,
                                        ),
                                      ),
                                    ),
                                    for (final item in added)
                                      ListTile(
                                        dense: true,
                                        visualDensity: VisualDensity.compact,
                                        title: Text(
                                          '[${item.category.isEmpty ? '기타' : item.category}] '
                                          '${item.name}'
                                          '${item.spec.isEmpty ? '' : ' (${item.spec})'}',
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                        subtitle: Text(
                                          '${item.quantity} ${item.unit} × '
                                          '${won.format(item.effectiveUnitPrice)}원 = '
                                          '${won.format(item.amount)}원',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            IconButton(
                                              tooltip: '항목 수정',
                                              icon: const Icon(Icons.edit_outlined, size: 18),
                                              onPressed: () async {
                                                await _editEstimateItemDialog(
                                                  context: context,
                                                  project: p,
                                                  item: item,
                                                  onSaved: () async {
                                                    if (mounted) setState(() {});
                                                    await widget.onChanged();
                                                  },
                                                );
                                              },
                                            ),
                                            IconButton(
                                              tooltip: '항목 삭제',
                                              icon: const Icon(Icons.delete_outline, size: 18),
                                              onPressed: () async {
                                                p.estimateItems.remove(item);
                                                setState(() {});
                                                await widget.onChanged();
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ];
                          })(),
                        ],
                      ),
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () {
                            final rows = <DisciplineReportRow>[
                              for (final s in group)
                                DisciplineReportRow(
                                  indexLabel: s.locationNo,
                                  facility: s.facilityName.trim().isEmpty
                                      ? s.effectiveEquipmentItem
                                      : s.facilityName,
                                  location: s.address,
                                  spec: s.reportSpecification,
                                  condition: s.reportInspectionResult,
                                  actionPlan: s.actionPlan,
                                  memo: s.repairOpinion,
                                ),
                            ];
                            Navigator.push<void>(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => DisciplineReportPage(
                                  disciplineTitle: _activeSiteSection == 'other'
                                      ? '준설·구조물'
                                      : '기계설비',
                                  projectId: p.id,
                                  projectTitle: p.title,
                                  meta: ExcelProjectMeta(
                                    projectId: p.id,
                                    projectTitle: p.title,
                                    coverTitle: p.estimateCoverTitle,
                                    area: p.area,
                                    purpose: p.purpose,
                                    reporter: p.reporter,
                                    branchName: p.branchName,
                                    tripDate: p.tripDate,
                      approvalRole1: p.approvalRole1, approvalRole2: p.approvalRole2,
                      approvalRole3: p.approvalRole3, approvalRole2Delegated: p.approvalRole2Delegated,
                      cooperatorEnabled: p.cooperatorEnabled, cooperatorName: p.cooperatorName,
                                  ),
                                  rows: rows,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.description_outlined),
                          label: const Text('이 조사 복명서 만들기'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _addEquipmentToSurvey(first),
                          icon: const Icon(Icons.add),
                          label: const Text('이 조사에 설비 추가'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 16),
          Card(
            color: const Color(0xFFF6F9FC),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '복명서 및 내역서 만들기',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '입력된 내역 ${p.estimateItems.length}건 · 직접공사비 합계 '
                    '${NumberFormat('#,##0', 'ko_KR').format(p.estimateItems.fold<double>(0, (sum, e) => sum + e.amount))}원',
                    style: const TextStyle(fontSize: 12, color: Colors.black87),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () {
                          final rows = <DisciplineReportRow>[
                            for (final s in p.sites)
                              DisciplineReportRow(
                                indexLabel: s.locationNo,
                                facility: s.facilityName.trim().isEmpty
                                    ? s.effectiveEquipmentItem
                                    : s.facilityName,
                                location: s.address,
                                spec: s.reportSpecification,
                                condition: s.reportInspectionResult,
                                actionPlan: s.actionPlan,
                                memo: s.repairOpinion,
                              ),
                          ];
                          Navigator.push<void>(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => DisciplineReportPage(
                                disciplineTitle: _activeSiteSection == 'other'
                                    ? '준설·구조물'
                                    : '기계설비',
                                projectId: p.id,
                                projectTitle: p.title,
                                meta: ExcelProjectMeta(
                                  projectId: p.id,
                                  projectTitle: p.title,
                                  coverTitle: p.estimateCoverTitle,
                                  area: p.area,
                                  purpose: p.purpose,
                                  reporter: p.reporter,
                                  branchName: p.branchName,
                                  tripDate: p.tripDate,
                      approvalRole1: p.approvalRole1, approvalRole2: p.approvalRole2,
                      approvalRole3: p.approvalRole3, approvalRole2Delegated: p.approvalRole2Delegated,
                      cooperatorEnabled: p.cooperatorEnabled, cooperatorName: p.cooperatorName,
                                ),
                                rows: rows,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.description_outlined),
                        label: const Text('복명서 만들기'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: exportHwpx,
                        icon: const Icon(Icons.download),
                        label: Text('HWPX 저장 (${p.reportTemplateId})'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _openAutoEstimate,
                        icon: const Icon(Icons.receipt_long),
                        label: const Text('내역서 만들기 · 편집'),
                      ),
                      FilledButton.icon(
                        onPressed: exportExcel,
                        icon: const Icon(Icons.table_view),
                        label: const Text('Excel 출력'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    return Scaffold(
      appBar: AppBar(title: Text(widget.surveyOnly
        ? (_activeSiteSection == 'other' ? '준설·구조물 현장조사' : '기계설비 현장조사')
        : p.title)),
      body: SafeArea(top:false, minimum: const EdgeInsets.only(bottom: 72), child:ListView(
        padding: const EdgeInsets.fromLTRB(12,12,12,32),
        children: [
          if (!widget.surveyOnly) ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: const Text('출장 기본정보'),
              subtitle: Text(
                '${DateFormat('yyyy.MM.dd').format(p.tripDate)} · ${p.area.isEmpty ? '출장지 미입력' : p.area}',
              ),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProjectInfoPage(project: p),
                  ),
                );
                if (!mounted) return;
                setState(() {});
                await widget.onChanged();
              },
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.map_outlined),
              title: const Text('지도 서비스 · 위치도'),
              subtitle: const Text('기계 · 전기 · 건축 · 준설 조사별 위성 위치도 등록'),
              trailing: IconButton(
                icon: const Icon(Icons.help_outline),
                tooltip: '위치도 연결 방법',
                onPressed: _showMapRecoveryGuide,
              ),
              onTap: _openProjectMap,
            ),
          ),
          const SizedBox(height: 8),
          // Four peer-level survey entries, instead of mixing new electrical /
          // building buttons above the original mechanical + button.
          Text('분야별 현장조사', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text('분야를 누르면 조사 입력 화면이 바로 열립니다. 규격·상태·보수수량을 기록하세요.'),
          const SizedBox(height: 10),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.precision_manufacturing_outlined),
                title: const Text('기계설비 조사'),
                subtitle: const Text('펌프 · 밸브 · 수문 · 제진기 · 권양기'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openSurveySection('mechanical'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.electrical_services_outlined),
                title: const Text('전기설비 조사'),
                subtitle: const Text('수배전반 · MCC · 전동기 · 케이블 · 계측'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(builder: (_) => ElectricalDraftPage(
                    projectId: p.id, projectTitle: p.title,
                    projectMeta: ExcelProjectMeta(
                      projectId: p.id,
                      projectTitle: p.title,
                      coverTitle: p.estimateCoverTitle,
                      area: p.area,
                      purpose: p.purpose,
                      reporter: p.reporter,
                      branchName: p.branchName,
                      tripDate: p.tripDate,
                      approvalRole1: p.approvalRole1, approvalRole2: p.approvalRole2,
                      approvalRole3: p.approvalRole3, approvalRole2Delegated: p.approvalRole2Delegated,
                      cooperatorEnabled: p.cooperatorEnabled, cooperatorName: p.cooperatorName,
                    ),
                  )),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.apartment_outlined),
                title: const Text('건축분야 조사'),
                subtitle: const Text('균열 · 방수 · 도장 · 창호 · 손상 및 보수물량'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(builder: (_) => BuildingSurveyPage(
                    projectId: p.id, projectTitle: p.title,
                    projectMeta: ExcelProjectMeta(
                      projectId: p.id,
                      projectTitle: p.title,
                      coverTitle: p.estimateCoverTitle,
                      area: p.area,
                      purpose: p.purpose,
                      reporter: p.reporter,
                      branchName: p.branchName,
                      tripDate: p.tripDate,
                      approvalRole1: p.approvalRole1, approvalRole2: p.approvalRole2,
                      approvalRole3: p.approvalRole3, approvalRole2Delegated: p.approvalRole2Delegated,
                      cooperatorEnabled: p.cooperatorEnabled, cooperatorName: p.cooperatorName,
                    ),
                  )),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.construction_outlined),
                title: const Text('기타 · 준설 및 구조물 조사'),
                subtitle: const Text('준설 · 철구조물 · 기타 시설'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openSurveySection('other'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.menu_book_outlined),
                title: const Text('양배수장 · 수문 참고자료'),
                subtitle: const Text('펌프·전동기·밸브·권양기 표준 규격 및 2026 품셈 검색'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const ReferenceDocsPage(),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          ],
          if (widget.surveyOnly) ..._surveySectionWidgets(),
          if (!widget.surveyOnly) ...[
          const SizedBox(height: 16),
          Card(
            color: const Color(0xFFF6F9FC),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('출장복명서 및 내역서 작업', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  const Text(
                    '① 조사 입력 → ② 개별 복명서 미리보기·저장·이메일 → ③ 내역서 편집·미리보기·Excel',
                    style: TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        final rows = <DisciplineReportRow>[
                          for (final s in p.sites)
                            DisciplineReportRow(
                              indexLabel: s.locationNo,
                              facility: s.facilityName.trim().isEmpty
                                  ? s.effectiveEquipmentItem
                                  : s.facilityName,
                              location: s.address,
                              spec: s.reportSpecification,
                              condition: s.reportInspectionResult,
                              actionPlan: s.actionPlan,
                              memo: s.repairOpinion,
                            ),
                        ];
                        Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => DisciplineReportPage(
                              disciplineTitle: '기계·기타 통합',
                              projectId: p.id,
                              projectTitle: p.title,
                              meta: ExcelProjectMeta(
                                projectId: p.id,
                                projectTitle: p.title,
                                coverTitle: p.estimateCoverTitle,
                                area: p.area,
                                purpose: p.purpose,
                                reporter: p.reporter,
                                branchName: p.branchName,
                                tripDate: p.tripDate,
                      approvalRole1: p.approvalRole1, approvalRole2: p.approvalRole2,
                      approvalRole3: p.approvalRole3, approvalRole2Delegated: p.approvalRole2Delegated,
                      cooperatorEnabled: p.cooperatorEnabled, cooperatorName: p.cooperatorName,
                              ),
                              rows: rows,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.description_outlined),
                      label: const Text('복명서 미리보기'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: exportHwpx,
                      icon: const Icon(Icons.download),
                      label: Text('HWPX 저장 (${p.reportTemplateId})'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openAutoEstimate,
                      icon: const Icon(Icons.receipt_long),
                      label: const Text('기계 내역서·Excel'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => ElectricalDraftPage(
                            projectId: p.id,
                            projectTitle: p.title,
                            projectMeta: ExcelProjectMeta(
                              projectId: p.id,
                              projectTitle: p.title,
                              coverTitle: p.estimateCoverTitle,
                              area: p.area,
                              purpose: p.purpose,
                              reporter: p.reporter,
                              branchName: p.branchName,
                              tripDate: p.tripDate,
                      approvalRole1: p.approvalRole1, approvalRole2: p.approvalRole2,
                      approvalRole3: p.approvalRole3, approvalRole2Delegated: p.approvalRole2Delegated,
                      cooperatorEnabled: p.cooperatorEnabled, cooperatorName: p.cooperatorName,
                            ),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.electrical_services_outlined),
                      label: const Text('전기 내역서·Excel'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => BuildingSurveyPage(
                            projectId: p.id,
                            projectTitle: p.title,
                            projectMeta: ExcelProjectMeta(
                              projectId: p.id,
                              projectTitle: p.title,
                              coverTitle: p.estimateCoverTitle,
                              area: p.area,
                              purpose: p.purpose,
                              reporter: p.reporter,
                              branchName: p.branchName,
                              tripDate: p.tripDate,
                      approvalRole1: p.approvalRole1, approvalRole2: p.approvalRole2,
                      approvalRole3: p.approvalRole3, approvalRole2Delegated: p.approvalRole2Delegated,
                      cooperatorEnabled: p.cooperatorEnabled, cooperatorName: p.cooperatorName,
                            ),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.apartment_outlined),
                      label: const Text('건축 내역서·Excel'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        final lines = <EstimatePreviewLine>[
                          for (final it in EstimateService.ordered(p))
                            EstimatePreviewLine(
                              name: it.name,
                              spec: it.spec,
                              unit: it.unit,
                              quantity: it.quantity,
                              unitPrice: it.effectiveUnitPrice,
                              categoryLabel: it.category.contains('노무')
                                  ? '노무비'
                                  : (it.category.contains('경비') ||
                                          it.category.contains('부대')
                                      ? '경비'
                                      : '재료비'),
                              amount: it.amount,
                              status: '산출 가능',
                            ),
                        ];
                        Navigator.push<void>(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => EstimatePreviewPage(
                              disciplineTitle: '기계공사',
                              meta: ExcelProjectMeta(
                                projectId: p.id,
                                projectTitle: p.title,
                                coverTitle: p.estimateCoverTitle,
                                area: p.area,
                                purpose: p.purpose,
                                reporter: p.reporter,
                                branchName: p.branchName,
                                tripDate: p.tripDate,
                      approvalRole1: p.approvalRole1, approvalRole2: p.approvalRole2,
                      approvalRole3: p.approvalRole3, approvalRole2Delegated: p.approvalRole2Delegated,
                      cooperatorEnabled: p.cooperatorEnabled, cooperatorName: p.cooperatorName,
                              ),
                              lines: lines,
                              onExportExcel: exportExcel,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.preview_outlined),
                      label: const Text('기계 내역서 미리보기'),
                    ),
                    FilledButton.icon(
                      onPressed: exportExcel,
                      icon: const Icon(Icons.table_view),
                      label: const Text('기계 Excel 출력'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _emailSavedDocuments,
                      icon: const Icon(Icons.email_outlined),
                      label: const Text('이메일 보내기'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push<void>(context,
                        MaterialPageRoute<void>(builder: (_) => ProjectReviewPage(
                          projectId: p.id, projectTitle: p.title,
                        ))),
                      icon: const Icon(Icons.fact_check_outlined),
                      label: const Text('통합 검토센터'),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          ],
          const SizedBox(height: 32),
        ],
      )),
    );
  }
}

class PriceCatalogPickerPage extends StatefulWidget {
  const PriceCatalogPickerPage({
    super.key,
    this.initialQuery = '',
    this.initialMode = CatalogSearchMode.all,
    this.allowDirectEntry = false,
  });

  static const String directEntryId = '__DIRECT_ENTRY__';
  static const PriceCatalogEntry directEntrySentinel = PriceCatalogEntry(
    id: directEntryId,
    source: '',
    domain: '',
    kind: '',
    code: '',
    name: '직접입력',
    spec: '',
    unit: '식',
    material: 0,
    labor: 0,
    expense: 0,
    total: 0,
    date: '',
    note: '',
  );

  final String initialQuery;
  final CatalogSearchMode initialMode;
  final bool allowDirectEntry;

  @override
  State<PriceCatalogPickerPage> createState() =>
      _PriceCatalogPickerPageState();
}

class _PriceCatalogPickerPageState extends State<PriceCatalogPickerPage> {
  final _currency = NumberFormat('#,##0', 'ko_KR');
  late final TextEditingController _query = TextEditingController(
    text: widget.initialQuery,
  );
  List<PriceCatalogEntry> _all = const [];
  List<PriceCatalogEntry> _results = const [];
  List<String> _sources = const ['전체'];
  List<String> _domains = const ['전체'];
  String _source = '전체';
  String _domain = '전체';
  late CatalogSearchMode _mode = widget.initialMode;
  bool _loading = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _query.addListener(_refresh);
    _load();
  }

  Future<void> _load() async {
    try {
      final entries = await PriceCatalogRepository.instance.load();
      if (!mounted) return;
      setState(() {
        _all = entries;
        _sources = [
          '전체',
          ...({for (final entry in entries) entry.source}.toList()..sort()),
        ];
        _domains = [
          '전체',
          ...({for (final entry in entries) entry.domain}.toList()..sort()),
        ];
        _loading = false;
      });
      _refresh();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  void _refresh() {
    if (!mounted || _loading) return;
    setState(() {
      _results = PriceCatalogRepository.instance.search(
        _all,
        query: _query.text,
        source: _source,
        domain: _domain,
        mode: _mode,
      );
    });
  }

  @override
  void dispose() {
    _query
      ..removeListener(_refresh)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('2026 단가자료 검색')),
      body: SafeArea(
        minimum: const EdgeInsets.only(bottom: 72),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: TextField(
                controller: _query,
                autofocus: widget.initialQuery.isEmpty,
                decoration: InputDecoration(
                  labelText: '품명·규격·코드 검색',
                  hintText: '예: 제수밸브 D300, 권양기, 펌프 500㎥/h',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: _query.clear,
                          icon: const Icon(Icons.clear),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _domain,
                      decoration: const InputDecoration(labelText: '분야'),
                      items: _domains
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        _domain = value ?? '전체';
                        _refresh();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _source,
                      decoration: const InputDecoration(labelText: '자료'),
                      items: _sources
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        _source = value ?? '전체';
                        _refresh();
                      },
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final option in const [
                      (mode: CatalogSearchMode.all, label: '전체'),
                      (mode: CatalogSearchMode.material, label: '재료비만'),
                      (mode: CatalogSearchMode.labor, label: '노무비(품셈)만'),
                      (mode: CatalogSearchMode.expense, label: '경비(중장비)'),
                    ]) ...[
                      ChoiceChip(
                        label: Text(option.label),
                        selected: _mode == option.mode,
                        onSelected: (_) {
                          _mode = option.mode;
                          _refresh();
                        },
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.allowDirectEntry)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () => Navigator.pop(
                      context,
                      PriceCatalogPickerPage.directEntrySentinel,
                    ),
                    icon: const Icon(Icons.edit_note),
                    label: const Text('찾는 항목이 없나요? 직접 입력하기'),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _loading
                      ? '단가자료를 불러오는 중...'
                      : '검색 결과 ${_results.length}건'
                          '${_results.length >= 250 ? ' (최대 250건 표시)' : ''}',
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error.isNotEmpty
                      ? Center(child: Text('단가자료를 읽지 못했습니다.\n$_error'))
                      : _results.isEmpty
                          ? const Center(child: Text('일치하는 단가자료가 없습니다.'))
                          : ListView.separated(
                              itemCount: _results.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final entry = _results[index];
                                final specText = entry.effectiveSpec;
                                return ListTile(
                                  title: Text(
                                    specText.isEmpty
                                        ? entry.name
                                        : '${entry.name} [$specText]',
                                  ),
                                  subtitle: Text(
                                    '$specText${entry.code.isEmpty ? '' : ' · ${entry.code}'}\n'
                                    '${entry.source} · ${entry.domain} · ${entry.date}\n'
                                    '재료 ${_currency.format(entry.material)} / '
                                    '노무 ${_currency.format(entry.labor)} / '
                                    '경비 ${_currency.format(entry.expense)}',
                                  ),
                                  isThreeLine: true,
                                  trailing: Text(
                                    '${_currency.format(entry.total)}원\n/${entry.unit}',
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  onTap: () => Navigator.pop(context, entry),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

class EstimateEditorPage extends StatefulWidget {
  const EstimateEditorPage({
    super.key,
    required this.project,
    required this.onChanged,
    required this.onExport,
  });

  final Project project;
  final Future<void> Function() onChanged;
  final Future<void> Function() onExport;

  @override
  State<EstimateEditorPage> createState() => _EstimateEditorPageState();
}

class _EstimateEditorPageState extends State<EstimateEditorPage> {
  final _currency = NumberFormat('#,##0', 'ko_KR');
  bool _calculating = true;

  List<MapEntry<String, List<EstimateItem>>> _groupedItems(
    List<EstimateItem> items,
  ) {
    final groups = <String, List<EstimateItem>>{};
    for (final site in widget.project.sites) {
      final key = site.locationNo.trim().isEmpty ? site.id : site.locationNo.trim();
      groups.putIfAbsent(key, () => <EstimateItem>[]);
    }
    for (final item in items) {
      final key = item.locationNo.trim().isEmpty ? '추가 내역' : item.locationNo.trim();
      groups.putIfAbsent(key, () => <EstimateItem>[]).add(item);
    }
    groups.removeWhere((key, value) => value.isEmpty);
    return groups.entries.toList(growable: false);
  }

  Future<void> _editConstructionTitle() async {
    final controller = TextEditingController(
      text: widget.project.estimateCoverTitle.trim().isNotEmpty
          ? widget.project.estimateCoverTitle
          : widget.project.title,
    );
    final result = await showDialog<String>(
      context: context,
      builder: (context) => _OwnedControllersScope(
        controllers: [controller],
        child: AlertDialog(
        title: const Text('공사 제목 수정'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '공사 제목'),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('저장'),
          ),
        ],
      ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      widget.project.estimateCoverTitle =
          result.isEmpty ? widget.project.title : result;
    });
    await widget.onChanged();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_initializeAutoEstimate());
  }

  Future<void> _initializeAutoEstimate() async {
    try {
      final requiresBuild89EstimateMigration =
          widget.project.estimateEngineVersion < EstimateService.currentEngineVersion &&
          widget.project.sites.isNotEmpty;
      if (!widget.project.estimateInitialized ||
          widget.project.estimateItems.isEmpty ||
          requiresBuild89EstimateMigration) {
        final catalog = await PriceCatalogRepository.instance.load();
        // BUILD90: 감속기 kg/ton 환산, 봉수·드레인 SS/STS 배관품 및 기존 운반·밸브 보정
        // 적산엔진 변경사항이 있으므로 이전 자동내역은 이력에 보관하고
        // BUILD90 엔진으로 한 번 재산출한다.
        EstimateService.resetFromSitesWithCatalog(widget.project, catalog);
        await widget.onChanged();
      }
    } finally {
      if (mounted) setState(() => _calculating = false);
    }
  }

  Future<void> _resetFromSites() async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('규격으로 자동 산출 다시 만들기'),
            content: const Text(
              '현재 내역을 지우고 시설 종류·규격·수량을 기준으로 2026 단가를 다시 자동 선택합니다.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('취소'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('다시 만들기'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() => _calculating = true);
    try {
      final catalog = await PriceCatalogRepository.instance.load();
      EstimateService.resetFromSitesWithCatalog(widget.project, catalog);
      await widget.onChanged();
    } finally {
      if (mounted) setState(() => _calculating = false);
    }
  }

  Future<void> _editItem([EstimateItem? existing]) async {
    final location = TextEditingController(text: existing?.locationNo ?? '');
    final category = TextEditingController(text: existing?.category ?? '');
    final name = TextEditingController(text: existing?.name ?? '');
    final spec = TextEditingController(text: existing?.spec ?? '');
    final unit = TextEditingController(text: existing?.unit ?? '');
    final quantity = TextEditingController(
      text: existing?.quantity.toString() ?? '1',
    );
    final unitPrice = TextEditingController(
      text: existing?.effectiveUnitPrice.toStringAsFixed(0) ?? '0',
    );
    final materialPrice = TextEditingController(
      text: existing?.materialUnitPrice.toStringAsFixed(0) ?? '0',
    );
    final laborPrice = TextEditingController(
      text: existing?.laborUnitPrice.toStringAsFixed(0) ?? '0',
    );
    final expensePrice = TextEditingController(
      text: existing?.expenseUnitPrice.toStringAsFixed(0) ?? '0',
    );
    final priceCode = TextEditingController(text: existing?.priceCode ?? '');
    final priceSource = TextEditingController(
      text: existing?.priceSource ?? '',
    );
    final priceDate = TextEditingController(text: existing?.priceDate ?? '');
    final remark = TextEditingController(text: existing?.remark ?? '');
    var catalogId = existing?.catalogId ?? '';

    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _OwnedControllersScope(
        controllers: [
          location,
          category,
          name,
          spec,
          unit,
          quantity,
          unitPrice,
          materialPrice,
          laborPrice,
          expensePrice,
          priceCode,
          priceSource,
          priceDate,
          remark,
        ],
        child: StatefulBuilder(
        builder: (context, _) => AlertDialog(
          title: Text(existing == null ? '내역 항목 추가' : '내역 항목 수정'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('자동 선택된 단가를 예외적으로 보정할 때만 수정하세요.'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: location,
                    decoration: const InputDecoration(labelText: '위치'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: category,
                    decoration: const InputDecoration(labelText: '구분'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: '품명'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: spec,
                    decoration: const InputDecoration(labelText: '규격'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: unit,
                          decoration: const InputDecoration(labelText: '단위'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: quantity,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(labelText: '수량'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '단위가격 구성',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: materialPrice,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: '재료비'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: laborPrice,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: '노무비'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: expensePrice,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: '경비'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: unitPrice,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '총 단가(구성단가가 모두 0일 때 적용)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: priceSource,
                    readOnly: true,
                    decoration: const InputDecoration(labelText: '단가 근거'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCode,
                          readOnly: true,
                          decoration: const InputDecoration(labelText: '단가 코드'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: priceDate,
                          readOnly: true,
                          decoration: const InputDecoration(labelText: '기준일'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: remark,
                    decoration: const InputDecoration(labelText: '비고'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, {
                'location': location.text.trim(),
                'category': category.text.trim(),
                'name': name.text.trim(),
                'spec': spec.text.trim(),
                'unit': unit.text.trim(),
                'quantity': quantity.text.trim(),
                'unitPrice': unitPrice.text.replaceAll(',', '').trim(),
                'materialPrice':
                    materialPrice.text.replaceAll(',', '').trim(),
                'laborPrice': laborPrice.text.replaceAll(',', '').trim(),
                'expensePrice': expensePrice.text.replaceAll(',', '').trim(),
                'catalogId': catalogId,
                'priceCode': priceCode.text.trim(),
                'priceSource': priceSource.text.trim(),
                'priceDate': priceDate.text.trim(),
                'remark': remark.text.trim(),
              }),
              child: const Text('저장'),
            ),
          ],
        ),
      ),
      ),
    );
    if (result == null || !mounted) return;
    final parsedQuantity = double.tryParse(result['quantity'] ?? '');
    final parsedUnitPrice = double.tryParse(result['unitPrice'] ?? '');
    final parsedMaterial = double.tryParse(result['materialPrice'] ?? '');
    final parsedLabor = double.tryParse(result['laborPrice'] ?? '');
    final parsedExpense = double.tryParse(result['expensePrice'] ?? '');
    if ((result['name'] ?? '').isEmpty ||
        parsedQuantity == null ||
        parsedQuantity < 0 ||
        parsedUnitPrice == null ||
        parsedUnitPrice < 0 ||
        parsedMaterial == null ||
        parsedMaterial < 0 ||
        parsedLabor == null ||
        parsedLabor < 0 ||
        parsedExpense == null ||
        parsedExpense < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('품명, 수량과 단가를 올바르게 입력하세요.')),
      );
      return;
    }

    setState(() {
      final target = existing ?? EstimateItem(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
      );
      target
        ..locationNo = result['location'] ?? ''
        ..category = result['category'] ?? ''
        ..name = result['name'] ?? ''
        ..spec = result['spec'] ?? ''
        ..unit = result['unit'] ?? ''
        ..quantity = parsedQuantity
        ..unitPrice = parsedUnitPrice
        ..materialUnitPrice = parsedMaterial
        ..laborUnitPrice = parsedLabor
        ..expenseUnitPrice = parsedExpense
        ..catalogId = result['catalogId'] ?? ''
        ..priceCode = result['priceCode'] ?? ''
        ..priceSource = result['priceSource'] ?? ''
        ..priceDate = result['priceDate'] ?? ''
        ..autoMatched = false
        ..matchScore = 0
        ..matchReason = '사용자 보정 단가'
        ..remark = result['remark'] ?? '';
      target.appliedBases.clear();
      target.alternatives.clear();
      if (existing == null) widget.project.estimateItems.add(target);
      widget.project.estimateInitialized = true;
    });
    await widget.onChanged();
  }

  Future<void> _deleteItem(EstimateItem item) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('내역 항목 삭제'),
            content: Text('“${item.name}” 항목을 삭제하시겠습니까?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('삭제')),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() => widget.project.estimateItems.remove(item));
    await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final items = EstimateService.ordered(widget.project);
    final total = EstimateService.total(widget.project);
    final materialTotal = EstimateService.materialTotal(widget.project);
    final laborTotal = EstimateService.laborTotal(widget.project);
    final expenseTotal = EstimateService.expenseTotal(widget.project);
    final groupedItems = _groupedItems(items);
    return Scaffold(
      appBar: AppBar(
        title: const Text('규격 자동 내역서'),
        actions: [
          IconButton(
            tooltip: '규격으로 자동 산출 다시 만들기',
            onPressed: _calculating ? null : _resetFromSites,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: '내역서 Excel 생성',
            onPressed: widget.onExport,
            icon: const Icon(Icons.table_view_outlined),
          ),
        ],
      ),
      body: SafeArea(
        minimum: const EdgeInsets.only(bottom: 72),
        child: _calculating
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('규격에 맞는 2026 단가를 자동 선택하고 있습니다.'),
                  ],
                ),
              )
            : ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  '시설 종류와 규격을 기준으로 2026 단가의 재료비·노무비·경비를 자동 적용하고, '
                  '위치별로 재료비 → 설치비 → 철거비 → 운반비 → 하차료 순서로 표시합니다. '
                  '단가자료에 없는 품목은 견적 대상으로 분류됩니다.',
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.title),
                title: const Text('공사 제목'),
                subtitle: Text(
                  widget.project.estimateCoverTitle.trim().isNotEmpty
                      ? widget.project.estimateCoverTitle
                      : widget.project.title,
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: _editConstructionTitle,
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 24,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Text('항목 ${items.length}개', style: Theme.of(context).textTheme.titleMedium),
                    Text('재료 ${_currency.format(materialTotal)}원'),
                    Text('노무 ${_currency.format(laborTotal)}원'),
                    Text('경비 ${_currency.format(expenseTotal)}원'),
                    Text(
                      '합계 ${_currency.format(total)}원',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ),
            if (widget.project.sites.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('현장정보가 없습니다. 조사 위치에서 시설 종류와 규격을 먼저 입력하세요.'),
                ),
              ),
            if (items.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(child: Text('등록된 내역 항목이 없습니다.')),
                ),
              ),
            ...groupedItems.asMap().entries.map((groupEntry) {
              final surveyIndex = groupEntry.key;
              final group = groupEntry.value.value;
              final groupTotal = group.fold<double>(
                0,
                (sum, item) => sum + item.amount,
              );
              return Card(
                child: ExpansionTile(
                  leading: CircleAvatar(child: Text('${surveyIndex + 1}')),
                  title: Text('조사 ${surveyIndex + 1}번 보수내역'),
                  subtitle: Text(
                    '${group.length}개 항목 · 합계 ${_currency.format(groupTotal)}원',
                  ),
                  children: [
                    for (var itemIndex = 0;
                        itemIndex < group.length;
                        itemIndex++)
                      ListTile(
                        contentPadding: const EdgeInsets.only(left: 28, right: 8),
                        leading: CircleAvatar(
                          radius: 15,
                          child: Text('${itemIndex + 1}'),
                        ),
                        title: Text(
                          group[itemIndex].name.isEmpty
                              ? '품명 미입력'
                              : group[itemIndex].name,
                        ),
                        subtitle: Text(
                          '${group[itemIndex].category}\n'
                          '${group[itemIndex].spec} / ${group[itemIndex].unit} / '
                          '${group[itemIndex].quantity} × '
                          '${_currency.format(group[itemIndex].effectiveUnitPrice)}원\n'
                          '재료 ${_currency.format(group[itemIndex].materialAmount)} · '
                          '노무 ${_currency.format(group[itemIndex].laborAmount)} · '
                          '경비 ${_currency.format(group[itemIndex].expenseAmount)}\n'
                          '금액 ${_currency.format(group[itemIndex].amount)}원'
                          '${group[itemIndex].priceSource.isEmpty ? '' : ' · 자동선택 ${group[itemIndex].priceSource} ${group[itemIndex].priceCode}'}'
                          '${group[itemIndex].matchReason.isEmpty ? '' : '\n${group[itemIndex].matchReason}'}',
                        ),
                        onTap: () => _editItem(group[itemIndex]),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'edit') _editItem(group[itemIndex]);
                            if (value == 'delete') _deleteItem(group[itemIndex]);
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('수정')),
                            PopupMenuItem(value: 'delete', child: Text('삭제')),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 2,
                        children: [
                          OutlinedButton(
                            onPressed: () async {
                              await _pickCatalogItemIntoProject(
                                context: context,
                                project: widget.project,
                                locationNo: group.first.locationNo,
                                siteId: group.first.siteId,
                                initialQuery: '',
                                onSaved: () async {
                                  if (mounted) setState(() {});
                                  await widget.onChanged();
                                },
                              );
                            },
                            child: const Text('2026 품셈·단가 추가'),
                          ),
                          for (final kind in const [
                            (name: '폐기물처리', unit: '톤'),
                            (name: '운반·하차', unit: '식'),
                            (name: '가설·양중', unit: '식'),
                          ])
                            OutlinedButton(
                              onPressed: () async {
                                await _editSupplementaryItemInProject(
                                  context: context,
                                  project: widget.project,
                                  locationNo: group.first.locationNo,
                                  siteId: group.first.siteId,
                                  itemName: kind.name,
                                  defaultUnit: kind.unit,
                                  onSaved: () async {
                                    if (mounted) setState(() {});
                                    await widget.onChanged();
                                  },
                                );
                              },
                              child: Text(
                                '${kind.name} ${group.any((e) => e.name == kind.name) ? '수정' : '추가'}',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class ProjectInfoPage extends StatefulWidget {
  const ProjectInfoPage({super.key, required this.project});
  final Project project;
  @override
  State<ProjectInfoPage> createState() => _ProjectInfoPageState();
}

class _ProjectInfoPageState extends State<ProjectInfoPage> {
  @override
  void initState() {
    super.initState();
    approvalRole2Delegated = widget.project.approvalRole2Delegated;
    cooperatorEnabled = widget.project.cooperatorEnabled;
  }

  late final title = TextEditingController(text: widget.project.title);
  late final purpose = TextEditingController(text: widget.project.purpose);
  late final area = TextEditingController(text: widget.project.area);
  late final reporter = TextEditingController(text: widget.project.reporter);
  late final department = TextEditingController(
    text: _branchInputName(widget.project.department),
  );
  late final summary = TextEditingController(text: widget.project.summary);
  late final approvalRole1 = TextEditingController(text: widget.project.approvalRole1);
  late final approvalRole2 = TextEditingController(text: widget.project.approvalRole2);
  late final approvalRole3 = TextEditingController(text: widget.project.approvalRole3);
  late final cooperatorName = TextEditingController(text: widget.project.cooperatorName);
  bool cooperatorEnabled = false;
  bool approvalRole2Delegated = true;
  late String reportTemplateId = widget.project.reportTemplateId;
  late final estimateCoverTitle = TextEditingController(
    text: widget.project.estimateCoverTitle,
  );

  @override
  void dispose() {
    title.dispose();
    purpose.dispose();
    area.dispose();
    reporter.dispose();
    department.dispose();
    summary.dispose();
    approvalRole1.dispose();
    approvalRole2.dispose();
    approvalRole3.dispose();
    cooperatorName.dispose();
    estimateCoverTitle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('출장 기본정보'),
      actions: [TextButton(onPressed: _save, child: const Text('저장'))],
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _field(
          title,
          '출장명/사업명',
          onChanged: (value) => widget.project.title = value.trim(),
        ),
        _field(
          estimateCoverTitle,
          'Excel 표지 제목 (미입력 시 사업명)',
          onChanged: (value) =>
              widget.project.estimateCoverTitle = value.trim(),
        ),
        _field(
          purpose,
          '출장 용무',
          onChanged: (value) => widget.project.purpose = value.trim(),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('출장 기일'),
          subtitle: Text(
            DateFormat('yyyy.MM.dd').format(widget.project.tripDate),
          ),
          trailing: const Icon(Icons.calendar_month),
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              firstDate: DateTime(2010),
              lastDate: DateTime(2100),
              initialDate: widget.project.tripDate,
            );
            if (!mounted) return;
            if (d != null) setState(() => widget.project.tripDate = d);
          },
        ),
        _field(
          area,
          '출장지',
          onChanged: (value) => widget.project.area = value.trim(),
        ),
        _field(
          department,
          '지사명 (예: 담양)',
          onChanged: (value) => widget.project.department = _branchInputName(value),
        ),
        _field(
          reporter,
          '보고자 직급·성명',
          onChanged: (value) => widget.project.reporter = value.trim(),
        ),
        const Divider(height: 30),
        DropdownButtonFormField<String>(
          initialValue: const <String>['R01', 'R02', 'R03'].contains(reportTemplateId)
              ? reportTemplateId : 'R01',
          decoration: const InputDecoration(labelText: '출장복명서 출력 양식'),
          items: const [
            DropdownMenuItem(
              value: 'R01',
              child: Text('R01 · 기존 시설별 출장복명서'),
            ),
            DropdownMenuItem(
              value: 'R02',
              child: Text('R02 · 간략 출장복명서'),
            ),
            DropdownMenuItem(
              value: 'R03',
              child: Text('R03 · 다수시설 일괄 출장복명서'),
            ),
          ],
          onChanged: (value) {
            if (value != null) setState(() => reportTemplateId = value);
          },
        ),
        const SizedBox(height: 8),
        Text(
          reportTemplateId == 'R03'
              ? '서로 다른 조사번호도 1개 HWPX에 시설별로 합산합니다. '
                  '시설 2건 이상일 때 사용하며, 1개 점검표당 최대 6건을 표시합니다.'
              : reportTemplateId == 'R02'
                  ? '시설별 간략 점검표(5항목)를 출력합니다. 사진대지 별첨, 협조자 및 전결 설정 유지.'
                  : '기존 한글 원본 서식 유지 · 동일 조사번호 설비를 묶어 출력',
        ),
        const Divider(height: 30),
        const Text('출장복명서 결재 설정', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        _field(approvalRole1, '첫 번째 결재 직책 (기본: 담당)'),
        _field(approvalRole2, '두 번째 결재 직책 (기본: 부장)'),
        _field(approvalRole3, '세 번째 결재 직책 (기본: 지사장)'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('부장 전결'),
          subtitle: const Text('사용: 두 번째 결재칸에 전결 표시 / 미사용: 일반 결재'),
          value: approvalRole2Delegated,
          onChanged: (value) => setState(() => approvalRole2Delegated = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('협조자 표시'),
          subtitle: const Text('결재란 아래에 *협조: 성명 (서명) 추가'),
          value: cooperatorEnabled,
          onChanged: (value) => setState(() => cooperatorEnabled = value),
        ),
        if (cooperatorEnabled)
          _field(cooperatorName, '협조자 성명 (필수)'),
        _field(
          summary,
          '종합 검토의견(개별 보수의견이 비면 사용)',
          maxLines: 5,
          onChanged: (value) => widget.project.summary = value.trim(),
        ),
      ],
    ),
  );

  void _save() {
    if (cooperatorEnabled && cooperatorName.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('협조자를 표시하려면 성명을 입력해 주세요.')),
      );
      return;
    }
    widget.project
      ..title = title.text.trim()
      ..purpose = purpose.text.trim()
      ..area = area.text.trim()
      ..reporter = reporter.text.trim()
      ..department = _branchInputName(department.text)
      ..summary = summary.text.trim()
      ..estimateCoverTitle = estimateCoverTitle.text.trim()
      ..reportTemplateId = reportTemplateId
      ..approvalRole1 = approvalRole1.text.trim().isEmpty ? '담당' : approvalRole1.text.trim()
      ..approvalRole2 = approvalRole2.text.trim().isEmpty ? '부장' : approvalRole2.text.trim()
      ..approvalRole3 = approvalRole3.text.trim().isEmpty ? '지사장' : approvalRole3.text.trim()
      ..approvalRole2Delegated = approvalRole2Delegated
      ..cooperatorEnabled = cooperatorEnabled
      ..cooperatorName = cooperatorName.text.trim();
    Navigator.pop(context);
  }
}

class SiteEditPage extends StatefulWidget {
  const SiteEditPage({super.key, required this.site, this.focusMap = false});
  final SiteRecord site;
  final bool focusMap;
  @override
  State<SiteEditPage> createState() => _SiteEditPageState();
}

class _SiteEditPageState extends State<SiteEditPage> {
  late bool _mapExpanded = widget.focusMap;

  late final no = TextEditingController(text: widget.site.locationNo);
  late final name = TextEditingController(text: widget.site.facilityName);
  late final address = TextEditingController(text: widget.site.address);
  late final width = TextEditingController(
    text: _displayDimensionValue(widget.site.widthM),
  );
  late final height = TextEditingController(
    text: _displayDimensionValue(widget.site.heightM),
  );
  late final diameter = TextEditingController(
    text: widget.site.normalizedDiameterSpec,
  );
  late final pipeLength = TextEditingController(
    text: widget.site.pipeLengthM > 0
        ? _formatCompactNumber(widget.site.pipeLengthM)
        : '',
  );
  late final channelLength = TextEditingController(
    text: widget.site.channelLengthM > 0
        ? _formatCompactNumber(widget.site.channelLengthM)
        : '',
  );
  late final qty = TextEditingController(text: widget.site.quantity.toString());
  late final hoist = TextEditingController(
    text: widget.site.hoistCapacityTon.toString(),
  );
  late final customEquipment = TextEditingController(
    text: widget.site.customEquipmentItem,
  );
  late final pumpPower = TextEditingController(
    text: widget.site.pumpPowerKw > 0
        ? _formatCompactNumber(widget.site.pumpPowerKw)
        : '',
  );
  late final pumpPole = TextEditingController(
    text: widget.site.pumpPoleCount > 0
        ? widget.site.pumpPoleCount.toString()
        : '',
  );
  late final pumpFlow = TextEditingController(
    text: widget.site.pumpFlowM3h > 0
        ? _formatCompactNumber(widget.site.pumpFlowM3min)
        : '',
  );
  late final pumpHead = TextEditingController(
    text: widget.site.pumpHeadM > 0
        ? _formatCompactNumber(widget.site.pumpHeadM)
        : '',
  );
  late final conveyorLength = TextEditingController(
    text: widget.site.conveyorLengthM > 0
        ? _formatCompactNumber(widget.site.conveyorLengthM)
        : '',
  );
  late final conveyorPower = TextEditingController(
    text: widget.site.conveyorPowerKw > 0
        ? _formatCompactNumber(widget.site.conveyorPowerKw)
        : '',
  );
  late final levelGaugeRange = TextEditingController(
    text: widget.site.levelGaugeRangeM > 0
        ? _formatCompactNumber(widget.site.levelGaugeRangeM)
        : '',
  );
  late final gateSealUnitWeight = TextEditingController(
    text: widget.site.gateSealUnitWeightKgM > 0
        ? _formatCompactNumber(widget.site.gateSealUnitWeightKgM)
        : '',
  );
  late final equipmentWeight = TextEditingController(
    text: widget.site.equipmentWeightTon > 0
        ? _formatCompactNumber(
            widget.site.isReducerEquipment
                ? widget.site.equipmentWeightTon * 1000
                : widget.site.equipmentWeightTon,
          )
        : '',
  );
  late final wireRopeDiameter = TextEditingController(
    text: widget.site.wireRopeDiameterMm > 0
        ? _formatCompactNumber(widget.site.wireRopeDiameterMm)
        : '',
  );
  late final wireRopeLength = TextEditingController(
    text: widget.site.wireRopeLengthM > 0
        ? _formatCompactNumber(widget.site.wireRopeLengthM)
        : '',
  );
  late final gateCustomRepair = TextEditingController(
    text: widget.site.gateCustomRepairComponent,
  );
  late final stationCustomRepair = TextEditingController(
    text: widget.site.stationCustomRepairComponent,
  );
  late final inspectionDetails = TextEditingController(
    text: widget.site.inspectionDetails,
  );
  late final guardian = TextEditingController(text: widget.site.guardian);
  late final complainant = TextEditingController(text: widget.site.complainant);
  late final opinion = TextEditingController(text: widget.site.repairOpinion);
  late final notes = TextEditingController(text: widget.site.notes);
  late final photo1Caption = TextEditingController(
    text: widget.site.photo1Caption.trim().isEmpty
        ? '위치도'
        : widget.site.photo1Caption,
  );
  late final photo2Caption = TextEditingController(
    text: widget.site.photo2Caption,
  );

  bool _mapBusy = false;

  static const actions = [
    '신설',
    '교체',
    '철거만',
    '보수',
    '재도장',
    '준설',
  ];

  String _displayDimensionValue(double meters) {
    final useMillimeters =
        widget.site.usesGateDimensions &&
        widget.site.dimensionUnit == 'mm';
    return _formatCompactNumber(
      useMillimeters ? meters * 1000 : meters,
    );
  }

  double _dimensionInputToMeters(String value) {
    final parsed = double.tryParse(value.trim()) ?? 0;
    final useMillimeters =
        widget.site.usesGateDimensions &&
        widget.site.dimensionUnit == 'mm';
    return useMillimeters ? parsed / 1000 : parsed;
  }

  String get _notesLabel {
    if (widget.site.facilityCategory.trim().isNotEmpty) {
      return notesLabelForSelection(widget.site.facilitySelection);
    }
    if (widget.site.facilityType == '양수장_펌프') {
      return '펌프 형식·종류 / 비고';
    }
    if (widget.site.facilityType == '양수장_밸브·관로') {
      return widget.site.equipmentSubtype == '배관'
          ? '배관 재질·종류 / 비고'
          : '밸브 종류 / 비고';
    }
    return '시설물 종류 / 비고';
  }

  void _ensureFacilitySelection() {
    final selection = normalizeFacilitySelection(
      facilityType: widget.site.facilityType,
      equipmentSubtype: widget.site.equipmentSubtype,
      category: widget.site.facilityCategory,
      group: widget.site.equipmentGroup,
      item: widget.site.equipmentItem,
    );
    widget.site
      ..facilityCategory = selection.category
      ..equipmentGroup = selection.group
      ..equipmentItem = selection.item
      ..syncTemplateTypeFromSelection();
    if (widget.site.usesDredgingDimensions) {
      widget.site
        ..actionPlan = '준설'
        ..includeDemolition = false;
    }
    if (widget.site.isPumpEquipment &&
        widget.site.actionPlan == '보수' &&
        widget.site.pumpRepairProcesses.isEmpty) {
      widget.site.pumpRepairProcesses.addAll(
        PumpRepairCatalog.defaultProcessesFor(
          widget.site.effectiveEquipmentItem,
        ),
      );
    }
    if (widget.site.usesGateRepairScope) {
      if (widget.site.gateRepairScope == '전체교체') {
        final selectedType = widget.site.catalogEquipmentItem == '기타'
            ? widget.site.effectiveEquipmentItem
            : widget.site.catalogEquipmentItem;
        widget.site.gateReplacementType = _normalizeGateType(selectedType);
        widget.site.gateRepairComponents.clear();
      } else {
        final allowed = widget.site.gateRepairOptions.toSet();
        widget.site.gateRepairComponents.removeWhere(
          (component) => !allowed.contains(component),
        );
        if (widget.site.gateRepairComponents.isEmpty) {
          widget.site.gateRepairComponents.add(
            widget.site.gateRepairOptions.first,
          );
        }
      }
    }
    final stationAllowed = widget.site.stationRepairOptions.toSet();
    widget.site.stationRepairComponents.removeWhere(
      (component) => !stationAllowed.contains(component),
    );
    if (widget.site.usesStationRepairChecklist &&
        widget.site.stationRepairComponents.isEmpty &&
        widget.site.stationRepairOptions.isNotEmpty) {
      widget.site.stationRepairComponents.add(
        widget.site.stationRepairOptions.first,
      );
    }
  }

  void _changeFacilitySelection(FacilitySelection selection) {
    setState(() {
      widget.site
        ..facilityCategory = selection.category
        ..equipmentGroup = selection.group
        ..equipmentItem = selection.item
        ..hoistType = '렉크형'
        ..syncTemplateTypeFromSelection();
      if (widget.site.usesGateRepairScope) {
        final gateType = _normalizeGateType(selection.item);
        widget.site
          ..gateRepairScope = isWholeGateItem(gateType)
              ? '전체교체'
              : '부분보수'
          ..gateReplacementType = gateType;
        if (_normalizeGateType(gateType) == '일체식분수문') {
          widget.site.gateMaterialCombination =
              widget.site.effectiveGateMaterialCombination;
        }
        widget.site.gateRepairComponents.clear();
        if (widget.site.gateRepairScope == '부분보수') {
          widget.site.gateRepairComponents.add(
            widget.site.gateRepairOptions.first,
          );
        }
      }
      widget.site.pumpRepairProcesses.clear();
      if (widget.site.isPumpEquipment && widget.site.actionPlan == '보수') {
        widget.site.pumpRepairProcesses.addAll(
          PumpRepairCatalog.defaultProcessesFor(
            widget.site.effectiveEquipmentItem,
          ),
        );
      }
      widget.site.stationRepairComponents.clear();
      widget.site.stationCustomRepairComponent = '';
      stationCustomRepair.clear();
      if (widget.site.usesStationRepairChecklist &&
          widget.site.stationRepairOptions.isNotEmpty) {
        widget.site.stationRepairComponents.add(
          widget.site.stationRepairOptions.first,
        );
      }
      if (widget.site.usesDredgingDimensions) {
        widget.site.actionPlan = '준설';
      } else if (widget.site.actionPlan == '준설') {
        widget.site.actionPlan = '교체';
      }
      if (widget.site.usesDiameterSpecification &&
          widget.site.diameterSpec.trim().isEmpty) {
        widget.site.diameterSpec = 'D200';
        diameter.text = 'D200';
      }
      width.text = _displayDimensionValue(widget.site.widthM);
      height.text = _displayDimensionValue(widget.site.heightM);
    });
  }

  void _changeDimensionUnit(String value) {
    setState(() {
      widget.site.dimensionUnit = value;
      width.text = _displayDimensionValue(widget.site.widthM);
      height.text = _displayDimensionValue(widget.site.heightM);
    });
  }

  Widget _buildGateRepairFields() {
    if (!widget.site.usesGateRepairScope) return const SizedBox.shrink();
    return Column(
      children: [
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('gate-survey-material-${widget.site.gateSurveyMaterial}'),
          initialValue: widget.site.gateSurveyMaterial,
          decoration: const InputDecoration(
            labelText: '조사재질(현재 수문)',
            helperText: '현장에서 확인한 기존 수문 재질',
          ),
          items: const <String>['SS', 'STS']
              .map((value) => DropdownMenuItem(value: value, child: Text(value)))
              .toList(),
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              widget.site.gateSurveyMaterial = _normalizeGateMaterial(value);
            });
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('gate-repair-material-${widget.site.gateRepairMaterial}'),
          initialValue: widget.site.gateRepairMaterial,
          decoration: const InputDecoration(
            labelText: '보수재질(내역서 적용)',
            helperText: 'SS 또는 STS를 선택하면 자동 내역서 자재 산정에 적용',
          ),
          items: const <String>['SS', 'STS']
              .map((value) => DropdownMenuItem(value: value, child: Text(value)))
              .toList(),
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              widget.site.gateRepairMaterial = _normalizeGateMaterial(value);
              widget.site.gateMaterialCombination =
                  widget.site.effectiveGateMaterialCombination;
            });
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('gate-scope-${widget.site.gateRepairScope}'),
          initialValue: widget.site.gateRepairScope,
          decoration: const InputDecoration(labelText: '수문 보수 범위'),
          items: const ['전체교체', '부분보수']
              .map((value) => DropdownMenuItem(value: value, child: Text(value)))
              .toList(),
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              widget.site.gateRepairScope = value;
              if (value == '전체교체') {
                final selectedType = widget.site.catalogEquipmentItem == '기타'
                    ? widget.site.effectiveEquipmentItem
                    : widget.site.catalogEquipmentItem;
                widget.site.gateReplacementType =
                    _normalizeGateType(selectedType);
                widget.site.gateRepairComponents.clear();
              } else {
                final allowed = widget.site.gateRepairOptions.toSet();
                widget.site.gateRepairComponents.removeWhere(
                  (component) => !allowed.contains(component),
                );
                if (widget.site.gateRepairComponents.isEmpty) {
                  widget.site.gateRepairComponents.add(
                    widget.site.gateRepairOptions.first,
                  );
                }
              }
            });
          },
        ),
        const SizedBox(height: 12),
        if (widget.site.gateRepairScope == '전체교체')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.check_box),
            title: Text(
              '${_normalizeGateType(widget.site.gateReplacementType)} 전체교체',
            ),
            subtitle: const Text(
              '선택한 세부품목을 전체교체하며 설치품은 한 번만 적용합니다.',
            ),
          )
        else ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${_normalizeGateType(widget.site.effectiveEquipmentItem)} 부분보수: 필요한 항목을 복수 선택하세요. 설치품은 합산중량으로 1회만 적용됩니다.',
            ),
          ),
          const SizedBox(height: 6),
          for (final component in widget.site.gateRepairOptions)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(component),
              value: widget.site.gateRepairComponents.contains(component),
              onChanged: (checked) {
                setState(() {
                  widget.site.gateRepairComponents.remove(component);
                  if (checked == true) {
                    widget.site.gateRepairComponents.add(component);
                  }
                });
              },
            ),
          if (widget.site.gateRepairComponents.contains('지수고무')) ...[
            DropdownButtonFormField<String>(
              initialValue: widget.site.gateSealType,
              decoration: const InputDecoration(
                labelText: '지수고무 형식',
                helperText: 'P형/Y형 단위중량은 도면 또는 제조사 자료와 비교 검토',
              ),
              items: const ['P형', 'Y형', '기타']
                  .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                  .toList(),
              onChanged: (value) => setState(
                () => widget.site.gateSealType = value ?? 'P형',
              ),
            ),
            const SizedBox(height: 12),
            _field(
              gateSealUnitWeight,
              '지수고무 단위중량(kg/m)',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (value) => widget.site.gateSealUnitWeightKgM =
                  double.tryParse(value.trim()) ?? 0,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '적용길이 = 문폭 + 2×문높이 = ${_formatCompactNumber(widget.site.widthM + 2 * widget.site.heightM)}m'
                '${widget.site.gateSealUnitWeightKgM > 0 ? ' / 중량 ${_formatCompactNumber((widget.site.widthM + 2 * widget.site.heightM) * widget.site.gateSealUnitWeightKgM)}kg/문' : ''}',
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (widget.site.gateRepairComponents.contains('기타(직접입력)'))
            _field(
              gateCustomRepair,
              '기타 보수품목 직접입력',
              onChanged: (value) =>
                  widget.site.gateCustomRepairComponent = value.trim(),
            ),
        ],
      ],
    );
  }

  Widget _buildStationRepairFields() {
    if (!widget.site.usesStationRepairChecklist) {
      return const SizedBox.shrink();
    }
    final selected = widget.site.stationRepairComponents.toSet();
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.site.effectiveEquipmentItem} 보수품목 선택',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text('실제 보수할 품목만 복수 선택하면 선택 항목만 내역서에 연결됩니다.'),
            const Divider(),
            for (final component in widget.site.stationRepairOptions)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(component),
                value: selected.contains(component),
                onChanged: (checked) {
                  setState(() {
                    widget.site.stationRepairComponents.remove(component);
                    if (checked == true) {
                      widget.site.stationRepairComponents.add(component);
                    }
                  });
                },
              ),
            if (selected.contains('기타(직접입력)'))
              _field(
                stationCustomRepair,
                '기타 보수품목 직접입력',
                onChanged: (value) =>
                    widget.site.stationCustomRepairComponent = value.trim(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPumpRepairFields() {
    if (!widget.site.isPumpEquipment || widget.site.actionPlan != '보수') {
      return const SizedBox.shrink();
    }
    final processes = PumpRepairCatalog.processNamesFor(
      widget.site.effectiveEquipmentItem,
    );
    final selected = widget.site.effectivePumpRepairProcesses;
    final usesCrane = PumpRepairCatalog.pumpTypeFor(
          widget.site.effectiveEquipmentItem,
        ) ==
        '수중펌프';
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '펌프 보수 공정 선택',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text(
              '선택한 공정의 품만 적용합니다. 수중펌프 인양 후 이물질 제거만 하는 경우 작업준비 및 정리와 분해 및 설치만 선택하세요.',
            ),
            const Divider(),
            for (final process in processes)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(process),
                value: selected.contains(process),
                onChanged: (checked) {
                  setState(() {
                    widget.site.pumpRepairProcesses.remove(process);
                    if (checked == true) {
                      widget.site.pumpRepairProcesses.add(process);
                    }
                  });
                },
              ),
            if (usesCrane && selected.contains('분해 및 설치'))
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('천장크레인 사용'),
                subtitle: const Text('선택하면 이동식크레인 8시간 품을 제외합니다.'),
                value: widget.site.useCeilingCrane,
                onChanged: (value) =>
                    setState(() => widget.site.useCeilingCrane = value),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecificationFields() {
    if (widget.site.facilityCategory.trim().isNotEmpty) {
      if (widget.site.usesDredgingDimensions) {
        return DredgingSpecificationFields(
          width: width,
          height: height,
          length: channelLength,
          volumeM3: widget.site.dredgingVolumeM3,
          onWidthChanged: (value) => setState(
            () => widget.site.widthM = double.tryParse(value.trim()) ?? 0,
          ),
          onHeightChanged: (value) => setState(
            () => widget.site.heightM = double.tryParse(value.trim()) ?? 0,
          ),
          onLengthChanged: (value) => setState(
            () => widget.site.channelLengthM =
                double.tryParse(value.trim()) ?? 0,
          ),
        );
      }
      if (widget.site.isOverheadCraneEquipment) {
        return Column(
          children: [
            _field(
              equipmentWeight,
              '천장주행크레인 적용중량(ton/대)',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (value) => widget.site.equipmentWeightTon =
                  double.tryParse(value.trim()) ?? 0,
            ),
            if (widget.site.actionPlan == '보수') ...[
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.info_outline),
                title: Text('보수 자동품 적용 제한'),
                subtitle: Text('와이어로프는 자재단가만 자동검토하고 교체 작업품은 보수적산품 확인 전 견적/적용검토로 남깁니다.'),
              ),
              Row(
                children: [
                  Expanded(
                    child: _field(
                      wireRopeDiameter,
                      '와이어로프 직경(mm)',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (value) => widget.site.wireRopeDiameterMm =
                          double.tryParse(value.trim()) ?? 0,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _field(
                      wireRopeLength,
                      '와이어로프 길이(m)',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (value) => widget.site.wireRopeLengthM =
                          double.tryParse(value.trim()) ?? 0,
                    ),
                  ),
                ],
              ),
            ],
            _field(
              qty,
              '수량(대)',
              keyboardType: TextInputType.number,
              onChanged: (value) => widget.site.quantity = int.tryParse(value) ?? 1,
            ),
          ],
        );
      }
      if (widget.site.isReducerEquipment) {
        return Column(
          children: [
            _field(
              equipmentWeight,
              '감속기 적용중량(kg/대)',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (value) => widget.site.equipmentWeightTon =
                  (double.tryParse(value.trim()) ?? 0) / 1000,
            ),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.info_outline),
              title: Text('감속기 설치품은 ton당 적용'),
              subtitle: Text('원본 양배수장 일위대가 4,324,127원/ton을 사용합니다. 현장에서는 kg/대로 입력하면 ton으로 자동환산합니다. 예: 100kg → 0.1ton → 설치비 약 432,413원/대. 감속기 본체 자재는 견적입니다.'),
            ),
            _field(
              qty,
              '수량(대)',
              keyboardType: TextInputType.number,
              onChanged: (value) => widget.site.quantity = int.tryParse(value) ?? 1,
            ),
          ],
        );
      }
      if (widget.site.isTrashRakeEquipment) {
        return Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _field(
                    width,
                    '제진기 폭 B(m)',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (value) => widget.site.widthM =
                        double.tryParse(value.trim()) ?? 0,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _field(
                    height,
                    '제진기 높이 H(m)',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (value) => widget.site.heightM =
                        double.tryParse(value.trim()) ?? 0,
                  ),
                ),
              ],
            ),
            if (widget.site.effectiveEquipmentItem.contains('유압')) ...[
              DropdownButtonFormField<String>(
                initialValue: widget.site.rakeStageType,
                decoration: const InputDecoration(labelText: '유압식 제진기 단수'),
                items: const ['미지정', '2단', '3단']
                    .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) => setState(
                  () => widget.site.rakeStageType = value ?? '미지정',
                ),
              ),
              const SizedBox(height: 12),
            ],
            _field(
              qty,
              '수량(대)',
              keyboardType: TextInputType.number,
              onChanged: (value) => widget.site.quantity = int.tryParse(value) ?? 1,
            ),
          ],
        );
      }
      if (widget.site.isConveyorEquipment) {
        return Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _field(
                    conveyorPower,
                    '컨베이어 동력(kW)',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (value) => widget.site.conveyorPowerKw =
                        double.tryParse(value.trim()) ?? 0,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _field(
                    conveyorLength,
                    '컨베이어 길이(m)',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (value) => widget.site.conveyorLengthM =
                        double.tryParse(value.trim()) ?? 0,
                  ),
                ),
              ],
            ),
            DropdownButtonFormField<String>(
              initialValue: widget.site.equipmentMaterial,
              decoration: const InputDecoration(
                labelText: '컨베이어 재질',
                helperText: 'STS 선택 시 설계단가 재질조건과 할증/견적을 적용검토로 표시',
              ),
              items: const ['SS', 'STS', '기타']
                  .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                  .toList(),
              onChanged: (value) => setState(
                () => widget.site.equipmentMaterial = value ?? 'SS',
              ),
            ),
            const SizedBox(height: 12),
            _field(
              qty,
              '수량(대)',
              keyboardType: TextInputType.number,
              onChanged: (value) => widget.site.quantity = int.tryParse(value) ?? 1,
            ),
          ],
        );
      }
      if (widget.site.isLevelGaugeEquipment) {
        return Column(
          children: [
            DropdownButtonFormField<String>(
              initialValue: widget.site.levelGaugeType,
              decoration: const InputDecoration(labelText: '수위계 방식'),
              items: const ['초음파', '레이더', '오뚜기식']
                  .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                  .toList(),
              onChanged: (value) => setState(
                () => widget.site.levelGaugeType = value ?? '초음파',
              ),
            ),
            const SizedBox(height: 12),
            if (widget.site.levelGaugeType != '오뚜기식') ...[
              DropdownButtonFormField<String>(
                initialValue: widget.site.levelGaugeForm,
                decoration: const InputDecoration(labelText: '수위계 형식'),
                items: const ['일체형', '분리형']
                    .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) => setState(
                  () => widget.site.levelGaugeForm = value ?? '일체형',
                ),
              ),
              const SizedBox(height: 12),
              _field(
                levelGaugeRange,
                '수위계 최대 Range(m)',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (value) => widget.site.levelGaugeRangeM =
                    double.tryParse(value.trim()) ?? 0,
              ),
              if (widget.site.levelGaugeForm == '분리형')
                DropdownButtonFormField<int>(
                  initialValue: widget.site.levelGaugeChannels,
                  decoration: const InputDecoration(labelText: '채널 수'),
                  items: const [1, 2]
                      .map((value) => DropdownMenuItem(value: value, child: Text('$value채널')))
                      .toList(),
                  onChanged: (value) => setState(
                    () => widget.site.levelGaugeChannels = value ?? 1,
                  ),
                ),
            ],
            const SizedBox(height: 12),
            _field(
              qty,
              '수량(SET)',
              keyboardType: TextInputType.number,
              onChanged: (value) => widget.site.quantity = int.tryParse(value) ?? 1,
            ),
          ],
        );
      }
      if (widget.site.usesDiameterSpecification) {
        return Column(
          children: [
            StationSpecificationFields(
              equipmentName: widget.site.effectiveEquipmentItem,
              diameter: diameter,
              pipeLength: pipeLength,
              quantity: qty,
              usesLinearLength: widget.site.usesLinearLength,
              usesValveDrive: widget.site.usesValveDrive,
              valveDriveType: widget.site.valveDriveType,
              onDiameterChanged: (value) {
                widget.site.diameterSpec = value.trim();
                final meters = _diameterSpecToMeters(value);
                if (meters > 0) widget.site.widthM = meters;
              },
              onPipeLengthChanged: (value) {
                widget.site.pipeLengthM =
                    double.tryParse(value.trim()) ?? 0;
              },
              onQuantityChanged: (value) {
                widget.site.quantity = int.tryParse(value) ?? 1;
              },
              onValveDriveChanged: (value) {
                setState(() => widget.site.valveDriveType = value);
              },
            ),
            if ((widget.site.usesValveDrive ||
                widget.site.effectiveEquipmentItem.contains('밸브') ||
                widget.site.effectiveEquipmentItem.contains('제수변') ||
                widget.site.effectiveEquipmentItem.contains('접형변')) &&
                !widget.site.isStrainerEquipment) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('valve-replacement-${widget.site.id}'),
                initialValue: widget.site.valveReplacementScope,
                decoration: const InputDecoration(
                  labelText: '밸브 교체 범위',
                  helperText: '부분교체는 자재·시공비를 별도 견적으로 검토합니다.',
                ),
                items: const ['액추에이터만 교체', '밸브 본체만 교체', '전체 교체']
                    .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                    .toList(),
                onChanged: (value) => setState(() =>
                    widget.site.valveReplacementScope = value ?? '전체 교체'),
              ),
              if (widget.site.valveReplacementScope == '액추에이터만 교체' &&
                  widget.site.valveDriveType == '수동식')
                const ListTile(
                  leading: Icon(Icons.warning_amber_outlined),
                  title: Text('수동식 밸브에는 통상 액추에이터가 없습니다.'),
                  subtitle: Text('구동방식을 먼저 확인하고 액추에이터 규격을 기입하세요.'),
                ),
            ],
            if (widget.site.isStrainerEquipment) ...[
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.info_outline),
                title: Text('스트레이너 적용기준'),
                subtitle: Text('본체 자재는 견적, 설치는 해당 구경 밸브 및 콕류 설치품을 적용합니다.'),
              ),
            ],
            if (widget.site.isServiceSteelPipeEquipment) ...[
              DropdownButtonFormField<String>(
                initialValue: widget.site.equipmentMaterial == 'STS' ? 'STS' : 'SS',
                decoration: const InputDecoration(
                  labelText: '봉수/드레인 배관 재질',
                  helperText: 'SS = 일반강관(아연도), STS = 배관용 STS강관(KSD3576)',
                ),
                items: const [
                  DropdownMenuItem(value: 'SS', child: Text('일반강관(아연도)')),
                  DropdownMenuItem(value: 'STS', child: Text('STS')),
                ],
                onChanged: (value) => setState(
                  () => widget.site.equipmentMaterial = value ?? 'SS',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: widget.site.installationLocation,
                decoration: InputDecoration(
                  labelText: '배관 설치 위치',
                  helperText: widget.site.equipmentMaterial == 'STS'
                      ? 'STS는 스테인리스 강관 배관(용접식) 옥내/옥외 품 적용'
                      : '일반강관은 기계실/옥외 일반배관 품 적용',
                ),
                items: const ['옥내', '옥외']
                    .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) => setState(
                  () => widget.site.installationLocation = value ?? '옥내',
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (widget.site.effectiveEquipmentItem.contains('플랩밸브')) ...[
              DropdownButtonFormField<String>(
                initialValue: widget.site.equipmentMaterial,
                decoration: const InputDecoration(labelText: '플랩밸브 재질'),
                items: const ['SS', 'STS']
                    .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) => setState(
                  () => widget.site.equipmentMaterial = value ?? 'SS',
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (widget.site.isAutoDetachmentEquipment) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('잠수부 작업 적용검토'),
                subtitle: const Text('수심·수중 체결상태·인양 가능여부에 따라 잠수부 투입비를 별도 검토합니다.'),
                value: widget.site.diverWorkReviewRequired,
                onChanged: (value) => setState(
                  () => widget.site.diverWorkReviewRequired = value,
                ),
              ),
            ],
            if (widget.site.isPipeFittingEquipment) ...[
              DropdownButtonFormField<String>(
                initialValue: widget.site.equipmentMaterial,
                decoration: const InputDecoration(labelText: '배관부속 재질'),
                items: const ['SS', 'STS', 'PE', '기타']
                    .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) => setState(
                  () => widget.site.equipmentMaterial = value ?? 'SS',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: widget.site.installationLocation,
                decoration: const InputDecoration(labelText: '접합 위치'),
                items: const ['옥내', '옥외']
                    .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) => setState(
                  () => widget.site.installationLocation = value ?? '옥외',
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (widget.site.usesValveStageSpecification) ...[
              DropdownButtonFormField<String>(
                initialValue: widget.site.valveStageType,
                decoration: const InputDecoration(labelText: '밸브 상식(설계단가 검토)'),
                items: const ['미지정', '1상식', '2상식']
                    .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) => setState(
                  () => widget.site.valveStageType = value ?? '미지정',
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (widget.site.usesPumpSpecification) ...[
              Row(
                children: [
                  Expanded(
                    child: _field(
                      pumpPower,
                      '펌프 동력(kW)',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (value) => widget.site.pumpPowerKw =
                          double.tryParse(value.trim()) ?? 0,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _field(
                      pumpPole,
                      '극수(P, 예: 4)',
                      keyboardType: TextInputType.number,
                      onChanged: (value) => widget.site.pumpPoleCount =
                          int.tryParse(value.trim()) ?? 0,
                    ),
                  ),
                ],
              ),
              _field(
                pumpFlow,
                '펌프 유량(㎥/min)',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (value) => widget.site.pumpFlowM3min =
                    double.tryParse(value.trim()) ?? 0,
              ),
              _field(
                pumpHead,
                '펌프 양정 H(m) - 양흡입펌프는 사이값 직선보간',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (value) => widget.site.pumpHeadM =
                    double.tryParse(value.trim()) ?? 0,
              ),
              if (widget.site.effectiveEquipmentItem.contains('입축'))
                DropdownButtonFormField<String>(
                  initialValue: widget.site.pumpStageType,
                  decoration: const InputDecoration(labelText: '입축펌프 상식'),
                  items: const ['미지정', '1상식', '2상식']
                      .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                      .toList(),
                  onChanged: (value) => setState(
                    () => widget.site.pumpStageType = value ?? '미지정',
                  ),
                ),
            ],
          ],
        );
      }
      return Column(
        children: [
          if (widget.site.usesHoistCapacity) ...[
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.settings_input_component),
              title: Text('권양기 형식: 렉크형권양기'),
              subtitle: Text('내역서에는 렉크형과 인양능력(톤)만 표시합니다.'),
            ),
          ],
          GateSpecificationFields(
            width: width,
            height: height,
            quantity: qty,
            hoistCapacity: hoist,
            dimensionUnit: widget.site.dimensionUnit,
            showDimensions: widget.site.usesComponentDimensions,
            showHoistCapacity: widget.site.usesHoistCapacity,
            hoistReadOnly: widget.site.usesGateRepairScope,
            onDimensionUnitChanged: _changeDimensionUnit,
            onWidthChanged: (value) {
              widget.site.widthM = _dimensionInputToMeters(value);
              final capacity =
                  SteelQuantityCalculator.defaultHoistCapacity(widget.site);
              widget.site.hoistCapacityTon = capacity;
              hoist.text = _formatCompactNumber(capacity);
            },
            onHeightChanged: (value) {
              widget.site.heightM = _dimensionInputToMeters(value);
              final capacity =
                  SteelQuantityCalculator.defaultHoistCapacity(widget.site);
              widget.site.hoistCapacityTon = capacity;
              hoist.text = _formatCompactNumber(capacity);
            },
            onQuantityChanged: (value) {
              widget.site.quantity = int.tryParse(value) ?? 1;
            },
            onHoistChanged: (value) {
              widget.site.hoistCapacityTon = double.tryParse(value) ?? 0;
            },
          ),
        ],
      );
    }
    if (widget.site.facilityType == '양수장_펌프') {
      return Column(
        children: [
          _field(
            diameter,
            '펌프 구경(D, 예: D200)',
            keyboardType: TextInputType.text,
            onChanged: (value) {
              widget.site.diameterSpec = value.trim();
              final meters = _diameterSpecToMeters(value);
              if (meters > 0) widget.site.widthM = meters;
            },
          ),
          _field(
            qty,
            '펌프 대수',
            keyboardType: TextInputType.number,
            onChanged: (value) =>
                widget.site.quantity = int.tryParse(value) ?? 1,
          ),
          Row(
            children: [
              Expanded(
                child: _field(
                  pumpPower,
                  '펌프 동력(kW)',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (value) => widget.site.pumpPowerKw =
                      double.tryParse(value.trim()) ?? 0,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _field(
                  pumpPole,
                  '극수(P, 예: 4)',
                  keyboardType: TextInputType.number,
                  onChanged: (value) => widget.site.pumpPoleCount =
                      int.tryParse(value.trim()) ?? 0,
                ),
              ),
            ],
          ),
          _field(
            pumpFlow,
            '펌프 유량(㎥/min)',
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            onChanged: (value) => widget.site.pumpFlowM3min =
                double.tryParse(value.trim()) ?? 0,
          ),
          _field(
            pumpHead,
            '펌프 양정 H(m) - 사이값 직선보간',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (value) => widget.site.pumpHeadM =
                double.tryParse(value.trim()) ?? 0,
          ),
        ],
      );
    }

    if (widget.site.facilityType == '양수장_밸브·관로') {
      final isPipe = widget.site.equipmentSubtype == '배관';
      return Column(
        children: [
          DropdownButtonFormField<String>(
            initialValue: widget.site.equipmentSubtype,
            decoration: const InputDecoration(labelText: '설비 구분'),
            items: const ['밸브', '배관']
                .map(
                  (value) => DropdownMenuItem(
                    value: value,
                    child: Text(value),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(
              () => widget.site.equipmentSubtype = value ?? '밸브',
            ),
          ),
          const SizedBox(height: 12),
          _field(
            diameter,
            isPipe
                ? '배관 구경(D, 예: D200)'
                : '밸브 구경(D, 예: D200)',
            keyboardType: TextInputType.text,
            onChanged: (value) {
              widget.site.diameterSpec = value.trim();
              final meters = _diameterSpecToMeters(value);
              if (meters > 0) widget.site.widthM = meters;
            },
          ),
          if (isPipe)
            _field(
              pipeLength,
              '배관 길이(m)',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (value) {
                widget.site.pipeLengthM =
                    double.tryParse(value.trim()) ?? 0;
              },
            )
          else ...[
            DropdownButtonFormField<String>(
              initialValue: widget.site.valveDriveType,
              decoration: const InputDecoration(
                labelText: '밸브 구동 방식',
              ),
              items: const [
                '수동식',
                '전동식',
                '유압식',
                '공압식',
                '기타',
              ]
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(value),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(
                () => widget.site.valveDriveType = value ?? '수동식',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('legacy-valve-replacement-${widget.site.id}'),
              initialValue: widget.site.valveReplacementScope,
              decoration: const InputDecoration(labelText: '교체 범위'),
              items: const ['액추에이터만 교체', '밸브 본체만 교체', '전체 교체']
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
              onChanged: (v) => setState(() =>
                  widget.site.valveReplacementScope = v ?? '전체 교체'),
            ),
            if (widget.site.valveDriveType == '전동식')
              DropdownButtonFormField<String>(
                initialValue: widget.site.valveStageType,
                decoration: const InputDecoration(labelText: '밸브 상식(설계단가 검토)'),
                items: const ['미지정', '1상식', '2상식']
                    .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                    .toList(),
                onChanged: (value) => setState(
                  () => widget.site.valveStageType = value ?? '미지정',
                ),
              ),
          ],
          _field(
            qty,
            isPipe ? '배관 수량(본)' : '밸브 수량(대)',
            keyboardType: TextInputType.number,
            onChanged: (value) =>
                widget.site.quantity = int.tryParse(value) ?? 1,
          ),
        ],
      );
    }

    final gateUnit =
        widget.site.dimensionUnit == 'mm' ? 'mm' : 'm';
    return Column(
      children: [
        if (widget.site.usesGateDimensions) ...[
          DropdownButtonFormField<String>(
            initialValue: gateUnit,
            decoration: const InputDecoration(
              labelText: '수문 규격 단위',
            ),
            items: const ['m', 'mm']
                .map(
                  (value) => DropdownMenuItem(
                    value: value,
                    child: Text(value),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) _changeDimensionUnit(value);
            },
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: _field(
                width,
                widget.site.usesGateDimensions
                    ? '가로($gateUnit)'
                    : '가로(m) / 구경(m)',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (value) {
                  widget.site.widthM =
                      _dimensionInputToMeters(value);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _field(
                height,
                widget.site.usesGateDimensions
                    ? '세로($gateUnit)'
                    : '세로(m)',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (value) {
                  widget.site.heightM =
                      _dimensionInputToMeters(value);
                },
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _field(
                qty,
                '수량/대수/길이',
                keyboardType: TextInputType.number,
                onChanged: (value) =>
                    widget.site.quantity = int.tryParse(value) ?? 1,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _field(
                hoist,
                '권양기 용량(톤)',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (value) {
                  widget.site.hoistCapacityTon =
                      double.tryParse(value) ?? 0;
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _ensureFacilitySelection();
    unawaited(_recoverLostPhoto());
  }

  Future<void> _recoverLostPhoto() async {
    try {
      final response = await PhotoStorage.picker.retrieveLostData();
      if (response.isEmpty) return;
      final recovered = response.files != null && response.files!.isNotEmpty
          ? response.files!.first
          : response.file;
      if (recovered == null) return;
      final path = await PhotoStorage.saveXFile(
        recovered,
        siteId: widget.site.id,
        slot: 2,
      );
      if (!mounted) return;
      setState(() => widget.site.photo2Path = path);
    } catch (_) {
      // Lost-data recovery is best-effort and must not block page opening.
    }
  }

  @override
  void dispose() {
    no.dispose();
    name.dispose();
    address.dispose();
    width.dispose();
    height.dispose();
    diameter.dispose();
    pipeLength.dispose();
    channelLength.dispose();
    qty.dispose();
    hoist.dispose();
    customEquipment.dispose();
    pumpPower.dispose();
    pumpPole.dispose();
    pumpFlow.dispose();
    gateCustomRepair.dispose();
    stationCustomRepair.dispose();
    inspectionDetails.dispose();
    guardian.dispose();
    complainant.dispose();
    opinion.dispose();
    notes.dispose();
    photo1Caption.dispose();
    photo2Caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.site.locationNo),
        actions: [TextButton(onPressed: _save, child: const Text('저장'))],
      ),
      body: SafeArea(top:false, minimum: const EdgeInsets.only(bottom: 72), child:ListView(
        padding: const EdgeInsets.fromLTRB(16,16,16,48),
        children: [
          _field(
            no,
            '지구명/위치번호',
            onChanged: (value) => widget.site.locationNo = value.trim(),
          ),
          _field(
            name,
            '시설명',
            onChanged: (value) => widget.site.facilityName = value.trim(),
          ),
          _field(
            address,
            '지번주소 또는 도로명주소 (선택 · 추후 입력 가능)',
            onChanged: _handleAddressChanged,
          ),
          Card(
            margin: EdgeInsets.zero,
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.map_outlined),
                title: const Text('지도 서비스 · 위치도'),
                subtitle: const Text('주소검색 · 위성지도 · 갤러리 위치도 · 연결 확인'),
                trailing: Icon(_mapExpanded ? Icons.expand_less : Icons.expand_more),
                onTap: () => setState(() => _mapExpanded = !_mapExpanded),
              ),
              if (_mapExpanded) _locationMapCard(),
            ]),
          ),
          const SizedBox(height: 16),
          FacilitySelectionPanel(
            selection: widget.site.facilitySelection,
            onChanged: _changeFacilitySelection,
          ),
          _buildGateRepairFields(),
          if (widget.site.catalogEquipmentItem == '기타') ...[
            const SizedBox(height: 12),
            _field(
              customEquipment,
              '기타 품목 직접입력',
              onChanged: (value) =>
                  widget.site.customEquipmentItem = value.trim(),
            ),
          ],
          const SizedBox(height: 12),
          _buildSpecificationFields(),
          if (!widget.site.usesDredgingDimensions) ...[
            DropdownButtonFormField<String>(
              initialValue: widget.site.operationStatus,
              decoration: const InputDecoration(labelText: '동작 여부'),
              items: [
                '작동가능',
                '작동불가',
                '전원투입불가',
                '확인불가',
              ].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
              onChanged: (v) =>
                  setState(() => widget.site.operationStatus = v!),
            ),

            const SizedBox(height: 12),
            if (widget.site.isPumpEquipment || widget.site.usesValveDrive) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('valve-seal-${widget.site.id}'),
                initialValue: widget.site.valveSealStatus,
                decoration: const InputDecoration(labelText: '밸브류 지수 가능 여부'),
                items: const <String>[
                  '미점검', '지수가능', '지수불가', '누수', '해당없음',
                ].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (v) => setState(() => widget.site.valveSealStatus = v!),
              ),
              const SizedBox(height: 12),
            ],
            if (widget.site.isPumpEquipment) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('vacuum-status-${widget.site.id}'),
                initialValue: widget.site.vacuumPumpStatus,
                decoration: const InputDecoration(labelText: '진공펌프 진공 형성 여부'),
                items: const <String>[
                  '미점검', '진공형성 정상', '진공형성 불량', '진공형성 불가', '해당없음',
                ].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                onChanged: (v) => setState(() => widget.site.vacuumPumpStatus = v!),
              ),
              const SizedBox(height: 12),
            ],
          ],
          DropdownButtonFormField<String>(
            initialValue: widget.site.actionPlan,
            decoration: const InputDecoration(labelText: '조치계획'),
            items: (widget.site.usesDredgingDimensions
                    ? const <String>['준설']
                    : actions)
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: (v) => setState(() {
              widget.site.actionPlan = v!;
              if (v == '보수' &&
                  widget.site.isPumpEquipment &&
                  widget.site.pumpRepairProcesses.isEmpty) {
                widget.site.pumpRepairProcesses.addAll(
                  PumpRepairCatalog.defaultProcessesFor(
                    widget.site.effectiveEquipmentItem,
                  ),
                );
              }
              if (v == '보수' &&
                  widget.site.usesStationRepairChecklist &&
                  widget.site.stationRepairComponents.isEmpty &&
                  widget.site.stationRepairOptions.isNotEmpty) {
                widget.site.stationRepairComponents.add(
                  widget.site.stationRepairOptions.first,
                );
              }
            }),
          ),
          _buildPumpRepairFields(),
          _buildStationRepairFields(),
          if (!widget.site.usesDredgingDimensions)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('철거비 포함'),
              subtitle: const Text(
                '선택하면 2026 표준품셈의 펌프 kW별 해체 품 또는 설비별 40%·50%·60% 철거율을 자동 적용합니다.',
              ),
              value: widget.site.includeDemolition ||
                  widget.site.actionPlan == '철거만',
              onChanged: widget.site.actionPlan == '철거만'
                  ? null
                  : (value) =>
                      setState(() => widget.site.includeDemolition = value),
            ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            initiallyExpanded: widget.site.guardian.trim().isNotEmpty ||
                widget.site.complainant.trim().isNotEmpty,
            title: const Text('감시원 · 민원인 입력 (선택)'),
            subtitle: const Text('필요할 때만 펼쳐서 입력하세요.'),
            children: [
              _field(
                guardian,
                '감시원 성명 / 연락처',
                onChanged: (value) => widget.site.guardian = value.trim(),
              ),
              _field(
                complainant,
                '민원인 성명 / 연락처',
                onChanged: (value) => widget.site.complainant = value.trim(),
              ),
            ],
          ),
          _field(
            inspectionDetails,
            '점검내용',
            maxLines: 4,
            onChanged: (value) =>
                widget.site.inspectionDetails = value.trim(),
          ),
          _field(
            opinion,
            '보수의견',
            maxLines: 4,
            onChanged: (value) => widget.site.repairOpinion = value.trim(),
          ),
          _field(
            notes,
            _notesLabel,
            maxLines: 3,
            onChanged: (value) => widget.site.notes = value.trim(),
          ),
          const SizedBox(height: 4),
          Text('사진대지', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const Card(child: ListTile(
            leading: Icon(Icons.map_outlined),
            title: Text('사진 1 · 위치도'),
            subtitle: Text('주소와 위치도는 이 조사 화면의 상단 지도 서비스에서 등록합니다.'),
          )),
          const SizedBox(height: 12),
          _photoCard(2),
          const SizedBox(height: 12),
          Text(
            '추가 사진대지 (${(widget.site.additionalPhotos.length + 1) ~/ 2}장 / 최대 ${_maxPhotoSheetsPerSite - 1}장)',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: widget.site.additionalPhotos.length >= _maxAdditionalPhotosPerSite
                    ? null
                    : () => _addAdditionalPhoto(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('갤러리에서 사진 추가'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (widget.site.additionalPhotos.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '현장사진 2를 추가하면 새 사진대지가 자동으로 생성됩니다. '
                '마지막 사진대지의 남는 칸은 빈칸으로 유지됩니다.',
              ),
            ),
          ...widget.site.additionalPhotos.asMap().entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _additionalPhotoCard(entry.key),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _showSiteBoq(context, widget.site),
            icon: const Icon(Icons.receipt_long),
            label: const Text('이 위치 내역 미리보기'),
          ),
          const SizedBox(height: 32),
        ],
      )),
    );
  }

  Widget _locationMapCard() {
    final path = widget.site.photo1Path;
    final exists = widget.site.hasCurrentSatelliteMap;
    final oldMapPreview = PhotoStorage.exists(path);
    final hasCoordinate =
        widget.site.mapLongitude != null && widget.site.mapLatitude != null;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '사진 1 · 위치도',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                const Tooltip(
                  message: '카카오 JavaScript 키를 등록한 후 지도 화면에서 확인하세요',
                  child: Icon(Icons.cloud_done_outlined),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: 368 / 164,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: _mapBusy
                    ? const Center(child: CircularProgressIndicator())
                    : oldMapPreview
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(path),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => const Center(
                            child: Text('위치도를 불러올 수 없습니다.'),
                          ),
                        ),
                      )
                    : const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.map_outlined, size: 42),
                            SizedBox(height: 6),
                            Text('주소로 위치도를 만들어 주세요.'),
                          ],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            if (PhotoStorage.exists(path) && !exists)
              Text(
                '이전 위치도입니다. 새 주소의 위치도를 만들거나 다시 등록하세요. 이전 이미지는 출력되지 않습니다.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (widget.site.mapMatchedAddress.trim().isNotEmpty)
              Text(
                '검색주소: ${widget.site.mapMatchedAddress}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (exists && widget.site.mapRendererVersion == 2)
              Text('등록 유형: 사용자가 선택한 위치도 이미지 (자동 지도 아님)',
                style: Theme.of(context).textTheme.bodySmall),
            if (hasCoordinate)
              Text(
                '좌표: ${widget.site.mapLatitude!.toStringAsFixed(6)}, '
                '${widget.site.mapLongitude!.toStringAsFixed(6)} · '
                '지도단계 ${widget.site.mapZoomLevel}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'HYBRID',
                  icon: Icon(Icons.layers_outlined),
                  label: Text('위성+지명'),
                ),
                ButtonSegment(
                  value: 'SKYVIEW',
                  icon: Icon(Icons.satellite_alt_outlined),
                  label: Text('순수 위성'),
                ),
              ],
              selected: {
                widget.site.mapStyle == 'SKYVIEW' ? 'SKYVIEW' : 'HYBRID',
              },
              onSelectionChanged: _mapBusy
                  ? null
                  : (values) => _changeMapStyle(values.first),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _mapBusy ? null : _createLocationMapFromAddress,
              icon: const Icon(Icons.location_searching),
              label: Text(
                exists ? '주소로 위치도 다시 만들기' : '주소로 위치도 만들기',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _mapBusy ? null : _pickManualLocationMap,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: const Text('갤러리에서 위치도 이미지 등록'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _mapBusy ? null : _checkMapServer,
              icon: const Icon(Icons.network_check_outlined),
              label: const Text('카카오 지도 키 등록 상태'),
            ),
            if (exists) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _mapBusy ? null : () => _removePhoto(1),
                icon: const Icon(Icons.delete_outline),
                label: const Text('위치도 삭제'),
              ),
            ],
            if (hasCoordinate) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _mapBusy || widget.site.mapZoomLevel <= 0
                        ? null
                        : () => _changeMapZoom(-1),
                    icon: const Icon(Icons.zoom_in),
                    label: const Text('확대'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _mapBusy || widget.site.mapZoomLevel >= 14
                        ? null
                        : () => _changeMapZoom(1),
                    icon: const Icon(Icons.zoom_out),
                    label: const Text('축소'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _mapBusy ? null : _adjustMapLocation,
                    icon: const Icon(Icons.open_with),
                    label: const Text('위치 미세조정'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Text(
              '사진 1은 위치도로 고정됩니다. 자동 생성이 안 되면 지도 이미지를 직접 등록할 수 있습니다. '
              '직접 등록한 위치도는 지도 좌표 없이도 출력할 수 있습니다.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoCard(int slot) {
    final path = widget.site.photo2Path;
    final exists = PhotoStorage.exists(path);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '현장사진 1 · 첫 번째 사진대지',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: 368 / 264,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: exists
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(path),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => const Center(
                            child: Text('사진을 불러올 수 없습니다.'),
                          ),
                        ),
                      )
                    : const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_a_photo_outlined, size: 38),
                            SizedBox(height: 6),
                            Text('현장사진 미등록'),
                          ],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: photo2Caption,
              decoration: const InputDecoration(
                labelText: '현장사진 1 내용(직접 입력)',
                hintText: '사진 설명을 입력하세요',
              ),
              onChanged: (value) => widget.site.photo2Caption = value.trim(),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => _pickPhoto(slot, ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(exists ? '갤러리에서 교체' : '갤러리에서 선택'),
                ),
                if (exists)
                  OutlinedButton.icon(
                    onPressed: () => _removePhoto(slot),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('삭제'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _additionalPhotoCard(int index) {
    final photo = widget.site.additionalPhotos[index];
    final exists = PhotoStorage.exists(photo.path);
    final number = index + 2;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '현장사진 $number · 추가 사진대지',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: '위로 이동',
                  onPressed: index == 0
                      ? null
                      : () => _moveAdditionalPhoto(index, -1),
                  icon: const Icon(Icons.arrow_upward),
                ),
                IconButton(
                  tooltip: '아래로 이동',
                  onPressed: index >= widget.site.additionalPhotos.length - 1
                      ? null
                      : () => _moveAdditionalPhoto(index, 1),
                  icon: const Icon(Icons.arrow_downward),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: 368 / 264,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: exists
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.file(
                          File(photo.path),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => const Center(
                            child: Text('사진을 불러올 수 없습니다.'),
                          ),
                        ),
                      )
                    : const Center(child: Text('현장사진 미등록')),
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              key: ValueKey('additional_caption_${photo.id}'),
              initialValue: photo.caption,
              decoration: InputDecoration(
                labelText: '현장사진 $number 내용(직접 입력)',
                hintText: '사진 설명을 입력하세요',
              ),
              onChanged: (value) => photo.caption = value.trim(),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () =>
                      _replaceAdditionalPhoto(index, ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('갤러리에서 교체'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _removeAdditionalPhoto(index),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('삭제'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addAdditionalPhoto(ImageSource source) async {
    if (widget.site.additionalPhotos.length >= _maxAdditionalPhotosPerSite) {
      _showMessage('사진대지는 위치별 최대 $_maxPhotoSheetsPerSite장까지 등록할 수 있습니다.');
      return;
    }
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    try {
      final path = await PhotoStorage.pickAndSave(
        source: source,
        siteId: '${widget.site.id}_extra_$id',
        slot: 2,
      );
      if (path == null) return;
      if (!mounted) {
        await PhotoStorage.deleteManaged(path);
        return;
      }
      setState(() {
        widget.site.additionalPhotos.add(
          AdditionalPhoto(id: id, path: path, caption: ''),
        );
      });
    } catch (error) {
      if (!mounted) return;
      _showMessage('추가 사진을 저장하지 못했습니다: ${_cleanError(error)}');
    }
  }

  Future<void> _replaceAdditionalPhoto(
    int index,
    ImageSource source,
  ) async {
    if (index < 0 || index >= widget.site.additionalPhotos.length) return;
    final photo = widget.site.additionalPhotos[index];
    final oldPath = photo.path;
    try {
      final path = await PhotoStorage.pickAndSave(
        source: source,
        siteId: '${widget.site.id}_extra_${photo.id}',
        slot: 2,
      );
      if (path == null) return;
      if (!mounted) {
        await PhotoStorage.deleteManaged(path);
        return;
      }
      setState(() => photo.path = path);
      if (oldPath.isNotEmpty && oldPath != path) {
        await PhotoStorage.deleteManaged(oldPath);
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage('추가 사진을 교체하지 못했습니다: ${_cleanError(error)}');
    }
  }

  Future<void> _removeAdditionalPhoto(int index) async {
    if (index < 0 || index >= widget.site.additionalPhotos.length) return;
    final photo = widget.site.additionalPhotos.removeAt(index);
    if (mounted) setState(() {});
    await PhotoStorage.deleteManaged(photo.path);
  }

  void _moveAdditionalPhoto(int index, int delta) {
    final next = index + delta;
    if (index < 0 ||
        index >= widget.site.additionalPhotos.length ||
        next < 0 ||
        next >= widget.site.additionalPhotos.length) {
      return;
    }
    setState(() {
      final photo = widget.site.additionalPhotos.removeAt(index);
      widget.site.additionalPhotos.insert(next, photo);
    });
  }

  void _handleAddressChanged(String value) {
    final nextAddress = value.trim();
    final addressChanged = nextAddress != widget.site.address;
    if (!addressChanged) return;

    setState(() {
      widget.site.address = nextAddress;
      // A manual map is independent of the typed address: keep it intact.
      // Automatic map data is stale after an address edit, so do not export
      // it as the current location; keep its image for reference/replacement.
      if (widget.site.mapRendererVersion != 2) {
        widget.site.mapRendererVersion = 0;
        widget.site.mapLongitude = null;
        widget.site.mapLatitude = null;
        widget.site.mapMatchedAddress = '';
      }
    });
  }

  Future<void> _checkMapServer() async {
    final key = await KakaoMapService.loadJavaScriptKey();
    if (!mounted) return;
    _showMessage(key == null
      ? '카카오 JavaScript 키가 없습니다. 「주소로 위치도 만들기」를 눌러 키를 등록하세요.'
      : '카카오 JavaScript 키가 등록되어 있습니다. 위성도 화면에서 실제 지도 로딩을 확인해 주세요.');
  }

  Future<void> _pickManualLocationMap() async {
    try {
      final path = await PhotoStorage.pickAndSave(
          source: ImageSource.gallery, siteId: widget.site.id, slot: 1);
      if (path == null) return;
      if (!mounted) {
        await PhotoStorage.deleteManaged(path);
        return;
      }
      final oldPath = widget.site.photo1Path;
      setState(() {
        widget.site
          ..photo1Path = path
          ..photo1Caption = '위치도'
          ..mapRendererVersion = 2
          ..mapLongitude = null
          ..mapLatitude = null
          ..mapMatchedAddress = '';
        photo1Caption.text = '위치도';
      });
      if (oldPath.isNotEmpty && oldPath != path) {
        await PhotoStorage.deleteManaged(oldPath);
      }
      _showMessage('위치도 이미지가 등록되었습니다. 조사 저장을 눌러 확정하세요.');
    } catch (error) {
      if (mounted) _showMessage('위치도 이미지 등록 실패: ${_cleanError(error)}');
    }
  }

  Future<void> _changeMapStyle(String selected) async {
    final nextStyle = selected == 'SKYVIEW' ? 'SKYVIEW' : 'HYBRID';
    if (nextStyle == widget.site.mapStyle) return;

    final previousStyle = widget.site.mapStyle;
    final longitude = widget.site.mapLongitude;
    final latitude = widget.site.mapLatitude;
    setState(() => widget.site.mapStyle = nextStyle);

    if (longitude == null || latitude == null) return;
    final updated = await _refreshLocationMap(
      longitude: longitude,
      latitude: latitude,
      zoomLevel: widget.site.mapZoomLevel,
    );
    if (!updated && mounted) {
      setState(() => widget.site.mapStyle = previousStyle);
    }
  }

  Future<void> _createLocationMapFromAddress() async {
    FocusScope.of(context).unfocus();
    final query = address.text.trim();
    if (query.isEmpty) {
      _showMessage('지번주소 또는 도로명주소를 먼저 입력해 주세요.');
      return;
    }
    setState(() => _mapBusy = true);
    try {
      await _downloadMap(
        longitude: null,
        latitude: null,
        zoomLevel: widget.site.mapZoomLevel,
        matchedAddress: query,
        lookupAddress: query,
      );
    } catch (e) {
      if (mounted) _showMessage('카카오 위치도를 만들지 못했습니다: ${_cleanError(e)}');
    } finally {
      if (mounted) setState(() => _mapBusy = false);
    }
  }

  Future<void> _changeMapZoom(int delta) async {
    final longitude = widget.site.mapLongitude;
    final latitude = widget.site.mapLatitude;
    if (longitude == null || latitude == null) return;
    final next = (widget.site.mapZoomLevel + delta).clamp(0, 14).toInt();
    await _refreshLocationMap(
      longitude: longitude,
      latitude: latitude,
      zoomLevel: next,
    );
  }

  Future<void> _adjustMapLocation() async {
    final longitude = widget.site.mapLongitude;
    final latitude = widget.site.mapLatitude;
    if (longitude == null || latitude == null) return;

    var tempLongitude = longitude;
    var tempLatitude = latitude;
    var step = 0.0001;
    final result = await showDialog<_AdjustedCoordinate>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('위치 미세조정'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${tempLatitude.toStringAsFixed(6)}, '
                '${tempLongitude.toStringAsFixed(6)}',
              ),
              const SizedBox(height: 12),
              SegmentedButton<double>(
                segments: const [
                  ButtonSegment(value: 0.0001, label: Text('약 10m')),
                  ButtonSegment(value: 0.0005, label: Text('약 50m')),
                ],
                selected: {step},
                onSelectionChanged: (value) =>
                    setDialogState(() => step = value.first),
              ),
              const SizedBox(height: 12),
              IconButton.filledTonal(
                tooltip: '북쪽',
                onPressed: () => setDialogState(() => tempLatitude += step),
                icon: const Icon(Icons.keyboard_arrow_up),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    tooltip: '서쪽',
                    onPressed: () =>
                        setDialogState(() => tempLongitude -= step),
                    icon: const Icon(Icons.keyboard_arrow_left),
                  ),
                  const SizedBox(width: 28),
                  IconButton.filledTonal(
                    tooltip: '동쪽',
                    onPressed: () =>
                        setDialogState(() => tempLongitude += step),
                    icon: const Icon(Icons.keyboard_arrow_right),
                  ),
                ],
              ),
              IconButton.filledTonal(
                tooltip: '남쪽',
                onPressed: () => setDialogState(() => tempLatitude -= step),
                icon: const Icon(Icons.keyboard_arrow_down),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                _AdjustedCoordinate(tempLongitude, tempLatitude),
              ),
              child: const Text('적용'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    await _refreshLocationMap(
      longitude: result.longitude,
      latitude: result.latitude,
      zoomLevel: widget.site.mapZoomLevel,
    );
  }

  Future<bool> _refreshLocationMap({
    required double longitude,
    required double latitude,
    required int zoomLevel,
  }) async {
    setState(() => _mapBusy = true);
    try {
      return await _downloadMap(
        longitude: longitude,
        latitude: latitude,
        zoomLevel: zoomLevel,
        matchedAddress: widget.site.mapMatchedAddress,
      );
    } catch (e) {
      if (mounted) {
        _showMessage('위치도를 갱신하지 못했습니다: ${_cleanError(e)}');
      }
      return false;
    } finally {
      if (mounted) setState(() => _mapBusy = false);
    }
  }

  Future<bool> _downloadMap({
    double? longitude,
    double? latitude,
    required int zoomLevel,
    required String matchedAddress,
    String lookupAddress = '',
  }) async {
    final result = await Navigator.push<KakaoSatelliteMapResult>(
      context,
      MaterialPageRoute(builder: (context) => KakaoSatelliteMapPage(
        address: lookupAddress.isEmpty ? matchedAddress : lookupAddress,
        longitude: longitude,
        latitude: latitude,
        zoomLevel: zoomLevel.clamp(1, 14).toInt(),
        mapStyle: widget.site.mapStyle,
      )),
    );
    if (!mounted || result == null) return false;
    final oldPath = widget.site.photo1Path;
    final path = await PhotoStorage.saveBytes(
      result.imageBytes,
      siteId: widget.site.id,
      slot: 1,
    );
    if (!mounted) {
      await PhotoStorage.deleteManaged(path);
      return false;
    }
    setState(() {
      widget.site
        ..photo1Path = path
        ..photo1Caption = '위치도'
        ..mapLongitude = result.longitude
        ..mapLatitude = result.latitude
        ..mapZoomLevel = result.zoomLevel
        ..mapMatchedAddress = result.matchedAddress
        ..mapRendererVersion = 1;
      photo1Caption.text = widget.site.photo1Caption;
    });
    if (oldPath.isNotEmpty && oldPath != path) {
      await PhotoStorage.deleteManaged(oldPath);
    }
    return true;
  }

  Future<void> _pickPhoto(int slot, ImageSource source) async {
    try {
      final oldPath = widget.site.photo2Path;
      final path = await PhotoStorage.pickAndSave(
        source: source,
        siteId: widget.site.id,
        slot: 2,
      );
      if (path == null) return;
      if (!mounted) {
        await PhotoStorage.deleteManaged(path);
        return;
      }
      setState(() => widget.site.photo2Path = path);
      if (oldPath.isNotEmpty && oldPath != path) {
        await PhotoStorage.deleteManaged(oldPath);
      }
    } catch (e) {
      if (!mounted) return;
      _showMessage('사진을 저장하지 못했습니다: ${_cleanError(e)}');
    }
  }

  Future<void> _removePhoto(int slot) async {
    final oldPath = slot == 1 ? widget.site.photo1Path : widget.site.photo2Path;
    setState(() {
      if (slot == 1) {
        widget.site
          ..photo1Path = ''
          ..mapLongitude = null
          ..mapLatitude = null
          ..mapMatchedAddress = ''
          ..mapRendererVersion = 0;
      } else {
        widget.site.photo2Path = '';
      }
    });
    await PhotoStorage.deleteManaged(oldPath);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _cleanError(Object error) {
    final text = error.toString();
    return text
        .replaceFirst('FormatException: ', '')
        .replaceFirst('Exception: ', '');
  }

  void _save() {
    if (widget.site.usesDiameterSpecification) {
      widget.site.diameterSpec = _normalizeDiameterSpec(
        diameter.text,
        fallbackMeters: widget.site.widthM,
      );
      final meters = _diameterSpecToMeters(widget.site.diameterSpec);
      if (meters > 0) widget.site.widthM = meters;
      widget.site.pipeLengthM =
          double.tryParse(pipeLength.text.trim()) ?? 0;
    } else {
      widget.site
        ..widthM = _dimensionInputToMeters(width.text)
        ..heightM = _dimensionInputToMeters(height.text);
    }

    final rawHoist =
        double.tryParse(hoist.text.trim()) ?? widget.site.hoistCapacityTon;
    final dimensionHoist = SteelQuantityCalculator.defaultHoistCapacity(
      widget.site,
    );
    final double normalizedHoist = widget.site.usesGateRepairScope
        ? dimensionHoist
        : (rawHoist <= 0.5
            ? 0.5
            : (rawHoist <= 0.8 ? 0.8 : (rawHoist < 1 ? 1.0 : rawHoist)));

    if (widget.site.usesDredgingDimensions) {
      widget.site
        ..actionPlan = '준설'
        ..includeDemolition = false;
    }

    widget.site
      ..locationNo = no.text.trim()
      ..facilityName = name.text.trim()
      ..address = address.text.trim()
      ..customEquipmentItem = customEquipment.text.trim()
      ..quantity = int.tryParse(qty.text) ?? 1
      ..hoistType = '렉크형'
      ..hoistCapacityTon = normalizedHoist
      ..pumpPowerKw = double.tryParse(pumpPower.text.trim()) ?? 0
      ..pumpPoleCount = int.tryParse(pumpPole.text.trim()) ?? 0
      ..pumpFlowM3min = double.tryParse(pumpFlow.text.trim()) ?? 0
      ..pumpHeadM = double.tryParse(pumpHead.text.trim()) ?? 0
      ..conveyorLengthM = double.tryParse(conveyorLength.text.trim()) ?? 0
      ..conveyorPowerKw = double.tryParse(conveyorPower.text.trim()) ?? 0
      ..levelGaugeRangeM = double.tryParse(levelGaugeRange.text.trim()) ?? widget.site.levelGaugeRangeM
      ..gateSealUnitWeightKgM = double.tryParse(gateSealUnitWeight.text.trim()) ?? 0
      ..equipmentWeightTon = double.tryParse(equipmentWeight.text.trim()) ?? 0
      ..wireRopeDiameterMm = double.tryParse(wireRopeDiameter.text.trim()) ?? 0
      ..wireRopeLengthM = double.tryParse(wireRopeLength.text.trim()) ?? 0
      ..gateCustomRepairComponent = gateCustomRepair.text.trim()
      ..stationCustomRepairComponent = stationCustomRepair.text.trim()
      ..inspectionDetails = inspectionDetails.text.trim()
      ..guardian = guardian.text.trim()
      ..complainant = complainant.text.trim()
      ..repairOpinion = opinion.text.trim()
      ..notes = notes.text.trim()
      ..photo1Caption = '위치도'
      ..photo2Caption = photo2Caption.text.trim()
      ..channelLengthM =
          double.tryParse(channelLength.text.trim()) ?? 0
      ..syncTemplateTypeFromSelection();
    Navigator.pop(context, true);
  }
}

class _AdjustedCoordinate {
  const _AdjustedCoordinate(this.longitude, this.latitude);
  final double longitude;
  final double latitude;
}

Widget _field(
  TextEditingController c,
  String label, {
  int maxLines = 1,
  TextInputType? keyboardType,
  ValueChanged<String>? onChanged,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: TextField(
    controller: c,
    maxLines: maxLines,
    keyboardType: keyboardType,
    onChanged: onChanged,
    decoration: InputDecoration(labelText: label),
  ),
);

Future<void> _addCostCategoryItemIntoProject({
  required BuildContext context,
  required Project project,
  required String locationNo,
  required String siteId,
  required String initialQuery,
  required CatalogSearchMode mode,
  required String costCategory,
  required Future<void> Function() onSaved,
}) async {
  final picked = await Navigator.push<PriceCatalogEntry>(
    context,
    MaterialPageRoute(
      builder: (_) => PriceCatalogPickerPage(
        initialQuery: initialQuery,
        initialMode: mode,
        allowDirectEntry: true,
      ),
    ),
  );
  if (picked == null || !context.mounted) return;
  if (picked.id == PriceCatalogPickerPage.directEntryId) {
    await _addDirectCostItemIntoProject(
      context: context,
      project: project,
      locationNo: locationNo,
      siteId: siteId,
      costCategory: costCategory,
      onSaved: onSaved,
    );
    return;
  }
  project.estimateInitialized = true;
  project.estimateEngineVersion = EstimateService.currentEngineVersion;
  final mat = mode == CatalogSearchMode.material
      ? (picked.material > 0 ? picked.material : picked.total)
      : picked.material;
  final lab = mode == CatalogSearchMode.labor
      ? (picked.labor > 0 ? picked.labor : picked.total)
      : picked.labor;
  final exp = mode == CatalogSearchMode.expense
      ? (picked.expense > 0 ? picked.expense : picked.total)
      : picked.expense;
  final total = picked.total > 0 ? picked.total : (mat + lab + exp);
  final created = EstimateItem(
    id: DateTime.now().microsecondsSinceEpoch.toString(),
    siteId: siteId,
    locationNo: locationNo,
    category: costCategory,
    name: picked.name,
    spec: picked.effectiveSpec,
    unit: picked.unit.isEmpty ? '식' : picked.unit,
    quantity: 1,
    unitPrice: total,
    materialUnitPrice: mat,
    laborUnitPrice: lab,
    expenseUnitPrice: exp,
    catalogId: picked.id,
    priceCode: picked.code,
    priceSource: picked.source,
    priceDate: picked.date,
    autoMatched: false,
    matchReason: '$costCategory 검색 선택',
  );
  project.estimateItems.add(created);
  await onSaved();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('[$costCategory] ${created.name} 항목을 추가했습니다.')),
  );
}

Future<void> _addDirectCostItemIntoProject({
  required BuildContext context,
  required Project project,
  required String locationNo,
  required String siteId,
  required String costCategory,
  required Future<void> Function() onSaved,
}) async {
  final nameCtrl = TextEditingController();
  final specCtrl = TextEditingController();
  final unitCtrl = TextEditingController(text: '식');
  final qtyCtrl = TextEditingController(text: '1');
  final priceCtrl = TextEditingController();
  var selectedCat = costCategory;
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => _OwnedControllersScope(
      controllers: [nameCtrl, specCtrl, unitCtrl, qtyCtrl, priceCtrl],
      child: StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('$selectedCat 직접 입력'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedCat,
                  decoration: const InputDecoration(labelText: '비목 구분'),
                  items: const ['재료비', '노무비', '경비', '기타']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => selectedCat = v);
                  },
                ),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: '품명 (필수)'),
                ),
                TextField(
                  controller: specCtrl,
                  decoration: const InputDecoration(labelText: '규격 (예: 2.2kW, D300)'),
                ),
                TextField(
                  controller: unitCtrl,
                  decoration: const InputDecoration(labelText: '단위'),
                ),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: '수량'),
                ),
                TextField(
                  controller: priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: '단가 (원)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('추가'),
            ),
          ],
        ),
      ),
    ),
  );
  if (saved != true || !context.mounted) return;
  final qty = double.tryParse(qtyCtrl.text.trim()) ?? 1;
  final price = double.tryParse(priceCtrl.text.trim()) ?? 0;
  project.estimateInitialized = true;
  project.estimateEngineVersion = EstimateService.currentEngineVersion;
  project.estimateItems.add(
    EstimateItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      siteId: siteId,
      locationNo: locationNo,
      category: selectedCat,
      name: nameCtrl.text.trim(),
      spec: specCtrl.text.trim(),
      unit: unitCtrl.text.trim().isEmpty ? '식' : unitCtrl.text.trim(),
      quantity: qty > 0 ? qty : 1,
      unitPrice: price,
      materialUnitPrice: selectedCat == '재료비' ? price : 0,
      laborUnitPrice: selectedCat == '노무비' ? price : 0,
      expenseUnitPrice: selectedCat == '경비' ? price : 0,
      priceSource: '사용자 직접입력',
      autoMatched: false,
      matchReason: '$selectedCat 직접입력',
    ),
  );
  await onSaved();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('[$selectedCat] ${nameCtrl.text.trim()} 항목을 추가했습니다.')),
  );
}

Future<void> _editEstimateItemDialog({
  required BuildContext context,
  required Project project,
  required EstimateItem item,
  required Future<void> Function() onSaved,
}) async {
  final nameCtrl = TextEditingController(text: item.name);
  final specCtrl = TextEditingController(text: item.spec);
  final unitCtrl = TextEditingController(text: item.unit);
  final qtyCtrl = TextEditingController(text: item.quantity.toString());
  final priceCtrl = TextEditingController(
    text: item.effectiveUnitPrice.toStringAsFixed(0),
  );
  var selectedCat = const ['재료비', '노무비', '경비', '기타'].contains(item.category)
      ? item.category
      : '기타';
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => _OwnedControllersScope(
      controllers: [nameCtrl, specCtrl, unitCtrl, qtyCtrl, priceCtrl],
      child: StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('내역 항목 수정'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedCat,
                  decoration: const InputDecoration(labelText: '비목 구분'),
                  items: const ['재료비', '노무비', '경비', '기타']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => selectedCat = v);
                  },
                ),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: '품명'),
                ),
                TextField(
                  controller: specCtrl,
                  decoration: const InputDecoration(labelText: '규격'),
                ),
                TextField(
                  controller: unitCtrl,
                  decoration: const InputDecoration(labelText: '단위'),
                ),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: '수량'),
                ),
                TextField(
                  controller: priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: '단가 (원)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    ),
  );
  if (saved != true || !context.mounted) return;
  final qty = double.tryParse(qtyCtrl.text.trim()) ?? item.quantity;
  final price = double.tryParse(priceCtrl.text.trim()) ?? item.effectiveUnitPrice;
  item.category = selectedCat;
  item.name = nameCtrl.text.trim().isEmpty ? item.name : nameCtrl.text.trim();
  item.spec = specCtrl.text.trim();
  item.unit = unitCtrl.text.trim().isEmpty ? item.unit : unitCtrl.text.trim();
  item.quantity = qty > 0 ? qty : item.quantity;
  item.unitPrice = price;
  if (selectedCat == '재료비') {
    item.materialUnitPrice = price;
    item.laborUnitPrice = 0;
    item.expenseUnitPrice = 0;
  } else if (selectedCat == '노무비') {
    item.materialUnitPrice = 0;
    item.laborUnitPrice = price;
    item.expenseUnitPrice = 0;
  } else if (selectedCat == '경비') {
    item.materialUnitPrice = 0;
    item.laborUnitPrice = 0;
    item.expenseUnitPrice = price;
  }
  await onSaved();
}

Future<void> _pickCatalogItemIntoProject({
  required BuildContext context,
  required Project project,
  required String locationNo,
  required String siteId,
  required String initialQuery,
  required Future<void> Function() onSaved,
}) async {
  final picked = await Navigator.push<PriceCatalogEntry>(
    context,
    MaterialPageRoute(
      builder: (_) => PriceCatalogPickerPage(initialQuery: initialQuery),
    ),
  );
  if (picked == null || !context.mounted) return;
  project.estimateInitialized = true;
  project.estimateEngineVersion = EstimateService.currentEngineVersion;
  project.estimateItems.add(
    EstimateItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      siteId: siteId,
      locationNo: locationNo,
      category: picked.domain.isEmpty ? '기계설비' : picked.domain,
      name: picked.name,
      spec: picked.spec,
      unit: picked.unit,
      quantity: 1,
      unitPrice: picked.total > 0
          ? picked.total
          : (picked.material + picked.labor + picked.expense),
      materialUnitPrice: picked.material,
      laborUnitPrice: picked.labor,
      expenseUnitPrice: picked.expense,
      catalogId: picked.id,
      priceCode: picked.code,
      priceSource: picked.source,
      priceDate: picked.date,
      autoMatched: false,
      matchReason: '사용자 직접 품셈·단가 선택',
    ),
  );
  await onSaved();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('${picked.name} 품을 내역에 추가했습니다.')),
  );
}

Future<void> _editSupplementaryItemInProject({
  required BuildContext context,
  required Project project,
  required String locationNo,
  required String siteId,
  required String itemName,
  required String defaultUnit,
  required Future<void> Function() onSaved,
}) async {
  final existing = project.estimateItems.cast<EstimateItem?>().firstWhere(
    (e) => e?.locationNo == locationNo && e?.name == itemName,
    orElse: () => null,
  );
  final qty = TextEditingController(
    text: existing != null ? existing.quantity.toString() : '1',
  );
  final unit = TextEditingController(
    text: existing?.unit.isNotEmpty == true ? existing!.unit : defaultUnit,
  );
  final price = TextEditingController(
    text: existing != null ? existing.effectiveUnitPrice.toStringAsFixed(0) : '',
  );
  final source = TextEditingController(
    text: existing?.priceSource ?? '',
  );
  final result = await showDialog<Map<String, String>>(
    context: context,
    builder: (ctx) => _OwnedControllersScope(
      controllers: [qty, unit, price, source],
      child: AlertDialog(
        title: Text('$itemName ${existing == null ? '추가' : '수정'}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showCatalogQuickSearch(
                    ctx,
                    initialQuery: itemName,
                  );
                  if (picked == null || !ctx.mounted) return;
                  final total = picked.total > 0
                      ? picked.total
                      : (picked.material + picked.labor + picked.expense);
                  unit.text = picked.unit.isEmpty ? defaultUnit : picked.unit;
                  price.text = total.toStringAsFixed(0);
                  source.text = '${picked.source} / ${picked.code.isEmpty ? picked.name : picked.code}';
                },
                icon: const Icon(Icons.search),
                label: const Text('2026 설계단가·품셈 검색 반영'),
              ),
              TextField(
                controller: qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '수량'),
              ),
              TextField(
                controller: unit,
                decoration: const InputDecoration(labelText: '단위'),
              ),
              TextField(
                controller: price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '단가 (원)'),
              ),
              TextField(
                controller: source,
                decoration: const InputDecoration(labelText: '적용 근거 / 출처'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, {
              'qty': qty.text.trim(),
              'unit': unit.text.trim(),
              'price': price.text.trim(),
              'source': source.text.trim(),
            }),
            child: const Text('저장'),
          ),
        ],
      ),
    ),
  );
  if (result == null || !context.mounted) return;
  final parsedQty = double.tryParse(result['qty'] ?? '');
  final parsedPrice = double.tryParse(result['price'] ?? '');
  if (parsedQty == null || !parsedQty.isFinite || parsedQty <= 0) return;
  final effectivePrice =
      (parsedPrice != null && parsedPrice.isFinite && parsedPrice >= 0)
          ? parsedPrice
          : 0.0;
  project.estimateInitialized = true;
  project.estimateEngineVersion = EstimateService.currentEngineVersion;
  if (existing != null) {
    existing.quantity = parsedQty;
    existing.unit = (result['unit'] ?? '').isEmpty ? defaultUnit : result['unit']!;
    existing.unitPrice = effectivePrice;
    existing.expenseUnitPrice = effectivePrice;
    existing.materialUnitPrice = 0;
    existing.laborUnitPrice = 0;
    existing.priceSource = result['source'] ?? '';
  } else {
    project.estimateItems.add(
      EstimateItem(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        siteId: siteId,
        locationNo: locationNo,
        category: '부대공종',
        name: itemName,
        spec: itemName,
        unit: (result['unit'] ?? '').isEmpty ? defaultUnit : result['unit']!,
        quantity: parsedQty,
        unitPrice: effectivePrice,
        expenseUnitPrice: effectivePrice,
        priceSource: result['source'] ?? '',
        matchReason: '사용자 직접 부대품 추가',
      ),
    );
  }
  await onSaved();
}

class _OwnedControllersScope extends StatefulWidget {
  const _OwnedControllersScope({
    required this.controllers,
    required this.child,
  });

  final List<ChangeNotifier> controllers;
  final Widget child;

  @override
  State<_OwnedControllersScope> createState() => _OwnedControllersScopeState();
}

class _OwnedControllersScopeState extends State<_OwnedControllersScope> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<String?> _textDialog(
  BuildContext context,
  String title,
  String label,
) async {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => _OwnedControllersScope(
      controllers: [c],
      child: AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, c.text),
            child: const Text('생성'),
          ),
        ],
      ),
    ),
  );
}

void _showReport(BuildContext context, Project p) {
  final text = buildReport(p);
  _preview(context, '출장복명서 미리보기', text);
}

void _showSiteBoq(BuildContext context, SiteRecord s) {
  final lines = BoqRuleEngine.create(s)
      .map((e) => '${e.category}\t${e.name}\t${e.spec}\t${e.unit}\t${e.qty}')
      .join('\n');
  _preview(context, '${s.locationNo} 내역', '구분\t품명\t규격\t단위\t수량\n$lines');
}

void _preview(BuildContext context, String title, String text) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      builder: (context, controller) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SelectableText(text),
            ],
          ),
        ),
      ),
    ),
  );
}

String buildReport(Project p) {
  final b = StringBuffer();
  b.writeln('출장복명서');
  b.writeln();
  b.writeln('출장 용무 : ${p.purpose}');
  b.writeln('출장 기일 : ${DateFormat('yyyy. MM. dd.').format(p.tripDate)}');
  b.writeln('출 장 지 : ${p.area}');
  b.writeln('출장내용 : ${p.title}');
  b.writeln('보고자 : ${p.reporter}');
  b.writeln();
  b.writeln('점검사항');
  for (final s in p.sites) {
    b.writeln('--------------------------------------------------');
    b.writeln('${s.locationNo} / ${s.facilityName}');
    b.writeln('조사위치 : ${s.locationNo}');
    b.writeln('주소 : ${s.address.isEmpty ? '추후 입력' : s.address}');
    b.writeln('시설 분류 : ${s.effectiveFacilityCategory}');
    b.writeln('설비 분류 : ${s.effectiveEquipmentGroup}');
    b.writeln('세부 품목 : ${s.effectiveEquipmentItem}');
    b.writeln('규격 : ${s.reportSpecification}');
    if (s.usesGateRepairScope) {
      b.writeln('조사재질 : ${s.gateSurveyMaterial}');
      b.writeln('보수재질 : ${s.gateRepairMaterial}');
    }
    if (s.usesGateDimensions) {
      b.writeln('권양기 : ${s.hoistCapacityTon}톤');
    }
    b.writeln('동작여부 : ${s.operationStatus}');
    b.writeln('수밀상태 : ${s.waterTightness}');
    if ((s.isPumpEquipment || s.usesValveDrive) && s.valveSealStatus != '미점검') {
      b.writeln('밸브 지수 : ${s.valveSealStatus}');
    }
    if (s.isPumpEquipment && s.vacuumPumpStatus != '미점검') {
      b.writeln('진공펌프 진공 : ${s.vacuumPumpStatus}');
    }
    b.writeln('긴급여부 : ${s.urgency ? '○' : '×'}');
    b.writeln('감시원 : ${s.guardian}');
    b.writeln('민원인 : ${s.complainant}');
    b.writeln('보수의견 : ${s.repairOpinion}');
  }
  b.writeln();
  b.writeln('종합 검토의견 : ${p.summary}');
  b.writeln('붙임 사진대장  끝.');
  return b.toString();
}

String buildBoq(Project p) {
  final b = StringBuffer('위치\t구분\t품명\t규격\t단위\t수량\t단가\t금액\t비고\n');
  for (final item in EstimateService.effective(p)) {
    b.writeln(
      '${item.locationNo}\t${item.category}\t${item.name}\t${item.spec}\t'
      '${item.unit}\t${item.quantity}\t${item.effectiveUnitPrice}\t${item.amount}\t${item.remark}',
    );
  }
  b.writeln('합계\t\t\t\t\t\t\t${EstimateService.total(p)}');
  return b.toString();
}
