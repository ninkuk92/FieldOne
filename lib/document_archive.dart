import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'document_backend.dart';

class ArchivedDocument {
  const ArchivedDocument({
    required this.id,
    required this.path,
    required this.name,
    required this.projectId,
    required this.projectTitle,
    required this.discipline,
    required this.createdAt,
  });
  final String id, path, name, projectId, projectTitle, discipline;
  final DateTime createdAt;
  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'name': name,
    'projectId': projectId,
    'projectTitle': projectTitle,
    'discipline': discipline,
    'createdAt': createdAt.toIso8601String(),
  };
  factory ArchivedDocument.fromJson(Map<String, dynamic> j) => ArchivedDocument(
    id: j['id'] as String,
    path: j['path'] as String,
    name: j['name'] as String,
    projectId: j['projectId'] as String,
    projectTitle: j['projectTitle'] as String,
    discipline: j['discipline'] as String,
    createdAt: DateTime.parse(j['createdAt'] as String),
  );
}

/// Immutable copies: reopening a sent file must never regenerate from newer data.
class DocumentArchive {
  static const _key = 'fieldone_document_archive_v1';
  static Future<void> _writes = Future<void>.value();
  static String _disciplineKey(String value) => switch (value.trim()) {
    'mechanical' || '기계설비' || '기계공사' => '기계',
    'electrical' || '전기설비' || '전기공사' => '전기',
    'building' || '건축분야' || '건축공사' => '건축',
    final other => other,
  };
  static List<ArchivedDocument> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    final data = jsonDecode(raw) as List;
    final result = <ArchivedDocument>[];
    for (final entry in data) {
      try {
        result.add(ArchivedDocument.fromJson(Map<String, dynamic>.from(entry as Map)));
      } catch (_) {
        // Keep malformed entries in the raw index, but do not let one entry
        // prevent the user from opening the remaining valid documents.
      }
    }
    return result;
  }

  static Future<String> create({
    required Uint8List bytes,
    required String fileName,
    required String projectId,
    required String projectTitle,
    required String discipline,
  }) async {
    final name = p.basename(fileName).replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (!name.toLowerCase().endsWith('.hwpx') &&
        !name.toLowerCase().endsWith('.xlsx')) {
      throw ArgumentError('HWPX 또는 Excel 파일만 보관할 수 있습니다.');
    }
    final now = DateTime.now();
    final id =
        '${now.microsecondsSinceEpoch}_${Random.secure().nextInt(1000000000)}';
    final path = await DocumentBackend.write(id, name, bytes);
    // Check the actual persisted copy, not just the generated in-memory file.
    try {
      final saved = await DocumentBackend.read(path);
      if (saved.length != bytes.length) throw StateError('파일 길이 검증 실패');
      for (var i = 0; i < bytes.length; i++) {
        if (saved[i] != bytes[i]) throw StateError('파일 내용 검증 실패');
      }
    } catch (_) {
      await DocumentBackend.deleteNew(path);
      rethrow;
    }
    final record = ArchivedDocument(
      id: id,
      path: path,
      name: name,
      projectId: projectId,
      projectTitle: projectTitle,
      discipline: discipline,
      createdAt: now,
    );
    final operation = _writes.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final raw = prefs.getString(_key);
      final entries = raw == null || raw.isEmpty
          ? <dynamic>[]
          : List<dynamic>.of(jsonDecode(raw) as List);
      entries.insert(0, record.toJson()); // preserve even unknown legacy entries
      if (!await prefs.setString(
        _key,
        jsonEncode(entries),
      )) {
        throw StateError('생성 파일 목록 저장 실패');
      }
    });
    _writes = operation.catchError((Object _) {});
    try {
      await operation;
    } catch (_) {
      await DocumentBackend.deleteNew(path);
      rethrow;
    }
    return path;
  }

  static Future<Uint8List> read(String path) => DocumentBackend.read(path);
  static Future<List<ArchivedDocument>> list({String? projectId, String? discipline}) async {
    await _writes;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final records = _decode(prefs.getString(_key));
    final known = records.map((e) => e.path).toSet();
    // Older files have no trustworthy project ID. Show them only in the
    // global list, never silently attribute them to a project.
    if (projectId == null) {
      for (final path in await DocumentBackend.legacyFiles()) {
        if (!known.contains(path)) {
          records.add(
            ArchivedDocument(
              id: path,
              path: path,
              name: p.basename(path),
              projectId: '',
              projectTitle: '이전 생성 파일',
              discipline: '미분류',
              createdAt: DateTime.fromMillisecondsSinceEpoch(0),
            ),
          );
        }
      }
    }
    return records
        .where((e) => (projectId == null || e.projectId == projectId) &&
          (discipline == null || _disciplineKey(e.discipline) == _disciplineKey(discipline)))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }
}
