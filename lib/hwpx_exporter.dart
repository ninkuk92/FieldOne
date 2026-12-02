import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:xml/xml.dart';

import 'main.dart' show Project, SiteRecord;
import 'photo_storage.dart';

class _PhotoPart {
  const _PhotoPart({
    required this.id,
    required this.path,
    required this.bytes,
  });

  final String id;
  final String path;
  final Uint8List bytes;
}

class GeneratedHwpxFile {
  const GeneratedHwpxFile({
    required this.path,
    required this.fileName,
    required this.bytes,
  });

  final String path;
  final String fileName;
  final Uint8List bytes;
}

class HwpxExporter {
  static const String mimeType = 'application/hwp+zip';
  static const String _mimetype = mimeType;

  static const Map<String, String> _templateAssets = {
    '양수장_펌프': 'assets/hwpx/pump.hwpx',
    '양수장_밸브·관로': 'assets/hwpx/valve_pipe.hwpx',
    '용배수로_제수문·방수문': 'assets/hwpx/gate.hwpx',
    '용배수로_스크린': 'assets/hwpx/screen.hwpx',
    '보_배사문': 'assets/hwpx/weir_gate.hwpx',
    '보_전동수문': 'assets/hwpx/electric_weir.hwpx',
    '기타_철구조물': 'assets/hwpx/steel.hwpx',
  };

  static const Map<String, String> _templateReportLabels = {
    '양수장_펌프': '양수장_펌프',
    '양수장_밸브·관로': '양수장_밸브,관로',
    '용배수로_제수문·방수문': '용배수로_제수문,방수문',
    '용배수로_스크린': '용배수로_스크린',
    '보_배사문': '보_배사문',
    '보_전동수문': '보_전동보',
    '기타_철구조물': '철구조물',
  };

  /// Returns report-page batches without mutating any surveyed equipment.
  /// R01 preserves legacy location-number grouping. R02 prints each site
  /// with five brief inspection items. R03 groups across
  /// locations and caps each inspection table at six equipment rows to keep
  /// the original approval block from overflowing a page. The order of
  /// facilities and associated photograph pages is preserved.
  static List<List<SiteRecord>> planReportGroups(Project project) {
    if (project.reportTemplateId == 'R02') {
      return <List<SiteRecord>>[for (final site in project.sites) <SiteRecord>[site]];
    }
    if (project.reportTemplateId == 'R03') {
      if (project.sites.length < 2) {
        throw StateError('R03 다수시설 복명서는 조사 시설을 2건 이상 등록해야 합니다.');
      }
      const pageSize = 6;
      final result = <List<SiteRecord>>[];
      var start = 0;
      while (start < project.sites.length) {
        final remaining = project.sites.length - start;
        // Avoid a final single-item batch, which would revert to the
        // original 4-column facility-specific inspection grid.
        final count = remaining == pageSize + 1
            ? pageSize - 1
            : remaining < pageSize ? remaining : pageSize;
        result.add(project.sites.sublist(start, start + count));
        start += count;
      }
      return result;
    }

    final grouped = <String, List<SiteRecord>>{};
    for (final site in project.sites) {
      final location = site.locationNo.trim();
      final key = location.isEmpty ? site.id : location;
      grouped.putIfAbsent(key, () => <SiteRecord>[]).add(site);
    }
    return grouped.values.toList(growable: false);
  }

  /// Builds one HWPX file per project. R01 uses the facility-specific original
  /// form. R03 uses the existing multi-equipment 7-column inspection layout.
  static Future<Uint8List> build(Project project) async {
    if (project.sites.isEmpty) {
      throw StateError('조사 위치를 먼저 추가해 주세요.');
    }

    final sections = <String>[];
    final photos = <_PhotoPart>[];

    // The package-level metadata/header is identical across the supplied forms,
    // so keep the pump package as the HWPX container base.  The visible section
    // XML, however, must come from the form that matches each facility type.
    // Using one pump section for every site drops gate/weir width-height fields.
    final source = await _loadTemplate('양수장_펌프');
    final sectionXmlCache = <String, String>{};

    Future<String> sectionXmlFor(SiteRecord site) async {
      final facilityType = _templateAssets.containsKey(site.facilityType)
          ? site.facilityType
          : '기타_철구조물';
      final cached = sectionXmlCache[facilityType];
      if (cached != null) return cached;

      final template = await _loadTemplate(facilityType);
      final sectionFile = _fileByName(template, 'Contents/section0.xml');
      final value = utf8.decode(_contentBytes(sectionFile));
      sectionXmlCache[facilityType] = value;
      return value;
    }

    final groups = planReportGroups(project);

    Future<void> appendPhotoPage({
      required SiteRecord site,
      required String topPath,
      required String bottomPath,
      required String topCaption,
      required String bottomCaption,
      required bool hasBottomPhoto,
      bool blankTopWhenMissing = false,
    }) async {
      final sectionIndex = sections.length;
      final topPhotoId = 'photo${sectionIndex}_1';
      final bottomPhotoId = 'photo${sectionIndex}_2';
      photos
        ..add(
          _PhotoPart(
            id: topPhotoId,
            path: 'BinData/$topPhotoId.jpg',
            bytes: await _readPhotoBytes(
              topPath,
              1,
              blankWhenMissing: blankTopWhenMissing,
            ),
          ),
        )
        ..add(
          _PhotoPart(
            id: bottomPhotoId,
            path: 'BinData/$bottomPhotoId.jpg',
            bytes: await _readPhotoBytes(
              bottomPath,
              2,
              blankWhenMissing: !hasBottomPhoto,
            ),
          ),
        );
      final photoSectionXml = await sectionXmlFor(site);
      sections.add(
        _fillPhotoOnlySection(
          photoSectionXml,
          project,
          site,
          topCaption: topCaption,
          bottomCaption: bottomCaption,
          hasBottomPhoto: hasBottomPhoto,
          firstPhotoId: topPhotoId,
          secondPhotoId: bottomPhotoId,
        ),
      );
    }

    for (final group in groups) {
      final firstSite = group.first;
      final mainSectionIndex = sections.length;
      final firstPhotoId = 'photo${mainSectionIndex}_1';
      final secondPhotoId = 'photo${mainSectionIndex}_2';
      photos
        ..add(
          _PhotoPart(
            id: firstPhotoId,
            path: 'BinData/$firstPhotoId.jpg',
            bytes: await _readPhotoBytes(
              firstSite.photo1Path,
              1,
              blankWhenMissing: !firstSite.hasCurrentSatelliteMap,
            ),
          ),
        )
        ..add(
          _PhotoPart(
            id: secondPhotoId,
            path: 'BinData/$secondPhotoId.jpg',
            bytes: await _readPhotoBytes(firstSite.photo2Path, 2),
          ),
        );
      final groupSectionXml = await sectionXmlFor(firstSite);
      final baseSection = _fillSection(
        groupSectionXml,
        project,
        firstSite,
        firstPhotoId: firstPhotoId,
        secondPhotoId: secondPhotoId,
      );
      final reportSection = _fillSurveyGroupSection(
        baseSection,
        group,
        preservePeopleRows: project.reportTemplateId == 'R02',
      );
      final selectedReport = project.reportTemplateId == 'R02'
          ? simplifyR02InspectionSection(reportSection, firstSite)
          : reportSection;
      final approvedReport = _applyR01ApprovalSettings(selectedReport, project);
      sections.add(_ensureReportStartsOnFirstPage(approvedReport));

      for (var photoIndex = 0;
          photoIndex < firstSite.additionalPhotos.length;
          photoIndex += 2) {
        final topPhoto = firstSite.additionalPhotos[photoIndex];
        final bottomPhoto = photoIndex + 1 < firstSite.additionalPhotos.length
            ? firstSite.additionalPhotos[photoIndex + 1]
            : null;
        await appendPhotoPage(
          site: firstSite,
          topPath: topPhoto.path,
          bottomPath: bottomPhoto?.path ?? '',
          topCaption: topPhoto.caption,
          bottomCaption: bottomPhoto?.caption ?? '',
          hasBottomPhoto: bottomPhoto != null,
        );
      }

      for (final site in group.skip(1)) {
        await appendPhotoPage(
          site: site,
          topPath: site.photo1Path,
          bottomPath: site.photo2Path,
          topCaption: site.photo1Caption.trim().isEmpty
              ? '위치도'
              : site.photo1Caption.trim(),
          bottomCaption: site.photo2Caption.trim(),
          hasBottomPhoto: true,
          blankTopWhenMissing: !site.hasCurrentSatelliteMap,
        );
        for (var photoIndex = 0;
            photoIndex < site.additionalPhotos.length;
            photoIndex += 2) {
          final topPhoto = site.additionalPhotos[photoIndex];
          final bottomPhoto = photoIndex + 1 < site.additionalPhotos.length
              ? site.additionalPhotos[photoIndex + 1]
              : null;
          await appendPhotoPage(
            site: site,
            topPath: topPhoto.path,
            bottomPath: bottomPhoto?.path ?? '',
            topCaption: topPhoto.caption,
            bottomCaption: bottomPhoto?.caption ?? '',
            hasBottomPhoto: bottomPhoto != null,
          );
        }
      }
    }

    final output = Archive();

    // HWPX requires mimetype as the first, uncompressed ZIP entry.
    final mimeBytes = utf8.encode(_mimetype);
    output.addFile(
      ArchiveFile.noCompress('mimetype', mimeBytes.length, mimeBytes),
    );

    for (final file in source.files) {
      if (!file.isFile || file.name == 'mimetype') continue;
      if (RegExp(r'^Contents/section\d+\.xml$').hasMatch(file.name)) continue;
      if (file.name.startsWith('BinData/')) continue;

      final original = _contentBytes(file);
      late final List<int> bytes;
      switch (file.name) {
        case 'Contents/header.xml':
          bytes = utf8.encode(
            _updateHeaderXml(
              utf8.decode(original),
              sections.length,
            ),
          );
          break;
        case 'Contents/content.hpf':
          bytes = utf8.encode(
            _updateContentHpf(
              utf8.decode(original),
              project,
              sections.length,
              photos,
            ),
          );
          break;
        case 'META-INF/container.rdf':
          bytes = utf8.encode(
            _updateContainerRdf(utf8.decode(original), sections.length),
          );
          break;
        case 'Preview/PrvText.txt':
          bytes = utf8.encode(_buildPreviewText(project));
          break;
        default:
          bytes = original;
      }
      output.addFile(ArchiveFile(file.name, bytes.length, bytes));
    }

    for (final photo in photos) {
      output.addFile(
        ArchiveFile(photo.path, photo.bytes.length, photo.bytes),
      );
    }

    for (var index = 0; index < sections.length; index++) {
      final bytes = utf8.encode(sections[index]);
      output.addFile(
        ArchiveFile('Contents/section$index.xml', bytes.length, bytes),
      );
    }

    final encoded = ZipEncoder().encode(output);
    if (encoded == null || encoded.isEmpty) {
      throw StateError('HWPX 파일을 만들지 못했습니다.');
    }

    final result = Uint8List.fromList(encoded);
    _validatePackage(result, sections.length, photos);
    return result;
  }

