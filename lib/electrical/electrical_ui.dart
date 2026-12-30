import 'dart:io';

import '../discipline_report.dart';
import '../discipline_export_adapter.dart';
import '../krc_excel_standard.dart';
import '../photo_storage.dart';
import '../survey_location_map.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'electrical_catalog.dart';
import 'electrical_models.dart';
import 'electrical_draft_link.dart';
import 'electrical_rules.dart';
import 'panel_ui.dart';
import 'work_ui.dart';
import 'work_models.dart';
import 'work_rules.dart';

/// This is a review-ready offline input notebook, NOT a completed priced
/// electrical estimate. User entries are stored independently by project id.
class ElectricalDraftPage extends StatefulWidget {
  const ElectricalDraftPage({
    super.key,
    required this.projectId,
    required this.projectTitle,
    this.projectMeta,
  });
  final String projectId;
  final String projectTitle;
  final ExcelProjectMeta? projectMeta;
  @override
  State<ElectricalDraftPage> createState() => _ElectricalDraftPageState();
}

class _ElectricalDraftPageState extends State<ElectricalDraftPage> {
  String _selectedId = electricalCatalog.first.id;
  String _selectedSpec = electricalCatalog.first.specExamples.first;
  final _customSpec = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _allowance = TextEditingController();
  final _memo = TextEditingController();
  final _surveyNo = TextEditingController();
  final _facility = TextEditingController();
  final _position = TextEditingController();
  String _condition = '확인 필요';
  String _actionPlan = '교체';
  String? _editingId;
  bool _editorOpen = false;
  bool _linking = false;
  String? _linkingItemId;
  Map<String, ElectricalWorkRecord> _linkedWorks = <String, ElectricalWorkRecord>{};
  List<String> _photoPaths = <String>[];
  List<ElectricalDraftItem> _items = <ElectricalDraftItem>[];
  bool _loaded = false;
  bool _locked = false;
  final _scrollController = ScrollController();

  String get _key => 'electrical_draft_v1_${widget.projectId}';
  ElectricalCatalogEntry get _entry => findElectricalCatalogEntry(_selectedId)!;

  @override
  void initState() {
    super.initState();
    final defaultFacility = widget.projectMeta?.area.trim().isNotEmpty == true
        ? widget.projectMeta!.area.trim()
        : widget.projectTitle;
    if (_facility.text.isEmpty) _facility.text = defaultFacility;
    _load();
  }

  @override
  void dispose() {
    for (final controller in <TextEditingController>[
      _customSpec,
      _quantity,
      _allowance,
      _memo,
      _surveyNo,
      _facility,
      _position,
    ]) {
      controller.dispose();
    }
    _scrollController.dispose();
    super.dispose();
  }

  Map<String, ElectricalWorkRecord> _readLinkedWorks(SharedPreferences prefs) {
    try {
      final raw = prefs.getString('electrical_work_v1_${widget.projectId}');
      if (raw == null) return <String, ElectricalWorkRecord>{};
      return ElectricalWorkCollection.decode(raw, widget.projectId)
        .works.fold<Map<String, ElectricalWorkRecord>>({}, (m, w) => m..[w.id] = w);
    } catch (_) {
      // Do not block viewing the survey. Linking still checks the stored data
      // and refuses to overwrite it if decoding fails.
      return <String, ElectricalWorkRecord>{};
    }
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = prefs.getString(_key);
      final found = data == null
          ? <ElectricalDraftItem>[]
          : ElectricalDraft.decode(data, widget.projectId).items;
      if (mounted) {
        setState(() {
          _items = found;
          _linkedWorks = _readLinkedWorks(prefs);
          _loaded = true;
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _locked = true;
      });
      _message('기존 전기자료를 보호하기 위해 저장을 잠갔습니다: $error');
    }
  }

