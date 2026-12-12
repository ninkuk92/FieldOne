import 'dart:io';

import 'package:image_picker/image_picker.dart';

import '../photo_storage.dart';
import '../survey_location_map.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'building_catalog.dart';
import 'building_models.dart';
import 'building_rules.dart';
import 'building_cost.dart';
import 'building_cost_input.dart';
import '../catalog_search_dialog.dart';
import '../discipline_report.dart';
import '../discipline_export_adapter.dart';
import '../estimate_preview_page.dart';
import '../krc_excel_standard.dart';
import 'building_excel.dart';
import 'building_price_match.dart';
import '../price_catalog.dart';

/// BUILD100: building repair survey; independent of electrical and mechanical
/// records. This screen does not infer any certified costs or labor factors.
class BuildingSurveyPage extends StatefulWidget {
  const BuildingSurveyPage({super.key,required this.projectId,
    required this.projectTitle,this.projectMeta});
  final String projectId,projectTitle;
  final ExcelProjectMeta? projectMeta;
  @override
  State<BuildingSurveyPage> createState()=>_BuildingSurveyPageState();
}
class _BuildingSurveyPageState extends State<BuildingSurveyPage> {
  List<BuildingSurveyItem> _items=[];
  bool _loaded=false,_locked=false,_exporting=false;
  String get _storageKey=>'building_survey_v1_${widget.projectId}';
  @override
  void initState(){super.initState();_load();}
  void _message(String value){
    if(mounted){ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content:Text(value)));}
  }
  Future<void> _load() async {
    try {
      final prefs=await SharedPreferences.getInstance();
      final text=prefs.getString(_storageKey);
      final restored=text==null?<BuildingSurveyItem>[]:
        BuildingSurveyCollection.decode(text,widget.projectId).items;
      if(mounted)setState((){_items=restored;_loaded=true;});
    }catch(e){
      if(mounted)setState((){_locked=true;_loaded=true;});
      _message('건축 조사자료 읽기 실패로 저장 잠금: $e');
    }
  }
  Future<bool> _store(List<BuildingSurveyItem> next) async {
    if(_locked)return false;
    try {
      final prefs=await SharedPreferences.getInstance();
      final encoded=BuildingSurveyCollection(projectId:widget.projectId,
        items:next).encode();
      if(!await prefs.setString(_storageKey,encoded)){
        throw StateError('저장소에서 저장을 거부했습니다.');
      }
      if(mounted)setState(()=>_items=next);
      return true;
    }catch(e){_message('기존 건축 자료를 변경하지 못했습니다: $e');return false;}
  }
  Widget _numberField(TextEditingController controller,String label){
    return TextField(controller:controller,
      keyboardType:const TextInputType.numberWithOptions(decimal:true),
      decoration:InputDecoration(labelText:label));
  }

  String _nextSurveyNo() {
    var next = 1;
    for (final item in _items) {
      final number = int.tryParse(item.surveyNo.trim());
      if (number != null && number >= next) next = number + 1;
    }
    while (_surveyGroups.containsKey('$next')) { next++; }
    return '$next';
  }

  Future<void> _edit({BuildingSurveyItem? old, BuildingSurveyItem? group}) async {
    var kindId=old?.kindId??buildingKinds.first.id;
    var scope=old?.scope??'partial';
    var operation=old?.operation??'repair';
    var defect=old?.defect??buildingDefectsFor(kindId).first;
    var method=old?.method??buildingMethodsFor(kindId,defect).first;
    var direct=old?.directQuantity!=null;
    final photoPaths=List<String>.from(old?.photoPaths??const []);
    final surveyNo=TextEditingController(text:old?.surveyNo??group?.surveyNo??_nextSurveyNo());
    final facility=TextEditingController(text:old?.facility??group?.facility??
      (widget.projectMeta?.area.trim().isNotEmpty == true ? widget.projectMeta!.area.trim() : widget.projectTitle));
    final position=TextEditingController(text:old?.position??'');
    final specification=TextEditingController(text:old?.specification??'');
    final count=TextEditingController(text:old?.count.toString()??'1');
    final length=TextEditingController(text:old?.lengthM?.toString()??'');
    final width=TextEditingController(text:old?.widthM?.toString()??'');
    final deduction=TextEditingController(text:old?.deductionM2.toString()??'0');
    final quantity=TextEditingController(text:old?.directQuantity?.toString()??'');
    final removal=TextEditingController(text:old?.removalQuantity?.toString()??'');
    final crackWidth=TextEditingController(text:old?.crackWidthMm?.toString()??'');
    final measureNote=TextEditingController(text:old?.measureNote??'');
    final memo=TextEditingController(text:old?.memo??'');
    var error='';
    final answer=await showDialog<BuildingSurveyItem>(context:context,
      builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh){
        final kind=findBuildingKind(kindId)!;
        final defects=buildingDefectsFor(kindId);
        // Old observations are kept when editing so a change doesn't hide data.
        // Ensure a changed parent never leaves DropdownButtonFormField holding
        // a selection from the previous options (Flutter assertion/red screen).
        // Preserve legacy values while editing rather than silently deleting.
        final visibleDefects=<String>{...defects,if(defect.isNotEmpty)defect}.toList();
        final recommended=buildingMethodsFor(kindId,defect);
        final visibleMethods=<String>{...recommended,if(method.isNotEmpty)method}.toList();
        return AlertDialog(
          insetPadding:const EdgeInsets.symmetric(horizontal:12,vertical:20),
          title:Text(old==null?(group==null?'건축 보수 조사 추가':'보수공종 추가'):'건축 조사 수정'),
          content:SizedBox(width:430,child:SingleChildScrollView(child:Column(
            mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,
            children:[
              DropdownButtonFormField<String>(
                key:ValueKey('building-kind-$kindId'),
                initialValue:kindId,isExpanded:true,
                decoration:const InputDecoration(labelText:'건축 공종'),
                items:buildingKinds.map((e)=>DropdownMenuItem(value:e.id,
                  child:Text('${e.name} (${e.unit})'))).toList(),
                onChanged:old!=null?null:(v){if(v!=null){refresh((){
                  kindId=v;defect=buildingDefectsFor(v).first;
                  method=buildingMethodsFor(v,defect).first;
                  direct=false;length.clear();width.clear();quantity.clear();
                  crackWidth.clear();deduction.text='0';
                });}}),
              TextField(controller:surveyNo,decoration:const InputDecoration(
                labelText:'조사번호 (예: 1, 2, 3)')),
              TextField(controller:facility,decoration:const InputDecoration(
                labelText:'시설명 (예: ○○양수장 관리동)')),
              TextField(controller:position,decoration:const InputDecoration(
                labelText:'손상 위치 (예: 옥상 동측 3구간)')),
              TextField(controller:specification,decoration:const InputDecoration(
                labelText:'실제 규격·재질 (예: 콘크리트 바닥 / 창호 1.2×1.5m)')),
              DropdownButtonFormField<String>(
                key:ValueKey('building-defect-$kindId-$defect'),
                initialValue:defect,isExpanded:true,
                decoration:const InputDecoration(labelText:'손상 유형'),
                items:visibleDefects.map((e)=>DropdownMenuItem(value:e,
                  child:Text(e))).toList(),
                onChanged:(v){if(v!=null){refresh((){
                  defect=v;method=buildingMethodsFor(kindId,defect).first;
                });}}),
              DropdownButtonFormField<String>(
                key:ValueKey('building-method-$kindId-$defect-$method'),
                initialValue:method,isExpanded:true,
                decoration:const InputDecoration(labelText:'보수공법 (현장 판단 / 추후 검토)'),
                items:visibleMethods.map((e)=>DropdownMenuItem(value:e,
                  child:Text(e,overflow:TextOverflow.ellipsis))).toList(),
                onChanged:(v){if(v!=null)refresh(()=>method=v);}),
              if(!recommended.contains(method))const Padding(
                padding:EdgeInsets.only(top:4),
                child:Text('기존 기록 공법입니다. 현재 손상유형별 후보와 일치하는지 확인하세요.',
                  style:TextStyle(fontSize:12,color:Colors.deepOrange))),
              if(buildingRequiresPerformanceReview(kind.id))const Padding(
                padding:EdgeInsets.only(top:6,bottom:8),
                child:Text('방화문·방화셔터: 인증 사양과 방화 성능, 법정 점검·연동 기준을 확인한 뒤 공법을 확정하세요. 임의 부속 교체 금지.',
                  style:TextStyle(fontSize:12,color:Colors.deepOrange))),
              Row(children:[
                Expanded(child:DropdownButtonFormField<String>(initialValue:scope,
                  decoration:const InputDecoration(labelText:'보수 범위'),
                  items:buildingScopes.entries.map((e)=>DropdownMenuItem(
                    value:e.key,child:Text(e.value))).toList(),
                  onChanged:(v){if(v!=null)refresh(()=>scope=v);})),
                const SizedBox(width:8),
                Expanded(child:DropdownButtonFormField<String>(initialValue:operation,
                  isExpanded:true,decoration:const InputDecoration(labelText:'작업 구분'),
                  items:buildingOperations.entries.map((e)=>DropdownMenuItem(
                    value:e.key,child:Text(e.value,overflow:TextOverflow.ellipsis))).toList(),
                  onChanged:(v){if(v!=null)refresh(()=>operation=v);})),
              ]),
              _numberField(count,'동일 크기 반복 개소수 (정수)'),
              if(kind.measure!='each')SwitchListTile(contentPadding:EdgeInsets.zero,
                title:const Text('직접 실측수량 사용'),
                subtitle:const Text('불규칙 형상 / 치수식 대신 총합 수량 입력'),
                value:direct,onChanged:(v)=>refresh(()=>direct=v)),
              if(direct)...[
                _numberField(quantity,'실측 총합 수량 (${kind.unit}, 반복계산 없음)'),
                TextField(controller:measureNote,decoration:const InputDecoration(
                  labelText:'직접 실측 산출근거 (필수)')),
              ] else ...[
                if(kind.measure!='each')_numberField(length,'실측 길이 (m, 1개소 기준)'),
                if(kind.measure=='area')...[
                  _numberField(width,'실측 폭·높이 (m, 1개소 기준)'),
                  _numberField(deduction,'개구부 공제면적 (㎡, 1개소 기준)'),
                ],
                Text('계산 단위: ${kind.measure=='area'?'(길이 × 폭 − 공제) × 개소수':kind.measure=='linear'?'길이 × 개소수':'개소수'}',
                  style:const TextStyle(fontSize:12)),
              ],
              if(const ['crack_injection','crack_seal'].contains(kind.id))
                _numberField(crackWidth,'균열폭 (mm, 선택사항)'),
              if(operation=='replace')
                _numberField(removal,'기존 철거 실측수량 (${kind.unit}, 별도 측정)'),
              TextField(controller:memo,maxLines:2,
                decoration:const InputDecoration(labelText:'현장사진 번호·손상상태·안전 메모')),
              const SizedBox(height:8),
              const SizedBox(height:10),
              Text('현장사진 (${photoPaths.length}장)',
                style:const TextStyle(fontWeight:FontWeight.w600)),
              const SizedBox(height:6),
              Wrap(spacing:8,runSpacing:6,children:[
                FilledButton.tonalIcon(
                  onPressed:()async{
                    final saved=await PhotoStorage.pickAndSave(
                      source:ImageSource.gallery,
                      siteId:'bldg_${old?.id??DateTime.now().microsecondsSinceEpoch}',
                      slot:photoPaths.length+2,
                    );
                    if(saved!=null)refresh(()=>photoPaths.add(saved));
                  },
                  icon:const Icon(Icons.photo_library_outlined),
                  label:const Text('갤러리 사진 추가'),
                ),
                OutlinedButton.icon(
                  onPressed:()async{
                    final saved=await PhotoStorage.pickAndSave(
                      source:ImageSource.camera,
                      siteId:'bldg_${old?.id??DateTime.now().microsecondsSinceEpoch}',
                      slot:photoPaths.length+2,
                    );
                    if(saved!=null)refresh(()=>photoPaths.add(saved));
                  },
                  icon:const Icon(Icons.camera_alt_outlined),
                  label:const Text('카메라 촬영'),
                ),
              ]),
              if(photoPaths.isNotEmpty)...[
                const SizedBox(height:8),
                Wrap(spacing:8,runSpacing:8,children:[
                  for(var i=0;i<photoPaths.length;i++)
                    Stack(children:[
                      ClipRRect(
                        borderRadius:BorderRadius.circular(8),
                        child:PhotoStorage.exists(photoPaths[i])
                          ?Image.file(File(photoPaths[i]),width:88,height:66,fit:BoxFit.cover)
                          :Container(width:88,height:66,color:Colors.black12,
                              child:const Icon(Icons.broken_image_outlined)),
                      ),
                      Positioned(top:2,right:2,child:InkWell(
                        onTap:()=>refresh(()=>photoPaths.removeAt(i)),
                        child:const CircleAvatar(radius:10,backgroundColor:Colors.black54,
                          child:Icon(Icons.close,size:12,color:Colors.white)),
                      )),
                    ]),
                ]),
              ],
              const SizedBox(height:8),
              const Text('건축 단가·노무품은 조사 저장 후 개별 검토 등록합니다. 실측 수량을 먼저 확인하세요.',
                style:TextStyle(fontSize:12)),
              if(error.isNotEmpty)Text(error,style:const TextStyle(color:Colors.red)),
            ],
          ))),
          actions:[
            TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('취소')),
            FilledButton(onPressed:(){
              double? parseOptional(TextEditingController c)=>
                c.text.trim().isEmpty?null:double.tryParse(c.text.trim());
              final n=int.tryParse(count.text.trim());
              final l=!direct&&kind.measure!='each'?parseOptional(length):null;
              final w=!direct&&kind.measure=='area'?parseOptional(width):null;
              final d=!direct&&kind.measure=='area'?(parseOptional(deduction)??0.0):0.0;
              final measured=direct?parseOptional(quantity):null;
              final rem=operation=='replace'?parseOptional(removal):null;
              final crack=const ['crack_injection','crack_seal'].contains(kind.id)
                ?parseOptional(crackWidth):null;
              final invalid=(direct&&quantity.text.trim().isNotEmpty&&measured==null)||
                (!direct&&kind.measure!='each'&&length.text.trim().isNotEmpty&&l==null)||
                (!direct&&kind.measure=='area'&&width.text.trim().isNotEmpty&&w==null)||
                (operation=='replace'&&removal.text.trim().isNotEmpty&&rem==null)||
                (crackWidth.text.trim().isNotEmpty&&crack==null&&
                  const ['crack_injection','crack_seal'].contains(kind.id))||
                (deduction.text.trim().isNotEmpty&&!direct&&kind.measure=='area'&&
                  parseOptional(deduction)==null);
              if(facility.text.trim().isEmpty||position.text.trim().isEmpty||
                specification.text.trim().isEmpty||n==null||n<1||invalid||
                (l!=null&&(!l.isFinite||l<=0))||
                (w!=null&&(!w.isFinite||w<=0))||
                !d.isFinite||d<0||
                (measured!=null&&(!measured.isFinite||measured<=0))||
                (rem!=null&&(!rem.isFinite||rem<=0))||
                (crack!=null&&(!crack.isFinite||crack<=0||crack>100))||
                (direct&&measureNote.text.trim().isEmpty)){
                refresh(()=>error='시설명·위치·규격·실측치와 산출근거를 확인해 주세요.');
                return;
              }
              Navigator.pop(ctx,BuildingSurveyItem(
                id:old?.id??'b_${DateTime.now().microsecondsSinceEpoch}',
                kindId:kind.id,surveyNo:surveyNo.text.trim(),
                facility:facility.text.trim(),
                position:position.text.trim(),specification:specification.text.trim(),
                defect:defect,method:method,scope:scope,operation:operation,
                count:n,lengthM:l,widthM:w,deductionM2:d,
                directQuantity:measured,removalQuantity:rem,
                crackWidthMm:crack,memo:memo.text.trim(),
                measureNote:direct?measureNote.text.trim():'',
                prices:old?.prices??const [],
                photoPaths:List<String>.from(photoPaths),
              ));
            },child:const Text('저장')),
          ],
        );
      }));
    // A dismissed AlertDialog stays mounted during its closing animation.
    Future<void>.delayed(const Duration(milliseconds:400), () {
      for(final c in [surveyNo,facility,position,specification,count,length,width,deduction,
        quantity,removal,crackWidth,measureNote,memo]){c.dispose();}
    });
    if(answer==null||!mounted)return;
    final next=old==null?[..._items,answer]:[
      for(final x in _items)if(x.id==old.id)answer else x,
    ];
    if(await _store(next))_message('건축 조사 저장 완료. 금액과 품셈은 검토 대기입니다.');
  }

  Future<void> _delete(BuildingSurveyItem item) async {
    final confirmed=await showDialog<bool>(context:context,
      builder:(ctx)=>AlertDialog(title:const Text('건축 조사 삭제'),
        content:Text('${item.facility} · ${item.position} 항목을 삭제할까요?'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),
          child:const Text('취소')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),
            child:const Text('삭제'))]));
    if(confirmed==true)await _store(_items.where((x)=>x.id!=item.id).toList());
  }
  Future<PriceCatalogEntry?> _chooseCatalogMaterial(BuildingSurveyItem item) async {
    final catalog=await PriceCatalogRepository.instance.load();
    if(!mounted)return null;
    final finder=TextEditingController();
    String search='';
    final answer=await showDialog<PriceCatalogEntry>(context:context,
      builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh){
        final matches=buildingMaterialCandidates(catalog,item,query:search);
        return AlertDialog(title:const Text('건축 자재단가 후보 검색'),
          content:SizedBox(width:440,height:370,child:Column(children:[
            const Text('규격·단위가 실제 조사규격과 정확히 일치하는 2026 설계단가만 표시합니다. 자동 확정하지 않습니다.',
              style:TextStyle(fontSize:12)),
            TextField(controller:finder,
              decoration:const InputDecoration(labelText:'자재명 또는 단가코드 검색'),
              onChanged:(value)=>refresh(()=>search=value)),
            const SizedBox(height:8),
            Expanded(child:ListView(children:[
              for(final entry in matches)ListTile(
                title:Text('${entry.name} · ${entry.material.toStringAsFixed(0)}원/${entry.unit}'),
                subtitle:Text('${entry.spec} / ${entry.code} / ${entry.date}'),
                onTap:()=>Navigator.pop(ctx,entry)),
              if(search.trim().isNotEmpty&&matches.isEmpty)
                const ListTile(title:Text('규격·단위 일치 단가 없음'),
                  subtitle:Text('단가표에 해당 규격이 없으면 견적서 또는 승인 자료로 직접 입력하세요.')),
            ])),
          ])),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx),
            child:const Text('닫기'))]);
      }));
    Future<void>.delayed(const Duration(milliseconds:400), finder.dispose);
    return answer;
  }

  Future<void> _editCost(BuildingSurveyItem item,String stage) async {
    final measured=calculateBuildingQuantity(item);
    final quantityRow=measured.rows.where((r)=>r.stage==stage).toList();
    final expense=buildingExpenseStages.containsKey(stage);
    if(!expense&&quantityRow.isEmpty)return;
    final name=expense?buildingExpenseStages[stage]! :quantityRow.first.description;
    final unit=expense?buildingExpenseUnits[stage]!:quantityRow.first.unit;
    BuildingCostInput? previous;
    for(final input in item.prices){if(input.stage==stage){previous=input;break;}}
    final rate=TextEditingController(text:previous?.unitPrice?.toString()??'');
    final coef=TextEditingController(text:previous?.laborCoefficient?.toString()??'');
    final wage=TextEditingController(text:previous?.laborWage?.toString()??'');
    final units=TextEditingController(text:previous?.manualQuantity?.toString()??'');
    final source=TextEditingController(text:previous?.source??'');
    final code=TextEditingController(text:previous?.sourceCode??'');
    final date=TextEditingController(text:previous?.sourceDate??'');
    final note=TextEditingController(text:previous?.note??'');
    final materialName=TextEditingController(text:previous?.resourceName??'');
    final materialUnit=TextEditingController(text:previous?.resourceUnit??'');
    final consumption=TextEditingController(text:previous?.resourceConsumption?.toString()??'');
    final allowance=TextEditingController(text:previous?.resourceAllowancePercent?.toString()??'');
    final materialRate=TextEditingController(text:previous?.resourceUnitPrice?.toString()??'');
    String error='';
    final value=await showDialog<BuildingCostInput>(context:context,
      builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
        title:Text('$name · 단가 및 근거'),
        content:SizedBox(width:420,child:SingleChildScrollView(child:Column(
          mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,
          children:[
            Text('수량 단위: $unit / 규격: ${item.specification}',
              style:const TextStyle(fontSize:12)),
            Text('공법: ${item.method}',style:const TextStyle(fontSize:12)),
            if(stage=='material')OutlinedButton.icon(
              onPressed:(){
                _chooseCatalogMaterial(item).then((chosen){
                  if(chosen==null||!ctx.mounted)return;
                  refresh((){
                    rate.text=chosen.material.toString();
                    source.text='${chosen.source} / ${chosen.name}';
                    code.text=chosen.code.isEmpty?chosen.id:chosen.code;
                    date.text=chosen.date;
                    note.text='사용자 선택: ${chosen.id} / ${chosen.note}';
                  });
                }).catchError((Object exception){
                  if(ctx.mounted)refresh(()=>error='단가자료 불러오기 실패: $exception');
                });
              },
              icon:const Icon(Icons.list_alt),label:const Text('규격 일치 자재단가 후보')),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showCatalogQuickSearch(
                  ctx,
                  initialQuery: item.specification,
                );
                if (picked == null || !ctx.mounted) return;
                final pickedRate = stage == 'material'
                    ? (picked.material > 0 ? picked.material : picked.total)
                    : stage == 'installation' || stage == 'removal'
                        ? (picked.labor > 0 ? picked.labor : picked.total)
                        : (picked.expense > 0 ? picked.expense : picked.total);
                refresh(() {
                  rate.text = pickedRate.toStringAsFixed(0);
                  source.text = '${picked.source} / ${picked.name}';
                  code.text = picked.code.isEmpty ? picked.id : picked.code;
                  date.text = picked.date;
                  note.text = picked.spec;
                });
              },
              icon: const Icon(Icons.search),
              label: const Text('2026 품셈·단가 적용'),
            ),
            if(expense)TextField(controller:units,
              keyboardType:const TextInputType.numberWithOptions(decimal:true),
              decoration:InputDecoration(labelText:'별도 실측 수량 ($unit, 필수)')),
            TextField(controller:rate,
              keyboardType:const TextInputType.numberWithOptions(decimal:true),
              decoration:const InputDecoration(labelText:'직접 일위대가(원/단위)')),
            if(stage=='material')...[
              const SizedBox(height:10),
              const Text('대안: 자재 소비량 방식 (직접 일위대가와 동시에 입력 불가)',
                style:TextStyle(fontSize:12,fontWeight:FontWeight.bold)),
              TextField(controller:materialName,decoration:const InputDecoration(
                labelText:'자재명 (예: 도막방수재)')),
              TextField(controller:materialUnit,decoration:const InputDecoration(
                labelText:'자재단위 (예: L, kg, 장)')),
              TextField(controller:consumption,
                keyboardType:const TextInputType.numberWithOptions(decimal:true),
                decoration:InputDecoration(labelText:'시공 1$unit당 자재 소비량 (자재단위/$unit)')),
              TextField(controller:allowance,
                keyboardType:const TextInputType.numberWithOptions(decimal:true),
                decoration:const InputDecoration(labelText:'자재 할증률(%, 근거 필수, 0도 직접 입력)')),
              TextField(controller:materialRate,
                keyboardType:const TextInputType.numberWithOptions(decimal:true),
                decoration:const InputDecoration(labelText:'자재단가(원/자재단위)')),
              const Text('적용식: 시공물량 × 소비계수 × (1 + 할증률/100). '
                '제조사 시방·공식 단가 근거는 출처란에 기입하세요.',
                style:TextStyle(fontSize:11,color:Colors.deepOrange)),
            ],
            if(stage=='installation'||stage=='removal')...[
              TextField(controller:coef,
                keyboardType:const TextInputType.numberWithOptions(decimal:true),
                decoration:const InputDecoration(labelText:'또는 검증된 품셈 노무계수(인/단위)')),
              TextField(controller:wage,
                keyboardType:const TextInputType.numberWithOptions(decimal:true),
                decoration:const InputDecoration(labelText:'적용 노임(원/인)')),
            ],
            TextField(controller:source,decoration:const InputDecoration(
              labelText:'단가 출처·품셈 근거(필수)')),
            TextField(controller:code,decoration:const InputDecoration(
              labelText:'자료 코드·품셈 번호(선택)')),
            TextField(controller:date,decoration:const InputDecoration(
              labelText:'적용 기준일/년도(선택)')),
            TextField(controller:note,decoration:const InputDecoration(
              labelText:'견적서 번호·검토 메모(선택)')),
            const Text('직접 일위대가와 품셈계수×노임은 중복 입력하지 않습니다. 자동 승인 단가가 아닙니다.',
              style:TextStyle(fontSize:12,color:Colors.deepOrange)),
            if(error.isNotEmpty)Text(error,style:const TextStyle(color:Colors.red)),
          ],
        ))),
        actions:[
          if(previous!=null)TextButton(onPressed:()=>Navigator.pop(ctx),
            child:const Text('취소')),
          if(previous!=null)TextButton(onPressed:()=>Navigator.pop(ctx,
            const BuildingCostInput(stage:'__DELETE__',label:'',unit:'')),
            child:const Text('단가 삭제')),
          if(previous==null)TextButton(onPressed:()=>Navigator.pop(ctx),
            child:const Text('취소')),
          FilledButton(onPressed:(){
            double? number(TextEditingController c)=>c.text.trim().isEmpty
              ?null:double.tryParse(c.text.trim());
            final u=number(rate), c=number(coef), w=number(wage),q=number(units);
            final con=number(consumption),al=number(allowance),mr=number(materialRate);
            final detailed=stage=='material'&&([
              materialName.text,materialUnit.text,consumption.text,
              allowance.text,materialRate.text].any((s)=>s.trim().isNotEmpty));
            final invalid=(rate.text.trim().isNotEmpty&&u==null)||
              (coef.text.trim().isNotEmpty&&c==null)||
              (wage.text.trim().isNotEmpty&&w==null)||
              (expense&&(q==null||!q.isFinite||q<=0))||
              (u!=null&&(!u.isFinite||u<=0))||
              (c!=null&&(!c.isFinite||c<=0))||
              (w!=null&&(!w.isFinite||w<=0))||
              (u!=null&&(c!=null||w!=null))||
              ((c==null)!=(w==null))||
              (u==null&&!detailed&&(c==null||w==null))||
              source.text.trim().isEmpty||
              (detailed&&(materialName.text.trim().isEmpty||
                materialUnit.text.trim().isEmpty||con==null||!con.isFinite||con<=0||
                al==null||!al.isFinite||al<0||al>100||
                mr==null||!mr.isFinite||mr<=0||u!=null));
            if(invalid){refresh(()=>error='수량·단가·노무계수·적용 노임 또는 출처를 확인하세요.');return;}
            Navigator.pop(ctx,BuildingCostInput(stage:stage,label:name,unit:unit,
              unitPrice:u,laborCoefficient:c,laborWage:w,manualQuantity:expense?q:null,
              source:source.text.trim(),sourceCode:code.text.trim(),
              sourceDate:date.text.trim(),boundSpec:item.specification,
              boundMethod:item.method,note:note.text.trim(),
              resourceName:detailed?materialName.text.trim():'',
              resourceUnit:detailed?materialUnit.text.trim():'',
              resourceConsumption:detailed?con:null,
              resourceAllowancePercent:detailed?al:null,
              resourceUnitPrice:detailed?mr:null));
          },child:const Text('검토 단가 저장')),
        ],
      )));
    Future<void>.delayed(const Duration(milliseconds:400), () {
      for(final c in [rate,coef,wage,units,source,code,date,note,
        materialName,materialUnit,consumption,allowance,materialRate]){c.dispose();}
    });
    if(!mounted||value==null)return;
    final updated=<BuildingCostInput>[
      for(final x in item.prices)if(x.stage!=stage)x,
      if(value.stage!='__DELETE__')value,
    ];
    if(await _store([for(final x in _items)
      if(x.id==item.id)x.withPrices(updated) else x])){
      _message(value.stage=='__DELETE__'?'입력 단가 삭제 완료':'건축 공종 단가·출처 저장 완료');
    }
  }

  Future<void> _exportExcel() async {
    if(!_loaded||_locked||_exporting||_items.isEmpty)return;
    setState(()=>_exporting=true);
    try{
      final output=await BuildingExcelExporter.createLocal(
        projectId:widget.projectId,projectTitle:widget.projectTitle,
        surveys:_items,meta:widget.projectMeta);
      if(!mounted)return;
      final save=await showDialog<bool>(context:context,
        builder:(ctx)=>AlertDialog(title:const Text('건축 Excel 10시트 생성'),
          content:const Text('입력 단가 출처 기준의 잠정 내역서입니다. 미확정 단가는 공란이며 기계와 동일한 총괄표 요율(검토용)을 적용합니다. 다른 위치에도 저장할까요?'),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),
            child:const Text('앱 내부 보관')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),
              child:const Text('저장 위치 선택'))]));
      if(save==true){
        final ok=await BuildingExcelExporter.saveCopy(output);
        _message(ok?'건축 Excel 내역서가 저장되었습니다.':'저장이 취소되었으며 생성본은 앱 내부에 있습니다.');
      }else{_message('건축 Excel 생성본을 앱 내부에 저장했습니다.');}
    }catch(e){_message('건축 Excel 생성 오류(조사자료 유지): $e');}
    finally{if(mounted)setState(()=>_exporting=false);}
  }

  void _openBuildingReport({List<BuildingSurveyItem>? subset}) {
    final rows = <DisciplineReportRow>[
      for (final item in (subset ?? _items))
        DisciplineReportRow(
          indexLabel: item.surveyNo.isEmpty ? '기존' : item.surveyNo,
          facility: item.facility,
          location: item.position,
          spec: '${item.specification} (${item.method})',
          condition: item.defect,
          actionPlan: '${buildingScopes[item.scope] ?? item.scope} · ${buildingOperations[item.operation] ?? item.operation}',
          memo: item.memo,
        ),
    ];
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DisciplineReportPage(
          disciplineTitle: '건축분야',
          projectId: widget.projectId,
          projectTitle: widget.projectTitle,
          meta: widget.projectMeta,
          rows: rows,
          onExportCustomFile: () => exportDisciplineReport(
            meta: widget.projectMeta ?? ExcelProjectMeta(projectId:widget.projectId,projectTitle:widget.projectTitle),
            discipline:'building', title:'건축분야', rows:[
              for(final item in (subset ?? _items)) DisciplineReportInput(id:item.id,surveyNo:item.surveyNo,
                facility:item.facility,location:item.position,spec:'${findBuildingKind(item.kindId)?.name??item.kindId} / ${item.specification} / ${item.method} / ${calculateBuildingQuantity(item).quantity??"미확정"} ${findBuildingKind(item.kindId)?.unit??""}',condition:item.defect,action:'${buildingScopes[item.scope]??item.scope} · ${buildingOperations[item.operation]??item.operation}',memo:item.memo,photos:item.photoPaths),
            ]),
        ),
      ),
    );
  }

  void _openBuildingEstimatePreview() {
    final previewLines = <EstimatePreviewLine>[];
    for (final item in _items) {
      final est = calculateBuildingEstimate(item);
      for (final row in est.rows) {
        final catKr = row.category == 'material'
            ? '재료비'
            : (row.category == 'labor' ? '노무비' : '경비');
        previewLines.add(
          EstimatePreviewLine(
            name: '${item.facility} · ${row.label}',
            spec: item.specification,
            unit: row.unit,
            quantity: row.quantity,
            unitPrice: row.priced ? row.unitRate : null,
            categoryLabel: catKr,
            amount: row.priced ? row.amount : null,
            status: row.status,
          ),
        );
      }
    }
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => EstimatePreviewPage(
          disciplineTitle: '건축분야',
          meta: widget.projectMeta ??
              ExcelProjectMeta(
                projectId: widget.projectId,
                projectTitle: widget.projectTitle,
              ),
          lines: previewLines,
          onExportExcel: _exportExcel,
        ),
      ),
    );
  }

  Map<String,List<BuildingSurveyItem>> get _surveyGroups {
    final groups=<String,List<BuildingSurveyItem>>{};
    for(final item in _items) {
      final key=item.surveyNo.trim().isEmpty?item.id:item.surveyNo.trim();
      groups.putIfAbsent(key,()=> <BuildingSurveyItem>[]).add(item);
    }
    return groups;
  }

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(
      title:const Text('건축 현장조사 · 복명 · 내역'),
      actions:[
        IconButton(
          tooltip:'건축 복명서 미리보기',
          onPressed:_loaded&&!_locked?_openBuildingReport:null,
          icon:const Icon(Icons.description_outlined),
        ),
        TextButton.icon(
          onPressed:_loaded&&!_locked?()=>_edit():null,
          icon:const Icon(Icons.add),
          label:const Text('등록'),
        ),
      ],
    ),
    body:SafeArea(top:false,minimum: const EdgeInsets.only(bottom:72),child:ListView(
      padding:const EdgeInsets.fromLTRB(16,16,16,40),children:[
      Text(widget.projectTitle,style:Theme.of(context).textTheme.titleLarge),
      const SizedBox(height:8),
      Card(
        margin:EdgeInsets.zero,
        child:ListTile(
          leading:const Icon(Icons.map_outlined),
          title:const Text('지도 서비스 · 위치도'),
          subtitle:const Text('주소검색 · 위성지도 · 갤러리 위치도 등록'),
          trailing:const Icon(Icons.chevron_right),
          onTap:()=>Navigator.push<void>(context,MaterialPageRoute<void>(
            builder:(_)=>SurveyLocationMapPage(
              projectId:widget.projectId,discipline:'building',
              surveyId:'building_default',title:'건축 · ${widget.projectTitle}',))),
        ),
      ),
      const SizedBox(height:10),
      if(_loaded&&!_locked)FilledButton.icon(
        onPressed:()=>_edit(),
        icon:const Icon(Icons.add),
        label:const Text('건축 조사 등록'),
      ),
      const SizedBox(height:12),
      if(!_loaded)const Center(child:CircularProgressIndicator()),
      if(_locked)const Card(child:ListTile(
        title:Text('원본 보호: 저장 잠금'),
        subtitle:Text('기존 건축자료를 읽는 데 실패해 자동 덮어쓰기를 막았습니다.'))),
      if(_loaded&&!_locked&&_items.isEmpty)const Card(child:Padding(
        padding:EdgeInsets.all(24),child:Text('등록된 건축 조사자료가 없습니다. 위의 등록 버튼으로 시작하세요.'))),
      Text('건축분야 조사번호별 목록 (${_surveyGroups.length}건 / 보수공종 ${_items.length}개)',
        style:Theme.of(context).textTheme.titleMedium),
      const SizedBox(height:6),
      for(final group in _surveyGroups.entries) Card(child:ExpansionTile(
        initiallyExpanded:true,
        key:ValueKey('building-survey-${group.key}'),
        title:Text('조사 ${group.value.first.surveyNo.isEmpty?'기존 자료':group.value.first.surveyNo}'),
        subtitle:Text('${group.value.first.facility} · 보수항목 ${group.value.length}건'),
        children:[
          Padding(padding:const EdgeInsets.fromLTRB(12,0,12,6),
            child:Wrap(spacing:8,runSpacing:6,children:[
              if(!_locked && group.value.first.surveyNo.trim().isNotEmpty)
                FilledButton.tonalIcon(onPressed:()=>_edit(group:group.value.first),
                  icon:const Icon(Icons.add),label:const Text('보수공종 추가')),
              OutlinedButton.icon(
                onPressed:()=>Navigator.push<void>(context,MaterialPageRoute<void>(
                  builder:(_)=>SurveyLocationMapPage(
                    projectId:widget.projectId,discipline:'building',
                    surveyId:group.key,title:'건축 · ${group.value.first.facility}',))),
                icon:const Icon(Icons.map_outlined),
                label:const Text('위성 위치도')),
              FilledButton.tonalIcon(
                onPressed:()=>_openBuildingReport(subset:group.value),
                icon:const Icon(Icons.description_outlined),
                label:const Text('복명서 만들기')),
            ])),
          for(final item in group.value)Builder(builder:(context){
        final kind=findBuildingKind(item.kindId);
        final result=calculateBuildingQuantity(item);
        final estimate=calculateBuildingEstimate(item);
        final q=result.quantity==null?'미확정':result.quantity!.toStringAsFixed(3);
        final name=kind?.name??'미지원 공종';
        return Card(child:ExpansionTile(
          title:Text('${item.surveyNo.isEmpty?'':"조사 ${item.surveyNo} · "}${item.facility} · $name'),
          subtitle:Text('${item.position} / ${buildingScopes[item.scope]??item.scope} · '
            '${buildingOperations[item.operation]??item.operation} · 사진 ${item.photoPaths.length}장\n'
            '보수수량 $q ${kind?.unit??''} · 단가/검토 ${estimate.unresolved}건'),
          children:[
            ListTile(title:Text('손상: ${item.defect} · 공법: ${item.method}'),
              subtitle:Text('규격: ${item.specification}\n현장 메모: ${item.memo.isEmpty?'없음':item.memo}'),
              isThreeLine:true),
            if(item.directQuantity!=null)ListTile(
              title:const Text('직접 실측수량 산출근거'),subtitle:Text(item.measureNote)),
            for(final issue in result.issues)Padding(
              padding:const EdgeInsets.fromLTRB(16,4,16,4),
              child:Align(alignment:Alignment.centerLeft,
                child:Text('검토 필요: $issue',style:const TextStyle(color:Colors.deepOrange)))),
            ExpansionTile(
              title:const Text('내역 및 단가 검토'),
              subtitle:Text('검토 ${estimate.unresolved}건 · 필요할 때 펼치기'),
              children:[
            for(final row in estimate.rows)ListTile(
              title:Text('${row.label} · ${row.quantity?.toStringAsFixed(3)??'미확정'} ${row.unit}'),
              subtitle:Text('${row.status}: ${row.reason}'
                '${row.resourceQuantity==null?'':' / 자재 실소요 ${row.resourceQuantity!.toStringAsFixed(3)} ${row.resourceUnit??''}'}'
                '${row.priced?' / 잠정 ${row.amount!.toStringAsFixed(0)}원':''}'),
              dense:true),
            Padding(padding:const EdgeInsets.symmetric(horizontal:12),
              child:Wrap(spacing:4,runSpacing:2,children:[
                for(final row in result.rows)
                  OutlinedButton.icon(icon:const Icon(Icons.search,size:16),
                    onPressed:_locked?null:()=>_editCost(item,row.stage),
                    label:Text('${row.description} 품·단가 수정')),
                for(final stage in buildingExpenseStages.keys)
                  OutlinedButton(onPressed:_locked?null:()=>_editCost(item,stage),
                    child:Text('${buildingExpenseStages[stage]} ${item.prices.any((x)=>x.stage==stage)?'수정':'추가'}')),
              ])),
              ],
            ),
            Padding(padding:const EdgeInsets.fromLTRB(12,4,12,8),
              child:Row(children:[
                OutlinedButton.icon(onPressed:_locked?null:()=>_edit(old:item),
                  icon:const Icon(Icons.edit_outlined,size:18),label:const Text('수정하기')),
                const SizedBox(width:8),
                TextButton.icon(onPressed:_locked?null:()=>_delete(item),
                  icon:const Icon(Icons.delete_outline),label:const Text('삭제')),
              ])),
          ],
        ));
          }),
        ],
      )),
      const SizedBox(height:16),
      Card(
        color:const Color(0xFFF6F9FC),
        child:Padding(
          padding:const EdgeInsets.all(12),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('복명서 및 내역서 만들기',
              style:Theme.of(context).textTheme.titleMedium),
            const SizedBox(height:4),
            const Text('조사한 건축 항목을 바탕으로 복명서를 작성하거나 내역서를 미리보기·Excel 출력합니다.',
              style:TextStyle(fontSize:12,color:Colors.black54)),
            const SizedBox(height:10),
            Wrap(spacing:8,runSpacing:6,children:[
              if(_loaded&&!_locked)OutlinedButton.icon(
                onPressed:()=>_openBuildingReport(),
                icon:const Icon(Icons.description_outlined),
                label:const Text('건축 복명서·이메일')),
              if(_loaded&&!_locked&&_items.isNotEmpty)FilledButton.tonalIcon(
                onPressed:_openBuildingEstimatePreview,
                icon:const Icon(Icons.preview_outlined),
                label:const Text('내역서 미리보기')),
              if(_loaded&&!_locked&&_items.isNotEmpty)FilledButton.icon(
                onPressed:_exporting?null:_exportExcel,
                icon:const Icon(Icons.table_view),
                label:Text(_exporting?'생성 중…':'건축 Excel 출력')),
            ]),
          ]),
        ),
      ),
      const SizedBox(height:40),
    ])),
  );
}