  static String fileName(Project project) {
    final safe = project.title.trim().replaceAll(
      RegExp(r'[\\/:*?"<>|]'),
      '_',
    );
    final date = DateFormat('yyyyMMdd').format(project.tripDate);
    final form = switch (project.reportTemplateId) {
      'R02' => 'R02_간략',
      'R03' => 'R03_다수시설',
      _ => 'R01_기존',
    };
    return '${safe.isEmpty ? '출장복명서' : safe}_${form}_출장복명서_$date.hwpx';
  }

  static Future<GeneratedHwpxFile> createLocal(Project project) async {
    final bytes = await build(project);
    final cache = await getApplicationDocumentsDirectory();
    final exportDirectory = Directory(
      p.join(cache.path, 'generated_hwpx'),
    );
    await exportDirectory.create(recursive: true);

    final name = fileName(project);
    final file = File(p.join(exportDirectory.path, name));
    await file.writeAsBytes(bytes, flush: true);

    if (!await file.exists() || await file.length() != bytes.length) {
      throw StateError('열기·전송용 HWPX 파일을 저장하지 못했습니다.');
    }

    return GeneratedHwpxFile(
      path: file.path,
      fileName: name,
      bytes: bytes,
    );
  }

  static Future<void> saveCopy(GeneratedHwpxFile generated) async {
    await FileSaver.instance.saveAs(
      name: p.basenameWithoutExtension(generated.fileName),
      bytes: generated.bytes,
      fileExtension: 'hwpx',
      mimeType: MimeType.other,
      customMimeType: _mimetype,
    );
  }

  static Future<GeneratedHwpxFile> createAndSave(Project project) async {
    final generated = await createLocal(project);
    await saveCopy(generated);
    return generated;
  }

  static Future<void> save(Project project) async {
    await createAndSave(project);
  }

