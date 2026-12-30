import 'panel_rules.dart';
import '../survey_location_map.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../catalog_search_dialog.dart';
import '../estimate_preview_page.dart';
import '../document_file_actions.dart';
import '../krc_excel_standard.dart';
import '../price_catalog.dart';
import 'electrical_catalog.dart';
import 'electrical_draft_link.dart';
import 'electrical_models.dart';
import 'electrical_integrated_excel.dart';
import 'panel_models.dart';
import 'work_models.dart';
import 'work_rules.dart';
import 'work_revision.dart';
import 'work_pricing.dart';

Map<String,String> _readLinkWarnings(SharedPreferences prefs,String project,
    List<ElectricalWorkRecord> works) {
  try {
    final raw=prefs.getString('electrical_draft_v1_$project');
    final items=raw==null ? <ElectricalDraftItem>[] :
      ElectricalDraft.decode(raw,project).items;
    final warnings = electricalLinkWarnings(items,works);
    final unlinked = unlinkedElectricalSurveyWarning(items,works);
    if (unlinked != null) warnings['*unlinked'] = unlinked;
    final manual = electricalManualReviewWarning(items);
    if (manual != null) warnings['*manual'] = manual;
    return warnings;
  } catch (_) {
    return {'*':'조사 원본을 읽지 못해 연결 상태를 확인할 수 없습니다.'};
  }
}

