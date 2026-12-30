import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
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
    final folder=Directory(p.join((await getApplicationDocumentsDirectory()).path,
      'generated_electrical_xlsx'));
    await folder.create(recursive:true);
    final safe=projectTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'),'_');
    final stamp=DateTime.now().millisecondsSinceEpoch;
    final filename='${safe.isEmpty?'현장조사':safe}_전기통합_검토내역서_$stamp.xlsx';
    final file=File(p.join(folder.path,filename));
    await file.writeAsBytes(bytes,flush:true);
    if(!await file.exists() || await file.length()!=bytes.length){
      throw StateError('전기 통합 Excel 저장 오류');
    }
    return PanelExcelOutput(file.path,filename,bytes);
  }
  static Future<bool> saveCopy(PanelExcelOutput output)=>PanelExcelExporter.saveCopy(output);
}