  Future<void> _persist(List<ElectricalDraftItem> next) async {
    final prefs = await SharedPreferences.getInstance();
    if (_locked) throw StateError('이전 저장자료 읽기 오류로 저장할 수 없습니다.');
    final saved = await prefs.setString(
      _key,
      ElectricalDraft(projectId: widget.projectId, items: next).encode(),
    );
    if (!saved) throw StateError('전기 조사자료 저장 실패');
    if (mounted) setState(() => _items = next);
  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final saved = await PhotoStorage.pickAndSave(
        source: source,
        siteId: 'elec_${_editingId ?? DateTime.now().microsecondsSinceEpoch}',
        slot: _photoPaths.length + 2,
      );
      if (saved == null || !mounted) return;
      setState(() => _photoPaths.add(saved));
    } catch (error) {
      if (mounted) _message('사진 추가 실패: $error');
    }
  }

  void _startEdit(ElectricalDraftItem item) {
    final selected = findElectricalCatalogEntry(item.catalogId);
    if (selected == null) {
      _message('미지원 전기 공종이라 편집할 수 없습니다.');
      return;
    }
    setState(() {
      _editorOpen = true;
      _editingId = item.id;
      _selectedId = item.catalogId;
      _selectedSpec = selected.specExamples.contains(item.specification)
          ? item.specification
          : '직접입력';
      _customSpec.text = selected.specExamples.contains(item.specification)
          ? ''
          : item.specification;
      _quantity.text = item.quantity.toString();
      _allowance.text = item.materialAllowancePercent?.toString() ?? '';
      _memo.text = item.memo;
      _surveyNo.text = item.surveyNo;
      _facility.text = item.facility;
      _position.text = item.position;
      _condition = item.condition.isEmpty ? '확인 필요' : item.condition;
      _actionPlan = item.actionPlan.isEmpty ? '교체' : item.actionPlan;
      _photoPaths = List<String>.from(item.photoPaths);
    });
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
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

  void _newSurvey({ElectricalDraftItem? group}) {
    _resetEditor();
    setState(() {
      _editorOpen = true;
      _surveyNo.text = group != null && group.surveyNo.trim().isNotEmpty
          ? group.surveyNo : _nextSurveyNo();
      _facility.text = group?.facility ?? (widget.projectMeta?.area.trim().isNotEmpty == true
          ? widget.projectMeta!.area.trim() : widget.projectTitle);
    });
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  void _resetEditor() {
    setState(() {
      _editorOpen = false;
      _editingId = null;
      _selectedId = electricalCatalog.first.id;
      _selectedSpec = electricalCatalog.first.specExamples.first;
      _condition = '확인 필요';
      _actionPlan = '교체';
      _quantity.text = '1';
      _photoPaths = <String>[];
      for (final c in <TextEditingController>[
        _customSpec,
        _allowance,
        _memo,
        _surveyNo,
        _facility,
        _position,
      ]) {
        c.clear();
      }
    });
  }

  Future<void> _add() async {
    final q = double.tryParse(_quantity.text.trim());
    final a = _allowance.text.trim().isEmpty
        ? null
        : double.tryParse(_allowance.text.trim());
    final s = _selectedSpec == '직접입력' ? _customSpec.text.trim() : _selectedSpec;
    if (s.isEmpty ||
        _facility.text.trim().isEmpty ||
        _position.text.trim().isEmpty ||
        q == null ||
        !q.isFinite ||
        q <= 0 ||
        (_allowance.text.trim().isNotEmpty && a == null) ||
        (a != null && (!a.isFinite || a < 0 || a > 100))) {
      _message('시설명·조사 위치·규격·시공수량·할증률을 확인해 주세요.');
      return;
    }
    final item = ElectricalDraftItem(
      id: _editingId ?? DateTime.now().microsecondsSinceEpoch.toString(),
      catalogId: _selectedId,
      specification: s,
      quantity: q,
      surveyNo: _surveyNo.text.trim(),
      facility: _facility.text.trim(),
      position: _position.text.trim(),
      condition: _condition,
      actionPlan: _actionPlan,
      materialAllowancePercent: _entry.supportsCableAllowance ? a : null,
      memo: _memo.text.trim(),
      photoPaths: List<String>.from(_photoPaths),
    );
    final next = _editingId == null
        ? <ElectricalDraftItem>[..._items, item]
        : <ElectricalDraftItem>[
            for (final previous in _items)
              if (previous.id == _editingId) item else previous,
          ];
    try {
      await _persist(next);
      if (!mounted) return;
      _resetEditor();
      _message('전기 조사 저장 완료. 아래 목록과 내역서 만들기에서 바로 확인할 수 있습니다.');
    } catch (error) {
      if (mounted) _message('전기 조사 저장 실패(기존 자료 보존): $error');
    }
  }

  Future<void> _openWorkPage({String? focusWorkId}) async {
    await Navigator.push<void>(context, MaterialPageRoute(
      builder: (_) => ElectricalWorkPage(
        projectId: widget.projectId, projectTitle: widget.projectTitle,
        focusWorkId: focusWorkId,
      ),
    ));
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => _linkedWorks = _readLinkedWorks(prefs));
  }

  Future<void> _linkEstimate(ElectricalDraftItem item) async {
    if (_linking || _locked || !_loaded) return;
    setState(() { _linking = true; _linkingItemId = item.id; });
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final key = 'electrical_work_v1_${widget.projectId}';
      List<ElectricalWorkRecord> readWorks() {
        final raw = prefs.getString(key);
        return raw == null ? <ElectricalWorkRecord>[] :
          ElectricalWorkCollection.decode(raw, widget.projectId).works;
      }
      var works = readWorks();
      var state = draftLinkState(item, works);
      if (state == DraftLinkState.invalidId) {
        _message('기존 조사의 항목 식별자가 올바르지 않아 연결할 수 없습니다. 원본을 확인해 주세요.');
        return;
      }
      // Viewing an existing link must work even if the survey action changed.
      final action = const {'신설':'new', '교체':'replace', '철거':'remove'}[item.actionPlan];
      if (state != DraftLinkState.alreadyLinked && action == null) {
        _message('보수·유지관리는 작업 범위를 확정한 뒤 시공내역에서 입력해 주세요.');
        return;
      }
      if (state == DraftLinkState.alreadyLinked) {
        final linked = works.firstWhere((w) => w.id == 'draft:${item.id}');
        final differences = surveyLinkDifferences(item, linked);
        if (differences.isNotEmpty) {
          final proceed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
            title: const Text('조사와 연결 내역이 다릅니다'),
            content: SizedBox(width: 360, child: SingleChildScrollView(child: Column(
              mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('자동으로 덮어쓰지 않습니다. 내역 화면에서 필요한 값만 수정하세요.'),
                for (final diff in differences) ...[
                  const Divider(), Text(diff.label, style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('조사: ${diff.survey}'), Text('내역: ${diff.work}'),
                ],
              ],
            ))),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('닫기')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('연결 내역 보기')),
            ],
          ));
          if (proceed != true || !mounted) return;
        }
      }
      final orphaned = orphanedWorkMatches(item, works, _items.map((i)=>i.id).toSet());
      if (state == DraftLinkState.possibleManualDuplicate ||
          (state == DraftLinkState.ready && orphaned.isNotEmpty)) {
        final matches = [...possibleManualMatches(item, works), ...orphaned];
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(orphaned.isEmpty ? '동일 규격 수동 내역 확인' : '기존 연결 내역 확인'),
            content: SizedBox(width: 360, child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('이번 조사: ${item.facility} / ${item.position} · ${item.quantity} ${workUnits[item.catalogId] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(orphaned.isEmpty
                    ? '같은 공종·규격의 수동 내역입니다. 다른 위치의 별도 물량인 경우에만 연결하세요. 기존 내역은 덮어쓰지 않습니다.'
                    : '원 조사가 삭제된 동일 규격 내역이 남아 있습니다. 중복 물량이 아닌지 확인하세요.'),
                  for (final match in matches) ...[
                    const Divider(),
                    Text(match.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    if(match.id.startsWith('draft:')) const Text('원 조사 삭제됨'),
                    Text('위치: ${match.location.isEmpty ? '미입력' : match.location}'),
                    Text('수량: ${match.physicalQuantity} ${workUnits[match.kindId] ?? ''} · '
                      '조치: ${workActions[match.action] ?? match.action}'),
                  ],
                ],
              ),
            )),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('별도 조사로 연결')),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        // Re-read after the dialog so a concurrent saved link is not duplicated.
        await prefs.reload();
        if(!mounted) return;
        works = readWorks();
        state = draftLinkState(item, works);
      }
      if (state != DraftLinkState.alreadyLinked) {
        final entry = findElectricalCatalogEntry(item.catalogId);
        if (entry == null || action == null) {
          _message('미지원 전기 공종 또는 작업 범위는 연결할 수 없습니다.');
          return;
        }
        final location = [item.facility, item.position]
          .where((v) => v.trim().isNotEmpty).join(' / ');
        final record = ElectricalWorkRecord(
          id: 'draft:${item.id}', kindId: item.catalogId, surveyNo: item.surveyNo.trim(),
          name: '${item.facility} · ${entry.name}', specification: item.specification,
          action: action, physicalQuantity: item.quantity,
          allowancePercent: item.materialAllowancePercent, location: location,
          memo: '조사번호 ${item.surveyNo.isEmpty ? '미지정(기존 자료)' : item.surveyNo} · ${item.memo}',
          lines: defaultWorkLines(item.catalogId, action),
        );
        if (!await prefs.setString(key, ElectricalWorkCollection(
          projectId: widget.projectId, works: [...works, record],
        ).encode())) {
          throw StateError('내역 저장 실패');
        }
        if (mounted) _message('내역 연결 완료. 단가·철거수량 등 미확정 항목을 확인하세요.');
      }
      if (mounted) await _openWorkPage(focusWorkId: 'draft:${item.id}');
    } catch (error) {
      if (mounted) _message('내역 연결 실패: $error');
    } finally {
      if (mounted) setState(() { _linking = false; _linkingItemId = null; });
    }
  }

  Map<String, List<ElectricalDraftItem>> get _surveyGroups {
    final result = <String, List<ElectricalDraftItem>>{};
    for (final item in _items) {
      final group = item.surveyNo.trim().isEmpty ? item.id : item.surveyNo.trim();
      result.putIfAbsent(group, () => <ElectricalDraftItem>[]).add(item);
    }
    return result;
  }

  void _openElectricalReport({List<ElectricalDraftItem>? subset}) {
    final target = subset ?? _items;
    final rows = <DisciplineReportRow>[
      for (final item in target)
        DisciplineReportRow(
          indexLabel: item.surveyNo.isEmpty ? '기존' : item.surveyNo,
          facility: item.facility.isEmpty ? widget.projectTitle : item.facility,
          location: item.position,
          spec: '${findElectricalCatalogEntry(item.catalogId)?.name ?? item.catalogId} (${item.specification})',
          condition: item.condition,
          actionPlan: item.actionPlan,
          memo: item.memo,
        ),
    ];
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DisciplineReportPage(
          disciplineTitle: '전기설비',
          projectId: widget.projectId,
          projectTitle: widget.projectTitle,
          meta: widget.projectMeta,
          rows: rows,
          onExportCustomFile: () => exportDisciplineReport(
            meta: widget.projectMeta ?? ExcelProjectMeta(projectId:widget.projectId,projectTitle:widget.projectTitle),
            discipline:'electrical', title:'전기설비', rows:[
              for(final item in target) DisciplineReportInput(id:item.id,surveyNo:item.surveyNo,
                facility:item.facility,location:item.position,spec:'${findElectricalCatalogEntry(item.catalogId)?.name??item.catalogId} / ${item.specification} / ${item.quantity} ${findElectricalCatalogEntry(item.catalogId)?.unit??""}',condition:item.condition,action:item.actionPlan,memo:item.memo,photos:item.photoPaths),
            ]),
        ),
      ),
    );
  }

  void _openLocationMap({String? surveyId, String? title}) {
    final id = (surveyId ?? _surveyNo.text.trim()).isEmpty
        ? 'electrical_default'
        : (surveyId ?? _surveyNo.text.trim());
    final label = (title ?? _facility.text.trim()).isEmpty
        ? '전기설비 위치도'
        : '전기설비 · ${title ?? _facility.text.trim()}';
    Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SurveyLocationMapPage(
          projectId: widget.projectId,
          discipline: 'electrical',
          surveyId: id,
          title: label,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('전기설비 현장조사'),
          actions: [
            IconButton(
              tooltip: '전기 복명서 미리보기',
              onPressed: _loaded && !_locked ? () => _openElectricalReport() : null,
              icon: const Icon(Icons.description_outlined),
            ),
            if (_editorOpen) TextButton.icon(
              onPressed: _loaded && !_locked && _editorOpen ? _add : null,
              icon: Icon(_editingId == null ? Icons.save_outlined : Icons.check),
              label: Text(_editingId == null ? '저장' : '수정저장'),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 72),
          child: ListView(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            children: <Widget>[
              Text(
                widget.projectTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (!_editorOpen && _loaded && !_locked)
                FilledButton.icon(onPressed: () => _newSurvey(),
                  icon: const Icon(Icons.add), label: const Text('조사 추가')),
              if (_editorOpen) ...<Widget>[
              Text(
                _editingId == null ? '전기설비 조사 등록' : '기존 전기설비 조사 수정',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              Text('1. 조사 기본정보', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              TextField(
                controller: _surveyNo,
                decoration: const InputDecoration(
                  labelText: '조사번호 (같은 번호의 설비는 묶어서 표시)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _facility,
                decoration: const InputDecoration(
                  labelText: '시설명 · 예: ○○배수장',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _position,
                decoration: const InputDecoration(
                  labelText: '조사 위치 · 예: 전기실 인입반',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: const Icon(Icons.map_outlined),
                  title: const Text('지도 서비스 · 위치도'),
                  subtitle: const Text('주소검색 · 위성지도 · 갤러리 위치도 등록'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openLocationMap(),
                ),
              ),
              const SizedBox(height: 14),
              Text('2. 설비·규격·수량', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('group-${_entry.group}'),
                initialValue: _entry.group,
                isExpanded: true,
                decoration: const InputDecoration(labelText: '설비 분류', border: OutlineInputBorder()),
                items: electricalCatalog.map((e) => e.group).toSet().map((group) =>
                  DropdownMenuItem(value: group, child: Text(group))).toList(),
                onChanged: (group) {
                  if (group == null || group == _entry.group) return;
                  final found = electricalCatalog.firstWhere((e) => e.group == group);
                  setState(() { _selectedId = found.id; _selectedSpec = found.specExamples.first; _allowance.clear(); });
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: ValueKey('catalog-$_editingId-$_selectedId'),
                initialValue: _selectedId,
                decoration: const InputDecoration(
                  labelText: '전기 공종',
                  border: OutlineInputBorder(),
                ),
                isExpanded: true,
                items: electricalCatalog.where((entry) => entry.group == _entry.group)
                    .map(
                      (entry) => DropdownMenuItem<String>(
                        value: entry.id,
                        child: Text('${entry.group} · ${entry.name}'),
                      ),
                    )
                    .toList(),
                onChanged: (id) {
                  if (id == null) return;
                  final found = findElectricalCatalogEntry(id)!;
                  setState(() {
                    _selectedId = id;
                    _selectedSpec = found.specExamples.first;
                    _allowance.clear();
                  });
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: ValueKey<String>('$_selectedId-$_editingId-$_selectedSpec'),
                initialValue: _selectedSpec,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: '규격',
                  border: OutlineInputBorder(),
                ),
                items: _entry.specExamples
                    .map(
                      (spec) => DropdownMenuItem<String>(
                        value: spec,
                        child: Text(spec),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _selectedSpec = value);
                },
              ),
              if (_selectedSpec == '직접입력') ...<Widget>[
                const SizedBox(height: 10),
                TextField(
                  controller: _customSpec,
                  decoration: const InputDecoration(
                    labelText: '실제 규격',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _quantity,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: '수량 (${_entry.unit})',
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_entry.supportsCableAllowance) ...<Widget>[
                const SizedBox(height: 10),
                TextField(
                  controller: _allowance,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: '케이블 자재할증률(%)',
                    helperText: '선택 입력 · 미입력 시 내역 검토 필요',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text('3. 현장 상태·사진', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('condition-$_editingId-$_condition'),
                initialValue: _condition,
                decoration: const InputDecoration(
                  labelText: '설비 상태',
                  border: OutlineInputBorder(),
                ),
                items: <String>{'확인 필요', '정상', '불량', '운전불가', _condition}
                    .map(
                      (value) => DropdownMenuItem<String>(
                        value: value,
                        child: Text(value),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _condition = value);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: ValueKey('action-$_editingId-$_actionPlan'),
                initialValue: _actionPlan,
                decoration: const InputDecoration(
                  labelText: '조치 계획',
                  border: OutlineInputBorder(),
                ),
                items: <String>{'신설', '교체', '보수', '철거', '유지관리', _actionPlan}
                    .map(
                      (value) => DropdownMenuItem<String>(
                        value: value,
                        child: Text(value),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _actionPlan = value);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _memo,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: '점검 의견·현장 메모',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '현장사진 (${_photoPaths.length}장)',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => _pickPhoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('갤러리에서 사진 추가'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _pickPhoto(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('카메라 촬영'),
                  ),
                ],
              ),
              if (_photoPaths.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _photoPaths.length; i++)
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: PhotoStorage.exists(_photoPaths[i])
                                ? Image.file(
                                    File(_photoPaths[i]),
                                    width: 104,
                                    height: 78,
                                    fit: BoxFit.cover,
                                  )
                                : Container(
                                    width: 104,
                                    height: 78,
                                    color: Colors.black12,
                                    alignment: Alignment.center,
                                    child: const Icon(Icons.broken_image_outlined),
                                  ),
                          ),
                          Positioned(
                            top: 2,
                            right: 2,
                            child: InkWell(
                              onTap: () => setState(() => _photoPaths.removeAt(i)),
                              child: const CircleAvatar(
                                radius: 11,
                                backgroundColor: Colors.black54,
                                child: Icon(Icons.close, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _loaded && !_locked ? _add : null,
                icon: Icon(_editingId == null ? Icons.add : Icons.save_outlined),
                label: Text(_editingId == null ? '전기 설비 조사 저장' : '수정 내용 저장'),
              ),
              TextButton(
                onPressed: () async {
                  final discard = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
                    title: const Text('입력 취소'), content: const Text('저장하지 않은 입력을 취소하시겠습니까?'),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('계속 입력')),
                      TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('취소하기'))],
                  ));
                  if (discard == true && mounted) _resetEditor();
                },
                child: const Text('입력 취소 · 조사 목록'),
              ),
              ],
              if (!_editorOpen) ...<Widget>[
              const SizedBox(height: 20),
              Text(
                '전기설비 현장조사 (${_surveyGroups.length}건 / 설비 ${_items.length}개)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              if (!_loaded) const Center(child: CircularProgressIndicator()),
              if (_locked)
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.lock_outline),
                    title: Text('원본 보호: 저장 잠금'),
                    subtitle: Text('기존 전기자료를 읽지 못하여 덮어쓰기를 막았습니다.'),
                  ),
                ),
              if (_loaded && _items.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Text('등록된 전기설비가 없습니다. 위의 조사 추가 버튼으로 시작하세요.'),
                  ),
                ),
              for (final group in _surveyGroups.entries)
                Card(
                  child: ExpansionTile(
                    initiallyExpanded: true,
                    key: ValueKey('electrical-survey-${group.key}'),
                    title: Text(
                      '조사 ${group.value.first.surveyNo.isEmpty ? '기존 자료' : group.value.first.surveyNo}',
                    ),
                    subtitle: Text(
                      '${group.value.first.facility.isEmpty ? '시설명 미입력' : group.value.first.facility} · 설비 ${group.value.length}개',
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (!_locked && group.value.first.surveyNo.trim().isNotEmpty)
                              FilledButton.tonalIcon(onPressed: () => _newSurvey(group: group.value.first),
                                icon: const Icon(Icons.add), label: const Text('설비 추가')),
                            OutlinedButton.icon(
                              onPressed: () => _openLocationMap(
                                surveyId: group.key,
                                title: group.value.first.facility,
                              ),
                              icon: const Icon(Icons.map_outlined),
                              label: const Text('위성 위치도'),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: () => _openElectricalReport(subset: group.value),
                              icon: const Icon(Icons.description_outlined),
                              label: const Text('복명서 만들기'),
                            ),
                          ],
                        ),
                      ),
                      for (final item in group.value)
                        Builder(
                          builder: (context) {
                            final entry = findElectricalCatalogEntry(item.catalogId);
                            if (entry == null) {
                              final linked = _linkedWorks.containsKey('draft:${item.id}');
                              return ListTile(
                                title: Text('미지원 항목 ${item.catalogId}'),
                                subtitle: const Text('검토 필요'),
                                trailing: linked ? TextButton(
                                  onPressed: _locked || _linking ? null : () => _linkEstimate(item),
                                  child: const Text('연결 내역 보기'),
                                ) : null,
                              );
                            }
                            final result = calculateElectricalQuantity(item);
                            final material = result.materialQuantity == null
                                ? '미확정'
                                : result.materialQuantity!.toStringAsFixed(2);
                            return Column(
                              children: [
                                ListTile(
                                  leading: const Icon(Icons.electrical_services_outlined),
                                  title: Text('${entry.name} · ${item.specification}'),
                                  subtitle: Text(
                                    '${item.position.isEmpty ? '위치 미입력' : item.position} / '
                                    '${item.condition.isEmpty ? '상태 미입력' : item.condition} / '
                                    '${item.actionPlan} · 사진 ${item.photoPaths.length}장\n'
                                    '시공 ${item.quantity} ${entry.unit} · 자재 $material · 노무 ${result.laborQuantity} ${entry.unit}',
                                  ),
                                  isThreeLine: true,
                                  onTap: _locked ? null : () => _startEdit(item),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    tooltip: '삭제',
                                    onPressed: _locked ? null : () async {
                                      final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
                                        title: const Text('설비 삭제'), content: Text(
                                          _linkedWorks.containsKey('draft:${item.id}')
                                            ? '${entry.name} 조사만 삭제합니다. 연결된 시공내역과 단가는 남습니다. 삭제할까요?'
                                            : '${entry.name} 조사자료를 삭제하시겠습니까?'),
                                        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
                                          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('삭제'))],
                                      ));
                                      if (confirmed != true || !mounted) return;
                                      try {
                                        await _persist(
                                          _items.where((x) => x.id != item.id).toList(),
                                        );
                                        if (mounted && _editingId == item.id) {
                                          _resetEditor();
                                        }
                                      } catch (error) {
                                        if (mounted) _message('삭제 실패: $error');
                                      }
                                    },
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                  child: Wrap(
                                    spacing: 8,
                                    children: [
                                      if (_linkedWorks['draft:${item.id}'] != null &&
                                          surveyLinkDifferences(item, _linkedWorks['draft:${item.id}']!).isNotEmpty)
                                        const Chip(
                                          avatar: Icon(Icons.warning_amber_outlined, size: 16),
                                          label: Text('조사와 다름'),
                                        ),
                                      OutlinedButton.icon(
                                        onPressed: _locked ? null : () => _startEdit(item),
                                        icon: const Icon(Icons.edit_outlined, size: 18),
                                        label: const Text('수정하기'),
                                      ),
                                      if (workKinds.containsKey(item.catalogId) ||
                                          _linkedWorks.containsKey('draft:${item.id}'))
                                        FilledButton.tonalIcon(
                                          onPressed: _locked || _linking ? null : () => _linkEstimate(item),
                                          icon: Icon(_linkingItemId == item.id
                                            ? Icons.hourglass_top
                                            : _linkedWorks.containsKey('draft:${item.id}')
                                              ? Icons.link : Icons.calculate_outlined),
                                          label: Text(_linkingItemId == item.id ? '연결 중' :
                                            _linkedWorks.containsKey('draft:${item.id}')
                                              ? '연결 내역 보기' : '내역 연결'),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              Card(
                color: const Color(0xFFF6F9FC),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '복명서 및 내역서 만들기',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '조사한 전기설비를 바탕으로 복명서를 작성하거나 배전반·시공 내역서를 편집·출력합니다.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _loaded && !_locked
                                ? () => _openElectricalReport()
                                : null,
                            icon: const Icon(Icons.description_outlined),
                            label: const Text('전기 복명서·이메일'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ElectricalPanelPage(
                                  projectId: widget.projectId,
                                  projectTitle: widget.projectTitle,
                                  projectMeta: widget.projectMeta,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.space_dashboard_outlined),
                            label: const Text('배전반·MCC 내역'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _openWorkPage(),
                            icon: const Icon(Icons.electrical_services),
                            label: const Text('전동기·케이블 시공내역'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ElectricalIntegratedExportButton(
                        projectId: widget.projectId,
                        projectTitle: widget.projectTitle,
                        projectMeta: widget.projectMeta,
                      ),
                    ],
                  ),
                ),
              ),
              ],
              const SizedBox(height: 32),
            ],
          ),
        ),
      );
}
