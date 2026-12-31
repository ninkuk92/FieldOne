@TestOn('browser')
library;

import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:field_report_mvp/document_archive.dart';
import 'package:field_report_mvp/photo_storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('browser stores and reopens exact document bytes and photos', () async {
    SharedPreferences.setMockInitialValues({});
    final bytes = Uint8List.fromList([80, 75, 1, 2, 3, 4]);
    final path = await DocumentArchive.create(
      bytes: bytes, fileName: 'test.xlsx', projectId: 'fixture',
      projectTitle: '가상 출장', discipline: '건축',
    );
    expect(await DocumentArchive.read(path), bytes);
    expect((await DocumentArchive.list(projectId: 'fixture')).single.path, path);
    final jpg = Uint8List.fromList(img.encodeJpg(img.Image(width: 4, height: 4)));
    final photo = await PhotoStorage.saveBytes(jpg, siteId: 'fixture', slot: 2);
    final restored = await PhotoStorage.readNormalized(photo, slot: 2);
    expect(img.decodeJpg(restored)?.width, 1472);
    await PhotoStorage.deleteManaged(photo);
  });
}
