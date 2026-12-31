import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'document_archive.dart';
import 'web_blob_store.dart';

/// Load first, then require a fresh tap for Safari's download/share gesture.
Future<void> showWebDocumentActions(BuildContext context, String path, String mime) async {
  try {
    final bytes = await DocumentArchive.read(path);
    if (!context.mounted) return;
    final name = path.split('/').last;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('파일 저장·공유'),
        content: Text('$name\n파일 앱에 저장하거나 공유할 수 있습니다.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('닫기')),
          TextButton(
            onPressed: () async {
              try {
                await SharePlus.instance.share(ShareParams(
                  files: [XFile.fromData(bytes, name: name, mimeType: mime)],
                  fileNameOverrides: [name],
                ));
              } catch (_) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('공유를 지원하지 않습니다. 다운로드를 이용하세요.')),
                  );
                }
              }
            },
            child: const Text('공유'),
          ),
          FilledButton(
            onPressed: () {
              WebBlobStore.download(bytes, name, mime);
              Navigator.pop(ctx);
            },
            child: const Text('다운로드'),
          ),
        ],
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('파일을 읽지 못했습니다: $e')),
      );
    }
  }
}
