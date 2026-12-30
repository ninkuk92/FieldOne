import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../krc_excel_standard.dart';
import 'electrical_draft_link.dart';
import 'electrical_models.dart';
import 'panel_models.dart';
import 'panel_ui.dart';
import 'work_models.dart';
import 'work_ui.dart';

/// A single electrical estimate workspace. The overview reads both existing
/// collections; editing still uses their original storage and price rules.
class ElectricalEstimateHubPage extends StatefulWidget {
  const ElectricalEstimateHubPage({
    super.key,
    required this.projectId,
    required this.projectTitle,
    this.projectMeta,
    this.focusWorkId,
  });
  final String projectId, projectTitle;
  final ExcelProjectMeta? projectMeta;
  final String? focusWorkId;

  @override
  State<ElectricalEstimateHubPage> createState() =>
      _ElectricalEstimateHubPageState();
}

typedef _ElectricalOverview = ({
  List<ElectricalPanelRecord> panels,
  List<ElectricalWorkRecord> works,
  List<String> warnings,
  bool readFailed,
});

class _ElectricalEstimateHubPageState extends State<ElectricalEstimateHubPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late Future<_ElectricalOverview> _overview;
  late int _lastIndex;
  String? _focusWorkId, _focusPanelId;
  int _panelRevision = 0, _workRevision = 0;

  @override
  void initState() {
    super.initState();
    _focusWorkId = widget.focusWorkId;
    _lastIndex = _focusWorkId == null ? 0 : 2;
    _tabs = TabController(length: 3, vsync: this, initialIndex: _lastIndex);
    _overview = _load();
    _tabs.addListener(_tabChanged);
  }

  Future<_ElectricalOverview> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final p = prefs.getString('electrical_panel_v1_${widget.projectId}');
      final w = prefs.getString('electrical_work_v1_${widget.projectId}');
      final d = prefs.getString('electrical_draft_v1_${widget.projectId}');
      final works = w == null
          ? <ElectricalWorkRecord>[]
          : ElectricalWorkCollection.decode(w, widget.projectId).works;
      final surveys = d == null
          ? <ElectricalDraftItem>[]
          : ElectricalDraft.decode(d, widget.projectId).items;
      return (
        panels: p == null
            ? <ElectricalPanelRecord>[]
            : ElectricalPanelCollection.decode(p, widget.projectId).panels,
        works: works,
        warnings: [
          ...electricalLinkWarnings(surveys, works).values,
          ?unlinkedElectricalSurveyWarning(surveys, works),
          ?electricalManualReviewWarning(surveys),
        ],
        readFailed: false,
      );
    } catch (_) {
      return (
        panels: <ElectricalPanelRecord>[],
        works: <ElectricalWorkRecord>[],
        warnings: <String>[],
        readFailed: true,
      );
    }
  }

  void _tabChanged() {
    if (_lastIndex == _tabs.index) return;
    _lastIndex = _tabs.index;
    if (_lastIndex == 0 && mounted) {
      setState(() {
        _overview = _load();
      });
    }
  }

  void _openPanel(String id) {
    setState(() {
      _focusPanelId = id;
      _panelRevision++;
    });
    _tabs.animateTo(1);
  }

  void _openWork(String id) {
    setState(() {
      _focusWorkId = id;
      _workRevision++;
    });
    _tabs.animateTo(2);
  }

  @override
  void dispose() {
    _tabs.removeListener(_tabChanged);
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('전기 통합 내역서'),
      bottom: TabBar(
        controller: _tabs,
        tabs: const [
          Tab(text: '전체'),
          Tab(text: '배전반'),
          Tab(text: '전동기·케이블 등'),
        ],
      ),
    ),
    body: TabBarView(
      controller: _tabs,
      children: [
        FutureBuilder<_ElectricalOverview>(
          future: _overview,
          builder: (context, snap) {
            if (snap.hasError || snap.data?.readFailed == true) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('기존 내역을 읽지 못했습니다. 원본은 변경하지 않았습니다.'),
                    TextButton(
                      onPressed: () => setState(() {
                        _overview = _load();
                      }),
                      child: const Text('다시 읽기'),
                    ),
                  ],
                ),
              );
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snap.data!;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
              children: [
                Text(
                  widget.projectTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text('배전반 ${data.panels.length}건 · 시공공종 ${data.works.length}건'),
                const SizedBox(height: 12),
                const Text(
                  '항목을 누르면 해당 편집 탭으로 이동합니다. 미리보기와 Excel은 전체 내역을 합칩니다.',
                ),
                if (data.warnings.isNotEmpty)
                  Card(
                    color: const Color(0xFFFFF3E0),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '조사·내역 대조 필요',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          for (final warning in data.warnings)
                            Text('• $warning'),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                if (data.panels.isEmpty && data.works.isEmpty)
                  const Card(
                    child: ListTile(
                      title: Text('등록된 내역이 없습니다.'),
                      subtitle: Text('위 탭에서 배전반 또는 시공공종을 추가하세요.'),
                    ),
                  ),
                for (final panel in data.panels)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.space_dashboard_outlined),
                      title: Text(panel.name),
                      subtitle: Text('배전반 · ${panel.lines.length}개 검토 행'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openPanel(panel.id),
                    ),
                  ),
                for (final work in data.works)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.electrical_services_outlined),
                      title: Text(work.name),
                      subtitle: Text(
                        '${workKinds[work.kindId] ?? work.kindId} · '
                        '${work.quantityUnconfirmed ? "수량 미확정" : work.physicalQuantity} '
                        '${workUnits[work.kindId] ?? ""}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _openWork(work.id),
                    ),
                  ),
              ],
            );
          },
        ),
        _KeepTab(
          child: ElectricalPanelPage(
            key: ValueKey('panel-${_focusPanelId ?? ""}-$_panelRevision'),
            projectId: widget.projectId,
            projectTitle: widget.projectTitle,
            projectMeta: widget.projectMeta,
            embedded: true,
            focusPanelId: _focusPanelId,
          ),
        ),
        _KeepTab(
          child: ElectricalWorkPage(
            key: ValueKey('work-${_focusWorkId ?? ""}-$_workRevision'),
            projectId: widget.projectId,
            projectTitle: widget.projectTitle,
            embedded: true,
            focusWorkId: _focusWorkId,
          ),
        ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: ElectricalIntegratedExportButton(
          projectId: widget.projectId,
          projectTitle: widget.projectTitle,
          projectMeta: widget.projectMeta,
        ),
      ),
    ),
  );
}

class _KeepTab extends StatefulWidget {
  const _KeepTab({required this.child});
  final Widget child;
  @override
  State<_KeepTab> createState() => _KeepTabState();
}

class _KeepTabState extends State<_KeepTab> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
