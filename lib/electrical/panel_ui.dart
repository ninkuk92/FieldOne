import '../krc_excel_standard.dart';
import '../survey_location_map.dart';
import '../catalog_search_dialog.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'panel_catalog.dart';
import 'panel_models.dart';
import 'panel_rules.dart';
import 'panel_pricing.dart';
import 'panel_excel_exporter.dart';
import '../price_catalog.dart';

/// Panel-level breakdown is separate from the BUILD96 generic electrical list.
/// It preserves original machine-project JSON and existing electrical drafts.
class ElectricalPanelPage extends StatefulWidget {
  const ElectricalPanelPage({super.key, required this.projectId,
    required this.projectTitle,this.projectMeta,this.embedded=false,this.focusPanelId});
  final String projectId;
  final String projectTitle;
  final ExcelProjectMeta? projectMeta;
  final bool embedded;
  final String? focusPanelId;
  @override
  State<ElectricalPanelPage> createState() => _ElectricalPanelPageState();
}

class _ElectricalPanelPageState extends State<ElectricalPanelPage> {
  List<ElectricalPanelRecord> _panels = <ElectricalPanelRecord>[];
  String? _lastSavedRaw;
  bool _loaded = false;
  bool _locked = false;
  bool _exporting = false;
  String get _storageKey => 'electrical_panel_v1_${widget.projectId}';
  @override
  void initState() { super.initState(); _load(); }
  void _info(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      final panels = raw == null ? <ElectricalPanelRecord>[] :
        ElectricalPanelCollection.decode(raw, widget.projectId).panels;
      if (!mounted) return;
      setState(() { _panels = panels; _lastSavedRaw = raw; _loaded = true; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _loaded = true; _locked = true; });
      _info('자료 복원 오류: 저장을 잠가 원본을 보호했습니다. $error');
    }
  }
  Future<bool> _save(List<ElectricalPanelRecord> next) async {
    if (_locked) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      if (prefs.getString(_storageKey) != _lastSavedRaw) {
        throw StateError('다른 화면에서 배전반 내역이 변경되었습니다. 다시 열어 확인하세요.');
      }
      final encoded = ElectricalPanelCollection(
        projectId: widget.projectId, panels: next).encode();
      if (!await prefs.setString(_storageKey, encoded)) {
        throw StateError('저장소 쓰기가 거부되었습니다.');
      }
      if (mounted) setState(() { _panels = next; _lastSavedRaw = encoded; });
      return true;
    } catch (e) {
      _info('저장 실패: $e');
      return false;
    }
  }


  Future<void> _exportExcel() async {
    if (!_loaded || _locked || _panels.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final output = await PanelExcelExporter.createLocal(
        projectId: widget.projectId, projectTitle: widget.projectTitle,
        panels: _panels, meta: widget.projectMeta,
      );
      if (!mounted) return;
      final doSave = await showDialog<bool>(context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('전기 배전반 검토용 Excel 생성'),
          content: const Text('10개 시트를 작성했습니다. 미확정 항목은 '
            '공란이며 기계 총괄표 요율은 검토용입니다. 파일을 저장하시겠습니까?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('나중에')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('저장 위치 선택')),
          ],
        ),
      );
      if (doSave == true) {
        final saved = await PanelExcelExporter.saveCopy(output);
        _info(saved ? '전기 검토용 Excel을 저장했습니다.'
          : '파일 저장이 취소되었습니다. 생성본은 앱 내부에 남아 있습니다.');
      } else {
        _info('앱 내부에 검토용 Excel을 생성했습니다.');
      }
    } catch (error) {
      _info('전기 Excel 생성·저장 실패: $error');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _newPanel() async {
    final name = TextEditingController();
    final volts = TextEditingController();
    final location = TextEditingController();
    var type = 'hv';
    var action = 'full';
    var formError = '';
    final answer = await showDialog<Map<String, String>>(
      context: context, builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => AlertDialog(
          title: const Text('배전반 조사 추가'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DropdownButtonFormField<String>(initialValue: type,
                decoration: const InputDecoration(labelText: '반 분류'),
                items: panelTypeLabels.entries.map((e) => DropdownMenuItem(
                  value: e.key, child: Text(e.value))).toList(),
                onChanged: (x) { if (x != null) refresh(() => type = x); }),
              TextField(controller: name, decoration: const InputDecoration(
                labelText: '반 이름 (예: 1호기 VCB반)')),
              TextField(controller: volts, decoration: const InputDecoration(
                labelText: '정격전압·용량 / 실제 제원')),
              TextField(controller: location, decoration: const InputDecoration(
                labelText: '설치 위치')),
              DropdownButtonFormField<String>(initialValue: action,
                decoration: const InputDecoration(labelText: '작업 범위'),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem(value: 'full', child: Text('전체 교체')),
                  DropdownMenuItem(value: 'partial', child: Text('부분 교체·보수')),
                ], onChanged: (x) { if (x != null) refresh(() => action = x); }),
              if (formError.isNotEmpty) Text(formError, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 8),
              const Text('전체교체는 구성품·작업 검토목록만 생성합니다. '
                '품셈 수량과 단가는 입력·검증 전까지 미확정입니다.',
                style: TextStyle(fontSize: 12)),
            ])),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
            FilledButton(onPressed: () {
              if (name.text.trim().isEmpty) {
                refresh(() => formError = '반 이름을 입력해 주세요.');
                return;
              }
              Navigator.pop(ctx, <String, String>{
                'name': name.text.trim(), 'type': type, 'action': action,
                'voltage': volts.text.trim(), 'location': location.text.trim(),
              });
            }, child: const Text('추가')),
          ],
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds:400), () {
      name.dispose(); volts.dispose(); location.dispose();
    });
    if (!mounted || answer == null) return;
    final panel = ElectricalPanelRecord(
      id: 'panel_${DateTime.now().microsecondsSinceEpoch}',
      panelType: answer['type']!, name: answer['name']!, action: answer['action']!,
      voltage: answer['voltage']!, location: answer['location']!,
      lines: buildPanelReviewLines(answer['type']!, answer['action']!),
    );
    if (await _save(<ElectricalPanelRecord>[..._panels, panel])) {
      _info('반별 구성품 검토목록을 생성했습니다. 시공품·단가는 아직 미확정입니다.');
    }
  }

  Future<bool> _updatePanel(ElectricalPanelRecord changed) => _save(<ElectricalPanelRecord>[
    for (final p in _panels) if (p.id == changed.id) changed else p,
  ]);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.embedded ? null : AppBar(title: const Text('배전반 구성품별 내역 · 검토용')),
    floatingActionButton: _loaded && !_locked ? FloatingActionButton.extended(
      heroTag: 'electrical-panel-add',
      onPressed: _newPanel, icon: const Icon(Icons.add),
      label: const Text('배전반 추가')) : null,
    body: SafeArea(top:false, minimum:const EdgeInsets.only(bottom:72), child:ListView(padding: const EdgeInsets.fromLTRB(16,16,16,96), children: <Widget>[
      Text(widget.projectTitle, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text('함체·차단기·모선·계전기부터 조립·결선·철거·시험·운반까지 '
        '세부 행으로 분리합니다. 전체교체 일괄 패키지 금액과 합산하지 않습니다.'),
      const SizedBox(height: 8),
      const Text('전기공사 표준품셈 원문/견적서가 등록되지 않은 항목은 '
        '0원으로 채우지 않고 검토 필요로 둡니다.'),
      const SizedBox(height: 12),
      if (!widget.embedded) FilledButton.icon(
        onPressed: _loaded && !_locked && _panels.isNotEmpty && !_exporting
          ? _exportExcel : null,
        icon: const Icon(Icons.table_view),
        label: Text(_exporting ? 'Excel 생성 중…' : '전기 배전반 Excel 10시트 · 검토용 출력'),
      ),
      if (!widget.embedded) const Text('미확정 항목은 금액 공란으로 출력합니다. 기계 내역서와 별도 파일입니다.',
        style: TextStyle(fontSize: 12)),
      if (!_loaded) const Center(child: CircularProgressIndicator()),
      if (_locked) const Card(child: ListTile(
        title: Text('저장 잠금 상태'),
        subtitle: Text('기존 데이터 형식 오류. 원본을 덮어쓰지 않습니다.'))),
      if (_loaded && _panels.isEmpty && !_locked)
        const Padding(padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('등록된 배전반이 없습니다. 아래 + 버튼에서 조사건을 추가하세요.')),
      for (final panel in [
        ..._panels.where((p) => p.id == widget.focusPanelId),
        ..._panels.where((p) => p.id != widget.focusPanelId),
      ]) Card(child: Column(children: [ListTile(
        selected: panel.id == widget.focusPanelId,
        title: Text('${panel.name} · ${panelTypeLabels[panel.panelType] ?? panel.panelType}'),
        subtitle: Text('${panel.action == 'full' ? '전체교체' : '부분교체'}'
          ' · ${panel.lines.length}개 검토 행 · 검토 필요 '
          '${calculatePanelEstimate(panel).unresolvedCount}건'),
        onTap: _locked ? null : () async {
          await Navigator.push<void>(context, MaterialPageRoute(
            builder: (_) => _ElectricalPanelEditor(
              panel: panel, onSave: _updatePanel)));
          if (mounted) setState(() {});
        },
        trailing: IconButton(icon: const Icon(Icons.delete_outline),
          tooltip: '배전반 삭제', onPressed: _locked ? null : () async {
            final yes = await showDialog<bool>(context: context,
              builder: (ctx) => AlertDialog(title: const Text('배전반 삭제'),
                content: Text('${panel.name}의 구성품 입력도 삭제합니다.'), actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('취소')),
                  TextButton(onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('삭제')),
                ]));
            if (yes == true) {
              await _save(_panels.where((p) => p.id != panel.id).toList());
            }
          }),
      ),
      Padding(padding:const EdgeInsets.fromLTRB(12,0,12,8),
        child:Wrap(spacing:8,alignment:WrapAlignment.end,children:[
          OutlinedButton.icon(
            onPressed:_locked?null:()async{
              await Navigator.push<void>(context,MaterialPageRoute(
                builder:(_)=>_ElectricalPanelEditor(
                  panel:panel, onSave:_updatePanel)));
              if(mounted)setState((){});
            },
            icon:const Icon(Icons.edit_outlined,size:18),
            label:const Text('품목 추가·수정')),
          TextButton.icon(
            onPressed:()=>Navigator.push<void>(context,MaterialPageRoute<void>(
              builder:(_)=>SurveyLocationMapPage(
                projectId:widget.projectId, discipline:'panel',
                surveyId:panel.id, title:'배전반 · ${panel.name}'))),
            icon:const Icon(Icons.map_outlined),
            label:const Text('위성 위치도 등록')),
        ])),
      ])),
    ])),
  );
}

