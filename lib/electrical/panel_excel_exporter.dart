import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart' as xls;
import 'package:file_saver/file_saver.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'panel_catalog.dart';
import 'panel_models.dart';
import 'panel_rules.dart';

/// Independent *electrical review workbook*, intentionally not the mechanical
/// Excel exporter. Undefined rows stay blank rather than becoming zero costs.
class PanelExcelOutput {
  const PanelExcelOutput(this.path, this.fileName, this.bytes);
  final String path;
  final String fileName;
  final Uint8List bytes;
}

class PanelExcelExporter {
  static const sheets = <String>[
    '표지', '사업개요', '총괄표', '순공사비', '일위대가',
    '일위대가산출근거', '단가대비', '물량산출표', '운임', '견적서',
  ];

  static final _headerStyle = xls.CellStyle(
    bold: true,
    fontColorHex: xls.ExcelColor.white,
    backgroundColorHex: xls.ExcelColor.fromHexString('#243F63'),
    textWrapping: xls.TextWrapping.WrapText,
  );
  static final _titleStyle = xls.CellStyle(
    bold: true,
    fontSize: 17,
    backgroundColorHex: xls.ExcelColor.fromHexString('#DCE8F3'),
    textWrapping: xls.TextWrapping.WrapText,
  );
  static final _numberStyle = xls.CellStyle(
    numberFormat: const xls.CustomNumericNumFormat(formatCode: '#,##0.##'),
  );

  static void _cell(xls.Sheet sh, int row, int column, Object? value,
      {bool header = false, bool title = false}) {
    final target = sh.cell(xls.CellIndex.indexByColumnRow(
      columnIndex: column, rowIndex: row));
    if (value is String) {
      target.value = xls.TextCellValue(value);
    } else if (value is int) {
      target.value = xls.IntCellValue(value);
    } else if (value is double && value.isFinite) {
      target.value = xls.DoubleCellValue(value);
    }
    if (header) target.cellStyle = _headerStyle;
    if (title) target.cellStyle = _titleStyle;
    if (value is num) target.cellStyle = _numberStyle;
  }

  static String _col(int zeroBased) {
    var n = zeroBased + 1;
    var value = '';
    while (n > 0) {
      n--;
      value = String.fromCharCode(65 + n % 26) + value;
      n ~/= 26;
    }
    return value;
  }

