import 'dart:convert';
import '../building/building_models.dart';
import '../electrical/electrical_models.dart';
import '../electrical/panel_models.dart';
import '../electrical/work_models.dart';
import '../survey_location_map.dart';

/// Optional snapshot of four extension stores and per-survey map metadata.
/// The original mechanical project DB and photo bytes are NOT included.
class ProjectReviewBackup {
  static const schemaVersion=1;
  static const prefixes=<String>[
    'building_survey_v1_', 'electrical_draft_v1_',
    'electrical_panel_v1_', 'electrical_work_v1_',
  ];
  static Map<String,String> storageKeys(String projectId)=>{
    for(final prefix in prefixes)prefix: '$prefix$projectId',
  };
  /// Per-survey map records are separate from the four base extension stores.
  /// They must be backed up with their project, without accepting foreign keys.
  static bool isSurveyMapKey(String projectId, String key) {
    final prefix = 'fieldone_survey_map_v1_${Uri.encodeComponent(projectId)}_';
    if (!key.startsWith(prefix)) return false;
    final remainder = key.substring(prefix.length);
    for (final trade in const ['electrical', 'building', 'panel', 'electrical_work']) {
      if (remainder.startsWith('${Uri.encodeComponent(trade)}_') &&
          remainder.length > Uri.encodeComponent(trade).length + 1) {
        return true;
      }
    }
    return false;
  }
  static bool isAllowedKey(String projectId, String key) =>
    storageKeys(projectId).values.contains(key) || isSurveyMapKey(projectId, key);
  /// Non-cryptographic checksum detects accidental changes, not malicious edits.
  static String checksum(String input){
    var hash=0x811c9dc5;
    for(final byte in utf8.encode(input)){
      hash=((hash^byte)*0x01000193)&0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8,'0');
  }
  static String create(String projectId,Map<String,String> raw){
    final records=<String,String>{};
    for(final entry in raw.entries){
      if(!isAllowedKey(projectId, entry.key)){
        throw const FormatException('허용되지 않은 저장 키 포함');
      }
      _validateRecord(entry.key,entry.value,projectId);
      records[entry.key]=entry.value;
    }
    final payload=<String,dynamic>{
      'schemaVersion':schemaVersion,
      'projectId':projectId,
      'createdAt':DateTime.now().toUtc().toIso8601String(),
      'records':records,
    };
    final canonical=jsonEncode(payload);
    return jsonEncode({'payload':payload,'checksum':checksum(canonical)});
  }
  static Map<String,String> inspect(String text,String expectedProjectId){
    if(text.length>10*1024*1024)throw const FormatException('백업 파일 용량 제한 초과');
    final root=jsonDecode(text);
    if(root is! Map||root['payload'] is! Map || root['checksum'] is! String){
      throw const FormatException('백업 형식 오류');
    }
    final payload=Map<String,dynamic>.from(root['payload'] as Map);
    if(payload['schemaVersion']!=schemaVersion ||
      payload['projectId']!=expectedProjectId ||
      checksum(jsonEncode(payload))!=root['checksum']){
      throw const FormatException('백업 무결성·버전·프로젝트 ID 불일치');
    }
    final raw=payload['records'];
    if(raw is! Map)throw const FormatException('백업 데이터 목록 오류');
    final result=<String,String>{};
    for(final entry in raw.entries){
      if(entry.key is! String||entry.value is! String){
        throw const FormatException('백업 저장 필드 오류');
      }
      final key=entry.key as String;
      final value=entry.value as String;
      if(!isAllowedKey(expectedProjectId, key)){
        throw const FormatException('프로젝트 범위 외 데이터 차단');
      }
      _validateRecord(key,value,expectedProjectId);
      result[key]=value;
    }
    return result;
  }
  static void _validateRecord(String key,String source,String projectId){
    if(key.startsWith('building_survey_v1_')){
      BuildingSurveyCollection.decode(source,projectId);
    }else if(key.startsWith('electrical_draft_v1_')){
      ElectricalDraft.decode(source,projectId);
    }else if(key.startsWith('electrical_panel_v1_')){
      ElectricalPanelCollection.decode(source,projectId);
    }else if(key.startsWith('electrical_work_v1_')){
      ElectricalWorkCollection.decode(source,projectId);
    }else if(isSurveyMapKey(projectId, key)){
      final decoded = jsonDecode(source);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('조사 위치도 저장자료 형식 오류');
      }
      SurveyLocationMap.fromJson(decoded);
    }else{
      throw const FormatException('지원하지 않는 보관 형식');
    }
  }
}
