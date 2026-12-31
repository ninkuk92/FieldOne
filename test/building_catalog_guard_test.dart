import 'package:flutter_test/flutter_test.dart';
import 'package:field_report_mvp/building/building_price_match.dart';
import 'package:field_report_mvp/price_catalog.dart';

PriceCatalogEntry entry({
  String unit = '㎡',
  String spec = '방수 A',
  double material = 0,
  double labor = 0,
  double expense = 0,
  double total = 999,
}) => PriceCatalogEntry(
  id: 'test',
  source: '시험',
  domain: '건축',
  kind: '시험',
  code: 'A',
  name: '방수',
  spec: spec,
  unit: unit,
  material: material,
  labor: labor,
  expense: expense,
  total: total,
  date: '2026',
  note: '',
);
void main() {
  test(
    'catalog never substitutes total for missing component or wrong units',
    () {
      expect(
        buildingCatalogComponent(
          entry(labor: 1234.5),
          stage: 'material',
          unit: '㎡',
          specification: '방수 A',
        ),
        isNull,
      );
      expect(
        buildingCatalogComponent(
          entry(material: 0.4),
          stage: 'material',
          unit: 'm',
          specification: '방수 A',
        ),
        isNull,
      );
      expect(
        buildingCatalogComponent(
          entry(material: 0.4),
          stage: 'material',
          unit: '㎡',
          specification: '다른 규격',
        ),
        isNull,
      );
      expect(
        buildingCatalogComponent(
          entry(material: 0.4),
          stage: 'material',
          unit: '㎡',
          specification: '방수 A',
        ),
        0.4,
      );
      expect(
        buildingCatalogComponent(
          entry(labor: 1234.5),
          stage: 'installation',
          unit: '㎡',
          specification: '방수 A',
        ),
        1234.5,
      );
    },
  );
}
