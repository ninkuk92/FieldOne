import '../document_archive.dart';
import 'dart:typed_data';
import '../main.dart' show ExcelExporter;
import '../discipline_export_adapter.dart';
import '../krc_excel_standard.dart';
import 'building_models.dart';
import '../electrical/panel_excel_exporter.dart';

class BuildingExcelExporter {
  static const sheets = <String>['표지','사업개요','총괄표','순공사비','일위대가','일위대가산출근거','단가대비','물량산출표','운임','견적서'];
  static Uint8List build({required String projectId, required String projectTitle, required List<BuildingSurveyItem> surveys, ExcelProjectMeta? meta}) {
    final effectiveMeta=meta??ExcelProjectMeta(projectId:projectId,projectTitle:projectTitle);
    return ExcelExporter.build(mapBuildingEstimate(effectiveMeta,surveys));
  }

  static Future<PanelExcelOutput> createLocal({required String projectId,
    required String projectTitle,required List<BuildingSurveyItem> surveys,
    ExcelProjectMeta? meta})async{
    final bytes=build(projectId:projectId,projectTitle:projectTitle,surveys:surveys,meta:meta);
    final safe=projectTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'),'_');
    final filename='${safe.isEmpty?'현장조사':safe}_건축_내역서.xlsx';
    final path=await DocumentArchive.create(bytes:bytes,fileName:filename,
      projectId:projectId,projectTitle:projectTitle,discipline:'건축');
    return PanelExcelOutput(path,filename,bytes);
  }
  static Future<bool> saveCopy(PanelExcelOutput output)=>PanelExcelExporter.saveCopy(output);
}