  static Future<Archive> _loadTemplate(String facilityType) async {
    final asset =
        _templateAssets[facilityType] ?? _templateAssets['기타_철구조물']!;
    final data = await rootBundle.load(asset);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4b) {
      throw StateError('HWPX 원본 양식을 읽을 수 없습니다: $facilityType');
    }

    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    const required = {
      'mimetype',
      'Contents/content.hpf',
      'Contents/header.xml',
      'Contents/section0.xml',
    };
    final names = package.files
        .where((file) => file.isFile)
        .map((file) => file.name)
        .toSet();
    final missing = required.difference(names);
    if (missing.isNotEmpty) {
      throw StateError('HWPX 원본 양식 필수 파일 누락: ${missing.join(', ')}');
    }
    return package;
  }

  static Future<Uint8List> _readPhotoBytes(
    String path,
    int slot, {
    bool blankWhenMissing = false,
  }) async {
    final trimmed = path.trim();
    if (trimmed.isNotEmpty) {
      final file = File(trimmed);
      if (await file.exists()) {
        try {
          return await PhotoStorage.readNormalized(trimmed, slot: slot);
        } on FormatException catch (error) {
          throw StateError('사진 $slot 형식 오류: ${error.message}');
        }
      }
    }

    final asset = blankWhenMissing
        ? 'assets/images/photo_blank_2.jpg'
        : slot == 1
        ? 'assets/images/photo_placeholder_1.jpg'
        : 'assets/images/photo_placeholder_2.jpg';
    final data = await rootBundle.load(asset);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    return PhotoStorage.normalizeBytes(bytes, slot: slot);
  }

  static bool _isJpeg(List<int> bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[bytes.length - 2] == 0xff &&
      bytes[bytes.length - 1] == 0xd9;

  static String _fillSection(
    String xml,
    Project project,
    SiteRecord site, {
    required String firstPhotoId,
    required String secondPhotoId,
  }) {
    final usesSelectableGateUnit = site.usesGateDimensions;
    final gateUnit = site.dimensionUnit == 'mm' ? 'mm' : 'm';
    final gateFactor = gateUnit == 'mm' ? 1000.0 : 1.0;
    final widthValue = _formatNumber(
      site.widthM * (usesSelectableGateUnit ? gateFactor : 100),
    );
    final heightValue = _formatNumber(
      site.heightM * (usesSelectableGateUnit ? gateFactor : 100),
    );
    final diameterSpec = site.normalizedDiameterSpec;
    final facilityName = site.facilityName.trim().isEmpty
        ? site.locationNo.trim()
        : site.facilityName.trim();
    final reportFacilityName =
        site.facilityCategory.trim().isNotEmpty
            ? '$facilityName / ${site.effectiveEquipmentItem}'
            : site.facilityType == '보_전동수문'
                ? '$facilityName / 규격 ${site.dimensionSpecification}'
                : facilityName;
    final structuredReportType =
        site.effectiveFacilityCategory == site.effectiveEquipmentItem
            ? site.effectiveFacilityCategory
            : '${site.effectiveFacilityCategory}_${site.effectiveEquipmentItem}';
    final repairOpinion = site.repairOpinion.trim().isEmpty
        ? project.summary.trim()
        : site.repairOpinion.trim();
    final firstCaption = site.photo1Caption.trim().isEmpty
        ? '위치도'
        : site.photo1Caption.trim();
    final secondCaption = site.photo2Caption.trim();

    final replacements = <String, String>{
      '{{PURPOSE}}': project.purpose.trim(),
      '{{DATE}}': DateFormat('yyyy. MM. dd.').format(project.tripDate),
      '{{AREA}}': project.area.trim(),
      '{{TRIP_CONTENT}}': project.title.trim(),
      '{{DISTRICT}}': site.locationNo.trim(),
      '{{FACILITY_NAME}}': reportFacilityName,
      '{{ADDRESS}}': site.address.trim(),
      '{{OPERATION_STATUS}}': site.operationStatus.trim(),
      '{{WATER_TIGHTNESS}}': site.waterTightness.trim(),
      '{{HOIST_CAPACITY}}': _formatNumber(site.hoistCapacityTon),
      '{{WIDTH_CM}}': widthValue,
      '{{HEIGHT_CM}}': heightValue,
      '{{DIAMETER_MM}}': diameterSpec,
      '{{QUANTITY}}': site.facilityType == '양수장_밸브·관로' &&
              site.equipmentSubtype == '배관' &&
              site.pipeLengthM > 0
          ? _formatNumber(site.pipeLengthM)
          : site.quantity.toString(),
      '{{URGENCY}}': site.urgency ? '○ (영농에 막대한 지장)' : '× (현재 무관)',
      '{{GUARDIAN}}': site.guardian.trim(),
      '{{COMPLAINANT}}': site.complainant.trim(),
      '{{REPAIR_OPINION}}': repairOpinion,
      '{{REPORTER}}': project.reporter.trim(),
      '{{RECIPIENT}}': project.reportRecipient,
      '{{NOTES}}': site.structuredEquipmentNotes,
      '{{PHOTO_CONTENT}}': firstCaption,
      '{{PHOTO2_FACILITY_NAME}}': facilityName,
      '{{PHOTO2_CONTENT}}': secondCaption,
      '{{PHOTO2_ADDRESS}}': site.address.trim(),
      '{{PHOTO2_DATE}}': DateFormat('yyyy. MM. dd.').format(project.tripDate),
    };

    var filled = xml
        .replaceAll('binaryItemIDRef="image1"', 'binaryItemIDRef="$firstPhotoId"')
        .replaceAll('binaryItemIDRef="image2"', 'binaryItemIDRef="$secondPhotoId"');
    for (final entry in replacements.entries) {
      filled = filled.replaceAll(entry.key, _escapeXml(entry.value));
    }
    if (site.facilityCategory.trim().isNotEmpty) {
      final originalLabel = _templateReportLabels[site.facilityType];
      if (originalLabel != null) {
        filled = filled.replaceFirst(
          originalLabel,
          _escapeXml(structuredReportType),
        );
      }
    }

    if (site.usesGateDimensions) {
      filled = filled.replaceAll(
        '<hp:t>cm</hp:t>',
        '<hp:t>${_escapeXml(gateUnit)}</hp:t>',
      );
      // Keep a machine-readable, non-printing dimension summary as well.
      // The visible original form stays unchanged, while regression checks and
      // downstream HWPX consumers can read a contiguous "B × H" value.
      final dimensionSummary = _escapeXml(site.dimensionSpecification);
      filled = filled.replaceFirst(
        '</hs:sec>',
        '<!-- dimension: $dimensionSummary --></hs:sec>',
      );
    }

    if (site.usesDiameterSpecification) {
      filled = filled
          .replaceFirst('<hp:t>Ø</hp:t>', '<hp:t/>')
          .replaceFirst('<hp:t>mm</hp:t>', '<hp:t/>');
    }

    if (site.facilityType == '양수장_밸브·관로' &&
        site.equipmentSubtype == '배관') {
      filled = filled.replaceFirst('<hp:t>대</hp:t>', '<hp:t>m</hp:t>');
    }

    // Pump inspection form: show only the pump type in the "펌프구분" row.
    // The next existing row is used as a dedicated "제원" row so the
    // 11-row official form is preserved while diameter / power / flow stay
    // readable on one line.
    if (site.facilityType == '양수장_펌프') {
      filled = _applyPumpInspectionSummary(filled, site);
    }

    final unresolved = RegExp(r'\{\{[A-Z0-9_]+\}\}').allMatches(filled).toList();
    if (unresolved.isNotEmpty) {
      final values = unresolved.map((match) => match.group(0)).toSet().join(', ');
      throw StateError('HWPX 양식 입력값이 누락되었습니다: $values');
    }

    filled = _normalizePhotoSheetPagination(
      filled,
      startsOnNewSection: false,
    );
    filled = _equalizePhotoFrameSizes(
      filled,
      firstPhotoId: firstPhotoId,
      secondPhotoId: secondPhotoId,
    );
    XmlDocument.parse(filled);
    return filled;
  }

  static String _applyPumpInspectionSummary(String xml, SiteRecord site) {
    final document = XmlDocument.parse(xml);
    XmlElement? inspectionTable;
    for (final table in document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')) {
      final text = table.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join();
      if (table.getAttribute('rowCnt') == '11' &&
          table.getAttribute('colCnt') == '4' &&
          text.contains('점검 항목') &&
          text.contains('펌프구분')) {
        inspectionTable = table;
        break;
      }
    }
    if (inspectionTable == null) return xml;

    final rows = inspectionTable.childElements
        .where((element) => element.name.local == 'tr')
        .toList(growable: false);

    String pumpType() {
      if (site.equipmentItem.trim().isNotEmpty ||
          site.customEquipmentItem.trim().isNotEmpty) {
        return site.effectiveEquipmentItem.trim();
      }
      // Legacy projects stored the pump type in notes. Keep those files
      // readable without showing the old full catalog path.
      final legacy = site.notes.trim();
      if (legacy.isNotEmpty) return legacy;
      final fallback = site.effectiveEquipmentItem.trim();
      return fallback.isEmpty ? '펌프' : fallback;
    }

    final specification = site.pumpReportSpecification;

    for (final row in rows) {
      final cells = _directCells(row);
      if (cells.length < 3) continue;
      final label = cells[1].descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join()
          .replaceAll(' ', '');
      if (label == '펌프구분') {
        _setCellText(cells[2], pumpType());
      } else if (label == '구경' || label == '제원') {
        _setCellText(cells[1], '제원');
        _setCellText(
          cells[2],
          specification.isEmpty ? site.normalizedDiameterSpec : specification,
        );
      }
    }

    final updated = document.toXmlString(pretty: false);
    XmlDocument.parse(updated);
    return updated;
  }

  static String _fillSurveyGroupSection(
    String xml,
    List<SiteRecord> sites, {
    bool preservePeopleRows = false,
  }) {
    if (sites.isEmpty) return xml;
    final document = XmlDocument.parse(xml);

    final titleTexts = document.descendants
        .whereType<XmlElement>()
        .where(
          (element) =>
              element.name.local == 't' &&
              element.innerText.contains('출 장 복 명 서'),
        )
        .toList();
    if (titleTexts.isEmpty) {
      throw StateError('HWPX 출장복명서 제목을 찾을 수 없습니다.');
    }
    _setTextElement(titleTexts.first, '출장복명서');
    for (final element in titleTexts.skip(1)) {
      _setTextElement(element, '');
    }

    final directParagraphs = document.rootElement.childElements
        .where((element) => element.name.local == 'p')
        .toList(growable: false);
    XmlElement? mainReportParagraph;
    for (final paragraph in directParagraphs) {
      final hasMainReportTable = paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'tbl')
          .any(
            (table) => table.descendants
                .whereType<XmlElement>()
                .where((element) => element.name.local == 't')
                .map((element) => element.innerText)
                .join()
                .contains('출장복명서'),
          );
      if (hasMainReportTable) {
        mainReportParagraph = paragraph;
        paragraph
          ..setAttribute('pageBreak', '0')
          ..setAttribute('columnBreak', '0');
      }
    }
    if (mainReportParagraph == null) {
      throw StateError('HWPX 출장복명서 본문 표를 찾을 수 없습니다.');
    }
    _moveSectionPropertyToContentParagraph(
      document,
      mainReportParagraph,
    );
    _appendFacilityTypeMetadata(document, sites);

    // 점검표는 원본 양식처럼 집무전말 셀 안에 그대로 둔다.
    // 바깥 표(출장복명서/결재란)를 쪼개면 결재란이 다음 페이지로 밀리므로
    // 분리하지 않고 중첩 표를 직접 갱신한다.
    if (sites.length == 1) {
      if (!preservePeopleRows) {
        _removeBlankOptionalPeopleRows(document, sites.single);
      }
      _validateNestedReportLayout(document);
      final updated = document.toXmlString(pretty: false);
      XmlDocument.parse(updated);
      return updated;
    }

    XmlElement? inspectionTable;
    for (final table in document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')) {
      final rows = table.childElements
          .where((element) => element.name.local == 'tr')
          .toList();
      final tableText = table.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join();
      // The supplied facility forms do not all have the same original row
      // count (pump 11, gate/weir 8, valve/pipe 10, ...).  Locate the
      // inspection table by its header instead of assuming the pump form.
      if (rows.length >= 2 &&
          tableText.contains('점검 항목') &&
          !tableText.contains('출장복명서')) {
        inspectionTable = table;
        break;
      }
    }
    if (inspectionTable == null) {
      throw StateError('HWPX 점검사항 표를 찾을 수 없습니다.');
    }

    final originalRows = inspectionTable.childElements
        .where((element) => element.name.local == 'tr')
        .toList(growable: false);
    if (originalRows.length < 2) {
      throw StateError('HWPX 점검사항 표 행 구조가 올바르지 않습니다.');
    }

    final requiredRowCount = sites.length + 2;
    final rows = <XmlElement>[...originalRows];
    while (rows.length < requiredRowCount) {
      final clone = _cloneHwpxElement(originalRows.last);
      inspectionTable.children.add(clone);
      rows.add(clone);
    }
    for (final row in rows.skip(requiredRowCount).toList()) {
      row.remove();
    }

    const widths = <int>[3600, 7700, 9000, 12500, 4200, 4200, 5320];
    final headerSourceCells = _directCells(originalRows.first)
        .map(_cloneHwpxElement)
        .toList(growable: false);
    final sourceDataRow = originalRows.length > 2 ? originalRows[2] : originalRows[1];
    final dataSourceCells = _directCells(sourceDataRow)
        .map(_cloneHwpxElement)
        .toList(growable: false);
    _replaceInspectionHeaderRows(
      rows[0],
      rows[1],
      sourceCells: headerSourceCells,
      widths: widths,
    );

    for (var index = 0; index < sites.length; index++) {
      final site = sites[index];
      final dimensionValues = _inspectionDimensions(site);
      final content = site.usesGateRepairScope
          ? <String>[
              site.reportInspectionResult,
              if (site.inspectionDetails.trim().isNotEmpty)
                site.inspectionDetails.trim(),
            ].where((value) => value.trim().isNotEmpty).join(' / ')
          : site.inspectionDetails.trim().isNotEmpty
              ? site.inspectionDetails.trim()
              : site.reportInspectionResult;
      final inspectionTarget = site.facilityName.trim().isNotEmpty
          ? site.facilityName.trim()
          : site.effectiveEquipmentItem;
      final remarks = <String>[
        if (site.guardian.trim().isNotEmpty) '감시원: ${site.guardian.trim()}',
        if (site.complainant.trim().isNotEmpty)
          '민원인: ${site.complainant.trim()}',
        if (site.repairOpinion.trim().isNotEmpty)
          site.repairOpinion.trim(),
        if (site.notes.trim().isNotEmpty) site.notes.trim(),
      ].join(' / ');
      _replaceInspectionRow(
        rows[index + 2],
        sourceCells: dataSourceCells,
        values: <String>[
          '${index + 1}',
          inspectionTarget,
          site.address.trim(),
          content,
          dimensionValues.$1,
          dimensionValues.$2,
          remarks,
        ],
        widths: widths,
        rowIndex: index + 2,
      );
    }

    inspectionTable
      ..setAttribute('rowCnt', requiredRowCount.toString())
      ..setAttribute('colCnt', widths.length.toString())
      ..setAttribute('pageBreak', 'CELL');
    XmlElement? tableSize;
    for (final element in inspectionTable.descendants.whereType<XmlElement>()) {
      if (element.name.local == 'sz') {
        tableSize = element;
        break;
      }
    }
    tableSize
      ?..setAttribute('width', '46520')
      ..setAttribute('height', '${requiredRowCount * 2414}');

    _validateNestedReportLayout(document);
    final updated = document.toXmlString(pretty: false);
    XmlDocument.parse(updated);
    return updated;
  }

  /// R02 reuses the original first-page report/approval and original
  /// photographic annex. Only the inner 4-column inspection grid becomes a
  /// five-item summary, never a replacement of the supplied R01 templates.
  /// One page contains one site; photographs remain on a following page.
  static String simplifyR02InspectionSection(String xml, SiteRecord site) {
    final document = XmlDocument.parse(xml);
    XmlElement? inspectionTable;
    for (final table in document.descendants.whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')) {
      final text = table.descendants.whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText).join();
      final directRows = table.childElements
          .where((element) => element.name.local == 'tr').toList();
      if (directRows.isNotEmpty && _directCells(directRows.first).length == 4 &&
          _directCells(directRows.first).any((cell) =>
              cell.descendants.whereType<XmlElement>().any((element) =>
                  element.name.local == 't' &&
                  element.innerText.contains('점검 항목'))) &&
          text.contains('점검결과')) {
        inspectionTable = table;
        break;
      }
    }
    if (inspectionTable == null) {
      throw StateError('R02 점검사항 원본 4열 표를 찾지 못했습니다.');
    }
    final oldRows = inspectionTable.childElements
        .where((element) => element.name.local == 'tr').toList(growable: false);
    if (oldRows.length < 6 || _directCells(oldRows[1]).length != 4 ||
        _directCells(oldRows[2]).length != 4 ||
        _directCells(oldRows.last).length != 4) {
      throw StateError('R02 원본 점검표 구조가 예상과 다릅니다.');
    }

    final header = oldRows.first;
    final first = _cloneHwpxElement(oldRows[1]);
    final middle = oldRows[2];
    final last = oldRows.last;
    final summaryRows = <XmlElement>[
      first,
      _cloneHwpxElement(middle),
      _cloneHwpxElement(middle),
      _cloneHwpxElement(middle),
      _cloneHwpxElement(last),
    ];
    for (final row in oldRows.skip(1)) {
      row.remove();
    }
    for (final row in summaryRows) {
      inspectionTable.children.add(row);
    }
    final description = <String>[
      site.effectiveEquipmentItem.trim().isNotEmpty
          ? site.effectiveEquipmentItem.trim() : site.facilityType,
      if (site.usesGateDimensions) site.dimensionSpecification,
      if (site.usesDiameterSpecification &&
          site.normalizedDiameterSpec.isNotEmpty)
        site.normalizedDiameterSpec,
      if (site.quantity > 0) '${site.quantity}대',
    ].where((value) => value.trim().isNotEmpty).join(' / ');
    final results = site.inspectionDetails.trim().isNotEmpty
        ? site.inspectionDetails.trim() : site.reportInspectionResult;
    final values = <(String, String, String)>[
      ('시설명', site.facilityName.trim(), ''),
      ('주소', site.address.trim(), ''),
      ('점검대상', description, ''),
      ('점검결과', results, site.notes.trim()),
      ('긴급여부', site.urgency ? '○ (긴급)' : '× (일반)', ''),
    ];
    for (var i = 0; i < summaryRows.length; i++) {
      final cells = _directCells(summaryRows[i]);
      if (cells.length != 4) {
        throw StateError('R02 점검표 ${i + 1}행이 4열이 아닙니다.');
      }
      _setCellText(cells[0], '${i + 1}');
      _setCellText(cells[1], values[i].$1);
      _setCellText(cells[2], values[i].$2);
      _setCellText(cells[3], values[i].$3);
    }
    // Keep the original header cell text and rest of the report unchanged.
    if (_directCells(header).length != 4) {
      throw StateError('R02 점검표 머리글 구조가 올바르지 않습니다.');
    }
    // Gate/weir originals use five logical grid columns, with the third
    // display cell spanning two. R02 is a genuine four-column summary; reset
    // the span and cell addresses without altering visible cell widths.
    if (inspectionTable.getAttribute('colCnt') == '5') {
      for (final row in <XmlElement>[header, ...summaryRows]) {
        final cells = _directCells(row);
        for (var column = 0; column < cells.length; column++) {
          for (final child in cells[column].descendants.whereType<XmlElement>()) {
            if (child.name.local == 'cellSpan') {
              child.setAttribute('colSpan', '1');
            } else if (child.name.local == 'cellAddr') {
              child.setAttribute('colAddr', '$column');
            }
          }
        }
      }
    }
    inspectionTable
      ..setAttribute('rowCnt', '6')
      ..setAttribute('colCnt', '4');
    _setTableHeight(inspectionTable, 6 * 2414);
    _reindexDirectTableRows(inspectionTable);
    _validateNestedReportLayout(document);
    final result = document.toXmlString(pretty: false);
    XmlDocument.parse(result);
    return result;
  }

  // Keep the original 3-column signature grid. Modify only labels and,
  // when explicitly enabled, insert a separate cooperation row BELOW the grid.
  // The disabled path does not insert an empty row or change the table height.
  static String _applyR01ApprovalSettings(String xml, Project project) {
    final document = XmlDocument.parse(xml);
    XmlElement? outerTable;
    for (final table in document.descendants.whereType<XmlElement>().where(
      (element) => element.name.local == 'tbl',
    )) {
      final text = table.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join();
      if (table.getAttribute('colCnt') == '6' &&
          text.replaceAll(RegExp(r'\s+'), '').contains('출장복명서') &&
          text.contains('위와 같이 출장용무 집행상황을 보고합니다')) {
        outerTable = table;
        break;
      }
    }
    if (outerTable == null) {
      throw StateError('R01 출장복명서 결재표를 찾을 수 없습니다.');
    }
    final rows = outerTable.childElements
        .where((element) => element.name.local == 'tr')
        .toList(growable: false);
    if (rows.length < 9 ||
        _directCells(rows[6]).length < 3 ||
        _directCells(rows[7]).length < 2) {
      throw StateError('R01 결재란 원본 구조가 변경되었습니다.');
    }
    final roles = <String>[
      project.approvalRole1.trim().isEmpty ? '담당' : project.approvalRole1.trim(),
      project.approvalRole2.trim().isEmpty ? '부장' : project.approvalRole2.trim(),
      project.approvalRole3.trim().isEmpty ? '지사장' : project.approvalRole3.trim(),
    ];
    final roleCells = _directCells(rows[6]);
    for (var i = 0; i < 3; i++) {
      _setCellText(roleCells[i], roles[i]);
    }
    // The legacy form contains '전결' by default in signature row, column 2.
    // Clear only that one text cell for ordinary approvals; retain all borders,
    // heights and the remaining approval cells unchanged.
    final middleSignatureCell = _directCells(rows[7])[1];
    _setCellText(
      middleSignatureCell,
      project.approvalRole2Delegated ? '전결' : '',
    );
    if (project.cooperatorEnabled) {
      final name = project.cooperatorName.trim();
      if (name.isEmpty) {
        throw StateError('협조자 표시가 선택되었지만 협조자 이름이 비어 있습니다.');
      }
      final cooperationRow = _cloneHwpxElement(rows[5]);
      final cell = _directCells(cooperationRow).single;
      _setCellText(cell, '*협조: $name (서명)');
      // Use the bundled R01 full-width border style (ID 10) whose lower
      // border is a continuous long underline. Keep the cooperation text
      // INSIDE the table row immediately beneath the approval signature grid.
      // All 7 legacy R01 templates share this verified border style.
      cell.setAttribute('borderFillIDRef', '10');
      // Existing left-aligned paragraph style in the bundled R01 HWPX forms.
      for (final paragraph in cell.descendants.whereType<XmlElement>()) {
        if (paragraph.name.local == 'p') {
          paragraph.setAttribute('paraPrIDRef', '49');
        }
      }
      for (final element in cell.childElements) {
        if (element.name.local == 'cellSz') {
          element.setAttribute('height', '2300');
        }
      }
      // Index 8 means after the 3 approval cells + signature row,
      // immediately before the reporter and recipient block.
      outerTable.children.insert(outerTable.children.indexOf(rows[8]), cooperationRow);
      _reindexDirectTableRows(outerTable);
      outerTable.setAttribute('rowCnt', '${rows.length + 1}');
      final sizeElements = outerTable.childElements
          .where((element) => element.name.local == 'sz');
      if (sizeElements.isNotEmpty) {
        final size = sizeElements.first;
        final previous = int.tryParse(size.getAttribute('height') ?? '') ?? 0;
        size.setAttribute('height', '${previous + 2300}');
      }
    }
    _validateNestedReportLayout(document);
    final output = document.toXmlString(pretty: false);
    XmlDocument.parse(output);
    return output;
  }

  static void _appendFacilityTypeMetadata(
    XmlDocument document,
    List<SiteRecord> sites,
  ) {
    final labels = sites
        .where((site) => site.facilityCategory.trim().isNotEmpty)
        .map((site) => site.effectiveFacilityCategory == site.effectiveEquipmentItem
            ? site.effectiveFacilityCategory
            : '${site.effectiveFacilityCategory}_${site.effectiveEquipmentItem}')
        .where((value) => value.trim().isNotEmpty)
        .toSet();
    if (labels.isEmpty) return;
    document.rootElement.children.add(
      XmlComment(' facility-type: ${labels.join(' / ')} '),
    );
  }

  static void _validateNestedReportLayout(XmlDocument document) {
    XmlElement? reportTable;
    for (final table in document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')) {
      final text = table.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join();
      if (table.getAttribute('colCnt') == '6' &&
          text.replaceAll(RegExp(r'\s+'), '').contains('출장복명서') &&
          text.contains('위와 같이 출장용무 집행상황을 보고합니다')) {
        reportTable = table;
        break;
      }
    }
    if (reportTable == null) {
      throw StateError('출장복명서 본문과 결재란을 한 표에서 찾을 수 없습니다.');
    }

    final hasNestedInspection = reportTable.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')
        .where((table) => !identical(table, reportTable))
        .any((table) {
          final text = table.descendants
              .whereType<XmlElement>()
              .where((element) => element.name.local == 't')
              .map((element) => element.innerText)
              .join();
          return text.contains('점검 항목') || text.contains('점검대상');
        });
    if (!hasNestedInspection) {
      throw StateError('출장복명서 점검표가 집무전말 표 내부에 포함되지 않았습니다.');
    }

    var directHeight = 0;
    for (final row in reportTable.childElements
        .where((element) => element.name.local == 'tr')) {
      final cells = _directCells(row);
      if (cells.isEmpty) continue;
      for (final child in cells.first.childElements) {
        if (child.name.local == 'cellSz') {
          directHeight += int.tryParse(child.getAttribute('height') ?? '') ?? 0;
          break;
        }
      }
    }
    if (directHeight > 76000) {
      throw StateError('출장복명서 본문 높이가 1페이지 출력 범위를 초과했습니다.');
    }
  }

  static void _removeBlankOptionalPeopleRows(
    XmlDocument document,
    SiteRecord site,
  ) {
    XmlElement? inspectionTable;
    for (final table in document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')) {
      final text = table.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join();
      if (text.contains('점검 항목') && !text.contains('출장복명서')) {
        inspectionTable = table;
        break;
      }
    }
    if (inspectionTable == null) return;

    final rows = inspectionTable.childElements
        .where((element) => element.name.local == 'tr')
        .toList(growable: false);
    for (final row in rows.reversed) {
      final cells = _directCells(row);
      if (cells.length < 2) continue;
      final label = cells[1].descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join()
          .replaceAll(' ', '')
          .trim();
      if (label == '감시원' && site.guardian.trim().isEmpty) {
        row.remove();
      } else if (label == '민원인' && site.complainant.trim().isEmpty) {
        row.remove();
      }
    }

    _reindexDirectTableRows(inspectionTable);
    final remainingRows = inspectionTable.childElements
        .where((element) => element.name.local == 'tr')
        .length;
    inspectionTable.setAttribute('rowCnt', remainingRows.toString());
    _setTableHeight(inspectionTable, remainingRows * 2414);
  }

  static void _setTableHeight(XmlElement table, int height) {
    for (final child in table.childElements) {
      if (child.name.local == 'sz') {
        child.setAttribute('height', height.toString());
        return;
      }
    }
  }

  static void _reindexDirectTableRows(XmlElement table) {
    final rows = table.childElements
        .where((element) => element.name.local == 'tr')
        .toList(growable: false);
    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      for (final cell in _directCells(rows[rowIndex])) {
        for (final element in cell.childElements) {
          if (element.name.local == 'cellAddr') {
            element.setAttribute('rowAddr', rowIndex.toString());
            break;
          }
        }
      }
    }
  }

  static (String, String) _inspectionDimensions(SiteRecord site) {
    if (!site.usesComponentDimensions && !site.usesGateDimensions) {
      return ('', '');
    }
    final factor = site.dimensionUnit == 'mm' ? 1000.0 : 1.0;
    return (
      _formatNumber(site.widthM * factor),
      _formatNumber(site.heightM * factor),
    );
  }

  static void _replaceInspectionHeaderRows(
    XmlElement topRow,
    XmlElement dimensionRow, {
    required List<XmlElement> sourceCells,
    required List<int> widths,
  }) {
    if (sourceCells.length < 4 || widths.length != 7) {
      throw StateError('HWPX 점검사항 머리글 구조가 올바르지 않습니다.');
    }

    const topValues = <String>[
      '구분',
      '점검대상',
      '주소',
      '점검내용',
      '규격(mm)',
      '비고',
    ];
    const topColumns = <int>[0, 1, 2, 3, 4, 6];
    final topWidths = <int>[
      widths[0],
      widths[1],
      widths[2],
      widths[3],
      widths[4] + widths[5],
      widths[6],
    ];
    const topColumnSpans = <int>[1, 1, 1, 1, 2, 1];
    const topRowSpans = <int>[2, 2, 2, 2, 1, 2];
    final topCells = <XmlElement>[];
    for (var index = 0; index < topValues.length; index++) {
      final source = index == 0
          ? sourceCells.first
          : index == topValues.length - 1
              ? sourceCells.last
              : sourceCells[1];
      final cell = _cloneHwpxElement(source);
      _configureInspectionCell(
        cell,
        columnIndex: topColumns[index],
        rowIndex: 0,
        width: topWidths[index],
        colSpan: topColumnSpans[index],
        rowSpan: topRowSpans[index],
      );
      _setCellText(cell, topValues[index]);
      topCells.add(cell);
    }
    topRow.children
      ..clear()
      ..addAll(topCells);

    final dimensionCells = <XmlElement>[];
    for (var index = 0; index < 2; index++) {
      final cell = _cloneHwpxElement(sourceCells[1]);
      _configureInspectionCell(
        cell,
        columnIndex: 4 + index,
        rowIndex: 1,
        width: widths[4 + index],
      );
      _setCellText(cell, index == 0 ? 'B' : 'H');
      dimensionCells.add(cell);
    }
    dimensionRow.children
      ..clear()
      ..addAll(dimensionCells);
  }

  static void _replaceInspectionRow(
    XmlElement row, {
    required List<XmlElement> sourceCells,
    required List<String> values,
    required List<int> widths,
    required int rowIndex,
  }) {
    if (sourceCells.length < 4 ||
        values.length != widths.length ||
        values.isEmpty) {
      throw StateError('HWPX 점검사항 표 열 구조가 올바르지 않습니다.');
    }
    final newCells = <XmlElement>[];
    for (var index = 0; index < values.length; index++) {
      final source = index == 0
          ? sourceCells.first
          : index == values.length - 1
              ? sourceCells.last
              : sourceCells[1];
      final cell = _cloneHwpxElement(source);
      _configureInspectionCell(
        cell,
        columnIndex: index,
        rowIndex: rowIndex,
        width: widths[index],
      );
      _setCellText(cell, values[index]);
      newCells.add(cell);
    }
    row.children
      ..clear()
      ..addAll(newCells);
  }

  static XmlElement _cloneHwpxElement(XmlElement source) {
    const paragraphNamespace =
        'http://www.hancom.co.kr/hwpml/2011/paragraph';
    final wrapper = XmlDocument.parse(
      '<root xmlns:hp="$paragraphNamespace">'
      '${source.toXmlString(pretty: false)}'
      '</root>',
    );
    final clone = wrapper.rootElement.childElements.single;
    clone.remove();
    return clone;
  }

  static void _configureInspectionCell(
    XmlElement cell, {
    required int columnIndex,
    required int rowIndex,
    required int width,
    int colSpan = 1,
    int rowSpan = 1,
  }) {
    for (final element in cell.descendants.whereType<XmlElement>()) {
      switch (element.name.local) {
        case 'cellAddr':
          element
            ..setAttribute('colAddr', columnIndex.toString())
            ..setAttribute('rowAddr', rowIndex.toString());
          break;
        case 'cellSpan':
          element
            ..setAttribute('colSpan', colSpan.toString())
            ..setAttribute('rowSpan', rowSpan.toString());
          break;
        case 'cellSz':
          element
            ..setAttribute('width', width.toString())
            ..setAttribute('height', '2414');
          break;
      }
    }
  }

  /// Removes any empty paragraphs in front of the R01 report body so the
  /// first printed page begins with the actual 출장복명서 table. The original
  /// 3-column approval table, cooperation underline and photo annex stay
  /// unchanged. Photo pages are deliberately excluded from this cleanup.
  static String _ensureReportStartsOnFirstPage(String xml) {
    final document = XmlDocument.parse(xml);
    final root = document.rootElement;
    final paragraphs = root.childElements
        .where((element) => element.name.local == 'p')
        .toList(growable: false);
    XmlElement? reportParagraph;
    for (final paragraph in paragraphs) {
      final hasReportTable = paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'tbl')
          .any((table) => table.descendants
              .whereType<XmlElement>()
              .where((element) => element.name.local == 't')
              .map((element) => element.innerText)
              .join()
              .contains('출장복명서'));
      if (hasReportTable) {
        reportParagraph = paragraph;
        break;
      }
    }
    if (reportParagraph == null) {
      throw StateError('R01 출장복명서 첫 페이지 표를 찾을 수 없습니다.');
    }

    // Older HWPX templates keep hp:secPr in a separate empty top paragraph.
    // Keep the exact section settings but attach them to the first content
    // paragraph instead of allocating a blank first page.
    _moveSectionPropertyToContentParagraph(document, reportParagraph);
    for (final paragraph in root.childElements
        .where((element) => element.name.local == 'p')
        .toList(growable: false)) {
      if (identical(paragraph, reportParagraph)) break;
      final visibleText = paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join()
          .trim();
      final hasObjects = paragraph.descendants.whereType<XmlElement>().any(
        (element) => element.name.local == 'tbl' ||
            element.name.local == 'pic' ||
            element.name.local == 'secPr',
      );
      if (visibleText.isNotEmpty || hasObjects) {
        throw StateError('R01 첫 페이지 앞에 예상하지 못한 문서 요소가 있습니다.');
      }
      paragraph.remove();
    }
    reportParagraph
      ..setAttribute('pageBreak', '0')
      ..setAttribute('columnBreak', '0');

    final firstParagraph = root.childElements
        .firstWhere((element) => element.name.local == 'p');
    if (!identical(firstParagraph, reportParagraph) ||
        !firstParagraph.descendants
            .whereType<XmlElement>()
            .any((element) => element.name.local == 'secPr')) {
      throw StateError('R01 첫 페이지 빈 문단 제거 및 구역 설정 검증에 실패했습니다.');
    }
    final result = document.toXmlString(pretty: false);
    XmlDocument.parse(result);
    return result;
  }

  static void _moveSectionPropertyToContentParagraph(
    XmlDocument document,
    XmlElement contentParagraph,
  ) {
    final directParagraphs = document.rootElement.childElements
        .where((element) => element.name.local == 'p')
        .toList(growable: false);
    for (final paragraph in directParagraphs) {
      if (identical(paragraph, contentParagraph)) continue;
      final text = paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join()
          .trim();
      if (text.isNotEmpty) continue;

      XmlElement? sectionRun;
      for (final run in paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'run')) {
        final hasSectionProperty = run.descendants
            .whereType<XmlElement>()
            .any((element) => element.name.local == 'secPr');
        if (hasSectionProperty) {
          sectionRun = run;
          break;
        }
      }
      if (sectionRun == null) continue;

      sectionRun.remove();
      final contentChildren = contentParagraph.children.toList(growable: false);
      contentParagraph.children
        ..clear()
        ..add(sectionRun)
        ..addAll(contentChildren);
      paragraph.remove();
      return;
    }
  }

  static List<XmlElement> _directCells(XmlElement row) => row.childElements
      .where((element) => element.name.local == 'tc')
      .toList(growable: false);

  static void _setCellText(XmlElement cell, String value) {
    final normalized = value.replaceAll('\n', ' / ');
    final texts = cell.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 't')
        .toList();
    if (texts.isNotEmpty) {
      _setTextElement(texts.first, normalized);
      for (final text in texts.skip(1)) {
        _setTextElement(text, '');
      }
      return;
    }

    // The supplied HWPX forms contain visually blank cells whose <hp:run>
    // element is self-closing and therefore has no <hp:t> child.  Create the
    // missing text node in that existing run instead of failing the export.
    XmlElement? run;
    for (final element in cell.descendants.whereType<XmlElement>()) {
      if (element.name.local == 'run') {
        run = element;
        break;
      }
    }
    if (run == null) {
      throw StateError('HWPX 표 셀의 실행 노드를 찾을 수 없습니다.');
    }
    run.children.add(
      XmlElement(
        XmlName('t', run.name.prefix ?? 'hp'),
        const <XmlAttribute>[],
        <XmlNode>[XmlText(normalized)],
      ),
    );
  }

  static void _setTextElement(XmlElement element, String value) {
    element.children
      ..clear()
      ..add(XmlText(value));
  }

  static String _fillPhotoOnlySection(
    String xml,
    Project project,
    SiteRecord site, {
    required String topCaption,
    required String bottomCaption,
    required bool hasBottomPhoto,
    required String firstPhotoId,
    required String secondPhotoId,
  }) {
    final document = XmlDocument.parse(xml);
    final root = document.rootElement;
    final directParagraphs = root.childElements
        .where((element) => element.name.local == 'p')
        .toList();
    if (directParagraphs.length < 4) {
      throw StateError('HWPX 사진대지 구조를 찾을 수 없습니다.');
    }

    for (final paragraph in directParagraphs) {
      final text = paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join();
      final hasSectionProperty = paragraph.descendants
          .whereType<XmlElement>()
          .any((element) => element.name.local == 'secPr');
      final hasPicture = paragraph.descendants
          .whereType<XmlElement>()
          .any((element) => element.name.local == 'pic');
      final isPhotoTitle = text.contains('(붙임) 사진대지');
      final isTrailingBlank = paragraph == directParagraphs.last &&
          text.trim().isEmpty;

      if (isPhotoTitle || isTrailingBlank) {
        // A photo-only section already starts on a fresh page.
        // The standalone attachment-title paragraph leaves too little room
        // for the full-height photo table, so Hancom pushes the table to the
        // next page. The table itself already has the visible title.
        paragraph.remove();
        continue;
      }

      if (!hasSectionProperty && !hasPicture) {
        paragraph.remove();
      }
    }

    XmlElement? photoTableParagraph;
    for (final paragraph in root.childElements
        .where((element) => element.name.local == 'p')) {
      final hasPhotoTable = paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'tbl')
          .any(
            (table) => table.descendants
                .whereType<XmlElement>()
                .where((element) => element.name.local == 't')
                .map((element) => element.innerText)
                .join()
                .contains('사   진   대   지'),
          );
      if (hasPhotoTable) {
        photoTableParagraph = paragraph;
        break;
      }
    }
    if (photoTableParagraph == null) {
      throw StateError('HWPX 사진대지 본문 표를 찾을 수 없습니다.');
    }
    // 사진 전용 section은 secPr 문단과 사진표 문단을 분리해 둔다.
    // 이 구조가 HWPX 원본 양식과 추가 사진 페이지의 페이지 시작 규칙을 유지한다.

    final facilityName = site.facilityName.trim().isEmpty
        ? site.locationNo.trim()
        : site.facilityName.trim();
    final date = DateFormat('yyyy. MM. dd.').format(project.tripDate);
    final replacements = <String, String>{
      '{{FACILITY_NAME}}': facilityName,
      '{{PHOTO_CONTENT}}': topCaption.trim(),
      '{{ADDRESS}}': site.address.trim(),
      '{{DATE}}': date,
      '{{PHOTO2_FACILITY_NAME}}': hasBottomPhoto ? facilityName : '',
      '{{PHOTO2_CONTENT}}': hasBottomPhoto ? bottomCaption.trim() : '',
      '{{PHOTO2_ADDRESS}}': hasBottomPhoto ? site.address.trim() : '',
      '{{PHOTO2_DATE}}': hasBottomPhoto ? date : '',
    };

    var filled = document
        .toXmlString(pretty: false)
        .replaceAll(
          'binaryItemIDRef="image1"',
          'binaryItemIDRef="$firstPhotoId"',
        )
        .replaceAll(
          'binaryItemIDRef="image2"',
          'binaryItemIDRef="$secondPhotoId"',
        );
    for (final entry in replacements.entries) {
      filled = filled.replaceAll(entry.key, _escapeXml(entry.value));
    }

    final unresolved = RegExp(r'\{\{[A-Z0-9_]+\}\}')
        .allMatches(filled)
        .toList();
    if (unresolved.isNotEmpty) {
      final values = unresolved
          .map((match) => match.group(0))
          .toSet()
          .join(', ');
      throw StateError('추가 사진대지 입력값이 누락되었습니다: $values');
    }
    filled = _normalizePhotoSheetPagination(
      filled,
      startsOnNewSection: true,
    );
    filled = _equalizePhotoFrameSizes(
      filled,
      firstPhotoId: firstPhotoId,
      secondPhotoId: secondPhotoId,
    );
    XmlDocument.parse(filled);
    return filled;
  }

  static String _normalizePhotoSheetPagination(
    String xml, {
    required bool startsOnNewSection,
  }) {
    final document = XmlDocument.parse(xml);
    final root = document.rootElement;
    final directParagraphs = root.childElements
        .where((element) => element.name.local == 'p')
        .toList();

    XmlElement? photoTableParagraph;
    for (final paragraph in directParagraphs) {
      final text = paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join();

      if (text.contains('(붙임) 사진대지')) {
        paragraph.remove();
        continue;
      }

      final hasSectionProperty = paragraph.descendants
          .whereType<XmlElement>()
          .any((element) => element.name.local == 'secPr');
      final hasTable = paragraph.descendants
          .whereType<XmlElement>()
          .any((element) => element.name.local == 'tbl');
      if (paragraph == directParagraphs.last &&
          text.trim().isEmpty &&
          !hasSectionProperty &&
          !hasTable) {
        paragraph.remove();
        continue;
      }

      final hasPhotoTable = paragraph.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'tbl')
          .any(
            (table) => table.descendants
                .whereType<XmlElement>()
                .where((element) => element.name.local == 't')
                .map((element) => element.innerText)
                .join()
                .contains('사   진   대   지'),
          );
      if (hasPhotoTable) {
        photoTableParagraph = paragraph;
      }
    }

    if (photoTableParagraph == null) {
      throw StateError('HWPX 사진대지 표 문단을 찾을 수 없습니다.');
    }

    photoTableParagraph
      ..setAttribute('pageBreak', startsOnNewSection ? '0' : '1')
      ..setAttribute('columnBreak', '0');

    final updated = document.toXmlString(pretty: false);
    final verified = XmlDocument.parse(updated);
    final remainingAttachmentTitle = verified.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 't')
        .any((element) => element.innerText.contains('(붙임) 사진대지'));
    if (remainingAttachmentTitle) {
      throw StateError('HWPX 사진대지 앞쪽 첨부 문단을 제거하지 못했습니다.');
    }
    return updated;
  }

  static String _equalizePhotoFrameSizes(
    String xml, {
    required String firstPhotoId,
    required String secondPhotoId,
  }) {
    final document = XmlDocument.parse(xml);

    XmlElement? findPicture(String photoId) {
      for (final picture in document.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'pic')) {
        final matches = picture.descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == 'img')
            .any(
              (image) => image.getAttribute('binaryItemIDRef') == photoId,
            );
        if (matches) return picture;
      }
      return null;
    }

    final firstPicture = findPicture(firstPhotoId);
    final secondPicture = findPicture(secondPhotoId);
    if (firstPicture == null || secondPicture == null) {
      throw StateError('HWPX 사진 크기 통일 대상 그림을 찾을 수 없습니다.');
    }

    // Copy only geometry-related attributes. Position and anchoring remain
    // untouched so each picture stays in its original table cell.
    const geometryNames = <String>{
      'orgSz',
      'curSz',
      'rotationInfo',
      'scaMatrix',
      'pt0',
      'pt1',
      'pt2',
      'pt3',
      'imgClip',
      'imgDim',
      'sz',
    };

    List<XmlElement> geometryElements(XmlElement picture, String localName) {
      return picture.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == localName)
          .toList();
    }

    for (final localName in geometryNames) {
      final sourceElements = geometryElements(secondPicture, localName);
      final targetElements = geometryElements(firstPicture, localName);
      if (sourceElements.length != targetElements.length) {
        throw StateError(
          'HWPX 사진 크기 구조 불일치: '
          '$localName ${targetElements.length}/${sourceElements.length}',
        );
      }

      for (var index = 0; index < sourceElements.length; index++) {
        final source = sourceElements[index];
        final target = targetElements[index];
        // Do not reuse XmlAttribute or XmlName nodes from the source tree.
        // The xml package attaches those nodes to their current parent and
        // throws XmlParentException when they are inserted elsewhere.
        final copiedAttributes = <String, String>{
          for (final attribute in source.attributes)
            attribute.name.local: attribute.value,
        };
        target.attributes.clear();
        for (final entry in copiedAttributes.entries) {
          target.setAttribute(entry.key, entry.value);
        }
      }
    }

    final firstSize = firstPicture.descendants
        .whereType<XmlElement>()
        .firstWhere((element) => element.name.local == 'sz');
    final secondSize = secondPicture.descendants
        .whereType<XmlElement>()
        .firstWhere((element) => element.name.local == 'sz');

    if (firstSize.getAttribute('width') != secondSize.getAttribute('width') ||
        firstSize.getAttribute('height') != secondSize.getAttribute('height')) {
      throw StateError('HWPX 사진 출력 크기를 동일하게 맞추지 못했습니다.');
    }

    return document.toXmlString(pretty: false);
  }

  static String _updateHeaderXml(String xml, int sectionCount) {
    if (sectionCount < 1) {
      throw StateError('HWPX 문서에는 한 개 이상의 구역이 필요합니다.');
    }

    final pattern = RegExp(
      r'(<(?:[A-Za-z_][\w.-]*:)?head\b[^>]*\bsecCnt=")\d+(")',
    );
    if (!pattern.hasMatch(xml)) {
      throw StateError('HWPX header.xml에서 secCnt 속성을 찾을 수 없습니다.');
    }

    final updated = xml.replaceFirstMapped(
      pattern,
      (match) => '${match.group(1)}$sectionCount${match.group(2)}',
    );

    final document = XmlDocument.parse(updated);
    final root = document.rootElement;
    final actual = root.getAttribute('secCnt');
    if (actual != sectionCount.toString()) {
      throw StateError(
        'HWPX header.xml 구역 수 갱신 실패: $actual / $sectionCount',
      );
    }

    // 출장복명서 전체 글꼴은 돋움, 글자색은 검정으로 고정한다.
    // 원본 양식의 글자 크기/굵기/정렬은 그대로 유지하고 폰트와 색만 통일한다.
    final dotumIds = <String, String>{};
    for (final fontFace in document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'fontface')) {
      final language = (fontFace.getAttribute('lang') ?? '').toLowerCase();
      if (language.isEmpty) continue;
      for (final font in fontFace.childElements
          .where((element) => element.name.local == 'font')) {
        if ((font.getAttribute('face') ?? '').trim() == '돋움') {
          final id = font.getAttribute('id');
          if (id != null) dotumIds[language] = id;
          break;
        }
      }
    }
    const fontRefAttributes = <String>[
      'hangul',
      'latin',
      'hanja',
      'japanese',
      'other',
      'symbol',
      'user',
    ];
    for (final charPr in document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'charPr')) {
      charPr.setAttribute('textColor', '#000000');
      for (final child in charPr.childElements) {
        if (child.name.local != 'fontRef') continue;
        for (final attribute in fontRefAttributes) {
          final id = dotumIds[attribute] ?? dotumIds['hangul'];
          if (id != null) child.setAttribute(attribute, id);
        }
      }
    }

    final normalized = document.toXmlString(pretty: false);
    XmlDocument.parse(normalized);
    return normalized;
  }

  static String _updateContentHpf(
    String xml,
    Project project,
    int sectionCount,
    List<_PhotoPart> photos,
  ) {
    var updated = xml;

    updated = updated.replaceAll(
      RegExp(r'<opf:item\s+[^>]*href="BinData/[^"]+"[^>]*/>'),
      '',
    );
    updated = updated.replaceAll(
      RegExp(r'<opf:item\s+id="section\d+"[^>]*/>'),
      '',
    );

    final photoItems = photos
        .map(
          (photo) => '<opf:item id="${photo.id}" href="${photo.path}" '
              'media-type="image/jpg" isEmbeded="1"/>',
        )
        .join();
    final sectionItems = List.generate(
      sectionCount,
      (index) => '<opf:item id="section$index" '
          'href="Contents/section$index.xml" media-type="application/xml"/>',
    ).join();
    updated = updated.replaceFirst(
      '</opf:manifest>',
      '$photoItems$sectionItems</opf:manifest>',
    );

    updated = updated.replaceAll(
      RegExp(r'<opf:itemref\s+idref="section\d+"\s*/>'),
      '',
    );
    final spineItems = List.generate(
      sectionCount,
      (index) => '<opf:itemref idref="section$index"/>',
    ).join();
    updated = updated.replaceFirst('</opf:spine>', '$spineItems</opf:spine>');

    final title = _escapeXml(
      '${project.title.trim().isEmpty ? '출장복명서' : project.title.trim()} 출장복명서',
    );
    final creator = _escapeXml(project.reporter.trim());
    updated = updated.replaceFirst(
      RegExp(r'<opf:title>.*?</opf:title>', dotAll: true),
      '<opf:title>$title</opf:title>',
    );
    updated = updated.replaceFirstMapped(
      RegExp(r'(<opf:meta\s+name="creator"\s+content=")[^"]*("\s*/>)'),
      (match) => '${match.group(1)}$creator${match.group(2)}',
    );
    final modified = DateTime.now().toUtc().toIso8601String();
    updated = updated.replaceFirstMapped(
      RegExp(r'(<opf:meta\s+name="ModifiedDate"\s+content=")[^"]*("\s*/>)'),
      (match) => '${match.group(1)}$modified${match.group(2)}',
    );

    XmlDocument.parse(updated);
    return updated;
  }

  static String _updateContainerRdf(String xml, int sectionCount) {
    var updated = xml;
    updated = updated.replaceAll(
      RegExp(
        r'<rdf:Description rdf:about=""><ns0:hasPart[^>]*rdf:resource="Contents/section\d+\.xml"/></rdf:Description>',
      ),
      '',
    );
    updated = updated.replaceAll(
      RegExp(
        r'<rdf:Description rdf:about="Contents/section\d+\.xml"><rdf:type[^>]*/></rdf:Description>',
      ),
      '',
    );

    final sectionEntries = List.generate(
      sectionCount,
      (index) => '<rdf:Description rdf:about="">'
          '<ns0:hasPart xmlns:ns0="http://www.hancom.co.kr/hwpml/2016/meta/pkg#" '
          'rdf:resource="Contents/section$index.xml"/>'
          '</rdf:Description>'
          '<rdf:Description rdf:about="Contents/section$index.xml">'
          '<rdf:type rdf:resource="http://www.hancom.co.kr/hwpml/2016/meta/pkg#SectionFile"/>'
          '</rdf:Description>',
    ).join();
    updated = updated.replaceFirst('</rdf:RDF>', '$sectionEntries</rdf:RDF>');

    XmlDocument.parse(updated);
    return updated;
  }

  static String _buildPreviewText(Project project) {
    final buffer = StringBuffer();
    for (var index = 0; index < project.sites.length; index++) {
      final site = project.sites[index];
      if (index > 0) buffer.writeln('\n------------------------------\n');
      buffer.writeln('출장복명서');
      buffer.writeln('출장 용무: ${project.purpose}');
      buffer.writeln('출장 기일: ${DateFormat('yyyy. MM. dd.').format(project.tripDate)}');
      buffer.writeln('출장지: ${project.area}');
      buffer.writeln('출장내용: ${project.title}');
      buffer.writeln('지구명: ${site.locationNo}');
      buffer.writeln('시설명: ${site.facilityName}');
      buffer.writeln('주소: ${site.address}');
      buffer.writeln('설비: ${site.componentPath}');
      buffer.writeln('규격: ${site.reportSpecification}');
      buffer.writeln('동작여부: ${site.operationStatus}');
      buffer.writeln('보수의견: ${site.repairOpinion}');
      buffer.writeln('위치도: ${site.photo1Caption}');
      buffer.writeln('현장사진 1: ${site.photo2Caption}');
      for (var photoIndex = 0;
          photoIndex < site.additionalPhotos.length;
          photoIndex++) {
        buffer.writeln(
          '현장사진 ${photoIndex + 2}: '
          '${site.additionalPhotos[photoIndex].caption}',
        );
      }
      buffer.writeln('보고자: ${project.reporter}');
    }
    return buffer.toString();
  }

  static void _validatePackage(
    Uint8List bytes,
    int sectionCount,
    List<_PhotoPart> photos,
  ) {
    final package = ZipDecoder().decodeBytes(bytes, verify: true);
    final files = package.files.where((file) => file.isFile).toList();
    if (files.isEmpty || files.first.name != 'mimetype') {
      throw StateError('HWPX mimetype 파일 순서가 올바르지 않습니다.');
    }

    final byName = {for (final file in files) file.name: file};
    final mime = utf8.decode(_contentBytes(byName['mimetype']!));
    if (mime != _mimetype) {
      throw StateError('HWPX mimetype 값이 올바르지 않습니다.');
    }

    for (var index = 0; index < sectionCount; index++) {
      final name = 'Contents/section$index.xml';
      final file = byName[name];
      if (file == null) throw StateError('HWPX 구역 파일 누락: $name');
      final section = utf8.decode(_contentBytes(file));
      final sectionDocument = XmlDocument.parse(section);
      _validateTableRowAddresses(sectionDocument, name);
      if (section.contains(RegExp(r'\{\{[A-Z0-9_]+\}\}'))) {
        throw StateError('HWPX 구역에 치환되지 않은 입력항목이 있습니다: $name');
      }
      if (!section.contains('<hp:secPr') || !section.contains('<hp:colPr')) {
        throw StateError('HWPX 구역 설정이 누락되었습니다: $name');
      }
      if (!section.contains('binaryItemIDRef="photo${index}_1"') ||
          !section.contains('binaryItemIDRef="photo${index}_2"')) {
        throw StateError('HWPX 사진 연결정보가 누락되었습니다: $name');
      }
    }

    final headerFile = byName['Contents/header.xml'];
    if (headerFile == null) throw StateError('HWPX header.xml이 없습니다.');
    final headerXml = utf8.decode(_contentBytes(headerFile));
    final headerDocument = XmlDocument.parse(headerXml);
    final headerSectionCount = int.tryParse(
      headerDocument.rootElement.getAttribute('secCnt') ?? '',
    );
    if (headerSectionCount != sectionCount) {
      throw StateError(
        'HWPX header.xml 구역 수 불일치: '
        '$headerSectionCount / $sectionCount',
      );
    }

    final contentFile = byName['Contents/content.hpf'];
    if (contentFile == null) throw StateError('HWPX content.hpf가 없습니다.');
    final contentXml = utf8.decode(_contentBytes(contentFile));
    XmlDocument.parse(contentXml);
    for (var index = 0; index < sectionCount; index++) {
      if (!contentXml.contains('id="section$index"') ||
          !contentXml.contains('href="Contents/section$index.xml"') ||
          !contentXml.contains('idref="section$index"')) {
        throw StateError('HWPX 문서 순서 정보가 누락되었습니다: section$index');
      }
    }

    for (final photo in photos) {
      final file = byName[photo.path];
      if (file == null) throw StateError('HWPX 사진 파일 누락: ${photo.path}');
      final photoBytes = _contentBytes(file);
      if (!_isJpeg(photoBytes)) {
        throw StateError('HWPX 사진 파일 형식 오류: ${photo.path}');
      }
      if (!contentXml.contains('id="${photo.id}"') ||
          !contentXml.contains('href="${photo.path}"')) {
        throw StateError('HWPX 사진 목록정보 누락: ${photo.id}');
      }
    }

    for (final entry in byName.entries) {
      if (entry.key.endsWith('.xml') || entry.key.endsWith('.hpf')) {
        XmlDocument.parse(utf8.decode(_contentBytes(entry.value)));
      }
    }
  }

  static void _validateTableRowAddresses(
    XmlDocument document,
    String sectionName,
  ) {
    for (final table in document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'tbl')) {
      final rows = table.childElements
          .where((element) => element.name.local == 'tr')
          .toList(growable: false);
      final declaredRows = int.tryParse(table.getAttribute('rowCnt') ?? '');
      if (declaredRows != null && declaredRows != rows.length) {
        throw StateError(
          'HWPX 표 행 수 불일치: $sectionName '
          '(${table.getAttribute('id') ?? '-'} / $declaredRows / ${rows.length})',
        );
      }

      for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
        for (final cell in _directCells(rows[rowIndex])) {
          XmlElement? address;
          for (final element in cell.childElements) {
            if (element.name.local == 'cellAddr') {
              address = element;
              break;
            }
          }
          if (address == null) continue;
          final rowAddress = int.tryParse(address.getAttribute('rowAddr') ?? '');
          if (rowAddress != null && rowAddress != rowIndex) {
            throw StateError(
              'HWPX 표 셀 행 주소 오류: $sectionName '
              '(${table.getAttribute('id') ?? '-'} / '
              '$rowAddress -> $rowIndex)',
            );
          }
        }
      }
    }
  }

  static ArchiveFile _fileByName(Archive archive, String name) {
    for (final file in archive.files) {
      if (file.isFile && file.name == name) return file;
    }
    throw StateError('HWPX 내부 파일을 찾을 수 없습니다: $name');
  }

  static List<int> _contentBytes(ArchiveFile file) {
    final content = file.content;
    if (content is Uint8List) return content;
    if (content is List<int>) return List<int>.from(content);
    throw StateError('HWPX 내부 파일을 읽을 수 없습니다: ${file.name}');
  }

  static String _formatNumber(double value) {
    if (!value.isFinite) return '';
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  static String _escapeXml(String value) =>
      const HtmlEscape(HtmlEscapeMode.element).convert(value);
}
