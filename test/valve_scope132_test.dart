import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/main.dart';

void main() {
  test('밸브 3가지 교체방식 JSON 복원', () {
    for (final type in ['액추에이터만 교체','밸브 본체만 교체','전체 교체']) {
      final s = SiteRecord(id: 'v', facilityType: '양수장_밸브·관로',
          valveDriveType: '전동식', valveReplacementScope: type);
      expect(SiteRecord.fromJson(s.toJson()).valveReplacementScope, type);
    }
  });

  test('액추에이터만 교체 - 밸브 본체 자재나 통합 교체품 미산정', () {
    final site = SiteRecord(id: 'v', facilityType: '양수장_밸브·관로',
        valveDriveType: '전동식', valveReplacementScope: '액추에이터만 교체',
        actionPlan: '교체');
    final boq = BoqRuleEngine.create(site);
    expect(boq.any((e) => e.name.contains('액추에이터 자재')), true);
    expect(boq.any((e) => e.name.contains('밸브 자재')), false);
    expect(boq.any((e) => e.name.contains('전체')), false);
  });

  test('밸브 본체만 교체 - 액추에이터 자재 미산정', () {
    final site = SiteRecord(id: 'v', facilityType: '양수장_밸브·관로',
        valveReplacementScope: '밸브 본체만 교체', actionPlan: '교체');
    final boq = BoqRuleEngine.create(site);
    expect(boq.any((e) => e.name.contains('밸브 본체 자재')), true);
    expect(boq.any((e) => e.name.contains('액추에이터')), false);
  });
}
