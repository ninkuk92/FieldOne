import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'document_file_actions.dart';
import 'document_web_dialog.dart';
import 'krc_excel_standard.dart';

class DisciplineReportRow {
  const DisciplineReportRow({
    required this.indexLabel,
    required this.facility,
    required this.location,
    required this.spec,
    required this.condition,
    required this.actionPlan,
    this.memo = '',
  });
  final String indexLabel,
      facility,
      location,
      spec,
      condition,
      actionPlan,
      memo;
}

/// This is a content summary, not a simulated HWPX layout. Opening or sharing
/// always generates the actual, existing HWPX form supplied by the caller.
class DisciplineReportPage extends StatefulWidget {
  const DisciplineReportPage({
    super.key,
    required this.disciplineTitle,
    required this.projectId,
    required this.projectTitle,
    required this.rows,
    required this.onExportCustomFile,
    this.meta,
    this.formNotice,
  });
  final String disciplineTitle, projectId, projectTitle;
  final List<DisciplineReportRow> rows;
  final ExcelProjectMeta? meta;
  final String? formNotice;
  final Future<String?> Function() onExportCustomFile;
  @override
  State<DisciplineReportPage> createState() => _DisciplineReportPageState();
}

class _DisciplineReportPageState extends State<DisciplineReportPage> {
  bool _busy = false;

  String _summary() {
    final m = widget.meta;
    final date = DateFormat(
      'yyyy. MM. dd.',
    ).format(m?.tripDate ?? DateTime.now());
    return [
      '출장복명서 · ${widget.disciplineTitle}',
      '출장명: ${widget.projectTitle}',
      '출장일자: $date',
      '지역/위치: ${m?.area ?? ''}',
      '출장목적: ${m?.purpose ?? ''}',
      '보고자: ${m?.reporter ?? ''}',
      '',
      for (final r in widget.rows)
        '[${r.indexLabel}] ${r.facility} · ${r.location} · ${r.spec} · ${r.condition} · ${r.actionPlan}${r.memo.isEmpty ? '' : ' · ${r.memo}'}',
    ].join('\n');
  }

  Future<void> _generate({required bool email, bool save = false}) async {
    if (_busy || widget.rows.isEmpty) return;
    setState(() => _busy = true);
    try {
      final path = await widget.onExportCustomFile();
      if (!mounted || path == null) return;
      if (!path.toLowerCase().endsWith('.hwpx')) {
        throw StateError('HWPX 원본을 생성하지 못했습니다.');
      }
      if (kIsWeb) {
        await showWebDocumentActions(context, path, DocumentFileActions.hwpxMime);
        return;
      }
      if (save) {
        final saved = await DocumentFileActions.save(
          path,
          DocumentFileActions.hwpxMime,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(saved ? 'HWPX를 저장했습니다.' : '저장이 취소되었습니다.')),
          );
        }
        return;
      }
      final error = email
          ? await DocumentFileActions.share(
              path,
              '${widget.projectTitle} ${widget.disciplineTitle} 출장복명서',
            )
          : await DocumentFileActions.open(path, DocumentFileActions.hwpxMime);
      if (mounted && error != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error)));
      } else if (mounted && !email) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('HWPX 생성: ${p.basename(path)}')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('복명서 생성 실패(기존 자료 유지): $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.meta;
    final date = DateFormat(
      'yyyy. MM. dd.',
    ).format(m?.tripDate ?? DateTime.now());
    final enabled = !_busy && widget.rows.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.disciplineTitle} 복명서'),
        actions: [
          IconButton(
            tooltip: '내용 복사',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _summary()));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('복명서 내용을 복사했습니다.')),
                );
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '출장복명서',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 6),
                          const Text('아래는 내용 요약입니다. 실제 양식은 한글 원본 열기에서 확인하세요.'),
                          if (widget.formNotice != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              widget.formNotice!,
                              style: const TextStyle(color: Colors.deepOrange),
                            ),
                          ],
                          const Divider(height: 24),
                          _infoRow('출장명', widget.projectTitle),
                          _infoRow('출장일자', date),
                          _infoRow(
                            '지역·위치',
                            m?.area.isNotEmpty == true ? m!.area : '미입력',
                          ),
                          _infoRow(
                            '출장목적',
                            m?.purpose.isNotEmpty == true ? m!.purpose : '미입력',
                          ),
                          _infoRow(
                            '보고자',
                            m?.reporter.isNotEmpty == true
                                ? m!.reporter
                                : '미입력',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '조사 및 조치계획 (${widget.rows.length}건)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (widget.rows.isEmpty) const Text('등록된 조사 항목이 없습니다.'),
                  for (final r in widget.rows)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${r.indexLabel} · ${r.facility}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 4),
                            Text('위치: ${r.location}'),
                            Text('규격: ${r.spec}'),
                            Text('상태: ${r.condition} · 조치: ${r.actionPlan}'),
                            if (r.memo.isNotEmpty) Text('의견: ${r.memo}'),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: enabled ? () => _generate(email: false) : null,
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('한글 원본 열기'),
                  ),
                  OutlinedButton.icon(
                    onPressed: enabled ? () => _generate(email: true) : null,
                    icon: const Icon(Icons.email_outlined),
                    label: const Text('이메일 보내기'),
                  ),
                  TextButton.icon(
                    onPressed: enabled
                        ? () => _generate(email: false, save: true)
                        : null,
                    icon: const Icon(Icons.save_alt_outlined),
                    label: const Text('다른 위치에 저장'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(child: Text(value)),
      ],
    ),
  );
}
