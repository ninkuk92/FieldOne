import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'document_archive.dart';
import 'document_file_actions.dart';
import 'document_web_dialog.dart';

class DocumentArchivePage extends StatefulWidget {
  const DocumentArchivePage({super.key, this.projectId, this.discipline});
  final String? projectId, discipline;
  @override
  State<DocumentArchivePage> createState() => _DocumentArchivePageState();
}

class _DocumentArchivePageState extends State<DocumentArchivePage> {
  late Future<List<ArchivedDocument>> _files;
  @override
  void initState() {
    super.initState();
    _files = DocumentArchive.list(projectId: widget.projectId, discipline: widget.discipline);
  }

  String _mime(ArchivedDocument f) => f.name.toLowerCase().endsWith('.hwpx')
      ? DocumentFileActions.hwpxMime
      : DocumentFileActions.excelMime;
  Future<void> _act(ArchivedDocument f, int action) async {
    if (kIsWeb) {
      await showWebDocumentActions(context, f.path, _mime(f));
      return;
    }
    try {
      final error = action == 0
          ? await DocumentFileActions.open(f.path, _mime(f))
          : action == 1
          ? await DocumentFileActions.share(f.path, f.name)
          : (await DocumentFileActions.save(f.path, _mime(f))
                ? null
                : '저장이 취소되었습니다.');
      if (mounted && error != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('파일 처리 실패: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('생성 파일')),
    body: FutureBuilder<List<ArchivedDocument>>(
      future: _files,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text('목록을 읽지 못했습니다. 원본은 변경하지 않았습니다.\n${snapshot.error}'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final files = snapshot.data!;
        if (files.isEmpty) {
          return const Center(child: Text('생성한 복명서·내역서가 없습니다.'));
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('생성 당시 파일입니다. 조사 수정 후에도 이전 파일 내용은 바뀌지 않습니다.'),
            ),
            for (final f in files)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.name,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Text(
                        '${f.projectTitle} · ${f.discipline} · ${f.createdAt.millisecondsSinceEpoch == 0 ? '이전 파일' : f.createdAt.toLocal().toString().split('.').first}',
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: () => _act(f, 0),
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('열기'),
                          ),
                          TextButton.icon(
                            onPressed: () => _act(f, 1),
                            icon: const Icon(Icons.share_outlined),
                            label: const Text('이메일·공유'),
                          ),
                          TextButton.icon(
                            onPressed: () => _act(f, 2),
                            icon: const Icon(Icons.save_alt),
                            label: const Text('저장'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
