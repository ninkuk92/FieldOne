import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:field_report_mvp/document_archive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'archive keeps immutable snapshots scoped to their original project',
    () async {
      final now = DateTime(2026, 12, 31);
      final a = ArchivedDocument(
        id: 'a',
        path: '/a.hwpx',
        name: '복명서.hwpx',
        projectId: 'p1',
        projectTitle: '첫 출장',
        discipline: '건축',
        createdAt: now,
      );
      final b = ArchivedDocument(
        id: 'b',
        path: '/b.xlsx',
        name: '내역서.xlsx',
        projectId: 'p2',
        projectTitle: '다른 출장',
        discipline: '전기',
        createdAt: now,
      );
      SharedPreferences.setMockInitialValues({
        'fieldone_document_archive_v1': jsonEncode([a.toJson(), b.toJson()]),
      });
      final result = await DocumentArchive.list(projectId: 'p1');
      expect(result.map((e) => e.path), ['/a.hwpx']);
      expect(result.single.name, '복명서.hwpx');
      expect(result.single.createdAt, now);
    },
  );

  test('discipline filters do not show another trade or legacy unknown files', () async {
    final now = DateTime(2026, 12, 31);
    ArchivedDocument file(String id, String discipline) => ArchivedDocument(
      id: id, path: '/$id.xlsx', name: '$id.xlsx', projectId: 'p1',
      projectTitle: '출장', discipline: discipline, createdAt: now,
    );
    SharedPreferences.setMockInitialValues({
      'fieldone_document_archive_v1': jsonEncode([
        file('a', '기계').toJson(), file('b', 'building').toJson(),
        file('c', '건축').toJson(), file('d', '전기').toJson(),
      ]),
    });
    final files = await DocumentArchive.list(projectId: 'p1', discipline: '건축');
    expect(files.map((f) => f.id).toSet(), {'b', 'c'});
  });
  test('one malformed index entry does not hide other documents', () async {
    final file = ArchivedDocument(id: 'a', path: '/a.hwpx', name: 'a.hwpx',
      projectId: 'p1', projectTitle: '출장', discipline: '건축',
      createdAt: DateTime(2026, 12, 31));
    SharedPreferences.setMockInitialValues({
      'fieldone_document_archive_v1': jsonEncode([{'bad': true}, file.toJson()]),
    });
    expect((await DocumentArchive.list(projectId: 'p1')).single.id, 'a');
  });
}
