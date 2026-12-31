import 'work_models.dart';
import 'work_rules.dart';

/// Reconcile only matching standard rows. A change of action can retain
/// material prices for identical rows when the specification is unchanged.\n/// Labor is retained for review, not priced, when the action changes.
/// Scope-dependent extras are kept but excluded until the user reviews them.
List<WorkCostLine> reconcileWorkLines({
  required ElectricalWorkRecord? previous,
  required String kind,
  required String action,
  required String specification,
}) {
  final templates = defaultWorkLines(kind, action);
  if (previous == null) return templates;
  final sameSpec =
      previous.kindId == kind &&
      previous.specification.trim() == specification.trim();
  final sameBasis = sameSpec && previous.action == action;
  if (sameBasis) {
    return [
      ...previous.lines,
      for (final template in templates)
        if (!previous.lines.any((line) => line.id == template.id)) template,
    ];
  }
  final oldById = {for (final line in previous.lines) line.id: line};
  final counts = <String, int>{};
  for (final line in previous.lines) {
    counts.update(line.id, (n) => n + 1, ifAbsent: () => 1);
  }
  bool sameRow(WorkCostLine a, WorkCostLine b) =>
      a.id == b.id &&
      a.stage == b.stage &&
      a.category == b.category &&
      a.unit == b.unit;
  return [
    for (final template in templates)
      if (sameSpec &&
          counts[template.id] == 1 &&
          oldById[template.id] != null &&
          sameRow(oldById[template.id]!, template))
        if (template.category == 'material')
          oldById[template.id]!
        else
          oldById[template.id]!.requiringReview('조치 변경으로 노무 품셈·단가 재확인 필요')
      else
        template,
    for (final line in previous.lines)
      if ((line.stage == 'custom' ||
              workExpenseStages.containsKey(line.stage)) &&
          !templates.any((template) => template.id == line.id))
        line.requiringReview('공종·규격·조치 변경으로 수량과 단가 근거 재확인 필요'),
  ];
}

/// Duplicate IDs or malformed standard rows must never be priced. Resolve
/// explicitly in the UI, with the original rows saved in basis history.
List<String> conflictingWorkLineIds(ElectricalWorkRecord work) {
  final counts = <String, int>{};
  for (final line in work.lines) {
    counts.update(line.id, (n) => n + 1, ifAbsent: () => 1);
  }
  final templates =
      workKinds.containsKey(work.kindId) && workActions.containsKey(work.action)
      ? {for (final t in defaultWorkLines(work.kindId, work.action)) t.id: t}
      : <String, WorkCostLine>{};
  return [
    for (final entry in counts.entries)
      if (entry.value > 1 ||
          work.lines.any((l) {
            final t = templates[l.id];
            return l.id == entry.key &&
                t != null &&
                (l.stage != t.stage ||
                    l.category != t.category ||
                    l.unit != t.unit);
          }))
        entry.key,
  ];
}

bool validStandardWorkLine(ElectricalWorkRecord work, WorkCostLine line) {
  if (!workKinds.containsKey(work.kindId) ||
      !workActions.containsKey(work.action)) {
    return false;
  }
  final templates = defaultWorkLines(work.kindId, work.action);
  return templates.any(
    (t) =>
        t.id == line.id &&
        t.stage == line.stage &&
        t.category == line.category &&
        t.unit == line.unit,
  );
}
