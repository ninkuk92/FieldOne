import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/main.dart';

void main() {
  test('new R01 defaults keep legacy approval', () {
    final p = Project(id: '1', title: 'A', tripDate: DateTime(2026, 10, 12));
    expect([p.approvalRole1, p.approvalRole2, p.approvalRole3],
        ['담당', '부장', '지사장']);
    expect(p.approvalRole2Delegated, isTrue);
    expect(p.cooperatorEnabled, isFalse);
    expect(p.cooperatorName, isEmpty);
  });
  test('R01 approval fields survive JSON roundtrip', () {
    final p = Project(
      id: '1', title: 'A', tripDate: DateTime(2026, 10, 12),
      approvalRole1: '담당', approvalRole2: '팀장', approvalRole3: '지사장',
      approvalRole2Delegated: false,
      cooperatorEnabled: true, cooperatorName: '홍길동',
    );
    final copied = Project.fromJson(p.toJson());
    expect(copied.approvalRole2, '팀장');
    expect(copied.approvalRole2Delegated, isFalse);
    expect(copied.cooperatorEnabled, isTrue);
    expect(copied.cooperatorName, '홍길동');
  });
  test('old project remains compatible', () {
    final old = Project.fromJson({'id':'old','title':'X','tripDate':'2026-10-12T00:00:00.000'});
    expect(old.approvalRole2, '부장');
    expect(old.approvalRole2Delegated, isTrue);
    expect(old.cooperatorEnabled, isFalse);
  });
}
