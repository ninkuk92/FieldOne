import 'dart:math' as math;

import 'package:excel/excel.dart' as xls;
import 'package:intl/intl.dart';

class ExcelProjectMeta {
  const ExcelProjectMeta({
    required this.projectId,
    required this.projectTitle,
    this.coverTitle = '',
    this.area = '',
    this.purpose = '',
    this.reporter = '',
    this.branchName = '',
    this.tripDate,
    this.approvalRole1 = '담당', this.approvalRole2 = '부장',
    this.approvalRole3 = '지사장', this.approvalRole2Delegated = true,
    this.cooperatorEnabled = false, this.cooperatorName = '',
  });

  final String projectId;
  final String projectTitle;
  final String coverTitle;
  final String area;
  final String purpose;
  final String reporter;
  final String branchName;
  final DateTime? tripDate;
  final String approvalRole1,approvalRole2,approvalRole3,cooperatorName;
  final bool approvalRole2Delegated,cooperatorEnabled;
}

class ExcelOverviewItem {
  const ExcelOverviewItem({
    required this.category,
    required this.facilityName,
    required this.location,
    required this.specification,
    required this.quantity,
    required this.repairContent,
    this.note = '',
  });

  final String category;
  final String facilityName;
  final String location;
  final String specification;
  final Object? quantity;
  final String repairContent;
  final String note;
}

/// 기계내역서와 동일한 한국농어촌공사 표준 표지 · 사업개요 · 총괄표 양식 생성기
class KrcExcelStandard {
  KrcExcelStandard._();

  static const String _accountingNumberFormat =
      r'_-"₩"* #,##0_-;-"₩"* #,##0_-;_-"₩"* "-"_-;_-@_-';

  static void _setWidths(xls.Sheet sheet, List<num> widths) {
    for (var i = 0; i < widths.length; i++) {
      sheet.setColumnWidth(i, widths[i].toDouble());
    }
  }

  static void _text(
    xls.Sheet sheet,
    String a1,
    String value,
    xls.CellStyle style,
  ) {
    final cell = sheet.cell(xls.CellIndex.indexByString(a1));
    cell.value = xls.TextCellValue(value);
    cell.cellStyle = style;
  }

  static void _value(
    xls.Sheet sheet,
    int col,
    int row,
    Object? value,
    xls.CellStyle style,
  ) {
    final cell = sheet.cell(
      xls.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
    );
    if (value == null) {
      cell.value = null;
    } else if (value is int) {
      cell.value = xls.IntCellValue(value);
    } else if (value is double) {
      cell.value = value.isFinite ? xls.DoubleCellValue(value) : null;
    } else {
      cell.value = xls.TextCellValue(value.toString());
    }
    cell.cellStyle = style;
  }

  static void _formula(
    xls.Sheet sheet,
    String a1,
    String formula,
    xls.CellStyle style,
  ) {
    final cell = sheet.cell(xls.CellIndex.indexByString(a1));
    cell.value = xls.FormulaCellValue(formula);
    cell.cellStyle = style;
  }