  static void _formula(xls.Sheet sh, int row, int col, String expression) {
    sh.cell(xls.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row))
      ..value = xls.FormulaCellValue(expression)
      ..cellStyle = _numberStyle;
  }

  static void _header(xls.Sheet sheet, List<String> names,
      {List<double>? widths}) {
    for (var i = 0; i < names.length; i++) {
      _cell(sheet, 2, i, names[i], header: true);
      sheet.setColumnWidth(i, widths != null && i < widths.length
        ? widths[i] : (i == 0 ? 19 : 17));
    }
  }

  static void _title(xls.Sheet sh, String text) {
    _cell(sh, 0, 0, text, title: true);
    _cell(sh, 1, 0, '검토용 · 미확정 항목을 제외한 금액은 잠정 부분합계이며 확정 공사비가 아닙니다.');
  }

  static Uint8List build({required String projectTitle,
    required String projectId, required List<ElectricalPanelRecord> panels}) {
    final wb = xls.Excel.createExcel();
    wb.rename('Sheet1', sheets.first);
    for (final name in sheets.skip(1)) { wb[name]; }
    final results = <String, PanelEstimateResult>{};
    for (final panel in panels) {
      if (results.containsKey(panel.id)) {
        throw StateError('중복 배전반 ID가 있어 Excel 산출을 중단합니다.');
      }
      results[panel.id] = calculatePanelEstimate(panel);
    }
    final list = <({ElectricalPanelRecord panel, PanelEstimateRow row})>[];
    for (final panel in panels) {
      for (final row in results[panel.id]!.rows) {
        list.add((panel: panel, row: row));
      }
    }
    final unresolved = results.values.fold<int>(0,
      (sum, e) => sum + e.unresolvedCount + e.reviewNotes.length);
    final subtotal = results.values.fold<double>(0,
      (sum, e) => sum + e.verifiedSubtotal);

    final cover = wb['표지'];
    cover.setColumnWidth(0, 26); cover.setColumnWidth(1, 53);
    _cell(cover, 1, 0, '전기공사 배전반 구성품 내역서', title: true);
    _cell(cover, 3, 0, '사업명'); _cell(cover, 3, 1, projectTitle);
    _cell(cover, 4, 0, '프로젝트 식별자'); _cell(cover, 4, 1, projectId);
    _cell(cover, 5, 0, '배전반 개수'); _cell(cover, 5, 1, panels.length);
    _cell(cover, 6, 0, '검토 미완료 수'); _cell(cover, 6, 1, unresolved);
    _cell(cover, 7, 0, '작성 구분'); _cell(cover, 7, 1, '검토용 (설계 확정본 아님)');
    _cell(cover, 9, 0, '유의사항');
    _cell(cover, 9, 1, '2026 단가자료는 사용자가 규격·출처를 선택한 행만 반영. '
      '전기공사 품셈 계수, 제경비·VAT 등은 자동 확정하지 않음.');

    final overview = wb['사업개요'];
    _title(overview, '사업개요 · 설비별 교체 계획');
    _header(overview, ['반 ID', '반 명칭', '분류', '교체 구분', '전압/용량', '위치', '검토필요'],
        widths: [24, 26, 19, 18, 24, 30, 16]);
    for (var i = 0; i < panels.length; i++) {
      final panel = panels[i];
      final values = [panel.id, panel.name,
        panelTypeLabels[panel.panelType] ?? panel.panelType,
        panel.action == 'full' ? '전체교체' : '부분교체',
        panel.voltage, panel.location,
        results[panel.id]!.unresolvedCount + results[panel.id]!.reviewNotes.length];
      for (var j = 0; j < values.length; j++) { _cell(overview, i + 3, j, values[j]); }
    }

    final detail = wb['순공사비'];
    _title(detail, '순공사비 · 구성품별 잠정 직접공사비');
    _header(detail, ['반 ID', '반 명칭', '구분', '자재·작업명', '규격',
        '단위', '상태', '수량', '단가(원)', '금액(원)', '근거', '행 ID'],
      widths: [23, 24, 12, 31, 31, 10, 15, 13, 19, 21, 40, 25]);
    for (var i = 0; i < list.length; i++) {
      final panel = list[i].panel;
      final row = list[i].row;
      final line = row.line;
      final values = <Object?>[panel.id, panel.name, line.category,
        line.label, line.specification, line.unit, row.status,
        line.included ? line.quantity : null, null, null,
        '${line.source}${row.note.isEmpty ? '' : ' / ${row.note}'}', line.id];
      if (row.status == '산출 가능') {
        values[8] = line.category == 'labor' && line.unitPrice == null
          ? line.laborCoefficient! * line.laborWage! : line.unitPrice;
      }
      for (var j = 0; j < values.length; j++) { _cell(detail, i + 3, j, values[j]); }
      if (row.status == '산출 가능') {
        final er = i + 4;
        _formula(detail, i + 3, 9, 'H$er*I$er');
      }
    }
    final lastDetailRow = list.length + 3;

    final summary = wb['총괄표'];
    _title(summary, '총괄표 · 확정 전 잠정 합계');
    _header(summary, ['구분', '입력 근거 기준 부분합계(원)', '주의'],
      widths: [25, 29, 55]);
    for (var i = 0; i < 3; i++) {
      final cat = ['material', 'labor', 'expense'][i];
      _cell(summary, i+3, 0, ['재료비', '노무비', '경비'][i]);
      // Sheet references include only rows with validated arithmetic.
      _formula(summary, i+3, 1, list.isEmpty ? '0' :
        "SUMIF('순공사비'!C4:C$lastDetailRow,\"$cat\",'순공사비'!J4:J$lastDetailRow)");
    }
    _cell(summary, 6, 0, '잠정 부분합계');
    _formula(summary, 6, 1, 'SUM(B4:B6)');
    _cell(summary, 7, 0, '검토 필요 건수'); _cell(summary, 7, 1, unresolved);
    _cell(summary, 8, 0, '산출 엔진 검산액'); _cell(summary, 8, 1, subtotal);
    _cell(summary, 9, 0, '제경비·부가가치세');
    _cell(summary, 9, 2, '미반영 · 설계 조건·승인된 요율 확인 필요');
    _cell(summary, 10, 0, '확정 총공사비');
    _cell(summary, 10, 2, '미산출 · 검토 완료 전 확정 금액 표시 금지');

    final unitCost = wb['일위대가'];
    _title(unitCost, '일위대가 · 설치/조립/결선/철거 등');
    _header(unitCost, ['반 명칭', '품명', '규격', '단위', '수량', '노무계수(인/단위)',
      '노임(원/인)', '직접 노무단가', '적용 단가', '상태'],
      widths: [24, 29, 28, 12, 15, 21, 21, 21, 19, 18]);
    var n = 3;
    for (final item in list.where((e) => e.row.line.category == 'labor')) {
      final line = item.row.line;
      final vals = <Object?>[item.panel.name, line.label, line.specification,
        line.unit, line.quantity, line.laborCoefficient, line.laborWage,
        line.unitPrice, item.row.status == '산출 가능' ?
          (line.unitPrice ?? line.laborCoefficient! * line.laborWage!) : null,
        item.row.status];
      for (var j=0; j<vals.length; j++) { _cell(unitCost,n,j,vals[j]); }
      n++;
    }

    final basis = wb['일위대가산출근거'];
    _title(basis, '일위대가산출근거 · 현장 노무/작업 항목');
    _header(basis, ['반 ID', '행 ID', '작업명', '단위', '수량', '노무계수',
      '노임', '원/단위', '증빙·기준일', '검토 상태', '비고'],
      widths: [22,24,28,10,12,16,17,18,47,16,34]);
    n=3;
    for (final item in list.where((e) => e.row.line.category == 'labor')) {
      final l=item.row.line;
      final vals=<Object?>[item.panel.id,l.id,l.label,l.unit,l.quantity,
        l.laborCoefficient,l.laborWage,l.unitPrice,l.source,item.row.status,l.note];
      for(var j=0;j<vals.length;j++){_cell(basis,n,j,vals[j]);}
      n++;
    }

    final comp = wb['단가대비'];
    _title(comp, '단가대비 · 선택한 2026 설계단가 원문 추적');
    _header(comp, ['반 명칭','품명','규격','단위','적용단가','자료 ID',
      '단가코드','기준일','근거','검토 상태'],
      widths: [24,30,32,11,19,16,24,17,49,18]);
    n=3;
    for (final item in list.where((e) => e.row.line.category == 'material')) {
      final l=item.row.line;
      final vals=<Object?>[item.panel.name,l.label,l.specification,l.unit,
        item.row.status == '산출 가능' ? l.unitPrice : null,
        l.catalogEntryId,l.catalogCode,l.catalogDate,l.source,item.row.status];
      for(var j=0;j<vals.length;j++){_cell(comp,n,j,vals[j]);}
      n++;
    }

    final qty = wb['물량산출표'];
    _title(qty, '물량산출표 · 입력 수량 근거와 내역 행 ID');
    _header(qty, ['반 명칭','행 ID','시공 항목','규격','단위','실측·적용 수량',
      '현장 메모/산식','검토 상태'],
      widths: [25,24,29,32,12,20,49,19]);
    for (var i=0;i<list.length;i++) {
      final l=list[i].row.line;
      final vals=<Object?>[list[i].panel.name,l.id,l.label,l.specification,
        l.unit,l.included?l.quantity:null,l.note,list[i].row.status];
      for(var j=0;j<vals.length;j++){_cell(qty,i+3,j,vals[j]);}
    }

    final freight = wb['운임'];
    _title(freight,'운임 · 현장 장비/양중/운반 검토');
    _header(freight,['반 명칭','운반·경비 항목','규격','단위','수량',
      '원/단위','금액','근거','검토 상태'],
      widths:[26,30,26,11,14,18,18,49,19]);
    n=3;
    for(final item in list.where((x)=>x.row.line.category=='expense')) {
      final l=item.row.line;
      final vals=<Object?>[item.panel.name,l.label,l.specification,l.unit,
        l.quantity,item.row.status=='산출 가능'?l.unitPrice:null,
        item.row.status=='산출 가능'?item.row.amount:null,l.source,item.row.status];
      for(var j=0;j<vals.length;j++){_cell(freight,n,j,vals[j]);}
      n++;
    }

    final quotes=wb['견적서'];
    _title(quotes,'견적서 · 실제 견적 증빙 확인(첨부파일 별도 보관)');
    _header(quotes,['반 명칭','견적 대상','규격','단위','수량','견적 단가',
      '견적번호·출처','상태','검토 메모'],
      widths:[25,30,30,12,14,20,48,18,42]);
    n=3;
    for(final item in list.where((x)=>x.row.line.source.contains('견적'))) {
      final l=item.row.line;
      final vals=<Object?>[item.panel.name,l.label,l.specification,l.unit,
        l.quantity,item.row.status=='산출 가능'?l.unitPrice:null,
        l.source,item.row.status,l.note];
      for(var j=0;j<vals.length;j++){_cell(quotes,n,j,vals[j]);}
      n++;
    }

    wb.setDefaultSheet('표지');
    final bytes=wb.save();
    if(bytes==null||bytes.isEmpty) {throw StateError('전기 검토 내역서 생성 실패');}
    final output=Uint8List.fromList(bytes);
    // Basic output integrity, not a substitute for desktop Excel validation.
    final readBack=xls.Excel.decodeBytes(output);
    for (final name in sheets) {
      if (!readBack.tables.containsKey(name)) {
        throw StateError('Excel 필수 시트 누락: $name');
      }
    }
    return output;
  }

  static Future<PanelExcelOutput> createLocal({required String projectTitle,
    required String projectId, required List<ElectricalPanelRecord> panels}) async {
    final bytes=build(projectTitle:projectTitle,projectId:projectId,panels:panels);
    final folder=Directory(p.join((await getApplicationDocumentsDirectory()).path,
      'generated_electrical_xlsx'));
    await folder.create(recursive:true);
    final safeName=projectTitle.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'),'_');
    final now=DateTime.now();
    final stamp='${now.year}${now.month.toString().padLeft(2,'0')}'
      '${now.day.toString().padLeft(2,'0')}_'
      '${now.hour.toString().padLeft(2,'0')}'
      '${now.minute.toString().padLeft(2,'0')}'
      '${now.second.toString().padLeft(2,'0')}';
    final fileName='${safeName.isEmpty?'현장조사':safeName}_전기배전반_검토내역서_$stamp.xlsx';
    final file=File(p.join(folder.path,fileName));
    await file.writeAsBytes(bytes,flush:true);
    if(!await file.exists() || await file.length()!=bytes.length) {
      throw StateError('전기 Excel 저장에 실패했습니다.');
    }
    return PanelExcelOutput(file.path,fileName,bytes);
  }

  static Future<bool> saveCopy(PanelExcelOutput data) async {
    final saved=await FileSaver.instance.saveAs(
      name:p.basenameWithoutExtension(data.fileName),
      bytes:data.bytes,fileExtension:'xlsx',includeExtension:true,
      mimeType:MimeType.microsoftExcel);
    if (saved==null) return false;
    if (saved.startsWith('content://')) return true;
    final dest=File(saved);
    if (!await dest.exists()) return false;
    final copied=await dest.readAsBytes();
    if (copied.length!=data.bytes.length) {
      throw StateError('파일 크기 검증 실패');
    }
    for(var i=0;i<copied.length;i++) {
      if(copied[i]!=data.bytes[i]) {
        throw StateError('저장한 파일 내용이 생성 원본과 다릅니다.');
      }
    }
    return true;
  }
}
