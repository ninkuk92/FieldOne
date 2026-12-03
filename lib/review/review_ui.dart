import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_saver/file_saver.dart';
import '../building/building_models.dart';
import '../electrical/electrical_models.dart';
import '../electrical/panel_models.dart';
import '../electrical/work_models.dart';
import 'review_engine.dart';
import 'project_backup.dart';

/// BUILD115-120: on-device quality gate for secondary survey records.
/// The mechanical Project DB and photo files are intentionally not modified.
class ProjectReviewPage extends StatefulWidget {
  const ProjectReviewPage({super.key,required this.projectId,required this.projectTitle});
  final String projectId,projectTitle;
  @override State<ProjectReviewPage> createState()=>_ProjectReviewPageState();
}
class _ProjectReviewPageState extends State<ProjectReviewPage>{
  ReviewSnapshot? _snapshot;
  bool _busy=false;
  String _filter='전체';
  String _search='';
  String get _snapshotKey=>'review_backup_v1_${widget.projectId}';
  String get _beforeRestoreKey=>'review_prerestore_v1_${widget.projectId}';
  @override void initState(){super.initState();_reload();}
  void _notice(String message){
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));
  }
  Future<Map<String,String>> _readRecords(SharedPreferences prefs) async {
    final result=<String,String>{};
    for(final key in ProjectReviewBackup.storageKeys(widget.projectId).values){
      final raw=prefs.getString(key);
      if(raw!=null)result[key]=raw;
    }
    // Include per-survey map metadata; the image files remain on device and
    // are NOT contained in this JSON backup.
    for (final key in prefs.getKeys()) {
      if (!ProjectReviewBackup.isSurveyMapKey(widget.projectId, key)) continue;
      final raw = prefs.getString(key);
      if (raw != null) result[key] = raw;
    }
    return result;
  }
  Future<void> _reload() async {
    try{
      final prefs=await SharedPreferences.getInstance();
      final raw=await _readRecords(prefs);
      final project=widget.projectId;
      final buildings=raw['building_survey_v1_$project']==null
        ?<BuildingSurveyItem>[]:BuildingSurveyCollection.decode(raw['building_survey_v1_$project']!,project).items;
      final panels=raw['electrical_panel_v1_$project']==null
        ?<ElectricalPanelRecord>[]:ElectricalPanelCollection.decode(raw['electrical_panel_v1_$project']!,project).panels;
      final works=raw['electrical_work_v1_$project']==null
        ?<ElectricalWorkRecord>[]:ElectricalWorkCollection.decode(raw['electrical_work_v1_$project']!,project).works;
      final drafts=raw['electrical_draft_v1_$project']==null
        ?<ElectricalDraftItem>[]:ElectricalDraft.decode(raw['electrical_draft_v1_$project']!,project).items;
      final report=buildReviewSnapshot(buildings:buildings,panels:panels,
        works:works,electricalDrafts:drafts);
      if(mounted)setState(()=>_snapshot=report);
    }catch(e){
      if(mounted)setState(()=>_snapshot=null);
      _notice('자료 읽기 오류: 원본을 변경하지 않았습니다. $e');
    }
  }
  Future<void> _backup() async {
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final prefs=await SharedPreferences.getInstance();
      final bundle=ProjectReviewBackup.create(widget.projectId,await _readRecords(prefs));
      if(!await prefs.setString(_snapshotKey,bundle))throw StateError('로컬 보관 실패');
      _notice('전기·건축 및 위치도 설정을 저장했습니다. 사진 원본은 별도 백업해야 합니다.');
    }catch(e){_notice('스냅샷 저장 실패: $e');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _saveText(String text,String extension,String filename) async {
    final bytes=Uint8List.fromList(utf8.encode(text));
    await FileSaver.instance.saveAs(name:filename,bytes:bytes,
      fileExtension:extension,includeExtension:true,mimeType:MimeType.other,
      customMimeType:extension=='json'?'application/json':'text/csv');
  }
  Future<void> _exportBackup() async {
    if(_busy)return;
    setState(()=>_busy=true);
    try{
      final prefs=await SharedPreferences.getInstance();
      final text=ProjectReviewBackup.create(widget.projectId,await _readRecords(prefs));
      final filename='field_report_${widget.projectId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'),'_')}_extensions_backup';
      await _saveText(text,'json',filename);
      _notice('조사자료·위치도 설정 JSON 저장을 요청했습니다. 지도 사진 파일은 포함되지 않습니다.');
    }catch(e){_notice('JSON 내보내기 오류: $e');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _exportIssues() async {
    if(_busy||_snapshot==null)return;
    setState(()=>_busy=true);
    try{
      final csv=exportReviewCsv(_snapshot!);
      final filename='field_report_${widget.projectId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'),'_')}_review';
      await _saveText(csv,'csv',filename);
      _notice('검토목록 CSV 내보내기 요청 완료(저장 취소 시 파일 없음).');
    }catch(e){_notice('CSV 내보내기 오류: $e');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  Future<void> _restore() async {
    if(_busy)return;
    final prefs=await SharedPreferences.getInstance();
    final saved=prefs.getString(_snapshotKey);
    if(saved==null){_notice('복원할 내부 스냅샷이 없습니다. 먼저 백업하세요.');return;}
    Map<String,String> records;
    try{records=ProjectReviewBackup.inspect(saved,widget.projectId);}
    catch(e){_notice('백업 검사 실패(원본 유지): $e');return;}
    if(!mounted)return;
    final answer=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('프로젝트 확장자료 복원'),
      content:Text('같은 프로젝트의 건축/전기 및 위치도 설정 ${records.length}종을 복원합니다. '
        '기존 자료는 복원 직전 안전 스냅샷으로 보관합니다. 사진 파일 자체는 복원되지 않습니다. 계속할까요?'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('취소')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('복원'))],
    ));
    if(answer!=true||!mounted)return;
    setState(()=>_busy=true);
    try{
      final current=await _readRecords(prefs);
      final pre=ProjectReviewBackup.create(widget.projectId,current);
      if(!await prefs.setString(_beforeRestoreKey,pre))throw StateError('사전 백업 저장 실패');
      try{
        for(final entry in records.entries){
          if(!await prefs.setString(entry.key,entry.value)){
            throw StateError('복원 저장 오류: ${entry.key}');
          }
        }
      }catch(e){
        // Roll back writes already made; keys absent in the original are deleted.
        for(final key in records.keys){
          if(current.containsKey(key)){
            await prefs.setString(key,current[key]!);
          }else{
            await prefs.remove(key);
          }
        }
        rethrow;
      }
      await _reload();
      _notice('로컬 스냅샷 복원 완료. 다른 화면에서 데이터 갱신 후 확인하세요.');
    }catch(e){_notice('복원 실패: $e');}
    finally{if(mounted)setState(()=>_busy=false);}
  }
  @override Widget build(BuildContext context){
    final snapshot=_snapshot;
    final all=snapshot?.findings??<ReviewFinding>[];
    final visible=all.where((x)=>(_filter=='전체'||x.trade==_filter)&&
      '${x.trade} ${x.title} ${x.message} ${x.recordId}'.toLowerCase()
        .contains(_search.toLowerCase())).toList();
    final trades=<String>['전체','건축','전기 배전반','전기 설치','전기 기초조사'];
    return Scaffold(appBar:AppBar(title:const Text('통합 검토센터'),
      actions:[IconButton(onPressed:_busy?null:_reload,
        tooltip:'현황 새로고침',icon:const Icon(Icons.refresh))]),
      body:SafeArea(top:false,minimum:const EdgeInsets.only(bottom:72),child:ListView(padding:const EdgeInsets.fromLTRB(16,16,16,96),children:[
        Text(widget.projectTitle,style:Theme.of(context).textTheme.titleLarge),
        const Text('기계 내역·사진 및 HWPX 출력 양식은 변경하지 않습니다. '
          '전기·건축 입력자료만 검토하며, 금액은 승인 전 잠정 부분합계입니다.',
          style:TextStyle(fontSize:12,color:Colors.deepOrange)),
        const SizedBox(height:12),
        if(snapshot==null)const Center(child:Text('검토현황을 읽는 중이거나 저장자료 검증에 실패했습니다.')),
        if(snapshot!=null)...[
          Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(
            crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('조사 ${snapshot.surveyed}건 / 검토 ${snapshot.unresolved}건',
              style:Theme.of(context).textTheme.titleMedium),
            Text('입력 근거 기준 잠정 부분합계: ${snapshot.partialSubtotal.toStringAsFixed(0)}원'),
            const Text('제경비·VAT·미확정 공사비 미포함. 검토 0건이어도 설계 승인액은 아닙니다.',
              style:TextStyle(fontSize:12)),
          ]))),
          for(final t in snapshot.sections)ListTile(dense:true,
            title:Text(t.trade),
            subtitle:Text('조사 ${t.records}건 · 검토 ${t.unresolved}건'),
            trailing:Text('${t.partialSubtotal.toStringAsFixed(0)}원')),
          const Divider(),
          const Text('백업 범위: 건축·전기·위치도 설정(기계 조사·사진 파일은 별도 백업)',
            style:TextStyle(fontSize:12)),
          Wrap(spacing:8,runSpacing:4,children:[
            OutlinedButton.icon(onPressed:_busy?null:_backup,
              icon:const Icon(Icons.save),label:const Text('내부 백업')),
            OutlinedButton.icon(onPressed:_busy?null:_restore,
              icon:const Icon(Icons.restore),label:const Text('내부 백업 복원')),
            OutlinedButton.icon(onPressed:_busy?null:_exportBackup,
              icon:const Icon(Icons.file_download),label:const Text('백업 JSON 저장')),
            OutlinedButton.icon(onPressed:_busy?null:_exportIssues,
              icon:const Icon(Icons.table_chart),label:const Text('검토목록 CSV')),
          ]),
          const SizedBox(height:12),
          DropdownButtonFormField<String>(initialValue:_filter,
            decoration:const InputDecoration(labelText:'검토분야'),
            items:trades.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),
            onChanged:(v)=>setState(()=>_filter=v??'전체')),
          TextField(decoration:const InputDecoration(labelText:'시설명·검토사유 검색'),
            onChanged:(v)=>setState(()=>_search=v)),
          const SizedBox(height:8),
          Text('표시 ${visible.length}건 / 전체 ${all.length}건'),
          for(final finding in visible)Card(child:ListTile(
            title:Text('${finding.trade} · ${finding.title}'),
            subtitle:Text('${finding.message}\nID: ${finding.recordId}'),
            isThreeLine:true)),
          const SizedBox(height:70),
        ],
      ])));
  }
}