class ElectricalWorkPage extends StatefulWidget {
  const ElectricalWorkPage({super.key,required this.projectId,required this.projectTitle,
    this.focusWorkId,this.embedded=false});
  final String projectId,projectTitle;
  /// Display this linked record first and expanded without changing stored order.
  final String? focusWorkId;
  final bool embedded;
  @override
  State<ElectricalWorkPage> createState()=>_ElectricalWorkPageState();
}
class _ElectricalWorkPageState extends State<ElectricalWorkPage> {
  List<ElectricalWorkRecord> _works=[];
  Map<String,String> _linkWarnings={};
  String? _lastSavedRaw;
  bool _loaded=false,_locked=false;
  String get _key=>'electrical_work_v1_${widget.projectId}';
  @override
  void initState(){super.initState();_load();}
  void _msg(String text){if(mounted){ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(content:Text(text)));}}
  Future<void> _load() async {
    try{
      final prefs=await SharedPreferences.getInstance();
      final raw=prefs.getString(_key);
      final works=raw==null?<ElectricalWorkRecord>[]:
        ElectricalWorkCollection.decode(raw,widget.projectId).works;
      if(mounted) {
        setState((){_works=works;_lastSavedRaw=raw;
          _linkWarnings=_readLinkWarnings(prefs,widget.projectId,works);_loaded=true;});
      }
    }catch(e){if(mounted)setState((){_locked=true;_loaded=true;});
      _msg('원본 보호: 전기공종 자료를 읽지 못했습니다. 저장 잠금: $e');}
  }
  Future<bool> _save(List<ElectricalWorkRecord> next) async {
    if(_locked)return false;
    try{
      final prefs=await SharedPreferences.getInstance();
      await prefs.reload();
      if(prefs.getString(_key)!=_lastSavedRaw) {
        throw StateError('다른 화면에서 내역이 변경되었습니다. 화면을 다시 열어 확인하세요.');
      }
      final encoded=ElectricalWorkCollection(projectId:widget.projectId,works:next).encode();
      if(!await prefs.setString(_key,encoded)){
        throw StateError('저장 실패');
      }
      if(mounted) {
        setState((){_works=next;_lastSavedRaw=encoded;
          _linkWarnings=_readLinkWarnings(prefs,widget.projectId,next);});
      }
      return true;
    }catch(e){_msg('원본을 변경하지 못했습니다: $e');return false;}
  }

  Future<void> _editDetails({ElectricalWorkRecord? old}) async {
    if (old != null && !workKinds.containsKey(old.kindId)) {
      _msg('이전 저장자료의 공종을 인식하지 못했습니다. 원본은 변경하지 않습니다.');
      return;
    }
    var kind=old?.kindId??'motor';
    var action=workActions.containsKey(old?.action)?old!.action:'new';
    // Custom historical specifications remain editable without changing data.
    var selectedSpec=electricalWorkSpecsFor(kind).contains(old?.specification)
      ?old!.specification:'직접입력';
    if(old==null) selectedSpec=electricalWorkSpecsFor(kind).first;
    final name=TextEditingController(text:old?.name??'');
    final spec=TextEditingController(text:selectedSpec=='직접입력'
      ?old?.specification??'':'');
    final location=TextEditingController(text:old?.location??'');
    final surveyNo=TextEditingController(text:old?.surveyNo??'');
    final q=TextEditingController(text:old==null?'1':
      old.quantityUnconfirmed?'':old.physicalQuantity.toString());
    final allowance=TextEditingController(text:old?.allowancePercent?.toString()??'');
    final removal=TextEditingController(text:old?.removalQuantity?.toString()??'');
    final term=TextEditingController(text:old?.terminationCount?.toString()??'');
    final memo=TextEditingController(text:old?.memo??'');
    String error='';
    final answer=await showDialog<ElectricalWorkRecord>(context:context,
      builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
        title:Text(old==null?'전기 시공공종 추가':'전기 시공수량 수정'),
        content:SizedBox(width:390,child:SingleChildScrollView(child:Column(
          mainAxisSize:MainAxisSize.min,children:[
          DropdownButtonFormField<String>(
            key:ValueKey('work-kind-$kind'),initialValue:kind,isExpanded:true,
            decoration:const InputDecoration(labelText:'공종'),
            items:workKinds.entries.map((e)=>DropdownMenuItem(
              value:e.key,child:Text(e.value))).toList(),
            onChanged:(x){if(x!=null && x!=kind){refresh(() {
              final previousUnit=workUnits[kind];
              kind=x;
              if(previousUnit!=workUnits[kind]) {
                q.clear();
                error='단위가 바뀌었습니다. 새 단위의 실측수량을 다시 입력하세요.';
              } else { error=''; }
              selectedSpec=electricalWorkSpecsFor(kind).first;
              spec.clear(); allowance.clear(); term.clear(); removal.clear();
            });}}),
          DropdownButtonFormField<String>(initialValue:action,isExpanded:true,
            decoration:const InputDecoration(labelText:'조치계획'),
            items:workActions.entries.map((e)=>DropdownMenuItem(
              value:e.key,child:Text(e.value))).toList(),
            onChanged:(x){if(x!=null)refresh(()=>action=x);}),
          TextField(controller:name,decoration:const InputDecoration(labelText:'설비명/노선명')),
          DropdownButtonFormField<String>(
            key:ValueKey('work-spec-$kind-$selectedSpec'),
            initialValue:selectedSpec,isExpanded:true,
            decoration:const InputDecoration(labelText:'자재 규격 선택'),
            items:electricalWorkSpecsFor(kind).map((v)=>
              DropdownMenuItem<String>(value:v,child:Text(v,overflow:TextOverflow.ellipsis)))
              .toList(),
            onChanged:(v){if(v!=null)refresh(() {selectedSpec=v; error='';});}),
          if(selectedSpec=='직접입력')TextField(controller:spec,
            decoration:const InputDecoration(
              labelText:'목록에 없는 실제 규격 입력',
              helperText:'표준 후보 외 규격은 검토용으로 보관하며 자동 단가 확정하지 않습니다.')),
          TextField(controller:surveyNo,decoration:const InputDecoration(labelText:'조사번호 (미지정 시 공란)')),
          TextField(controller:location,decoration:const InputDecoration(labelText:'설치 위치')),
          TextField(controller:q,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:InputDecoration(labelText:'실측 시공수량 (${workUnits[kind]})')),
          if(workSupportsAllowance(kind)&&action!='remove')
            TextField(controller:allowance,keyboardType:const TextInputType.numberWithOptions(decimal:true),
              decoration:const InputDecoration(labelText:'케이블 자재할증률(%, 근거 확인 후 입력)')),
          if(action!='new')TextField(controller:removal,
            keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:InputDecoration(labelText:'실측 철거수량 (${workUnits[kind]}, 별도)')),
          if(workSupportsAllowance(kind)&&action!='remove')TextField(controller:term,
            keyboardType:const TextInputType.numberWithOptions(decimal:false),
            decoration:const InputDecoration(labelText:'단말·접속 개소(없으면 0, 미확정이면 공란)')),
          TextField(controller:memo,decoration:const InputDecoration(labelText:'현장 메모')),
          if(error.isNotEmpty)Text(error,style:const TextStyle(color:Colors.red)),
          const SizedBox(height:8),const Text('단가·시공품은 저장 후 각 산출행에서 별도 입력합니다.',
            style:TextStyle(fontSize:12)),
          if(old!=null)const Text('공종·규격·조치계획 변경 시 이전 산출 기준을 이력에 보관하고, '
            '같은 규격의 자재 단가는 유지하고 노무·추가 비용은 다시 확인합니다.',
            style:TextStyle(fontSize:12,color:Colors.deepOrange)),
        ]))),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('취소')),
          FilledButton(onPressed:() async {
            double? optional(TextEditingController c)=>c.text.trim().isEmpty
              ?null:double.tryParse(c.text.trim());
            final measured=double.tryParse(q.text.trim());
            final chosenSpec=selectedSpec=='직접입력'
              ?spec.text.trim():selectedSpec;
            final a=optional(allowance),r=optional(removal),t=optional(term);
            final hasInvalid=(allowance.text.trim().isNotEmpty && a==null)||
              (removal.text.trim().isNotEmpty&&r==null)||
              (term.text.trim().isNotEmpty&&t==null);
            if(name.text.trim().isEmpty||chosenSpec.isEmpty||
              measured==null||!measured.isFinite||measured<=0||hasInvalid||
              (a!=null&&(!a.isFinite||a<0||a>100))||
              (r!=null&&(!r.isFinite||r<=0))||
              (t!=null&&(!t.isFinite||t<0||t%1!=0))) {
              refresh(()=>error='설비명·규격·수량·할증률/개소를 확인해 주세요.');return;
            }
            final sameBasis=old!=null && old.action==action &&
              old.kindId==kind && old.specification.trim()==chosenSpec;
            if(old==null) {
              final matches=matchingWorkSpecs(kind,chosenSpec,_works);
              if(matches.isNotEmpty) {
                final separate=await showDialog<bool>(context:ctx,builder:(confirmCtx)=>AlertDialog(
                  title:const Text('동일 규격 내역 확인'),
                  content:SizedBox(width:360,child:SingleChildScrollView(child:Column(
                    mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,
                    children:[
                      Text('이번 입력: ${name.text.trim()} · $measured ${workUnits[kind]}'),
                      const Text('기존 내역과 다른 물량일 때만 별도로 추가하세요.'),
                      for(final match in matches) ...[
                        const Divider(),Text(match.name),
                        Text('${match.location} · ${match.physicalQuantity} ${workUnits[match.kindId]}'),
                      ],
                    ],
                  ))),
                  actions:[
                    TextButton(onPressed:()=>Navigator.pop(confirmCtx,false),child:const Text('취소')),
                    FilledButton(onPressed:()=>Navigator.pop(confirmCtx,true),child:const Text('별도 내역 추가')),
                  ],
                ));
                if(separate!=true || !ctx.mounted) return;
              }
            }
            if(old!=null && !sameBasis) {
              final pricedCount=old.lines.where((l)=>l.stage!='custom' &&
                !workExpenseStages.containsKey(l.stage) &&
                (l.unitPrice!=null || l.laborCoefficient!=null)).length;
              final confirmed=await showDialog<bool>(context:ctx,builder:(confirmCtx)=>AlertDialog(
                title:const Text('산출 기준 변경 확인'),
                content:Text('기존 표준 단가 $pricedCount행과 철거·단말 수량은 이력에 보관합니다. '
                  '같은 규격의 자재 단가는 유지합니다. 노무·추가 비용은 다시 확인하고 규격·공종 변경 시 표준 단가는 비웁니다.'),
                actions:[
                  TextButton(onPressed:()=>Navigator.pop(confirmCtx,false),child:const Text('취소')),
                  FilledButton(onPressed:()=>Navigator.pop(confirmCtx,true),child:const Text('기준 변경')),
                ],
              ));
              if(confirmed!=true || !ctx.mounted) return;
            }
            final lines=reconcileWorkLines(previous:old,kind:kind,
              action:action,specification:chosenSpec);
            Navigator.pop(ctx,ElectricalWorkRecord(
              id:old?.id??'work_${DateTime.now().microsecondsSinceEpoch}',
              surveyNo:surveyNo.text.trim(),kindId:kind,name:name.text.trim(),specification:chosenSpec,
              basisHistory:old==null?const []:sameBasis?old.basisHistory:[...old.basisHistory,old.snapshot()],
              action:action,physicalQuantity:measured,
              allowancePercent:workSupportsAllowance(kind)&&action!='remove'?a:null,
              removalQuantity:action!='new'?r:null,
              terminationCount:workSupportsAllowance(kind)&&action!='remove'?t:null,
              location:location.text.trim(),memo:memo.text.trim(),lines:lines));
          },child:const Text('저장'))],
      )));
    // The pop animation keeps TextFields mounted briefly after showDialog returns.
    Future<void>.delayed(const Duration(milliseconds:400), () {
      name.dispose();spec.dispose();location.dispose();surveyNo.dispose();q.dispose();
      allowance.dispose();removal.dispose();term.dispose();memo.dispose();
    });
    if(answer==null||!mounted)return;
    final next=old==null?[..._works,answer]:[
      for(final w in _works)if(w.id==old.id)answer else w];
    if(await _save(next))_msg('전기 시공공종 저장. 금액 미확정 행은 검토 대상으로 표시됩니다.');
  }

  Future<void> _editExpenseLine(ElectricalWorkRecord work,String stage) async {
    final info=workExpenseStages[stage]!;
    final existing=work.lines.cast<WorkCostLine?>().firstWhere(
      (l)=>l?.stage==stage&&l?.category=='expense',orElse:()=>null);
    final target=existing??WorkCostLine(id:'expense_$stage',stage:stage,
      category:'expense',label:info.label,unit:info.unit);
    await _editPrice(work,target);
  }

  Future<void> _editPrice(ElectricalWorkRecord work,WorkCostLine line) async {
    final isExpense=workExpenseStages.containsKey(line.stage)&&line.category=='expense';
    final isCustom=line.stage=='custom';
    final hasManualQty=isExpense||isCustom;
    final labelCtrl=TextEditingController(text:line.label);
    final unitCtrl=TextEditingController(text:line.unit);
    final manualQty=TextEditingController(text:line.manualQuantity?.toString()??'1');
    final direct=TextEditingController(text:line.unitPrice?.toString()??'');
    final coef=TextEditingController(text:line.laborCoefficient?.toString()??'');
    final wage=TextEditingController(text:line.laborWage?.toString()??'');
    final source=TextEditingController(text:line.source);
    final note=TextEditingController(text:line.note);
    var mode=line.category!='labor'||line.laborCoefficient==null?'direct':'factor';
    String error='';
    PriceCatalogEntry? selectedPrice;
    final next=await showDialog<WorkCostLine>(context:context,
      builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
        title:Text('${line.label} · 단가 근거'),
        content:SizedBox(width:360,child:SingleChildScrollView(child:Column(
          mainAxisSize:MainAxisSize.min,children:[
            Text('${work.specification} · ${line.unit}당',style:const TextStyle(fontSize:12)),
            if(line.reviewRequired) Padding(padding:const EdgeInsets.symmetric(vertical:8),
              child:Text(line.reviewReason.isEmpty?'이전 기준 단가 재확인 필요':line.reviewReason,
                style:const TextStyle(color:Colors.deepOrange,fontWeight:FontWeight.bold))),
            if(line.category=='labor')DropdownButtonFormField<String>(initialValue:mode,
              decoration:const InputDecoration(labelText:'노무비 산정 방식'),
              items:const [DropdownMenuItem(value:'direct',child:Text('원/단위 일위대가 입력')),
                DropdownMenuItem(value:'factor',child:Text('품셈계수 × 노임'))],
              onChanged:(v){if(v!=null)refresh(()=>mode=v);}),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showCatalogQuickSearch(
                  ctx,
                  initialQuery: '${work.name} ${work.specification}',
                );
                if (picked == null || !ctx.mounted) return;
                final pickedPrice = line.category == 'material' ? picked.material
                  : line.category == 'labor' ? picked.labor : picked.expense;
                if(picked.unit.trim()!=line.unit.trim() || !pickedPrice.isFinite || pickedPrice<=0 ||
                  (line.category=='material' &&
                    (picked.source!='2026 설계단가' ||
                      normalizeWorkSpec(picked.spec)!=normalizeWorkSpec(work.specification)))) {
                  refresh(()=>error='비용 분류·단위·규격이 일치하는 단가만 적용할 수 있습니다.');
                  return;
                }
                refresh(() {
                  error = '';
                  selectedPrice = picked;
                  mode = 'direct';
                  direct.text = pickedPrice.toStringAsFixed(0);
                  source.text = '${picked.source} / ${picked.code.isEmpty ? picked.name : picked.code}';
                  note.text = picked.spec;
                });
              },
              icon: const Icon(Icons.search),
              label: const Text('2026 품셈·단가 적용'),
            ),
            if(line.category=='material') OutlinedButton.icon(
              onPressed:(){
                Navigator.pop(ctx);
                _selectMaterialPrice(work,line);
              },
              icon:const Icon(Icons.list_alt),
              label:const Text('규격 일치 자재단가 후보'),
            ),
            if(isCustom) ...[
              TextField(controller:labelCtrl,decoration:const InputDecoration(labelText:'품명')),
              TextField(controller:unitCtrl,decoration:const InputDecoration(labelText:'단위')),
            ],
            if(hasManualQty)TextField(controller:manualQty,
              keyboardType:const TextInputType.numberWithOptions(decimal:true),
              decoration:InputDecoration(labelText:'실측 수량 (${line.unit})')),
            if(mode=='direct')TextField(controller:direct,
              keyboardType:const TextInputType.numberWithOptions(decimal:true),
              decoration:const InputDecoration(labelText:'적용단가 (원/단위)')),
            if(mode=='factor') ...[
              TextField(controller:coef,keyboardType:const TextInputType.numberWithOptions(decimal:true),
                decoration:const InputDecoration(labelText:'노무계수 (인/단위)')),
              TextField(controller:wage,keyboardType:const TextInputType.numberWithOptions(decimal:true),
                decoration:const InputDecoration(labelText:'시중노임 (원/인)')),
            ],
            TextField(controller:source,decoration:const InputDecoration(
              labelText:'단가 근거·기준일/견적번호')),
            TextField(controller:note,decoration:const InputDecoration(labelText:'검토 메모')),
            if(error.isNotEmpty)Text(error,style:const TextStyle(color:Colors.red)),
            const Text('숫자는 근거 자료와 대조해 입력해 주세요. 근거가 없으면 공란으로 남깁니다.',
              style:TextStyle(fontSize:12)),
          ]))),
        actions:[
          if(isCustom||isExpense) TextButton(
            onPressed:()=>Navigator.pop(ctx,const WorkCostLine(id:'__DELETE__',stage:'',category:'',label:'',unit:'')),
            child:const Text('행 삭제',style:TextStyle(color:Colors.red)),
          ),
          TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('취소')),
          FilledButton(onPressed:(){
            double? parse(TextEditingController c)=>c.text.trim().isEmpty
              ?null:double.tryParse(c.text.trim());
            final mq=hasManualQty?parse(manualQty):null;
            final p=mode=='direct'?parse(direct):null;
            final c=mode=='factor'?parse(coef):null;
            final w=mode=='factor'?parse(wage):null;
            if(isCustom&&labelCtrl.text.trim().isEmpty) {
              refresh(()=>error='품명을 입력해 주세요.');return;
            }
            if(hasManualQty&&(mq==null||!mq.isFinite||mq<=0)) {
              refresh(()=>error='실측 수량은 양수여야 합니다.');return;
            }
            if((mode=='direct'&&direct.text.trim().isNotEmpty&&(p==null||!p.isFinite||p<=0))||
              (mode=='factor'&&((coef.text.trim().isNotEmpty&&(c==null||!c.isFinite||c<=0))||
                (wage.text.trim().isNotEmpty&&(w==null||!w.isFinite||w<=0))))) {
              refresh(()=>error='입력된 단가와 품셈계수는 양수여야 합니다.');return;
            }
            final chosen=selectedPrice;
            final selectedRate=chosen==null?null:line.category=='material'?chosen.material:
              line.category=='labor'?chosen.labor:chosen.expense;
            final fromCatalog=chosen!=null && p==selectedRate &&
              source.text.trim()=='${chosen.source} / ${chosen.code.isEmpty?chosen.name:chosen.code}';
            final unchanged=p==line.unitPrice && c==line.laborCoefficient &&
              w==line.laborWage && source.text.trim()==line.source;
            final nextLabel=isCustom?labelCtrl.text.trim():line.label;
            final nextUnit=isCustom&&unitCtrl.text.trim().isNotEmpty?unitCtrl.text.trim():line.unit;
            Navigator.pop(ctx,WorkCostLine(
              id:line.id,stage:line.stage,category:line.category,
              label:nextLabel,unit:nextUnit,
              unitPrice:p,laborCoefficient:c,laborWage:w,
              manualQuantity:mq??line.manualQuantity,
              source:source.text.trim(),catalogId:fromCatalog?chosen.id:unchanged?line.catalogId:'',
              catalogCode:fromCatalog?chosen.code:unchanged?line.catalogCode:'',
              catalogDate:fromCatalog?chosen.date:unchanged?line.catalogDate:'',
              note:note.text.trim(),
            ));
          },child:Text(line.reviewRequired?'검토 후 저장':'저장'))],
      )));
    Future<void>.delayed(const Duration(milliseconds:400), () {
      labelCtrl.dispose();unitCtrl.dispose();
      manualQty.dispose();direct.dispose();coef.dispose();wage.dispose();source.dispose();note.dispose();
    });
    if(next==null||!mounted)return;
    if(next.id=='__DELETE__') {
      await _save([for(final w in _works)if(w.id==work.id)
        w.withLines(w.lines.where((l)=>l.id!=line.id).toList()) else w]);
      return;
    }
    await _save([for(final w in _works)if(w.id==work.id)
      w.withLines(w.lines.any((l)=>l.id==line.id)
        ?[for(final l in w.lines)if(l.id==line.id)next else l]
        :[...w.lines,next]) else w]);
  }

  Future<void> _addCustomLine(ElectricalWorkRecord work) async {
    final picked = await showCatalogQuickSearch(
      context,
      initialQuery: '${work.name} ${work.specification}'.trim(),
    );
    if (picked == null || !mounted) return;
    var category = picked.material > 0
        ? 'material'
        : picked.labor > 0
            ? 'labor'
            : 'expense';
    double initialPrice() => category == 'material'
        ? (picked.material > 0 ? picked.material : picked.total)
        : category == 'labor'
            ? (picked.labor > 0 ? picked.labor : picked.total)
            : (picked.expense > 0 ? picked.expense : picked.total);
    final labelCtrl = TextEditingController(text: picked.name);
    final unitCtrl = TextEditingController(text: picked.unit.isEmpty ? '식' : picked.unit);
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController(text: initialPrice() > 0 ? initialPrice().toStringAsFixed(0) : '');
    final sourceCtrl = TextEditingController(text: '${picked.source} / ${picked.code.isEmpty ? picked.name : picked.code}');
    final noteCtrl = TextEditingController(text: picked.spec);
    String error = '';
    final added = await showDialog<WorkCostLine>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('2026 품셈·단가 항목 추가'),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: '비용 구분'),
                    items: const [
                      DropdownMenuItem(value: 'material', child: Text('재료비')),
                      DropdownMenuItem(value: 'labor', child: Text('노무비')),
                      DropdownMenuItem(value: 'expense', child: Text('경비')),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      refresh(() {
                        category = v;
                        final p = initialPrice();
                        if (p > 0) priceCtrl.text = p.toStringAsFixed(0);
                      });
                    },
                  ),
                  TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: '품명')),
                  TextField(controller: unitCtrl, decoration: const InputDecoration(labelText: '단위')),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: '실측 수량'),
                  ),
                  TextField(
                    controller: priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: '적용단가 (원/단위)'),
                  ),
                  TextField(controller: sourceCtrl, decoration: const InputDecoration(labelText: '단가 근거·코드')),
                  TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: '규격·메모')),
                  if (error.isNotEmpty) Text(error, style: const TextStyle(color: Colors.red)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
            FilledButton(
              onPressed: () {
                final q = double.tryParse(qtyCtrl.text.trim());
                final p = priceCtrl.text.trim().isEmpty ? null : double.tryParse(priceCtrl.text.trim());
                if (labelCtrl.text.trim().isEmpty || unitCtrl.text.trim().isEmpty) {
                  refresh(() => error = '품명과 단위를 입력해 주세요.');
                  return;
                }
                if (q == null || !q.isFinite || q <= 0) {
                  refresh(() => error = '실측 수량은 양수여야 합니다.');
                  return;
                }
                if (priceCtrl.text.trim().isNotEmpty && (p == null || !p.isFinite || p <= 0)) {
                  refresh(() => error = '단가는 양수여야 합니다.');
                  return;
                }
                Navigator.pop(
                  ctx,
                  WorkCostLine(
                    id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
                    stage: 'custom',
                    category: category,
                    label: labelCtrl.text.trim(),
                    unit: unitCtrl.text.trim(),
                    manualQuantity: q,
                    unitPrice: p,
                    source: sourceCtrl.text.trim(),
                    catalogId: picked.id,
                    catalogCode: picked.code,
                    catalogDate: picked.date,
                    note: noteCtrl.text.trim(),
                  ),
                );
              },
              child: const Text('추가'),
            ),
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      labelCtrl.dispose();
      unitCtrl.dispose();
      qtyCtrl.dispose();
      priceCtrl.dispose();
      sourceCtrl.dispose();
      noteCtrl.dispose();
    });
    if (added == null || !mounted) return;
    await _save([for (final w in _works) if (w.id == work.id) w.withLines([...w.lines, added]) else w]);
  }

  Future<void> _selectMaterialPrice(ElectricalWorkRecord work,WorkCostLine line) async {
    try {
      final catalog=await PriceCatalogRepository.instance.load();
      if(!mounted)return;
      final query=TextEditingController(text:workKinds[work.kindId]??'');
      var matches=workMaterialCandidates(catalog,work,line,query:query.text);
      final chosen=await showDialog<PriceCatalogEntry>(context:context,
        builder:(ctx)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(
          title:const Text('2026 설계단가 자재 후보 · 수동 선택'),
          content:SizedBox(width:400,height:390,child:Column(children:[
            Text('기준 규격: ${work.specification} / ${line.unit}'),
            TextField(controller:query,decoration:const InputDecoration(labelText:'품명 검색'),
              onChanged:(x)=>refresh(()=>matches=workMaterialCandidates(
                catalog,work,line,query:x))),
            Expanded(child:matches.isEmpty
              ?const Center(child:Text('일치하는 규격·단위 후보 없음. 수동 근거 입력 필요.'))
              :ListView.builder(itemCount:matches.length,itemBuilder:(ctx,i){
                final e=matches[i];
                return ListTile(title:Text('${e.name} · ${e.material}원/${e.unit}'),
                  subtitle:Text('${e.code} / ${e.spec} / ${e.date}'),
                  onTap:()=>Navigator.pop(ctx,e));
              })),
          ])),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('닫기'))],
        )));
      Future<void>.delayed(const Duration(milliseconds:400), query.dispose);
      if(chosen==null||!mounted)return;
      final replacement=adoptWorkMaterialPrice(work,line,chosen);
      await _save([for(final w in _works)if(w.id==work.id)
        w.withLines(w.lines.any((l)=>l.id==line.id)
          ? [for(final l in w.lines)if(l.id==line.id)replacement else l]
          : [...w.lines,replacement]) else w]);
    }catch(e){_msg('카탈로그 검색 오류: $e');}
  }

  Future<void> _resolveLineConflict(ElectricalWorkRecord work) async {
    final ids=conflictingWorkLineIds(work);
    if(ids.isEmpty) return;
    final id=ids.first;
    final candidates=work.lines.where((l)=>l.id==id).toList();
    final templates=workKinds.containsKey(work.kindId) && workActions.containsKey(work.action)
      ? defaultWorkLines(work.kindId,work.action) : <WorkCostLine>[];
    final template=templates.where((l)=>l.id==id).firstOrNull;
    final chosen=await showDialog<WorkCostLine>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('중복·표준행 검토'),
      content:SizedBox(width:360,child:SingleChildScrollView(child:Column(
        mainAxisSize:MainAxisSize.min,children:[
          const Text('유지할 행을 선택합니다. 원본 전체는 이력에 보관됩니다.'),
          for(final line in candidates)
            ListTile(title:Text('${line.label} / ${line.unit}'),
              subtitle:Text('단가 ${line.unitPrice??'-'} · ${line.source}'),
              enabled:template==null || validStandardWorkLine(work,line),
              onTap:()=>Navigator.pop(ctx,line)),
          if(template!=null)TextButton(onPressed:()=>Navigator.pop(ctx,template),
            child:const Text('표준행으로 재생성 (단가 비움)')),
        ],
      ))),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('취소'))],
    ));
    if(chosen==null || !mounted) return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('행 정리 확인'),
      content:const Text('선택한 행만 사용하고 나머지는 이전 산출 이력에 보관합니다.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('취소')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('정리'))],
    ));
    if(yes!=true || !mounted) return;
    var inserted=false;
    final unique=<WorkCostLine>[];
    for(final line in work.lines) {
      if(line.id!=id) { unique.add(line); }
      else if(!inserted) { unique.add(chosen); inserted=true; }
    }
    await _save([for(final w in _works)if(w.id==work.id)
      w.withLines(unique,saveSnapshot:true) else w]);
  }

  Future<void> _showBasisHistory(ElectricalWorkRecord work) async {
    final previous=await showDialog<ElectricalWorkRecord>(context:context,
      builder:(ctx)=>AlertDialog(
        title:const Text('이전 산출 기준·단가 이력'),
        content:SizedBox(width:400,child:SingleChildScrollView(child:Column(
          mainAxisSize:MainAxisSize.min,children:[
            for(final entry in work.basisHistory.reversed)
              ExpansionTile(
                title:Text('${entry.specification} · ${workActions[entry.action]??entry.action}'),
                subtitle:Text('${DateTime.tryParse(entry.revisionSavedAt)?.toLocal().toString().split('.').first??'시각 미지정'} · '
                  '${entry.physicalQuantity} ${workUnits[entry.kindId]??''}'),
                children:[
                  if(entry.removalQuantity!=null)Text('철거 ${entry.removalQuantity}'),
                  for(final line in entry.lines)
                    ListTile(dense:true,title:Text(line.label),subtitle:Text(
                      '단가 ${line.unitPrice??'-'} · 노무계수 ${line.laborCoefficient??'-'} × ${line.laborWage??'-'} · ${line.source}')),
                  TextButton(onPressed:()=>Navigator.pop(ctx,entry),child:const Text('이 기준 복원 선택')),
                ],
              ),
          ],
        ))),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('닫기'))],
      ));
    if(previous==null || !mounted) return;
    final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('이전 기준 복원'),
      content:Text('현재 ${work.physicalQuantity} ${workUnits[work.kindId]??''} → 이전 '
        '${previous.physicalQuantity} ${workUnits[previous.kindId]??''}. 규격·조치·단가도 복원합니다. '
        '현재 기준은 이력에 보관됩니다.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('취소')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('복원'))],
    ));
    if(yes!=true || !mounted) return;
    await _save([for(final w in _works)if(w.id==work.id)w.restoreBasis(previous) else w]);
  }

  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:widget.embedded?null:AppBar(title:const Text('전동기·케이블·배관/트레이 내역')),
    floatingActionButton:_loaded&&!_locked?FloatingActionButton.extended(
      heroTag:'electrical-work-add',
      onPressed:()=>_editDetails(),icon:const Icon(Icons.add),label:const Text('시공공종 추가')):null,
    body:SafeArea(top:false,minimum:const EdgeInsets.only(bottom:72),child:ListView(padding:const EdgeInsets.fromLTRB(16,16,16,96),children:[
      Text(widget.projectTitle,style:Theme.of(context).textTheme.titleLarge),
      const Text('케이블 자재할증은 자재에만 적용. 철거물량·단말 개소를 실제 값으로 분리. '
        '품셈/단가 미확정 항목의 금액은 공란으로 표시됩니다.'),
      if(widget.focusWorkId!=null) const Padding(
        padding:EdgeInsets.only(top:8),
        child:Card(child:ListTile(
          leading:Icon(Icons.info_outline),
          title:Text('연결 내역 검토'),
          subtitle:Text('조사 수정은 연결 내역에 자동 반영되지 않습니다. 수량·단가를 여기서 확인하세요.'),
        )),
      ),
      const SizedBox(height:12),
      if(!_loaded)const Center(child:CircularProgressIndicator()),
      if(_linkWarnings['*unlinked']!=null) Padding(
        padding:const EdgeInsets.only(bottom:8),
        child:Text(_linkWarnings['*unlinked']!,style:const TextStyle(color:Colors.deepOrange))),
      if(_linkWarnings['*']!=null)Text(_linkWarnings['*']!,
        style:const TextStyle(color:Colors.deepOrange)),
      if(_locked)const Card(child:ListTile(title:Text('데이터 잠금'),
        subtitle:Text('읽기 오류로 기존 자료 덮어쓰기를 막았습니다.'))),
      if(_loaded&&!_locked&&_works.isEmpty)const Padding(
        padding:EdgeInsets.symmetric(vertical:24),child:Text('시공공종을 추가해 주세요.')),
      // Reorder only the view, not the persisted records.
      for(final work in [
        ..._works.where((w)=>w.id==widget.focusWorkId),
        ..._works.where((w)=>w.id!=widget.focusWorkId),
      ])Builder(builder:(ctx){
        final result=calculateWorkEstimate(work);
        return Card(child:ExpansionTile(
          key:PageStorageKey('electrical-work-${work.id}-focus-${work.id==widget.focusWorkId}'),
          initiallyExpanded:work.id==widget.focusWorkId,
          title:Text('${work.name} · ${workKinds[work.kindId]??work.kindId}'),
          subtitle:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(work.id.startsWith('draft:')
              ? '조사 연동 · ${work.surveyNo.isEmpty ? '번호 미지정' : '조사 ${work.surveyNo}'}'
              : '수동 내역${work.surveyNo.isEmpty ? '' : ' · 조사 ${work.surveyNo}'}'),
            Text('${work.physicalQuantity} ${workUnits[work.kindId]} · '
              '${workActions[work.action]} · 검토 ${result.unresolvedCount}건'),
            Text(work.specification,maxLines:2,overflow:TextOverflow.ellipsis),
          ]),
          children:[
            Wrap(spacing:4,children:[
              TextButton.icon(onPressed:()=>Navigator.push<void>(context,
                MaterialPageRoute<void>(builder:(_)=>SurveyLocationMapPage(
                  projectId:widget.projectId, discipline:'electrical_work',
                  surveyId:work.id, title:'전기 공종 · ${work.name}'))),
                icon:const Icon(Icons.map_outlined),label:const Text('위치도')),
              TextButton.icon(onPressed:_locked?null:()=>_editDetails(old:work),
                icon:const Icon(Icons.edit),label:const Text('수량·규격 수정')),
              if(conflictingWorkLineIds(work).isNotEmpty)TextButton.icon(
                onPressed:_locked?null:()=>_resolveLineConflict(work),
                icon:const Icon(Icons.rule),label:const Text('중복·표준행 검토')),
              if(work.basisHistory.isNotEmpty)TextButton.icon(
                onPressed:_locked?null:()=>_showBasisHistory(work),
                icon:const Icon(Icons.history),label:const Text('이전 산출 이력')),
              TextButton.icon(onPressed:_locked?null:()async{
                final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
                  title:const Text('전기공종 삭제'),content:Text('${work.name}을 삭제하시겠습니까?'),
                  actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('취소')),
                    TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('삭제'))]));
                if(yes==true)await _save(_works.where((w)=>w.id!=work.id).toList());
              },icon:const Icon(Icons.delete_outline),label:const Text('삭제')),
            ]),
            if(_linkWarnings[work.id]!=null)Padding(
              padding:const EdgeInsets.all(12),
              child:Text(_linkWarnings[work.id]!,style:const TextStyle(color:Colors.deepOrange))),
            for(final issue in result.issues)Padding(padding:const EdgeInsets.symmetric(horizontal:16),
              child:Text('검토: $issue',style:const TextStyle(color:Colors.deepOrange))),
            for(final row in result.rows)ListTile(
              isThreeLine:true,title:Text('${row.line.label} (${row.line.unit})'),
              subtitle:Text('수량: ${row.quantity?.toStringAsFixed(3)??'미확정'} · '
                '${row.status}${row.amount==null?'':' · 잠정 ${row.amount!.toStringAsFixed(0)}원'}\n'
                '${row.reason}'),
              trailing:OutlinedButton.icon(
                onPressed:_locked?null:()=>_editPrice(work,row.line),
                icon:const Icon(Icons.edit_outlined,size:16),
                label:const Text('수정·품 적용'),
              ),
              onTap:_locked?null:()=>_editPrice(work,row.line),
            ),
            Padding(padding:const EdgeInsets.fromLTRB(12,4,12,10),
              child:Wrap(spacing:4,runSpacing:2,children:[
                for(final row in result.rows)
                  OutlinedButton.icon(
                    icon:const Icon(Icons.search,size:16),
                    onPressed:_locked?null:()=>_editPrice(work,row.line),
                    label:Text('${row.line.label} 품·단가 수정')),
                OutlinedButton.icon(
                  icon:const Icon(Icons.add,size:16),
                  onPressed:_locked?null:()=>_addCustomLine(work),
                  label:const Text('2026 품셈·단가 추가'),
                ),
                for(final entry in workExpenseStages.entries)
                  OutlinedButton(
                    onPressed:_locked?null:()=>_editExpenseLine(work,entry.key),
                    child:Text('${entry.value.label} ${work.lines.any((x)=>x.stage==entry.key&&x.category=='expense')?'수정':'추가'}')),
              ])),
          ],
        ));
      }),
      const SizedBox(height:84),
    ])),
  );
}

