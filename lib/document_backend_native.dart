import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class DocumentBackend {
  static Future<String> write(String id, String name, Uint8List bytes) async {
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(root.path, 'generated_documents', id));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    if (await file.length() != bytes.length) throw StateError('파일 저장 실패');
    return file.path;
  }

  static Future<Uint8List> read(String path) => File(path).readAsBytes();
  static Future<bool> exists(String path) => File(path).exists();
  static Future<List<String>> legacyFiles() async {
    final root = await getApplicationDocumentsDirectory();
    final paths = <String>[];
    for (final name in [
      'generated_hwpx',
      'generated_xlsx',
      'generated_electrical_xlsx',
      'generated_building_xlsx',
      'generated_documents',
    ]) {
      final dir = Directory(p.join(root.path, name));
      if (!await dir.exists()) continue;
      await for (final entity in dir.list(
        recursive: name == 'generated_documents',
        followLinks: false,
      )) {
        if (entity is File &&
            const {
              '.hwpx',
              '.xlsx',
            }.contains(p.extension(entity.path).toLowerCase())) {
          paths.add(entity.path);
        }
      }
    }
    return paths;
  }

  static Future<void> deleteNew(String path) async {
    final root = await getApplicationDocumentsDirectory();
    final dir = p.normalize(p.join(root.path, 'generated_documents'));
    if (p.isWithin(dir, p.normalize(path))) {
      final f = File(path);
      if (await f.exists()) await f.delete();
    }
  }
}
