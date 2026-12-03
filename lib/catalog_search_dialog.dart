import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'price_catalog.dart';

/// 재료비 · 노무비 · 경비 직접입력 중에도 2026 설계단가·표준품셈을 검색해 단가·근거를 채워주는 공용 시트
Future<PriceCatalogEntry?> showCatalogQuickSearch(
  BuildContext context, {
  String initialQuery = '',
  CatalogSearchMode mode = CatalogSearchMode.all,
}) {
  return showDialog<PriceCatalogEntry>(
    context: context,
    builder: (_) => _CatalogQuickSearchDialog(
      initialQuery: initialQuery,
      mode: mode,
    ),
  );
}

class _CatalogQuickSearchDialog extends StatefulWidget {
  const _CatalogQuickSearchDialog({
    required this.initialQuery,
    this.mode = CatalogSearchMode.all,
  });
  final String initialQuery;
  final CatalogSearchMode mode;

  @override
  State<_CatalogQuickSearchDialog> createState() =>
      _CatalogQuickSearchDialogState();
}

class _CatalogQuickSearchDialogState extends State<_CatalogQuickSearchDialog> {
  late final TextEditingController _query =
      TextEditingController(text: widget.initialQuery);
  final _won = NumberFormat('#,##0', 'ko_KR');
  List<PriceCatalogEntry> _all = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await PriceCatalogRepository.instance.load();
      if (!mounted) return;
      setState(() {
        _all = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  String get _dialogTitle {
    switch (widget.mode) {
      case CatalogSearchMode.material:
        return '2026 재료비(자재) 단가 검색';
      case CatalogSearchMode.labor:
        return '2026 노무비(품셈·일위대가) 검색';
      case CatalogSearchMode.expense:
        return '2026 경비(중장비·운반·임대) 검색';
      case CatalogSearchMode.all:
        return '2026 설계단가 · 표준품셈 검색';
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = PriceCatalogRepository.instance.search(
      _all,
      query: _query.text,
      mode: widget.mode,
      limit: 60,
    );

    return AlertDialog(
      title: Text(_dialogTitle),
      content: SizedBox(
        width: 520,
        height: 440,
        child: Column(
          children: [
            TextField(
              controller: _query,
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: '품명 · 규격(kW/mm) · 코드 검색',
                hintText: widget.mode == CatalogSearchMode.expense
                    ? '예: 크레인, 굴삭기, 덤프, 카고, 양중, 운반'
                    : '예: 배수펌프 2.2kW, 제수밸브 D300, 케이블',
                suffixIcon: _query.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _query.clear();
                          setState(() {});
                        },
                      )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : filtered.isEmpty
                      ? const Center(child: Text('일치하는 단가·품셈 항목이 없습니다.'))
                      : ListView.separated(
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            final e = filtered[idx];
                            final specText = e.effectiveSpec;
                            final total = e.total > 0
                                ? e.total
                                : (e.material + e.labor + e.expense);
                            return ListTile(
                              dense: true,
                              title: Text(
                                specText.isEmpty
                                    ? e.name
                                    : '${e.name} [$specText]',
                              ),
                              subtitle: Text(
                                '${e.source} · ${e.code} · ${e.unit}\n'
                                '재료 ${_won.format(e.material)} / 노무 ${_won.format(e.labor)} / 경비 ${_won.format(e.expense)}',
                              ),
                              isThreeLine: true,
                              trailing: Text(
                                '${_won.format(total)}원',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                              onTap: () => Navigator.pop(context, e),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('닫기 (없으면 직접입력)'),
        ),
      ],
    );
  }
}
