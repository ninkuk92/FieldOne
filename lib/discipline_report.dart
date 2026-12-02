import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'android_file_opener.dart';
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

  final String indexLabel;
  final String facility;
  final String location;
  final String spec;
  final String condition;
  final String actionPlan;
  final String memo;
}

/// 전 공종(기계 · 전기 · 건축 · 기타) 공통 개별 출장복명서 양식 미리보기 · 저장 · 이메일 화면
class DisciplineReportPage extends StatefulWidget {
  const DisciplineReportPage({
    super.key,
    required this.disciplineTitle,
    required this.projectId,
    required this.projectTitle,
    required this.rows,
    this.meta,
    this.onExportCustomFile,
  });

  final String disciplineTitle;
  final String projectId;
  final String projectTitle;
  final List<DisciplineReportRow> rows;
  final ExcelProjectMeta? meta;
  final Future<String?> Function()? onExportCustomFile;

  @override
  State<DisciplineReportPage> createState() => _DisciplineReportPageState();
}

class _DisciplineReportPageState extends State<DisciplineReportPage> {
  bool _busy = false;

  String _buildPlainReportText() {
    final m = widget.meta;
    final dateText = DateFormat('yyyy. MM. dd.')
        .format(m?.tripDate ?? DateTime.now());
    final buf = StringBuffer()
      ..writeln('[출 장 복 명 서 — ${widget.disciplineTitle}]')
      ..writeln('1. 출장명: ${widget.projectTitle}')
      ..writeln('2. 출장일자: $dateText')
      ..writeln('3. 지역/위치: ${m?.area.isNotEmpty == true ? m!.area : '미입력'}')
      ..writeln('4. 출장목적: ${m?.purpose.isNotEmpty == true ? m!.purpose : '현장조사 및 보수계획 수립'}')
      ..writeln('5. 보고자: ${m?.reporter.isNotEmpty == true ? m!.reporter : '담당자'} (${m?.branchName.isNotEmpty == true ? '${m!.branchName}지사' : '한국농어촌공사'})')
      ..writeln('')
      ..writeln('[조사 내역 (${widget.rows.length}건)]');
    for (var i = 0; i < widget.rows.length; i++) {
      final r = widget.rows[i];
      buf.writeln(
        '${i + 1}. [${r.indexLabel}] ${r.facility} (${r.location}) | 규격: ${r.spec} | 상태: ${r.condition} | 조치: ${r.actionPlan}${r.memo.isEmpty ? '' : ' | 메모: ${r.memo}'}',
      );
    }
    return buf.toString();
  }

  Future<File> _saveTextFile() async {
    final dir = Directory(
      p.join((await getApplicationDocumentsDirectory()).path, 'generated_reports'),
    );
    await dir.create(recursive: true);
    final safeTitle =
        widget.projectTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final safeDisc =
        widget.disciplineTitle.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final file = File(
      p.join(dir.path, '${safeTitle}_${safeDisc}_출장복명서_$stamp.txt'),
    );
    await file.writeAsString(_buildPlainReportText(), flush: true);
    return file;
  }

  Future<void> _saveAndOpen() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      String path;
      if (widget.onExportCustomFile != null) {
        final custom = await widget.onExportCustomFile!();
        if (custom == null) return;
        path = custom;
      } else {
        final file = await _saveTextFile();
        path = file.path;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('복명서를 저장했습니다: ${p.basename(path)}')),
      );
      final error = await AndroidFileOpener.openWithChooser(
        path: path,
        mimeType: path.endsWith('.hwpx') ? 'application/hwp+zip' : 'text/plain',
        title: '${widget.disciplineTitle} 복명서 열기',
      );
      if (mounted && error != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('복명서 저장 실패: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendEmail() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final path = widget.onExportCustomFile != null
          ? await widget.onExportCustomFile!()
          : (await _saveTextFile()).path;
      if (!mounted || path == null) return;
      final error = await AndroidFileOpener.shareAttachments(
        title: '출장복명서 이메일 전송',
        paths: [path],
        subject: '[출장복명서] ${widget.projectTitle} (${widget.disciplineTitle})',
        text: '${widget.projectTitle} ${widget.disciplineTitle} 현장조사 출장복명서를 송부합니다.',
      );
      if (mounted && error != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('이메일 전송 준비 실패: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.meta;
    final dateText = DateFormat('yyyy. MM. dd.')
        .format(m?.tripDate ?? DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.disciplineTitle} 복명서 미리보기'),
        actions: [
          IconButton(
            tooltip: '본문 복사',
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: _buildPlainReportText()),
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('복명서 내용을 클립보드에 복사했습니다.')),
              );
            },
            icon: const Icon(Icons.copy_all_outlined),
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
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Colors.black54),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '출 장 복 명 서',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '분야: ${widget.disciplineTitle}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF244363),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Table(
                              defaultColumnWidth: const FixedColumnWidth(46),
                              border: TableBorder.all(color: Colors.black54),
                              children: [
                                const TableRow(
                                  decoration:
                                      BoxDecoration(color: Color(0xFFEFF3F6)),
                                  children: [
                                    Padding(
                                      padding: EdgeInsets.all(4),
                                      child: Text('담당',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(fontSize: 11)),
                                    ),
                                    Padding(
                                      padding: EdgeInsets.all(4),
                                      child: Text('부장',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(fontSize: 11)),
                                    ),
                                    Padding(
                                      padding: EdgeInsets.all(4),
                                      child: Text('지사장',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(fontSize: 11)),
                                    ),
                                  ],
                                ),
                                TableRow(
                                  children: [
                                    SizedBox(
                                      height: 36,
                                      child: Center(
                                        child: Text(
                                          m?.reporter ?? '',
                                          style: const TextStyle(fontSize: 10),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 36),
                                    const SizedBox(height: 36),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        _infoRow('1. 출 장 명', widget.projectTitle),
                        _infoRow('2. 출장일자', dateText),
                        _infoRow(
                          '3. 위    치',
                          m?.area.isNotEmpty == true ? m!.area : '현장조사 지역',
                        ),
                        _infoRow(
                          '4. 출장목적',
                          m?.purpose.isNotEmpty == true
                              ? m!.purpose
                              : '시설물 현장점검 및 보수계획 수립',
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '5. 조사 및 조치계획 (${widget.rows.length}건)',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 6),
                        if (widget.rows.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('등록된 조사 항목이 없습니다.'),
                          )
                        else
                          for (var i = 0; i < widget.rows.length; i++)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFC),
                                border: Border.all(color: Colors.black26),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${i + 1}. ${widget.rows[i].facility} (${widget.rows[i].indexLabel})',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '위치: ${widget.rows[i].location} · 규격: ${widget.rows[i].spec}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  Text(
                                    '상태: ${widget.rows[i].condition} · 조치: ${widget.rows[i].actionPlan}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  if (widget.rows[i].memo.isNotEmpty)
                                    Text(
                                      '의견: ${widget.rows[i].memo}',
                                      style: const TextStyle(
                                          fontSize: 12, color: Colors.black54),
                                    ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _saveAndOpen,
                      icon: const Icon(Icons.save_alt),
                      label: Text(
                        widget.onExportCustomFile != null
                            ? '복명서 저장 (.hwpx)'
                            : '복명서 저장·열기',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _sendEmail,
                      icon: const Icon(Icons.email_outlined),
                      label: const Text('이메일 보내기'),
                    ),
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
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 82,
              child: Text(label,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Expanded(child: Text(value)),
          ],
        ),
      );
}
