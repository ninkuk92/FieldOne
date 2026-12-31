import '../document_archive.dart';
import 'dart:typed_data';
import '../main.dart' show ExcelExporter;
import '../discipline_export_adapter.dart';
import '../krc_excel_standard.dart';
import 'panel_excel_exporter.dart';
import 'panel_models.dart';
import 'work_models.dart';

class ElectricalIntegratedExcel {
  static const sheets = <String>['표지','사업개요','총괄표','순공사비','일위대가','일위대가산출근거','단가대비','물량산출표','운임','견적서'];
  static Uint8List build({required String projectId, required String projectTitle, required List<ElectricalPanelRecord> panels, required List<ElectricalWorkRecord> works, ExcelProjectMeta? meta, Map<String,String> linkWarnings=const {}}) {
    final effectiveMeta=meta??ExcelProjectMeta(projectId:projectId,projectTitle:projectTitle);
    return ExcelExporter.build(mapElectricalEstimate(effectiveMeta,panels,works,linkWarnings:linkWarnings));
  }

  static Future<PanelExcelOutput> createLocal({required String projectId,
    required String projectTitle,required List<ElectricalPanelRecord> panels,
    required List<ElectricalWorkRecord> works,ExcelProjectMeta? meta,Map<String,String> linkWarnings=const {}}) async {
    final bytes=build(projectId:projectId,projectTitle:projectTitle,panels:panels,works:works,meta:meta,linkWarnings:linkWarnings);
    final safe=projectTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'),'_');
    final filename='${safe.isEmpty?'현장조사':safe}_전기_내역서.xlsx';
    final path=await DocumentArchive.create(bytes:bytes,fileName:filename,
      projectId:projectId,projectTitle:projectTitle,discipline:'전기');
    return PanelExcelOutput(path,filename,bytes);
  }
  static Future<bool> saveCopy(PanelExcelOutput output)=>PanelExcelExporter.saveCopy(output);
}
