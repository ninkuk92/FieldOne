import 'package:flutter/material.dart';

import 'facility_catalog.dart';
import 'facility_logic.dart';

class FacilitySelectionPanel extends StatelessWidget {
  const FacilitySelectionPanel({
    super.key,
    required this.selection,
    required this.onChanged,
  });

  final FacilitySelection selection;
  final ValueChanged<FacilitySelection> onChanged;

  @override
  Widget build(BuildContext context) {
    final groups = facilityEquipmentCatalog[selection.category]!;
    final items = groups[selection.group]!;
    return Column(
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('facility-${selection.category}'),
          initialValue: selection.category,
          decoration: const InputDecoration(labelText: '시설 분류'),
          items: facilityEquipmentCatalog.keys
              .map((value) => DropdownMenuItem(value: value, child: Text(value)))
              .toList(),
          onChanged: (category) {
            if (category == null) return;
            final nextGroups = facilityEquipmentCatalog[category]!;
            final nextGroup = nextGroups.keys.first;
            onChanged(
              FacilitySelection(
                category: category,
                group: nextGroup,
                item: nextGroups[nextGroup]!.first,
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('group-${selection.category}-${selection.group}'),
          initialValue: selection.group,
          decoration: const InputDecoration(labelText: '설비 분류'),
          items: groups.keys
              .map((value) => DropdownMenuItem(value: value, child: Text(value)))
              .toList(),
          onChanged: (group) {
            if (group == null) return;
            onChanged(
              FacilitySelection(
                category: selection.category,
                group: group,
                item: groups[group]!.first,
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey(
            'item-${selection.category}-${selection.group}-${selection.item}',
          ),
          initialValue: selection.item,
          decoration: const InputDecoration(labelText: '세부 품목'),
          items: items
              .map((value) => DropdownMenuItem(value: value, child: Text(value)))
              .toList(),
          onChanged: (item) {
            if (item == null) return;
            onChanged(
              FacilitySelection(
                category: selection.category,
                group: selection.group,
                item: item,
              ),
            );
          },
        ),
      ],
    );
  }
}

class StationSpecificationFields extends StatelessWidget {
  const StationSpecificationFields({
    super.key,
    required this.equipmentName,
    required this.diameter,
    required this.pipeLength,
    required this.quantity,
    required this.usesLinearLength,
    required this.usesValveDrive,
    required this.valveDriveType,
    required this.onDiameterChanged,
    required this.onPipeLengthChanged,
    required this.onQuantityChanged,
    required this.onValveDriveChanged,
  });

  final String equipmentName;
  final TextEditingController diameter;
  final TextEditingController pipeLength;
  final TextEditingController quantity;
  final bool usesLinearLength;
  final bool usesValveDrive;
  final String valveDriveType;
  final ValueChanged<String> onDiameterChanged;
  final ValueChanged<String> onPipeLengthChanged;
  final ValueChanged<String> onQuantityChanged;
  final ValueChanged<String> onValveDriveChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextFormField(
          controller: diameter,
          decoration: InputDecoration(
            labelText: '$equipmentName 구경(D, 예: D200)',
          ),
          onChanged: onDiameterChanged,
        ),
        const SizedBox(height: 12),
        if (usesLinearLength) ...[
          TextFormField(
            controller: pipeLength,
            decoration: const InputDecoration(labelText: '배관·라인 길이(m)'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: onPipeLengthChanged,
          ),
          const SizedBox(height: 12),
        ],
        if (usesValveDrive) ...[
          DropdownButtonFormField<String>(
            key: ValueKey('drive-$valveDriveType'),
            initialValue: valveDriveType,
            decoration: const InputDecoration(labelText: '밸브 구동 방식'),
            items: const ['수동식', '전동식', '유압식', '공압식', '기타']
                .map(
                  (value) => DropdownMenuItem(value: value, child: Text(value)),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) onValveDriveChanged(value);
            },
          ),
          const SizedBox(height: 12),
        ],
        TextFormField(
          controller: quantity,
          decoration: const InputDecoration(labelText: '수량/대수'),
          keyboardType: TextInputType.number,
          onChanged: onQuantityChanged,
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class GateSpecificationFields extends StatelessWidget {
  const GateSpecificationFields({
    super.key,
    required this.width,
    required this.height,
    required this.quantity,
    required this.hoistCapacity,
    required this.dimensionUnit,
    required this.showDimensions,
    required this.showHoistCapacity,
    required this.onDimensionUnitChanged,
    required this.onWidthChanged,
    required this.onHeightChanged,
    required this.onQuantityChanged,
    required this.onHoistChanged,
    this.hoistReadOnly = false,
  });

  final TextEditingController width;
  final TextEditingController height;
  final TextEditingController quantity;
  final TextEditingController hoistCapacity;
  final String dimensionUnit;
  final bool showDimensions;
  final bool showHoistCapacity;
  final bool hoistReadOnly;
  final ValueChanged<String> onDimensionUnitChanged;
  final ValueChanged<String> onWidthChanged;
  final ValueChanged<String> onHeightChanged;
  final ValueChanged<String> onQuantityChanged;
  final ValueChanged<String> onHoistChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (showDimensions) ...[
          DropdownButtonFormField<String>(
            key: ValueKey('unit-$dimensionUnit'),
            initialValue: dimensionUnit,
            decoration: const InputDecoration(labelText: '규격 단위'),
            items: const ['m', 'mm']
                .map(
                  (value) => DropdownMenuItem(value: value, child: Text(value)),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) onDimensionUnitChanged(value);
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: width,
                  decoration: InputDecoration(labelText: '가로($dimensionUnit)'),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: onWidthChanged,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: height,
                  decoration: InputDecoration(labelText: '세로($dimensionUnit)'),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: onHeightChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        TextFormField(
          controller: quantity,
          decoration: const InputDecoration(labelText: '수량/대수'),
          keyboardType: TextInputType.number,
          onChanged: onQuantityChanged,
        ),
        const SizedBox(height: 12),
        if (showHoistCapacity) ...[
          TextFormField(
            controller: hoistCapacity,
            readOnly: hoistReadOnly,
            decoration: InputDecoration(
              labelText: '렉크형권양기 용량(톤)',
              helperText: hoistReadOnly
                  ? '수문 규격에 따라 자동 적용됩니다.'
                  : '0.5톤, 0.8톤 또는 1.0톤 이상을 입력하세요.',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: onHoistChanged,
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class DredgingSpecificationFields extends StatelessWidget {
  const DredgingSpecificationFields({
    super.key,
    required this.width,
    required this.height,
    required this.length,
    required this.volumeM3,
    required this.onWidthChanged,
    required this.onHeightChanged,
    required this.onLengthChanged,
  });

  final TextEditingController width;
  final TextEditingController height;
  final TextEditingController length;
  final double volumeM3;
  final ValueChanged<String> onWidthChanged;
  final ValueChanged<String> onHeightChanged;
  final ValueChanged<String> onLengthChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('수로 크기 B × H × L(m)'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: width,
                decoration: const InputDecoration(labelText: 'B 폭(m)'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: onWidthChanged,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextFormField(
                controller: height,
                decoration: const InputDecoration(labelText: 'H 준설깊이(m)'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: onHeightChanged,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: length,
          decoration: const InputDecoration(labelText: 'L 수로 길이(m)'),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: onLengthChanged,
        ),
        const SizedBox(height: 8),
        Text('예상 준설량: ${formatFacilityNumber(volumeM3)}㎥'),
        const SizedBox(height: 12),
      ],
    );
  }
}
