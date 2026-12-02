import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/photo_storage.dart';
import 'package:path/path.dart' as p;

void main() {
  test('BUILD128: only paths inside app-managed photo directory are removable', () {
    final docs = p.absolute('fieldone_test_documents');
    final valid = p.join(docs, 'field_report_photos', 'survey_photo1_1.jpg');
    final outside = p.join(docs, 'other', 'private.jpg');
    final traversal = p.join(docs, 'field_report_photos', '..', 'private.jpg');
    final invalidType = p.join(docs, 'field_report_photos', 'backup.json');
    expect(PhotoStorage.isSafeManagedPhotoPath(valid, docs), isTrue);
    expect(PhotoStorage.isSafeManagedPhotoPath(outside, docs), isFalse);
    expect(PhotoStorage.isSafeManagedPhotoPath(traversal, docs), isFalse);
    expect(PhotoStorage.isSafeManagedPhotoPath(invalidType, docs), isFalse);
    expect(PhotoStorage.isSafeManagedPhotoPath('', docs), isFalse);
  });
}
