import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../main.dart' show ExcelExporter;
import '../discipline_export_adapter.dart';
import '../krc_excel_standard.dart';
import 'panel_models.dart';
import 'package:file_saver/file_saver.dart';

class PanelExcelOutput {
  const PanelExcelOutput(this.path, this.fileName, this.bytes);
  final String path,fileName;
  final Uint8List bytes;
}

class PanelExcelExporter {
  static const sheets = <String>['표지','사업개요','총괄표','순공사비','일위대가','일위대가산출근거','단가대비','물량산출표','운임','견적서'];
  static Uint8List build({required String projectId, required String projectTitle, required List<ElectricalPanelRecord> panels, ExcelProjectMeta? meta}) {
    final effectiveMeta=meta??ExcelProjectMeta(projectId:projectId,projectTitle:projectTitle);
    return ExcelExporter.build(mapElectricalEstimate(effectiveMeta,panels,const []));
  }

  static Future<PanelExcelOutput> createLocal({required String projectTitle,
    required String projectId, required List<ElectricalPanelRecord> panels, ExcelProjectMeta? meta}) async {
    final bytes=build(projectTitle:projectTitle,projectId:projectId,panels:panels,meta:meta);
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