/// Called from main electrical screen. Loads both submodules, independent of
/// BUILD96 measurement-only notebook to prevent duplicate priced quantities.
class ElectricalIntegratedExportButton extends StatefulWidget {
  const ElectricalIntegratedExportButton({super.key,required this.projectId,
    required this.projectTitle,this.projectMeta});
  final String projectId,projectTitle;
  final ExcelProjectMeta? projectMeta;
  @override
  State<ElectricalIntegratedExportButton> createState()=>_ElectricalIntegratedExportButtonState();
}
class _ElectricalIntegratedExportButtonState extends State<ElectricalIntegratedExportButton> {
  bool busy=false;
  void _toast(String s){if(mounted){ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(content:Text(s)));}}
  Future<void> _preview() async {
    try {
    final prefs=await SharedPreferences.getInstance();
    await prefs.reload();
    final panelsRaw=prefs.getString('electrical_panel_v1_${widget.projectId}');
    final workRaw=prefs.getString('electrical_work_v1_${widget.projectId}');
    final panels=panelsRaw==null?<ElectricalPanelRecord>[]:
      ElectricalPanelCollection.decode(panelsRaw,widget.projectId).panels;
    final works=workRaw==null?<ElectricalWorkRecord>[]:
      ElectricalWorkCollection.decode(workRaw,widget.projectId).works;
    if(panels.isEmpty&&works.isEmpty){_toast('배전반 또는 시공공종을 먼저 등록해 주세요.');return;}
    final linkWarnings=_readLinkWarnings(prefs,widget.projectId,works);
    final previewLines=<EstimatePreviewLine>[];
    for(final panel in panels){
      final res=calculatePanelEstimate(panel);
      for(final row in res.rows){
        final l=row.line;
        final catKr=l.category=='material'?'재료비':(l.category=='labor'?'노무비':'경비');
        previewLines.add(EstimatePreviewLine(
          name:'${panel.name} · ${l.label}',
          spec:l.specification,unit:l.unit,
          quantity:l.included?l.quantity:null,
          unitPrice:row.status=='산출 가능'?(l.unitPrice??(l.laborCoefficient!=null&&l.laborWage!=null?l.laborCoefficient!*l.laborWage!:null)):null,
          categoryLabel:catKr,
          amount:row.status=='산출 가능'?row.amount:null,
          status:row.status,
        ));
      }
    }
    for(final work in works){
      final res=calculateWorkEstimate(work);
      for(final row in res.rows){
        final l=row.line;
        final catKr=l.category=='material'?'재료비':(l.category=='labor'?'노무비':'경비');
        final rate=row.status=='산출 가능'&&row.amount!=null&&row.quantity!=null&&row.quantity!>0?row.amount!/row.quantity!:null;
        previewLines.add(EstimatePreviewLine(
          name:'${work.name} · ${l.label}',
          spec:work.specification,unit:l.unit,
          quantity:row.quantity,unitPrice:rate,
          categoryLabel:catKr,
          amount:row.status=='산출 가능'?row.amount:null,
          status:row.status,
        ));
      }
    }
    if(!mounted)return;
    await Navigator.push<void>(context,MaterialPageRoute<void>(
      builder:(_)=>EstimatePreviewPage(
        disciplineTitle:'전기공사',
        meta:widget.projectMeta??ExcelProjectMeta(projectId:widget.projectId,projectTitle:widget.projectTitle),
        lines:previewLines,
        warnings:linkWarnings.entries.map((e)=>e.key.startsWith('*')?e.value:
          '${works.firstWhere((w)=>w.id==e.key).name}: ${e.value}').toList(),
        onExportExcel:_export,
      ),
    ));
    } catch(e) {
      _toast('미리보기 실패(기존 자료는 유지됩니다): $e');
    }
  }
  Future<void> _export() async {
    if(busy)return;
    setState(()=>busy=true);
    try {
      final prefs=await SharedPreferences.getInstance();
      await prefs.reload();
      final panelsRaw=prefs.getString('electrical_panel_v1_${widget.projectId}');
      final workRaw=prefs.getString('electrical_work_v1_${widget.projectId}');
      final panels=panelsRaw==null?<ElectricalPanelRecord>[]:
        ElectricalPanelCollection.decode(panelsRaw,widget.projectId).panels;
      final works=workRaw==null?<ElectricalWorkRecord>[]:
        ElectricalWorkCollection.decode(workRaw,widget.projectId).works;
      if(panels.isEmpty&&works.isEmpty){_toast('배전반 또는 시공공종을 먼저 등록해 주세요.');return;}
      final linkWarnings=_readLinkWarnings(prefs,widget.projectId,works);
      if(linkWarnings.isNotEmpty && mounted) {
        final proceed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
          title:const Text('조사와 내역 확인'),
          content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,
            crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('조사와 다른 내역 또는 원 조사 확인이 필요한 내역이 있습니다. 현재 내역 기준으로 출력합니다.'),
              for(final warning in linkWarnings.values) Text('• $warning'),
            ])),
          actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('취소')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('확인 후 출력'))],
        ));
        if(proceed!=true || !mounted)return;
      }
      final output=await ElectricalIntegratedExcel.createLocal(
        projectId:widget.projectId,projectTitle:widget.projectTitle,
        panels:panels,works:works,meta:widget.projectMeta,linkWarnings:linkWarnings);
      if(!mounted)return;
      await showGeneratedExcelActions(context, path: output.path,
        title: '전기 통합 내역서',
        saveCopy: () => ElectricalIntegratedExcel.saveCopy(output));
    }catch(e){_toast('내역서 생성 실패(기존 조사자료는 유지): $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context)=>Wrap(spacing:8,runSpacing:6,children:[
    FilledButton.tonalIcon(
      onPressed:busy?null:_preview,
      icon:const Icon(Icons.preview_outlined),
      label:const Text('내역서 미리보기')),
    FilledButton.icon(
      onPressed:busy?null:_export,
      icon:const Icon(Icons.table_view),
      label:Text(busy?'생성 중…':'Excel 출력')),
  ]);
}