  static void _styleRectangle(
    xls.Sheet sheet,
    int startCol,
    int endCol,
    int startRow,
    int endRow,
    xls.CellStyle style,
  ) {
    for (var r = startRow; r <= endRow; r++) {
      for (var c = startCol; c <= endCol; c++) {
        sheet
            .cell(xls.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r))
            .cellStyle = style;
      }
    }
  }

  static void _mergedTitle(
    xls.Sheet sheet,
    String startA1,
    String endA1,
    String title,
    xls.CellStyle style,
  ) {
    final start = xls.CellIndex.indexByString(startA1);
    final end = xls.CellIndex.indexByString(endA1);
    for (var r = start.rowIndex; r <= end.rowIndex; r++) {
      for (var c = start.columnIndex; c <= end.columnIndex; c++) {
        sheet
            .cell(xls.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r))
            .cellStyle = style;
      }
    }
    sheet.merge(start, end);
    _text(sheet, startA1, title, style);
  }

  static void _writeRow(
    xls.Sheet sheet,
    int row1Based,
    List<Object?> values,
    xls.CellStyle style,
  ) {
    for (var i = 0; i < values.length; i++) {
      _value(sheet, i, row1Based - 1, values[i], style);
    }
  }

  static void _writeStyledRow(
    xls.Sheet sheet,
    int row1Based,
    List<Object?> values,
    xls.CellStyle baseStyle,
    Map<int, xls.CellStyle> overrides,
  ) {
    for (var i = 0; i < values.length; i++) {
      _value(sheet, i, row1Based - 1, values[i], overrides[i] ?? baseStyle);
    }
  }

  static void buildCover(
    xls.Sheet sheet,
    ExcelProjectMeta meta, {
    String fallbackTitleSuffix = '',
  }) {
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

    final areaText = meta.area.trim();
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

    final baseTitle = meta.coverTitle.trim().isNotEmpty
        ? meta.coverTitle.trim()
        : (meta.projectTitle.trim().isEmpty
            ? '공사명 입력'
            : meta.projectTitle.trim());
    final coverTitle = fallbackTitleSuffix.isEmpty ||
            baseTitle.contains(fallbackTitleSuffix)
        ? baseTitle
        : '$baseTitle ($fallbackTitleSuffix)';
    final organization = meta.branchName.trim().isEmpty
        ? '한국농어촌공사'
        : '한국농어촌공사 ${meta.branchName.trim()}지사';
    final dateText =
        DateFormat('yyyy. MM.').format(meta.tripDate ?? DateTime.now());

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
    _text(sheet, 'Q3', dateText, dateStyle);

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
    sheet.setRowHeight(25, 30);
    _text(sheet, 'N26', '', compatibilityStyle);

    _text(sheet, 'C5', coverTitle, compatibilityStyle);
    _text(sheet, 'C17', '한국농어촌공사', compatibilityStyle);
    _text(sheet, 'C18', '설계내역서', compatibilityStyle);
  }

  static void buildOverview(
    xls.Sheet sheet,
    ExcelProjectMeta meta,
    List<ExcelOverviewItem> items, {
    String unitBasisLabel = '2026 통합 단가자료 · 사용자 입력 근거',
    String materialBasisLabel = '2026 설계단가 · 사급/입력 단가',
    String laborBasisLabel = '2026 표준시장단가 · 전문 일위대가',
  }) {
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
    final quantityStyle = textStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Center,
      numberFormat: const xls.CustomNumericNumFormat(formatCode: '#,##0.##'),
    );
    final overviewTextStyle = xls.CellStyle(
      horizontalAlign: xls.HorizontalAlign.Left,
      verticalAlign: xls.VerticalAlign.Center,
    );
    final overviewSectionStyle = overviewTextStyle.copyWith(boldVal: true);

    _mergedTitle(sheet, 'A1', 'G1', '공 사 개 요', titleStyle);
    _writeStyledRow(
      sheet,
      3,
      ['1. 사 업 명', meta.projectTitle],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );
    _writeStyledRow(
      sheet,
      4,
      ['2. 위     치', meta.area],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );
    _writeStyledRow(
      sheet,
      5,
      ['3. 공사목적', meta.purpose],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );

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
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      _writeStyledRow(
        sheet,
        index + 10,
        [
          item.category,
          item.facilityName,
          item.location,
          item.specification,
          item.quantity,
          item.repairContent,
          item.note,
        ],
        textStyle,
        <int, xls.CellStyle>{
          0: centerStyle,
          4: quantityStyle,
          6: centerStyle,
        },
      );
    }

    final periodRow = math.max(14, 10 + items.length + 2);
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
      ['    가. 품셈', unitBasisLabel],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );
    _writeStyledRow(
      sheet,
      periodRow + 2,
      ['    나. 자재단가', materialBasisLabel],
      overviewTextStyle,
      <int, xls.CellStyle>{0: overviewSectionStyle},
    );
    _writeStyledRow(
      sheet,
      periodRow + 3,
      ['    다. 노무·경비', laborBasisLabel],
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
        10,
        29.5703125,
        22.7109375,
      ],
    );
    sheet.setRowHeight(0, 31.5);
    for (final row in <int>[2, 3, 4, 7, 8]) {
      sheet.setRowHeight(row, 26.25);
    }
    for (var row = 9; row < 9 + items.length; row++) {
      sheet.setRowHeight(row, 26.25);
    }
    for (var row = periodRow - 1; row <= periodRow + 2; row++) {
      sheet.setRowHeight(row, 26.25);
    }
  }

  static void buildSummary(
    xls.Sheet sheet, {
    required String projectTitle,
    required String tradeColumnTitle,
    required String directCostSheetName,
    required String categoryColumn,
    required String amountColumn,
    required int firstDirectRow,
    required int lastDirectRow,
    String materialKey = 'material',
    String laborKey = 'labor',
    String expenseKey = 'expense',
    bool hasDirectRows = true,
    bool ensureB9NonNull = false,
    String footerWarning = '',
  }) {
    final border = xls.Border(
      borderStyle: xls.BorderStyle.Thin,
      borderColorHex: xls.ExcelColor.fromHexString('#000000'),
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
    final moneyStyle = textStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Right,
      numberFormat:
          const xls.CustomNumericNumFormat(formatCode: _accountingNumberFormat),
    );
    final rateStyle = textStyle.copyWith(
      horizontalAlignVal: xls.HorizontalAlign.Right,
      backgroundColorHexVal: xls.ExcelColor.fromHexString('#FFF2CC'),
      numberFormat: const xls.CustomNumericNumFormat(formatCode: '0.000%'),
    );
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
      ['공 사 명 :', '', projectTitle, '', '', '', '', '', ''],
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
        sheet
            .cell(xls.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r - 1))
            .cellStyle = xls.CellStyle(
          verticalAlign: xls.VerticalAlign.Center,
          textWrapping: xls.TextWrapping.Clip,
        );
      }
    }
    _writeRow(
      sheet,
      4,
      ['구     분', '', '', '요율', tradeColumnTitle, '0', '0', '계', '비 고'],
      headerStyle,
    );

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
      _writeStyledRow(sheet, r, rows[i], textStyle, <int, xls.CellStyle>{
        if (rows[i][3] != null) 3: rateStyle,
        4: moneyStyle,
        5: moneyStyle,
        6: moneyStyle,
        7: moneyStyle,
      });
    }

    String sumIf(String key) {
      if (!hasDirectRows || lastDirectRow < firstDirectRow) return '0';
      return "SUMIF('$directCostSheetName'!$categoryColumn$firstDirectRow:$categoryColumn$lastDirectRow,\"$key\",'$directCostSheetName'!$amountColumn$firstDirectRow:$amountColumn$lastDirectRow)";
    }

    String directTotalExpr() {
      if (!hasDirectRows || lastDirectRow < firstDirectRow) return '0';
      return "SUM('$directCostSheetName'!$amountColumn$firstDirectRow:$amountColumn$lastDirectRow)";
    }

    _formula(sheet, 'E5', '0', moneyStyle);
    _formula(sheet, 'E6', sumIf(materialKey), moneyStyle);
    _formula(sheet, 'E7', sumIf(laborKey), moneyStyle);
    _formula(sheet, 'E8', 'ROUND(E7*D8,0)', moneyStyle);
    _formula(sheet, 'E9', 'SUM(E7:E8)', moneyStyle.copyWith(boldVal: true));
    _formula(sheet, 'E10', sumIf(expenseKey), moneyStyle);
    _formula(sheet, 'E11', 'ROUND(E9*D11,0)', moneyStyle);
    _formula(sheet, 'E12', 'ROUND(E9*D12,0)', moneyStyle);
    _formula(sheet, 'E13', 'ROUND(E9*D13,0)', moneyStyle);
    _formula(sheet, 'E14', 'ROUND(E9*D14,0)', moneyStyle);
    _formula(sheet, 'E15', 'ROUND(E13*D15,0)', moneyStyle);
    _formula(sheet, 'E16', 'ROUND(E9*D16,0)', moneyStyle);
    _formula(sheet, 'E17', 'ROUND((E6+E7)*D17,0)', moneyStyle);
    _formula(
      sheet,
      'E18',
      'ROUND((${directTotalExpr()})*D18,0)',
      moneyStyle,
    );
    _formula(sheet, 'E19', 'ROUND(E9*D19,0)', moneyStyle);
    _formula(sheet, 'E20', 'ROUND((E6+E9)*D20,0)', moneyStyle);
    _formula(sheet, 'E21', 'SUM(E10:E20)', moneyStyle.copyWith(boldVal: true));
    _formula(
      sheet,
      'E22',
      'SUM(E5,E6,E9,E21)',
      moneyStyle.copyWith(boldVal: true),
    );
    _formula(sheet, 'E23', 'ROUND(E22*D23,0)', moneyStyle);
    _formula(sheet, 'E24', 'E22+E23', moneyStyle.copyWith(boldVal: true));
    _formula(sheet, 'E25', 'ROUND((E9+E21+E23)*D25,0)', moneyStyle);
    _formula(sheet, 'E26', 'E24+E25', moneyStyle.copyWith(boldVal: true));
    _formula(sheet, 'E27', 'ROUND(E26*D27,0)', moneyStyle);
    _formula(
      sheet,
      'E28',
      'ROUNDDOWN((E26+E27)/1000,0)*1000',
      moneyStyle.copyWith(boldVal: true),
    );
    for (var r = 5; r <= 28; r++) {
      _formula(sheet, 'H$r', 'E$r', moneyStyle);
    }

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

    for (final range in const <List<String>>[
      ['A1', 'I1'],
      ['C2', 'I2'],
      ['E3', 'I3'],
      ['A4', 'C4'],
      ['A5', 'A22'],
      ['B5', 'D5'],
      ['B6', 'D6'],
      ['B7', 'B9'],
      ['B10', 'B21'],
      ['B22', 'D22'],
      ['A23', 'C23'],
      ['A24', 'C24'],
      ['A25', 'C25'],
      ['A26', 'C26'],
      ['A27', 'C27'],
      ['A28', 'C28'],
    ]) {
      sheet.merge(
        xls.CellIndex.indexByString(range.first),
        xls.CellIndex.indexByString(range.last),
      );
    }
    if (ensureB9NonNull) {
      _text(sheet, 'B9', '', verticalGroupStyle);
    }
    for (final columnIndex in [0, 1, 2]) {
      sheet
          .cell(xls.CellIndex.indexByColumnRow(
            columnIndex: columnIndex,
            rowIndex: 3,
          ))
          .cellStyle = headerStyle;
    }
    sheet.cell(xls.CellIndex.indexByString('A5')).cellStyle = verticalGroupStyle;
    sheet.cell(xls.CellIndex.indexByString('B7')).cellStyle = verticalGroupStyle;
    sheet.cell(xls.CellIndex.indexByString('B10')).cellStyle = verticalGroupStyle;

    if (footerWarning.trim().isNotEmpty) {
      _text(
        sheet,
        'A30',
        footerWarning,
        xls.CellStyle(fontSize: 10, italic: true),
      );
    }

    _setWidths(
      sheet,
      const <num>[5.7109375, 15, 25, 8.5703125, 16, 16, 16, 16, 42],
    );
    sheet.setRowHeight(0, 41.25);
    sheet.setRowHeight(1, 31.5);
    sheet.setRowHeight(2, 31.5);
    sheet.setRowHeight(3, 24.75);
    for (var r = 4; r < 28; r++) {
      sheet.setRowHeight(r, 16.5);
    }
  }
}
