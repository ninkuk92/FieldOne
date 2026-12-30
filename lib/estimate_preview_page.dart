import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'krc_excel_standard.dart';

class EstimatePreviewLine {
  const EstimatePreviewLine({
    required this.name,
    required this.spec,
    required this.unit,
    required this.quantity,
    required this.unitPrice,
    required this.categoryLabel,
    required this.amount,
    required this.status,
  });

  final String name;
  final String spec;
  final String unit;
  final double? quantity;
  final double? unitPrice;
  final String categoryLabel; // 재료비, 노무비, 경비
  final double? amount;
  final String status;
}

/// 기계 · 전기 · 건축 공통 내역서 앱 내 미리보기 화면 (표지/총괄표/상세 내역 확인 후 Excel 생성)
class EstimatePreviewPage extends StatelessWidget {
  const EstimatePreviewPage({
    super.key,
    required this.disciplineTitle,
    required this.meta,
    required this.lines,
    required this.onExportExcel,
    this.warnings = const [],
  });

  final String disciplineTitle;
  final ExcelProjectMeta meta;
  final List<EstimatePreviewLine> lines;
  final List<String> warnings;
  final Future<void> Function() onExportExcel;

  @override
  Widget build(BuildContext context) {
    final won = NumberFormat('#,##0', 'ko_KR');
    final materialSum = lines
        .where((e) => e.categoryLabel == '재료비')
        .fold<double>(0, (s, e) => s + (e.amount ?? 0));
    final directLabor = lines
        .where((e) => e.categoryLabel == '노무비')
        .fold<double>(0, (s, e) => s + (e.amount ?? 0));
    final directExpense = lines
        .where((e) => e.categoryLabel == '경비')
        .fold<double>(0, (s, e) => s + (e.amount ?? 0));

    final indirectLabor = (directLabor * 0.191).roundToDouble();
    final laborSubtotal = directLabor + indirectLabor;
    final unclassified = lines
        .where((e) => e.categoryLabel == '미분류')
        .fold<double>(0, (s, e) => s + (e.amount ?? 0));
    final directTotal = materialSum + directLabor + directExpense + unclassified;
    final insurance = [0.0356, 0.0101, 0.03595, 0.0475, 0.023, 0.0009]
            .fold<double>(0, (sum, rate) => sum + (laborSubtotal * rate).roundToDouble()) +
        ((laborSubtotal * 0.03595).roundToDouble() * 0.1314).roundToDouble() +
        ((materialSum + directLabor) * 0.0311).roundToDouble() +
        (directTotal * 0.00006).roundToDouble() +
        ((materialSum + laborSubtotal) * 0.055).roundToDouble();
    final expenseSubtotal = directExpense + insurance;
    final pureConstruction = materialSum + laborSubtotal + expenseSubtotal + unclassified;
    final generalAdmin = (pureConstruction * 0.08).roundToDouble();
    final profit =
        ((laborSubtotal + expenseSubtotal + generalAdmin) * 0.15).roundToDouble();
    final supplyTotal = pureConstruction + generalAdmin + profit;
    final vat = (supplyTotal * 0.1).roundToDouble();
    final grandTotal = (((supplyTotal + vat) / 1000).floor() * 1000).toDouble();

    return Scaffold(
      appBar: AppBar(title: Text('$disciplineTitle 내역서 미리보기')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (warnings.isNotEmpty) Card(
                    color: const Color(0xFFFFF3E0),
                    child: Padding(padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('조사·내역 확인 필요', style: TextStyle(fontWeight: FontWeight.bold)),
                        for (final warning in warnings) Text(warning),
                      ])),
                  ),
                  if (lines.any((e) => e.amount == null && e.status != '제외'))
                    const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('미확정 항목은 합계에서 제외됩니다. 현재 금액은 잠정 금액입니다.', style: TextStyle(color: Colors.deepOrange))),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '표지 · 사업개요 요약',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const Divider(),
                          Text('공사명: ${meta.coverTitle.isNotEmpty ? meta.coverTitle : meta.projectTitle}'),
                          Text('위치: ${meta.area.isEmpty ? '미입력' : meta.area}'),
                          Text('시행: ${meta.branchName.isEmpty ? '한국농어촌공사' : '한국농어촌공사 ${meta.branchName}지사'}'),
                          Text('담당: ${meta.reporter.isEmpty ? '미입력' : meta.reporter}'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    color: const Color(0xFFF6FAFF),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '공사비 총괄표 (천원 미만 절사)',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const Divider(),
                          _sumRow('재료비 합계', won.format(materialSum)),
                          _sumRow('직접노무비', won.format(directLabor)),
                          _sumRow('간접노무비 (19.1%)', won.format(indirectLabor)),
                          _sumRow('직접경비', won.format(directExpense)),
                          if (unclassified != 0)
                            _sumRow('미분류 직접비', won.format(unclassified)),
                          _sumRow('제보험료·기타경비', won.format(insurance)),
                          _sumRow('순공사비 합계', won.format(pureConstruction),
                              bold: true),
                          _sumRow('일반관리비 (8.0%)', won.format(generalAdmin)),
                          _sumRow('이윤 (15.0%)', won.format(profit)),
                          _sumRow('부가가치세 (10.0%)', won.format(vat)),
                          const Divider(),
                          _sumRow(
                            '총계 (최종 추정공사비)',
                            '${won.format(grandTotal)} 원',
                            bold: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '순공사비 상세 항목 (${lines.length}건)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  for (final line in lines)
                    Card(
                      child: ListTile(
                        dense: true,
                        title: Text('${line.name} (${line.categoryLabel})'),
                        subtitle: Text(
                          '${line.spec} · ${line.quantity?.toStringAsFixed(2) ?? '미확정'} ${line.unit} × ${line.unitPrice != null ? '${won.format(line.unitPrice)}원' : '단가미확정'}',
                        ),
                        trailing: Text(
                          line.amount != null
                              ? '${won.format(line.amount)}원'
                              : line.status,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: line.amount != null
                                ? Colors.black87
                                : Colors.deepOrange,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    Navigator.pop(context);
                    await onExportExcel();
                  },
                  icon: const Icon(Icons.table_view),
                  label: const Text('이 내용으로 Excel (.xlsx) 파일 생성'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sumRow(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w700 : FontWeight.normal)),
            Text(value,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w700 : FontWeight.normal)),
          ],
        ),
      );
}
