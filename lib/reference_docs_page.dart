import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'price_catalog.dart';
import 'pump_repair_catalog.dart';

/// 양배수장 · 수문 관련 표준 규격, 보수공법 및 2026 단가·품셈 참고자료 열람 화면
class ReferenceDocsPage extends StatefulWidget {
  const ReferenceDocsPage({super.key});

  @override
  State<ReferenceDocsPage> createState() => _ReferenceDocsPageState();
}

class _ReferenceDocsPageState extends State<ReferenceDocsPage> {
  final _queryController = TextEditingController();
  final _won = NumberFormat('#,##0', 'ko_KR');
  List<PriceCatalogEntry> _allEntries = const [];
  bool _loading = true;
  String _tab = 'pump'; // pump, gate, catalog

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    try {
      final loaded = await PriceCatalogRepository.instance.load();
      if (!mounted) return;
      setState(() {
        _allEntries = loaded;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _queryController.text.trim().toLowerCase();
    final filteredCatalog = _allEntries.where((e) {
      final matchesTab = _tab == 'pump'
          ? (e.name.contains('펌프') ||
              e.name.contains('밸브') ||
              e.name.contains('전동기') ||
              e.name.contains('제진기') ||
              e.name.contains('배관'))
          : _tab == 'gate'
              ? (e.name.contains('수문') ||
                  e.name.contains('권양기') ||
                  e.name.contains('가동보') ||
                  e.name.contains('문비'))
              : true;
      if (!matchesTab) return false;
      if (q.isEmpty) return true;
      return '${e.name} ${e.spec} ${e.source} ${e.code}'
          .toLowerCase()
          .contains(q);
    }).take(60).toList(growable: false);

    return Scaffold(
      appBar: AppBar(title: const Text('양배수장 · 수문 참고자료')),
      body: SafeArea(
        top: false,
        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'pump', label: Text('양배수장 자료')),
                ButtonSegment(value: 'gate', label: Text('수문·권양기 자료')),
                ButtonSegment(value: 'catalog', label: Text('전체 단가·품셈')),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: TextField(
              controller: _queryController,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: '품명, 규격, 코드 검색 (예: 수중펌프, 권양기, 제수밸브)',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: q.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _queryController.clear();
                          setState(() {});
                        },
                      )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (_tab == 'pump')
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Card(
                color: const Color(0xFFF3F8FE),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '양배수장 펌프 주요 보수항목 기준 (참고)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${PumpRepairCatalog.reference} · 표준품셈 4-1-6(펌프 설치/해체) 및 4-1-7(철거율 40~60%) 적용 기준',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_tab == 'gate')
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Card(
                color: Color(0xFFF3F8FE),
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '수문 · 권양기 · 가동보 점검 기준 (참고)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      SizedBox(height: 4),
                      Text(
                        '문비(B×H), 수밀고무, 스핀들/와이어로프, 권양기 감속기·브레이크, 가동보 실린더 및 유압유니트 상태 점검 후 보수물량 산정',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filteredCatalog.isEmpty
                    ? const Center(child: Text('일치하는 참고자료가 없습니다.'))
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: filteredCatalog.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final e = filteredCatalog[idx];
                          final total = e.total > 0
                              ? e.total
                              : (e.material + e.labor + e.expense);
                          return ListTile(
                            dense: true,
                            title: Text('${e.name} (${e.spec})'),
                            subtitle: Text(
                              '${e.source} · ${e.code} · 단위 ${e.unit}\n'
                              '재료 ${_won.format(e.material)} / 노무 ${_won.format(e.labor)} / 경비 ${_won.format(e.expense)}',
                            ),
                            isThreeLine: true,
                            trailing: Text(
                              '${_won.format(total)}원',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          );
                        },
                      ),
          ),
        ],
        ),
      ),
    );
  }
}
