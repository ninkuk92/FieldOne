import 'package:flutter/material.dart';

/// Shared labels and entry points keep the three disciplines consistent.
enum FieldDiscipline { mechanical, electrical, building }

extension FieldDisciplineLabel on FieldDiscipline {
  String get label => switch (this) {
    FieldDiscipline.mechanical => '기계',
    FieldDiscipline.electrical => '전기',
    FieldDiscipline.building => '건축',
  };
  String get reportTitle => '$label 복명서';
  String get estimateTitle => '$label 내역서';
  IconData get icon => switch (this) {
    FieldDiscipline.mechanical => Icons.precision_manufacturing_outlined,
    FieldDiscipline.electrical => Icons.electrical_services_outlined,
    FieldDiscipline.building => Icons.apartment_outlined,
  };
}

class DisciplineActionsCard extends StatelessWidget {
  const DisciplineActionsCard({
    super.key,
    required this.onReport,
    required this.onEstimate,
    this.onFiles,
  });
  final ValueChanged<FieldDiscipline> onReport, onEstimate;
  final ValueChanged<FieldDiscipline>? onFiles;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('분야별 문서·내역', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text('분야별 복명서와 내역서를 같은 방식으로 열 수 있습니다.'),
          for (final discipline in FieldDiscipline.values) ...[
            const Divider(height: 24),
            Row(
              children: [
                Icon(discipline.icon, size: 20),
                const SizedBox(width: 8),
                Text(
                  discipline.label,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => onReport(discipline),
                  icon: const Icon(Icons.description_outlined),
                  label: const Text('복명서·이메일'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => onEstimate(discipline),
                  icon: const Icon(Icons.table_view_outlined),
                  label: const Text('내역서·Excel'),
                ),
                if (onFiles != null)
                  OutlinedButton.icon(
                    onPressed: () => onFiles!(discipline),
                    icon: const Icon(Icons.folder_open_outlined),
                    label: const Text('생성 파일'),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

/// Common output screen for disciplines with a single estimate editor.
class DisciplineEstimateActionsPage extends StatelessWidget {
  const DisciplineEstimateActionsPage({
    super.key,
    required this.title,
    required this.onEdit,
    required this.onPreview,
    required this.onExport,
    this.description = '',
  });
  final String title, description;
  final VoidCallback? onEdit, onPreview, onExport;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (description.isNotEmpty) ...[
          Text(description),
          const SizedBox(height: 12),
        ],
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('내역 편집'),
                onTap: onEdit,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.preview_outlined),
                title: const Text('내역서 미리보기'),
                onTap: onPreview,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.table_view_outlined),
                title: const Text('Excel 출력'),
                onTap: onExport,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The same actions appear in every discipline's survey, including empty ones.
class DisciplineDocumentPanel extends StatelessWidget {
  const DisciplineDocumentPanel({
    super.key,
    required this.onReport,
    required this.onEstimate,
    required this.onFiles,
  });
  final VoidCallback onReport, onEstimate, onFiles;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('복명서 및 내역서', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text('조사자료로 문서를 만들거나 이전에 만든 파일을 엽니다.'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onReport,
                icon: const Icon(Icons.description_outlined),
                label: const Text('복명서·이메일'),
              ),
              FilledButton.tonalIcon(
                onPressed: onEstimate,
                icon: const Icon(Icons.table_view_outlined),
                label: const Text('내역서·Excel'),
              ),
              OutlinedButton.icon(
                onPressed: onFiles,
                icon: const Icon(Icons.folder_open_outlined),
                label: const Text('생성 파일'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