class _ElectricalPanelEditor extends StatefulWidget {
  const _ElectricalPanelEditor({required this.panel, required this.onSave});
  final ElectricalPanelRecord panel;
  final Future<bool> Function(ElectricalPanelRecord) onSave;
  @override
  State<_ElectricalPanelEditor> createState() => _ElectricalPanelEditorState();
}

class _ElectricalPanelEditorState extends State<_ElectricalPanelEditor> {
  late ElectricalPanelRecord _panel;
  @override
  void initState() { super.initState(); _panel = widget.panel; }
  Future<void> _change(List<ElectricalPanelLine> next) async {
    final updated = _panel.withLines(next);
    if (await widget.onSave(updated) && mounted) setState(() => _panel = updated);
  }
  Future<void> _addLine() async {
    var selected = panelComponentCatalog.first.id;
    final choice = await showDialog<String>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: const Text('내역 구성품·작업 추가'),
        content: DropdownButtonFormField<String>(initialValue: selected, isExpanded: true,
          items: panelComponentCatalog.map((c) => DropdownMenuItem(
            value: c.id, child: Text('${c.label} (${c.unit})',
              overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (x) { if (x != null) refresh(() => selected = x); }),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(ctx, selected),
            child: const Text('추가')),
        ],
      )));
    if (choice == null || !mounted) return;
    final t = getPanelLineTemplate(choice)!;
    final line = ElectricalPanelLine(
      id: 'line_${DateTime.now().microsecondsSinceEpoch}',
      kindId: t.id, category: t.category, label: t.label, unit: t.unit);
    await _change(<ElectricalPanelLine>[..._panel.lines, line]);
    if (mounted) {
      await _editLine(line);
    }
  }


  Future<PanelPriceCandidate?> _selectCatalogMaterialPrice(
      ElectricalPanelLine current) async {
    if (current.category != 'material') return null;
    List<PriceCatalogEntry> catalog;
    try {
      catalog = await PriceCatalogRepository.instance.load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('설계단가 자료를 열 수 없습니다: $error')),
        );
      }
      return null;
    }
    if (!mounted) return null;
    final query = TextEditingController(text: current.kindId == 'mccb'
      ? '배선용차단기' : current.kindId == 'hv_breaker'
      ? '진공차단기' : '');
    final chosen = await showDialog<PanelPriceCandidate>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
        final matches = panelCatalogCandidates(catalog, current,
          query: query.text);
        return AlertDialog(
          title: const Text('2026 설계단가 자재 후보 선택'),
          content: SizedBox(width: 520, height: 420, child: Column(children: [
            TextField(controller: query,
              decoration: const InputDecoration(labelText: '품명·규격·코드 검색',
                hintText: '예: 진공차단기, 배선용차단기'),
              onChanged: (_) => refresh(() {})),
            const SizedBox(height: 10),
            Text('동일 단위(${current.unit})와 정확한 규격만 표시합니다. '
              '규격 공란이면 후보 규격을 선택 후 입력합니다.',
              style: const TextStyle(fontSize: 12)),
            const Divider(),
            Expanded(child: matches.isEmpty
              ? const Center(child: Text('일치 후보 없음 · 규격/단위 확인 또는 수동 근거 입력'))
              : ListView.builder(itemCount: matches.length,
                itemBuilder: (ctx, index) {
                  final c = matches[index];
                  final e = c.entry;
                  return ListTile(
                    title: Text(e.name),
                    subtitle: Text('${e.spec} · ${e.unit} · ${e.code}\n'
                      '${e.source} / ${e.date}'),
                    isThreeLine: true,
                    trailing: Text('${c.componentPrice.toStringAsFixed(0)}원'),
                    onTap: () async {
                      final confirmed = await showDialog<bool>(context: ctx,
                        builder: (inner) => AlertDialog(
                          title: const Text('규격·단위 직접 확인'),
                          content: Text('${e.name}\n${e.spec}\n'
                            '${e.unit}당 ${c.componentPrice.toStringAsFixed(0)}원\n'
                            '출처: ${e.source} ${e.code} (${e.date})\n\n'
                            '현장 구성품과 일치하는 것을 확인했습니까?'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(inner, false),
                              child: const Text('취소')),
                            FilledButton(onPressed: () => Navigator.pop(inner, true),
                              child: const Text('선택 적용')),
                          ],
                        ));
                      if (confirmed == true && ctx.mounted) Navigator.pop(ctx, c);
                    },
                  );
                })),
          ])),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx),
            child: const Text('닫기'))],
        );
      }),
    );
    Future<void>.delayed(const Duration(milliseconds:400), query.dispose);
    return chosen;
  }

  Future<void> _editLine(ElectricalPanelLine line) async {
    final spec = TextEditingController(text: line.specification);
    final qty = TextEditingController(text: line.quantity?.toString() ?? '');
    final price = TextEditingController(text: line.unitPrice?.toString() ?? '');
    final coefficient = TextEditingController(text: line.laborCoefficient?.toString() ?? '');
    final wage = TextEditingController(text: line.laborWage?.toString() ?? '');
    final source = TextEditingController(text: line.source);
    final note = TextEditingController(text: line.note);
    var included = line.included;
    var catalogEntryId = line.catalogEntryId;
    var catalogCode = line.catalogCode;
    var catalogDate = line.catalogDate;
    var selectedSpec = line.specification;
    var selectedPrice = line.unitPrice;
    var selectedSource = line.source;
    var formError = '';
    final updated = await showDialog<ElectricalPanelLine>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: Text('${line.label} · ${line.unit}'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SwitchListTile(title: const Text('내역에 포함'),
              subtitle: const Text('미시공 시 OFF (금액에 미반영)'),
              value: included, onChanged: (v) => refresh(() => included = v)),
            TextField(controller: spec,
              decoration: const InputDecoration(labelText: '형식·용량·상세규격')),
            TextField(controller: qty,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: '적용 수량 (${line.unit}) · 직접 확인')),
            TextField(controller: price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: '단가 (원/단위) · 미확정 시 공란')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.search),
              label: const Text('2026 품셈·단가 적용'),
              onPressed: () async {
                final picked = await showCatalogQuickSearch(
                  ctx,
                  initialQuery: '${line.label} ${spec.text.trim()}'.trim(),
                );
                if (picked == null || !ctx.mounted) return;
                final pickedPrice = line.category == 'material'
                    ? (picked.material > 0 ? picked.material : picked.total)
                    : line.category == 'labor'
                        ? (picked.labor > 0 ? picked.labor : picked.total)
                        : (picked.expense > 0 ? picked.expense : picked.total);
                refresh(() {
                  if (spec.text.trim().isEmpty) spec.text = picked.spec;
                  price.text = pickedPrice.toStringAsFixed(0);
                  source.text = '${picked.source} / ${picked.code.isEmpty ? picked.name : picked.code}';
                  if (note.text.trim().isEmpty) note.text = picked.spec;
                  if (line.category == 'labor') {
                    coefficient.clear();
                    wage.clear();
                  }
                });
              },
            ),
            if (line.category == 'material') ...<Widget>[
              const SizedBox(height: 6),
              OutlinedButton.icon(
                icon: const Icon(Icons.list_alt),
                label: const Text('규격 일치 자재단가 후보'),
                onPressed: () async {
                  final selected = await _selectCatalogMaterialPrice(
                    line.copyWith(specification: spec.text.trim()));
                  if (selected == null || !ctx.mounted) return;
                  try {
                    final applied = applyPanelCatalogPrice(
                      line.copyWith(specification: spec.text.trim()), selected);
                    refresh(() {
                      spec.text = applied.specification;
                      price.text = applied.unitPrice!.toString();
                      source.text = applied.source;
                      catalogEntryId = applied.catalogEntryId;
                      catalogCode = applied.catalogCode;
                      catalogDate = applied.catalogDate;
                      selectedSpec = applied.specification;
                      selectedPrice = applied.unitPrice;
                      selectedSource = applied.source;
                    });
                  } catch (error) {
                    refresh(() => formError = '$error');
                  }
                },
              ),
              if (catalogEntryId.isNotEmpty) Text(
                '선택 단가코드: $catalogCode · $catalogDate',
                style: const TextStyle(fontSize: 12)),
            ],
            if (line.category == 'labor') ...<Widget>[
              TextField(controller: coefficient,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '품셈 계수 (인/단위) · 근거 확인')),
              TextField(controller: wage,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '노임 (원/인) · 적용 기준일 확인')),
            ],
            TextField(controller: source,
              decoration: const InputDecoration(
                labelText: '단가 출처 / 기준일 / 견적번호')),
            TextField(controller: note,
              decoration: const InputDecoration(labelText: '현장 메모')),
            if (formError.isNotEmpty) Text(formError,
              style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 8),
            const Text('설치·철거·조립 노무량은 자재 수량에서 자동 유추하지 '
              '않습니다. 해당 품셈 산출 근거를 별도로 입력해 주세요.',
              style: TextStyle(fontSize: 12)),
          ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          FilledButton(onPressed: () {
            final q = qty.text.trim().isEmpty ? null : double.tryParse(qty.text.trim());
            final p = price.text.trim().isEmpty ? null : double.tryParse(price.text.trim());
            if ((qty.text.trim().isNotEmpty && q == null) ||
              (price.text.trim().isNotEmpty && p == null) ||
              (q != null && (!q.isFinite || q <= 0)) ||
              (p != null && (!p.isFinite || p < 0))) {
              refresh(() => formError = '수량·단가에 유효한 숫자를 입력해 주세요.');
              return;
            }
            final c = coefficient.text.trim().isEmpty ? null : double.tryParse(coefficient.text.trim());
            final w = wage.text.trim().isEmpty ? null : double.tryParse(wage.text.trim());
            if ((coefficient.text.trim().isNotEmpty && c == null) ||
                (wage.text.trim().isNotEmpty && w == null) ||
                (c != null && (!c.isFinite || c <= 0)) ||
                (w != null && (!w.isFinite || w < 0))) {
              refresh(() => formError = '품셈계수·노임을 확인해 주세요.');
              return;
            }
            if (catalogEntryId.isNotEmpty &&
                (spec.text.trim() != selectedSpec || p != selectedPrice) &&
                source.text.trim() == selectedSource) {
              refresh(() => formError = '선택한 단가와 규격/금액을 변경했습니다. '
                '수정 근거를 입력한 뒤 저장하세요.');
              return;
            }
            Navigator.pop(ctx, ElectricalPanelLine(
              id: line.id, kindId: line.kindId, category: line.category,
              label: line.label, unit: line.unit, specification: spec.text.trim(),
              quantity: q, unitPrice: p, laborCoefficient: c, laborWage: w,
              source: source.text.trim(),
              catalogEntryId: catalogEntryId.isNotEmpty &&
                  spec.text.trim() == selectedSpec && p == selectedPrice &&
                  source.text.trim() == selectedSource ? catalogEntryId : '',
              catalogCode: catalogEntryId.isNotEmpty &&
                  spec.text.trim() == selectedSpec && p == selectedPrice &&
                  source.text.trim() == selectedSource ? catalogCode : '',
              catalogDate: catalogEntryId.isNotEmpty &&
                  spec.text.trim() == selectedSpec && p == selectedPrice &&
                  source.text.trim() == selectedSource ? catalogDate : '',
              included: included, note: note.text.trim()));
          }, child: const Text('저장')),
        ],
      )));
    Future<void>.delayed(const Duration(milliseconds:400), () {
      spec.dispose(); qty.dispose(); price.dispose(); coefficient.dispose();
      wage.dispose(); source.dispose(); note.dispose();
    });
    if (updated != null && mounted) {
      await _change(<ElectricalPanelLine>[
        for (final row in _panel.lines) if (row.id == line.id) updated else row,
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final calc = calculatePanelEstimate(_panel);
    String won(double v) => '${v.toStringAsFixed(0)}원';
    String amountText(PanelEstimateRow row) => row.amount == null
      ? '' : ' · 계산금액 ${won(row.amount!)}';
    return Scaffold(
      appBar: AppBar(title: Text(_panel.name)),
      floatingActionButton: FloatingActionButton.extended(heroTag: 'electrical-panel-line-add', onPressed: _addLine,
        icon: const Icon(Icons.add), label: const Text('구성품·작업 추가')),
      body: SafeArea(top:false,minimum:const EdgeInsets.only(bottom:72),child:ListView(padding: const EdgeInsets.fromLTRB(12,12,12,96), children: [
        Text('${panelTypeLabels[_panel.panelType] ?? _panel.panelType} · '
          '${_panel.action == 'full' ? '전체교체' : '부분교체'} · '
          '${_panel.voltage} ${_panel.location}',
          style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        Card(child: Padding(padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('출처 입력된 행만 합산 · 확정 공사비 아님',
              style: TextStyle(fontWeight: FontWeight.bold)),
            Text('재료비 ${won(calc.verifiedMaterial)}  /  노무비 ${won(calc.verifiedLabor)}'),
            Text('경비 ${won(calc.verifiedExpense)}'),
            Text('입력 근거 기준 부분합계 ${won(calc.verifiedSubtotal)}'),
            Text('미확정·근거 누락 ${calc.unresolvedCount}행, 중복·필수검토 ${calc.reviewNotes.length}건'),
            const SizedBox(height: 5),
            Text(calc.canFinalize ? '산식상 누락 없음 · 담당자 검증 필요' : '검토 미완료 · 확정내역 출력 불가',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          ]))),
        for (final warning in calc.reviewNotes)
          ListTile(dense: true, leading: const Icon(Icons.warning_amber),
            title: Text(warning)),
        const SizedBox(height: 8),
        ...calc.rows.map((row) => Card(child: ListTile(
          leading: Icon(row.line.category == 'material'
            ? Icons.inventory_2_outlined : row.line.category == 'labor'
              ? Icons.handyman_outlined : Icons.local_shipping_outlined),
          title: Text(row.line.label),
          subtitle: Text('규격 ${row.line.specification.isEmpty ? '미입력' : row.line.specification} '
            '· ${row.line.quantity?.toString() ?? '미입력'} ${row.line.unit}\n'
            '${row.status}: ${row.note}'
            '${amountText(row)}'),
          isThreeLine: true,
          onTap: () => _editLine(row.line),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            TextButton.icon(
              onPressed: () => _editLine(row.line),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('수정·품 적용'),
            ),
            IconButton(tooltip: '행 삭제',
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: () async {
              final yes = await showDialog<bool>(context: context,
                builder: (ctx) => AlertDialog(title: const Text('내역 행 삭제'),
                  content: Text('${row.line.label} 항목을 삭제할까요?'), actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('취소')),
                    TextButton(onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('삭제')),
                  ]));
              if (yes == true) {
                await _change(_panel.lines.where((x) => x.id != row.line.id).toList());
              }
            }),
          ]),
        ))),
        const SizedBox(height: 76),
      ])),
    );
  }
}
