import 'dart:convert';

import 'package:flutter/services.dart';

class PriceCatalogDetail {
  const PriceCatalogDetail({
    required this.name,
    this.spec = '',
    this.quantity = 0,
    this.unit = '',
    this.totalAmount = 0,
    this.laborUnitPrice = 0,
    this.laborAmount = 0,
    this.materialUnitPrice = 0,
    this.materialAmount = 0,
    this.expenseUnitPrice = 0,
    this.expenseAmount = 0,
    this.remark = '',
    this.sourceRow = 0,
    this.subtotal = false,
  });

  final String name;
  final String spec;
  final double quantity;
  final String unit;
  final double totalAmount;
  final double laborUnitPrice;
  final double laborAmount;
  final double materialUnitPrice;
  final double materialAmount;
  final double expenseUnitPrice;
  final double expenseAmount;
  final String remark;
  final int sourceRow;
  final bool subtotal;

  Map<String, dynamic> toJson() => {
        'name': name,
        'spec': spec,
        'quantity': quantity,
        'unit': unit,
        'totalAmount': totalAmount,
        'laborUnitPrice': laborUnitPrice,
        'laborAmount': laborAmount,
        'materialUnitPrice': materialUnitPrice,
        'materialAmount': materialAmount,
        'expenseUnitPrice': expenseUnitPrice,
        'expenseAmount': expenseAmount,
        'remark': remark,
        'sourceRow': sourceRow,
        'subtotal': subtotal,
      };

  factory PriceCatalogDetail.fromJson(Map<String, dynamic> json) =>
      PriceCatalogDetail(
        name: json['name'] as String? ?? '',
        spec: json['spec'] as String? ?? '',
        quantity: (json['quantity'] as num?)?.toDouble() ?? 0,
        unit: json['unit'] as String? ?? '',
        totalAmount: (json['totalAmount'] as num?)?.toDouble() ?? 0,
        laborUnitPrice:
            (json['laborUnitPrice'] as num?)?.toDouble() ?? 0,
        laborAmount: (json['laborAmount'] as num?)?.toDouble() ?? 0,
        materialUnitPrice:
            (json['materialUnitPrice'] as num?)?.toDouble() ?? 0,
        materialAmount: (json['materialAmount'] as num?)?.toDouble() ?? 0,
        expenseUnitPrice:
            (json['expenseUnitPrice'] as num?)?.toDouble() ?? 0,
        expenseAmount: (json['expenseAmount'] as num?)?.toDouble() ?? 0,
        remark: json['remark'] as String? ?? '',
        sourceRow: (json['sourceRow'] as num?)?.toInt() ?? 0,
        subtotal: json['subtotal'] as bool? ?? false,
      );
}

class PriceCatalogEntry {
  const PriceCatalogEntry({
    required this.id,
    required this.source,
    required this.domain,
    required this.kind,
    required this.code,
    required this.name,
    required this.spec,
    required this.unit,
    required this.material,
    required this.labor,
    required this.expense,
    required this.total,
    required this.date,
    required this.note,
    this.details = const [],
  });

  final String id;
  final String source;
  final String domain;
  final String kind;
  final String code;
  final String name;
  final String spec;
  final String unit;
  final double material;
  final double labor;
  final double expense;
  final double total;
  final String date;
  final String note;
  final List<PriceCatalogDetail> details;

  String get effectiveSpec {
    final trimmed = spec.trim();
    if (trimmed.isNotEmpty &&
        !RegExp(r'^(kW|㎾)\s*(이하|초과)?$', caseSensitive: false)
            .hasMatch(trimmed)) {
      return trimmed;
    }
    if (details.isNotEmpty) {
      final match = RegExp(
        r'(\d+(?:\.\d+)?\s*(?:kW|㎾)(?:\s*(?:이하|초과))?)',
        caseSensitive: false,
      ).firstMatch(details.first.name);
      if (match != null) {
        return match.group(1)!.replaceAll('㎾', 'kW');
      }
    }
    return trimmed;
  }

  String get searchText => _normalize(
        '$source $domain $kind $code $name $effectiveSpec $unit $date $note',
      );

  factory PriceCatalogEntry.fromJson(Map<String, dynamic> json) =>
      PriceCatalogEntry(
        id: json['id'] as String? ?? '',
        source: json['source'] as String? ?? '',
        domain: json['domain'] as String? ?? '',
        kind: json['kind'] as String? ?? '',
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        spec: json['spec'] as String? ?? '',
        unit: json['unit'] as String? ?? '',
        material: (json['material'] as num?)?.toDouble() ?? 0,
        labor: (json['labor'] as num?)?.toDouble() ?? 0,
        expense: (json['expense'] as num?)?.toDouble() ?? 0,
        total: (json['total'] as num?)?.toDouble() ?? 0,
        date: json['date'] as String? ?? '',
        note: json['note'] as String? ?? '',
        details: (json['details'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map(
              (item) => PriceCatalogDetail.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList(growable: false),
      );
}

class PriceMatchBasis {
  const PriceMatchBasis({
    required this.id,
    required this.source,
    required this.code,
    required this.name,
    required this.spec,
    required this.unit,
    required this.material,
    required this.labor,
    required this.expense,
    required this.total,
    required this.date,
    this.note = '',
    this.details = const [],
  });

  final String id;
  final String source;
  final String code;
  final String name;
  final String spec;
  final String unit;
  final double material;
  final double labor;
  final double expense;
  final double total;
  final String date;
  final String note;
  final List<PriceCatalogDetail> details;

  factory PriceMatchBasis.fromEntry(PriceCatalogEntry entry) =>
      PriceMatchBasis(
        id: entry.id,
        source: entry.source,
        code: entry.code,
        name: entry.name,
        spec: entry.spec,
        unit: entry.unit,
        material: entry.material,
        labor: entry.labor,
        expense: entry.expense,
        total: entry.total,
        date: entry.date,
        note: entry.note,
        details: entry.details,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'source': source,
        'code': code,
        'name': name,
        'spec': spec,
        'unit': unit,
        'material': material,
        'labor': labor,
        'expense': expense,
        'total': total,
        'date': date,
        'note': note,
        'details': details.map((item) => item.toJson()).toList(),
      };

  factory PriceMatchBasis.fromJson(Map<String, dynamic> json) =>
      PriceMatchBasis(
        id: json['id'] as String? ?? '',
        source: json['source'] as String? ?? '',
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        spec: json['spec'] as String? ?? '',
        unit: json['unit'] as String? ?? '',
        material: (json['material'] as num?)?.toDouble() ?? 0,
        labor: (json['labor'] as num?)?.toDouble() ?? 0,
        expense: (json['expense'] as num?)?.toDouble() ?? 0,
        total: (json['total'] as num?)?.toDouble() ?? 0,
        date: json['date'] as String? ?? '',
        note: json['note'] as String? ?? '',
        details: (json['details'] as List<dynamic>? ?? const [])
            .whereType<Map>()
            .map(
              (item) => PriceCatalogDetail.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList(growable: false),
      );
}

class AutoPriceMatchResult {
  const AutoPriceMatchResult({
    required this.selected,
    required this.alternatives,
    required this.score,
    required this.reason,
  });

  final PriceCatalogEntry selected;
  final List<PriceCatalogEntry> alternatives;
  final double score;
  final String reason;
}

class _ScoredPrice {
  const _ScoredPrice(this.entry, this.score);
  final PriceCatalogEntry entry;
  final double score;
}

/// 2026 통합 단가자료에서 시설명과 규격에 가장 가까운 항목을 결정한다.
///
/// 동일 규격이 여러 자료에 있을 때는 제작품은 설계/표준단가표, 설치품은
/// 전문 일위대가를 먼저 적용한다. 이 규칙은 사용자가 단가표를 직접 고르지
/// 않아도 결과가 재현 가능하도록 의도적으로 결정론적으로 작성했다.
class AutoPriceMatcher {
  const AutoPriceMatcher._();

  static AutoPriceMatchResult? match(
    List<PriceCatalogEntry> entries, {
    required String name,
    required String spec,
    required String unit,
    required String category,
    bool allowPrivateMaterial = false,
  }) {
    if (entries.isEmpty) return null;
    final request = _canonical('$category $name $spec $unit');
    if (request.contains('철거')) return null;
    final materialRequest = category.contains('재료') ||
        category.contains('자재') ||
        request.contains('자재');

    final targetMm = _targetMillimeters(spec);
    final targetKg = _targetCapacityKilograms(name, spec);
    final targetKm = _targetKilometers(spec);
    final targetKw = _targetKilowatts('$name $spec');
    final targetFlow = _targetFlowCubicMetersPerHour('$name $spec');
    final hasCheckValveCockBasis = (request.contains('체크밸브') || request.contains('플랩밸브')) &&
        targetMm > 0 &&
        targetMm < 300 &&
        entries.any((entry) =>
            entry.source == '2026 기계설비 일위대가' &&
            entry.name.replaceAll(' ', '') == '밸브및콕류설치' &&
            _diameterRangeDistance(entry.spec, targetMm) == 0);
    final scored = <_ScoredPrice>[];
    for (final entry in entries) {
      if (entry.total <= 0) continue;
      // 자재 자동단가는 사용자가 제공한 2026 설계단가 자료만 허용한다.
      // 일위대가·표준단가표·운임자료는 단가대비표의 자재 후보로도 넣지 않는다.
      final approvedMaterialSource = entry.source == '2026 설계단가' ||
          (allowPrivateMaterial && entry.source == '사급자재 단가대비표');
      if (materialRequest && (!approvedMaterialSource || entry.material <= 0)) {
        continue;
      }
      final candidate = _canonical(
        '${entry.domain} ${entry.kind} ${entry.name} ${entry.spec} ${entry.unit}',
      );
      var score = _baseScore(request, candidate, name, entry.name);

      if (_isFreight(request)) {
        if (entry.source != '2026 기전분야 운임단가') continue;
        score = 120 - (_numberDistance(_firstNumber(entry.spec), targetKm) / 2);
      } else if (_isIntegratedGate(request)) {
        final integratedGateCandidate =
            candidate.contains('일체식문비') ||
            candidate.contains('일체식분수문') ||
            candidate.contains('일체식분수비');
        if (!integratedGateCandidate) continue;
        score = 118 - _numberDistance(_firstNumber(entry.spec), targetMm) / 10;
        if (candidate.contains('sssts')) score += 3;
        if (request.contains('stssts') && candidate.contains('stssts')) {
          score += 8;
        }
      } else if (_isHoist(request)) {
        if (!candidate.contains('권양기') || candidate.contains('스핀들')) {
          continue;
        }
        if (candidate.contains('전동장치') && !request.contains('전동장치')) {
          continue;
        }
        final hoistType = _hoistType(request);
        if (!_matchesHoistType(hoistType, candidate, entry.name)) continue;
        final capacity = _capacityKilograms(entry.spec);
        if (capacity > 0) {
          score = 116 - _numberDistance(capacity, targetKg) / 50;
        } else if (hoistType == '횡형') {
          score = 110 -
              _numberDistance(_firstNumber(entry.spec), targetKg / 1000) * 5;
        } else {
          continue;
        }
        if (hoistType == '랙크형' && entry.name == '권양기(신형)') {
          score += 12;
        }
        if (request.contains('전동') && candidate.contains('전동')) score += 6;
        if (!request.contains('전동') && candidate.contains('전동')) score -= 15;
      } else if (_isScreen(request)) {
        if (entry.name != '스크린') continue;
        final model = _firstNumber(entry.spec);
        final area = _dimensionAreaSquareMeters(spec);
        final targetModel =
            (9 - area.clamp(0, 8)).roundToDouble().clamp(1, 9).toDouble();
        score = 112 - _numberDistance(model, targetModel) * 4;
      } else if (_isValve(request)) {
        final checkValve = request.contains('체크밸브');
        final flapValve = request.contains('플랩밸브');
        final checkFormValve = checkValve || flapValve;
        final ballValve = request.contains('볼밸브');
        final airValve = request.contains('공기변') || request.contains('공기밸브');
        final waterSupplyOpener = request.contains('급수개폐기');
        final expansionJoint = request.contains('신축관');
        final flexibleFlange = request.contains('유동후렌지') || request.contains('유동플랜지');
        final butterfly = request.contains('버터플라이') || request.contains('접형');
        final isInstallRequest = request.contains('설치') || category == '설치';

        if (isInstallRequest) {
          // BUILD88 품 적용 원칙:
          // 1) 체크밸브 D300 미만 -> 기계설비 '밸브 및 콕류 설치' 우선
          // 2) D300 이상 또는 콕류 적용대상이 아니면 지정된 밸브 설치 품 적용
          // 3) 유동후렌지·신축관 -> 제수밸브 설치 품
          if (checkFormValve && targetMm > 0 && targetMm < 300 && hasCheckValveCockBasis) {
            if (entry.source == '2026 기계설비 일위대가' &&
                entry.name.replaceAll(' ', '') == '밸브및콕류설치') {
              final distance = _diameterRangeDistance(entry.spec, targetMm);
              if (distance != 0) continue;
              score = 140 - distance;
            } else {
              continue;
            }
          } else {
            // 체크밸브 D300 이상, 유동후렌지, 신축관은 제수밸브 설치품을 적용한다.
            // 접형변은 전용 버터플라이밸브 설치품이 있으면 그것을 우선한다.
            final useGateValveBasis = checkFormValve || expansionJoint || flexibleFlange ||
                (!butterfly);
            final useButterflyBasis = butterfly;
            final useCockBasis = false;

            if (useCockBasis) {
              if (entry.source == '2026 기계설비 일위대가' &&
                  entry.name.replaceAll(' ', '') == '밸브및콕류설치') {
                final distance = _diameterRangeDistance(entry.spec, targetMm);
                if (distance >= 100000) continue;
                score = 132 - distance;
              } else {
                continue;
              }
            } else if (useButterflyBasis) {
              if (!entry.source.contains('일위대가') ||
                  !candidate.contains('버터플라이밸브') ||
                  !candidate.contains('설치')) {
                continue;
              }
              score = 128 -
                  _numberDistance(_diameterMillimeters(entry.spec), targetMm) / 10;
            } else if (useGateValveBasis || ballValve || airValve) {
              if (!entry.source.contains('일위대가') ||
                  !candidate.contains('제수밸브') ||
                  !candidate.contains('설치')) {
                continue;
              }
              score = 126 -
                  _numberDistance(_diameterMillimeters(entry.spec), targetMm) / 10;
              if (candidate.contains('옥내')) score += 2;
            } else {
              continue;
            }
          }
        } else {
          if (entry.source != '2026 설계단가' &&
              !(allowPrivateMaterial && entry.source == '사급자재 단가대비표')) {
            continue;
          }
          bool candidateMatches;
          if (flapValve) {
            candidateMatches = candidate.contains('플랩밸브');
          } else if (checkValve) {
            candidateMatches = candidate.contains('체크밸브');
          } else if (ballValve) {
            candidateMatches = candidate.contains('볼밸브');
          } else if (airValve) {
            candidateMatches = candidate.contains('공기밸브');
          } else if (waterSupplyOpener) {
            candidateMatches = candidate.contains('급수개폐기');
          } else if (expansionJoint) {
            candidateMatches = candidate.contains('신축관이음');
          } else if (flexibleFlange) {
            candidateMatches = candidate.contains('유동후렌지') ||
                candidate.contains('유동플랜지');
          } else if (butterfly) {
            candidateMatches = candidate.contains('버터플라이밸브');
          } else {
            candidateMatches = candidate.contains('제수밸브');
          }
          if (!candidateMatches || entry.material <= 0) continue;
          // 밸브/관이음 자재는 구경을 임의 최근접으로 대체하지 않는다.
          if (targetMm <= 0) continue;
          final candidateMm = _diameterMillimeters(entry.spec);
          if (candidateMm <= 0 || (candidateMm - targetMm).abs() >= 0.001) {
            continue;
          }

          // 전동 밸브는 1상식/2상식이 명시된 경우 같은 상식만 후보로 사용한다.
          if (request.contains('1상식') && !candidate.contains('1상식')) continue;
          if (request.contains('2상식') && !candidate.contains('2상식')) continue;

          score = 128 -
              _numberDistance(_diameterMillimeters(entry.spec), targetMm) / 10;
        }
        if (request.contains('전동') && candidate.contains('전동')) score += 8;
        if (!request.contains('전동') && candidate.contains('수동')) score += 5;
        if (request.contains('수동') && candidate.contains('전동')) score -= 30;
        if (request.contains('전동') && !candidate.contains('전동') && !isInstallRequest) {
          score -= 15;
        }
      } else if (_isVibrationBase(request)) {
        const powers = <String, double>{
          '기계-36': 0.75,
          '기계-37': 1.5,
          '기계-38': 2.2,
          '기계-39': 3.7,
          '기계-40': 5.5,
          '기계-41': 7.5,
          '기계-42': 11,
          '기계-43': 15,
          '기계-44': 22,
          '기계-45': 37,
        };
        final candidatePower = powers[entry.code];
        if (entry.source != '2026 기계설비 일위대가' ||
            candidatePower == null) {
          continue;
        }
        score = 120 - _numberDistance(candidatePower, targetKw) * 4;
      } else if (_isPump(request)) {
        final auxiliaryGeneralPump = _isAuxiliaryGeneralPump(request);
        final drainPump = _isDrainPump(request);
        if (materialRequest) {
          if (!candidate.contains('펌프') ||
              entry.material <= 0 ||
              (entry.source != '2026 설계단가' &&
                  !(allowPrivateMaterial &&
                      entry.source == '사급자재 단가대비표'))) {
            continue;
          }
          // 수중펌프 자재 요청에 일반 배수펌프나 부속품이 선택되지 않도록
          // 실제 수중펌프 본체 품목만 후보로 사용한다. 기존에는 단위가 '대'인
          // 일반 배수펌프가 단위 점수 때문에 80D×5.5kW 수중펌프보다 앞섰다.
          if (drainPump) {
            // BUILD88: 배수펌프 자재는 직경+동력 정확 일치만 자동 적용한다.
            if (targetKw <= 0 || targetMm <= 0 || !candidate.contains('배수펌프')) {
              continue;
            }
            final candidateKw = _targetKilowatts(entry.spec);
            final candidateMm = _targetMillimeters(entry.spec);
            if ((candidateKw - targetKw).abs() >= 0.001 ||
                (candidateMm - targetMm).abs() >= 0.001) {
              continue;
            }
            score += 125;
          } else if (auxiliaryGeneralPump) {
            // BUILD88: 진공/봉수펌프 자재는 동력 정확 일치만 자동 적용한다.
            // 구경·유량만으로 가장 싼 펌프를 임의 선택하는 경로를 차단한다.
            if (targetKw <= 0) continue;
            final candidateKw = _targetKilowatts(entry.spec);
            if (candidateKw <= 0 || (candidateKw - targetKw).abs() >= 0.001) {
              continue;
            }
            if (request.contains('진공펌프') &&
                !candidate.contains('진공펌프')) {
              continue;
            }
            if (request.contains('봉수펌프') &&
                !candidate.contains('봉수펌프')) {
              continue;
            }
            score += 120;
          } else if (request.contains('수중펌프')) {
            final isSubmersiblePumpBody =
                candidate.contains('수중펌프') ||
                candidate.contains('수중모터펌프');
            final isSubmersibleAccessory =
                candidate.contains('자동탈착장치') ||
                candidate.contains('지지상판') ||
                candidate.contains('케이블') && !candidate.contains('포함');
            if (!isSubmersiblePumpBody || isSubmersibleAccessory) continue;

            // 수중펌프 자재단가는 임의 최근접/유사규격을 금지한다.
            // 직경과 동력이 모두 설계단가 품목과 정확히 일치할 때만 자동 적용한다.
            final candidateMm = _targetMillimeters(entry.spec);
            final candidateKw = _targetKilowatts(entry.spec);
            final exactDiameter = targetMm > 0 &&
                candidateMm > 0 &&
                (candidateMm - targetMm).abs() < 0.001;
            final exactPower = targetKw > 0 &&
                candidateKw > 0 &&
                (candidateKw - targetKw).abs() < 0.001;
            if (!exactDiameter || !exactPower) continue;
            score += 100;
          } else {
            // 입축펌프는 구경과 1상식/2상식이 모두 정확히 일치해야 한다.
            if (request.contains('입축')) {
              final candidateMm = _targetMillimeters(entry.spec);
              if (targetMm <= 0 ||
                  candidateMm <= 0 ||
                  (candidateMm - targetMm).abs() >= 0.001) {
                continue;
              }
            }
            if (request.contains('1상식') && !candidate.contains('1상식')) continue;
            if (request.contains('2상식') && !candidate.contains('2상식')) continue;
            score += 55;
            final candidateKw = _targetKilowatts(entry.spec);
            if (targetKw > 0 && candidateKw > 0) {
              score += 25 - _numberDistance(candidateKw, targetKw) * 3;
            }
            if (targetMm > 0) {
              score += 18 -
                  _numberDistance(_diameterMillimeters(entry.spec), targetMm) /
                      15;
            }
          }
        } else if (drainPump) {
          // BUILD88: 배수펌프는 유량과 관계없이 집수정 배수펌프 kW 품을 적용한다.
          if (targetKw <= 0 ||
              entry.source != '2026 양배수장 일위대가' ||
              !entry.name.replaceAll(' ', '').startsWith('집수정배수펌프(')) {
            continue;
          }
          final candidateKw = _targetKilowatts(entry.spec);
          if (candidateKw <= 0 || candidateKw + 0.0001 < targetKw) continue;
          score = 135 - (candidateKw - targetKw) * 8;
        } else if (auxiliaryGeneralPump) {
          // BUILD88: 진공펌프/봉수펌프는 유량 기준의 대형 주펌프 설치품을
          // 절대 적용하지 않는다. 2026 양배수장 일위대가의
          // '일반펌프(육상용 진공펌프, 입형 펌프 등 설치)' kW 구간만 사용한다.
          // 동력이 없으면 잘못된 자동단가를 만들지 않고 견적/수기 입력으로 남긴다.
          if (targetKw <= 0 ||
              entry.source != '2026 양배수장 일위대가' ||
              !entry.name.replaceAll(' ', '').startsWith('일반펌프(')) {
            continue;
          }
          final candidateKw = _targetKilowatts(entry.spec);
          if (candidateKw <= 0 || candidateKw + 0.0001 < targetKw) {
            continue;
          }
          // 'kW 이하' 표이므로 목표 동력을 포함하는 가장 작은 상위 구간을 선택한다.
          score = 130 - (candidateKw - targetKw) * 8;
        } else if (request.contains('수중펌프') &&
            targetKw >= 0.75 &&
            targetKw <= 7.5) {
          const powers = <String, double>{
            '기계-28': 0.75,
            '기계-29': 1.5,
            '기계-30': 2.2,
            '기계-31': 3.7,
            '기계-32': 5.5,
            '기계-33': 7.5,
          };
          final candidatePower = powers[entry.code];
          if (entry.source != '2026 기계설비 일위대가' ||
              candidatePower == null) {
            continue;
          }
          score = 125 - _numberDistance(candidatePower, targetKw) * 8;
        } else if (targetFlow > 0) {
          if (entry.source != '2026 양배수장 일위대가' ||
              entry.name != '펌프 설치 (1대당)') {
            continue;
          }
          score = 122 - _flowRangeDistance(entry.spec, targetFlow) / 5;
        } else {
          if (!candidate.contains('펌프') || !candidate.contains('설치')) {
            continue;
          }
          score += 35;
          if (targetMm > 0) {
            score += 15 -
                _numberDistance(
                      _diameterMillimeters(entry.spec),
                      targetMm,
                    ) /
                    20;
          }
          if (entry.source == '2026 양배수장 일위대가') score += 10;
        }
      } else if (_isGateFabrication(request)) {
        final miscellaneousSteel = request.contains('철구조물') ||
            request.contains('잡철물');
        if (miscellaneousSteel) {
          final requestedMode = request.contains('규격철물')
              ? '규격철물설치'
              : request.contains('제품설치')
                  ? '제품설치'
                  : '현장제작설치';
          if (!candidate.contains('잡철물제작') ||
              !candidate.contains(requestedMode) ||
              !entry.source.contains('일위대가') ||
              entry.details.isEmpty) {
            continue;
          }
          score = 120;
          if (candidate.contains('일반철재')) score += 5;
        } else {
          final gateLeaf = candidate.contains('gateleaf');
          final guideFrame = candidate.contains('guideframe');
          if (!gateLeaf &&
              !guideFrame &&
              !candidate.contains('잡철물제작')) {
            continue;
          }
          score += 45;
          if (category.contains('제작') && candidate.contains('제작가공비')) {
            score += 12;
          }
          if (category.contains('설치') && candidate.contains('설치비')) {
            score += 12;
          }
        }
      } else if (_isPainting(request)) {
        if (!candidate.contains('coating') && !candidate.contains('도장')) continue;
        score += 45;
      } else if (score < 42) {
        continue;
      }

      if (entry.unit == unit) score += 4;
      if (entry.source.contains('2026')) score += 2;
      scored.add(_ScoredPrice(entry, score));
    }

    if (scored.isEmpty) return null;
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byPrice = a.entry.total.compareTo(b.entry.total);
      if (byPrice != 0) return byPrice;
      return a.entry.id.compareTo(b.entry.id);
    });
    final unique = <PriceCatalogEntry>[];
    final seen = <String>{};
    for (final candidate in scored) {
      final key = '${candidate.entry.source}|${candidate.entry.code}|'
          '${candidate.entry.name}|${candidate.entry.spec}';
      if (seen.add(key)) unique.add(candidate.entry);
      if (unique.length == 4) break;
    }
    final selectedScore = scored.first.score.clamp(0, 100).toDouble();
    final reason = _matchReason(
      request: request,
      targetMm: targetMm,
      targetKg: targetKg,
      targetKm: targetKm,
      targetKw: targetKw,
      targetFlow: targetFlow,
      selected: scored.first.entry,
    );
    return AutoPriceMatchResult(
      selected: scored.first.entry,
      alternatives: unique.skip(1).take(3).toList(growable: false),
      score: selectedScore,
      reason: reason,
    );
  }

  static AutoPriceMatchResult? interpolateMaterial(
    List<PriceCatalogEntry> entries, {
    required String name,
    required String spec,
    required String unit,
  }) {
    final target = _targetMillimeters(spec) > 0
        ? _targetMillimeters(spec)
        : _firstNumber(spec);
    if (target <= 0) return null;
    final requestName = _materialFamily(name);
    if (requestName.isEmpty) return null;

    final groups = <String, List<PriceCatalogEntry>>{};
    for (final entry in entries) {
      if (entry.source != '2026 설계단가' || entry.material <= 0) continue;
      if (unit.trim().isNotEmpty &&
          entry.unit.trim().isNotEmpty &&
          entry.unit.trim() != unit.trim()) {
        continue;
      }
      final family = _materialFamily(entry.name);
      if (family.isEmpty || !_sameMaterialFamily(requestName, family)) continue;
      final value = _targetMillimeters(entry.spec) > 0
          ? _targetMillimeters(entry.spec)
          : _firstNumber(entry.spec);
      if (value <= 0) continue;
      groups.putIfAbsent('$family|${entry.unit}', () => <PriceCatalogEntry>[])
          .add(entry);
    }
    if (groups.isEmpty) return null;

    List<PriceCatalogEntry>? best;
    var bestScore = -1.0;
    for (final group in groups.values) {
      final family = _materialFamily(group.first.name);
      final score = _familySimilarity(requestName, family);
      if (group.length >= 2 && score > bestScore) {
        best = group;
        bestScore = score;
      }
    }
    if (best == null) return null;
    best.sort((a, b) => _materialSpecValue(a).compareTo(_materialSpecValue(b)));
    PriceCatalogEntry? lower;
    PriceCatalogEntry? upper;
    for (final entry in best) {
      final value = _materialSpecValue(entry);
      if (value <= target && (lower == null || value > _materialSpecValue(lower))) {
        lower = entry;
      }
      if (value >= target && (upper == null || value < _materialSpecValue(upper))) {
        upper = entry;
      }
    }
    if (lower == null || upper == null || identical(lower, upper)) return null;
    final lowValue = _materialSpecValue(lower);
    final highValue = _materialSpecValue(upper);
    if (highValue <= lowValue) return null;
    final ratio = (target - lowValue) / (highValue - lowValue);
    final price = lower.material + (upper.material - lower.material) * ratio;
    if (!price.isFinite || price <= 0) return null;
    final selected = PriceCatalogEntry(
      id: 'INTERPOLATED_${lower.id}_${upper.id}_${target.toStringAsFixed(3)}',
      source: '2026 설계단가',
      domain: lower.domain,
      kind: '직선보간',
      code: '직선보간',
      name: name.replaceAll(' 자재', '').trim(),
      spec: spec,
      unit: unit.isNotEmpty ? unit : lower.unit,
      material: price.roundToDouble(),
      labor: 0,
      expense: 0,
      total: price.roundToDouble(),
      date: lower.date,
      note: '직선보간: ${lower.name} ${lower.spec} ↔ ${upper.name} ${upper.spec} · 시중물가지와 비교할것',
    );
    return AutoPriceMatchResult(
      selected: selected,
      alternatives: <PriceCatalogEntry>[lower, upper],
      score: 95,
      reason: '설계단가 인접 규격 직선보간법 적용 · 시중물가지와 비교할것',
    );
  }

  static double _materialSpecValue(PriceCatalogEntry entry) {
    final diameter = _targetMillimeters(entry.spec);
    return diameter > 0 ? diameter : _firstNumber(entry.spec);
  }

  static String _materialFamily(String value) => _canonical(value)
      .replaceAll('자재', '')
      .replaceAll('교체', '')
      .replaceAll('설치', '')
      .replaceAll('제작', '')
      .replaceAll('일체식', '');

  static bool _sameMaterialFamily(String request, String candidate) {
    if (request == candidate || request.contains(candidate) || candidate.contains(request)) {
      return true;
    }
    final requestTokens = _materialTokens(request).toSet();
    final candidateTokens = _materialTokens(candidate).toSet();
    return requestTokens.intersection(candidateTokens).length >= 2;
  }

  static double _familySimilarity(String request, String candidate) {
    if (request == candidate) return 100;
    if (request.contains(candidate) || candidate.contains(request)) return 80;
    final requestTokens = _materialTokens(request).toSet();
    final candidateTokens = _materialTokens(candidate).toSet();
    return requestTokens.intersection(candidateTokens).length * 10.0;
  }

  static Iterable<String> _materialTokens(String value) sync* {
    const tokens = <String>[
      '강관', '스테인리스', '폴리에틸렌', '밸브', '제수밸브', '버터플라이밸브',
      '체크밸브', '펌프', '수중펌프', '베어링', '슬리브', '웨어링링', '임펠러',
      '케이블', '문비', '문틀', '권양기', '랙크바', '철판', '형강',
    ];
    for (final token in tokens) {
      if (value.contains(token)) yield token;
    }
  }

  static bool _isFreight(String value) =>
      value.contains('운반') || value.contains('운임');

  static bool _isIntegratedGate(String value) =>
      value.contains('일체식문비') ||
      value.contains('일체식분수문') ||
      (value.contains('문비') && value.contains('제작설치'));

  static bool _isHoist(String value) => value.contains('권양기');

  static String _hoistType(String value) => '랙크형';

  static bool _matchesHoistType(
    String type,
    String candidate,
    String rawName,
  ) =>
      type == '랙크형' &&
      (rawName == '권양기(신형)' || candidate.contains('랙크형'));

  static bool _isScreen(String value) => value.contains('스크린');

  static bool _isValve(String value) =>
      value.contains('밸브') ||
      value.contains('제수변') ||
      value.contains('급수개폐기') ||
      value.contains('접형') ||
      value.contains('신축관') ||
      value.contains('유동후렌지') ||
      value.contains('유동플랜지');

  static bool _isPump(String value) => value.contains('펌프');

  static bool _isAuxiliaryGeneralPump(String value) =>
      value.contains('진공펌프') || value.contains('봉수펌프');

  static bool _isDrainPump(String value) => value.contains('배수펌프');

  // 펌프 방진가대는 자동내역 산출 대상에서 제외한다.
  static bool _isVibrationBase(String value) => false;

  static bool _isGateFabrication(String value) =>
      value.contains('문비') ||
      value.contains('문틀') ||
      value.contains('수문') ||
      value.contains('철구조물') ||
      value.contains('잡철물');

  static bool _isPainting(String value) =>
      value.contains('도장') || value.contains('코팅');

  static double _baseScore(
    String request,
    String candidate,
    String rawName,
    String candidateName,
  ) {
    var score = 0.0;
    final normalizedName = _canonical(rawName);
    final normalizedCandidateName = _canonical(candidateName);
    if (normalizedName.isNotEmpty &&
        (normalizedCandidateName.contains(normalizedName) ||
            normalizedName.contains(normalizedCandidateName))) {
      score += 55;
    }
    for (final token in _keywordTokens(request)) {
      if (candidate.contains(token)) score += 9;
    }
    return score;
  }

  static Iterable<String> _keywordTokens(String value) sync* {
    const tokens = <String>[
      '설치',
      '제작',
      '수문',
      '문비',
      '문틀',
      '스크린',
      '펌프',
      '배관',
      '제수밸브',
      '버터플라이밸브',
      '권양기',
      '도장',
      '준설',
      '시험',
    ];
    for (final token in tokens) {
      if (value.contains(token)) yield token;
    }
  }

  static String _matchReason({
    required String request,
    required double targetMm,
    required double targetKg,
    required double targetKm,
    required double targetKw,
    required double targetFlow,
    required PriceCatalogEntry selected,
  }) {
    if (_isFreight(request)) {
      return '${targetKm.toStringAsFixed(0)}km 운임 규격 자동 일치';
    }
    if (_isHoist(request) && targetKg > 0) {
      return '${_hoistType(request)} · ${targetKg.toStringAsFixed(0)}kg 인양능력 최근접 자동 일치';
    }
    if (_isVibrationBase(request) && targetKw > 0) {
      return '${targetKw.toStringAsFixed(2)}kW 방진가대 일위 최근접 자동 일치';
    }
    if (_isPump(request) &&
        _isAuxiliaryGeneralPump(request) &&
        targetKw > 0 &&
        selected.source == '2026 양배수장 일위대가') {
      return '${targetKw.toStringAsFixed(2)}kW 보조펌프 일반펌프 설치 일위 자동 일치';
    }
    if (_isPump(request) && request.contains('수중펌프') && targetKw > 0) {
      if (targetKw <= 7.5 &&
          selected.source == '2026 기계설비 일위대가') {
        return '${targetKw.toStringAsFixed(2)}kW 소규모 수중펌프 기계설비 일위 자동 일치';
      }
      if (targetFlow > 0 &&
          selected.source == '2026 양배수장 일위대가') {
        return '${targetFlow.toStringAsFixed(0)}㎥/h 양배수장 펌프 일위 자동 일치';
      }
    }
    if (_isPump(request) &&
        targetFlow > 0 &&
        selected.source == '2026 양배수장 일위대가') {
      return '${targetFlow.toStringAsFixed(0)}㎥/h 양배수장 펌프 일위 자동 일치';
    }
    if ((_isValve(request) || _isIntegratedGate(request)) && targetMm > 0) {
      return '${targetMm.toStringAsFixed(0)}mm 규격 최근접 자동 일치';
    }
    return '품명·공종·규격 유사도 자동 선택 (${selected.source})';
  }

  static String _canonical(String value) => _normalize(value)
      .replaceAll('제수변', '제수밸브')
      .replaceAll('접형밸브', '버터플라이밸브')
      .replaceAll('렉크형', '랙크형')
      .replaceAll('락크형', '랙크형')
      .replaceAll('렉크바', '랙크바')
      .replaceAll('락크바', '랙크바')
      .replaceAll('철거후교체', '교체');

  static double _targetMillimeters(String value) {
    final diameter = _diameterMillimeters(value);
    if (diameter > 0) return diameter;
    final numbers = RegExp(r'\d+(?:\.\d+)?')
        .allMatches(value.replaceAll(',', ''))
        .map((match) => double.tryParse(match.group(0) ?? '') ?? 0)
        .where((number) => number > 0)
        .toList(growable: false);
    if (numbers.isEmpty) return 0;
    final first = numbers.first;
    return first <= 10 ? first * 1000 : first;
  }

  static double _diameterMillimeters(String value) {
    final cleaned = value.replaceAll(',', '');
    final match = RegExp(
      r'(?:d\s*=?\s*|ф\s*|ø\s*|φ\s*)(\d+(?:\.\d+)?)|'
      r'(\d+(?:\.\d+)?)\s*(?:ф|ø|φ|d\b)',
      caseSensitive: false,
    ).firstMatch(cleaned);
    return double.tryParse(match?.group(1) ?? match?.group(2) ?? '') ?? 0;
  }

  static double _targetCapacityKilograms(String name, String spec) {
    final combined = '$name $spec'.replaceAll(',', '');
    final ton = RegExp(
      r'(\d+(?:\.\d+)?)\s*(?:ton|톤)',
      caseSensitive: false,
    ).firstMatch(combined);
    if (ton != null) {
      return (double.tryParse(ton.group(1) ?? '') ?? 0) * 1000;
    }
    final kg = RegExp(r'(\d+(?:\.\d+)?)\s*(?:kg|㎏)', caseSensitive: false)
        .firstMatch(combined);
    return double.tryParse(kg?.group(1) ?? '') ?? 0;
  }

  static double _capacityKilograms(String value) =>
      _targetCapacityKilograms('', value);

  static double _targetKilometers(String value) {
    final match = RegExp(r'(\d+(?:\.\d+)?)\s*km', caseSensitive: false)
        .firstMatch(value);
    return double.tryParse(match?.group(1) ?? '') ?? 50;
  }

  static double _targetKilowatts(String value) {
    final match = RegExp(
      r'(\d+(?:\.\d+)?)\s*(?:kw|㎾)',
      caseSensitive: false,
    ).firstMatch(value.replaceAll(',', ''));
    return double.tryParse(match?.group(1) ?? '') ?? 0;
  }

  static double _targetFlowCubicMetersPerHour(String value) {
    final normalized = value.replaceAll(',', '');
    final labeled = RegExp(
      r'(?:q\s*=\s*)?(\d+(?:\.\d+)?)\s*(?:㎥|m3|m³)\s*/\s*h',
      caseSensitive: false,
    ).firstMatch(normalized);
    return double.tryParse(labeled?.group(1) ?? '') ?? 0;
  }

  static double _diameterRangeDistance(String specification, double target) {
    final numbers = RegExp(r'\d+(?:\.\d+)?')
        .allMatches(specification.replaceAll(',', ''))
        .map((match) => double.tryParse(match.group(0) ?? '') ?? 0)
        .where((value) => value > 0)
        .toList(growable: false);
    if (numbers.isEmpty || target <= 0) return 100000;
    final minimum = numbers.length > 1 ? numbers[0] : numbers[0];
    final maximum = numbers.length > 1 ? numbers[1] : numbers[0];
    if (target >= minimum && target <= maximum) return 0;
    return target < minimum ? minimum - target : target - maximum;
  }

  static double _flowRangeDistance(String specification, double target) {
    final numbers = RegExp(r'\d+(?:\.\d+)?')
        .allMatches(specification.replaceAll(',', ''))
        .map((match) => double.tryParse(match.group(0) ?? '') ?? 0)
        .where((value) => value > 0)
        .toList(growable: false);
    if (numbers.isEmpty || target <= 0) return 100000;
    final minimum = numbers.length > 1 ? numbers[0] : 0;
    final maximum = numbers.length > 1 ? numbers[1] : numbers[0];
    if (target >= minimum && target <= maximum) return 0;
    return target < minimum ? minimum - target : target - maximum;
  }

  static double _dimensionAreaSquareMeters(String value) {
    final numbers = RegExp(r'\d+(?:\.\d+)?')
        .allMatches(value.replaceAll(',', ''))
        .map((match) => double.tryParse(match.group(0) ?? '') ?? 0)
        .where((number) => number > 0)
        .take(2)
        .toList(growable: false);
    if (numbers.length < 2) return 1;
    final first = numbers[0] > 10 ? numbers[0] / 1000 : numbers[0];
    final second = numbers[1] > 10 ? numbers[1] / 1000 : numbers[1];
    return first * second;
  }

  static double _firstNumber(String value) {
    final match = RegExp(r'\d+(?:\.\d+)?').firstMatch(value.replaceAll(',', ''));
    return double.tryParse(match?.group(0) ?? '') ?? 0;
  }

  static double _numberDistance(double a, double b) {
    if (a <= 0 || b <= 0) return 1000;
    return (a - b).abs();
  }
}

String _normalize(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[\s·ㆍ,._()\[\]{}\-×x/]+'), '');

enum CatalogSearchMode { all, material, labor, expense }

class PriceCatalogRepository {
  PriceCatalogRepository._();

  static final PriceCatalogRepository instance = PriceCatalogRepository._();
  Future<List<PriceCatalogEntry>>? _loading;

  Future<List<PriceCatalogEntry>> load() => _loading ??= _load();

  Future<List<PriceCatalogEntry>> _load() async {
    final raw = await rootBundle.loadString(
      'assets/data/price_catalog_2026.json',
    );
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return (decoded['entries'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map(
          (entry) => PriceCatalogEntry.fromJson(
            Map<String, dynamic>.from(entry),
          ),
        )
        .toList(growable: false);
  }

  static bool isHeavyEquipment(PriceCatalogEntry entry) {
    final hay = '${entry.name} ${entry.spec} ${entry.source} ${entry.note}';
    return hay.contains('크레인') ||
        hay.contains('굴삭기') ||
        hay.contains('백호') ||
        hay.contains('카고') ||
        hay.contains('덤프') ||
        hay.contains('지게차') ||
        hay.contains('트럭') ||
        hay.contains('양중') ||
        hay.contains('운반') ||
        hay.contains('중장비') ||
        hay.contains('고소작업') ||
        hay.contains('펌프카') ||
        hay.contains('운임') ||
        hay.contains('임대') ||
        entry.kind == '운임';
  }

  static bool matchesMode(PriceCatalogEntry entry, CatalogSearchMode mode) {
    switch (mode) {
      case CatalogSearchMode.all:
        return true;
      case CatalogSearchMode.material:
        return entry.material > 0 || entry.kind == '자재';
      case CatalogSearchMode.labor:
        return entry.labor > 0 ||
            entry.kind == '노임' ||
            entry.kind == '전문일위' ||
            entry.kind == '표준단가' ||
            entry.kind == '시장단가';
      case CatalogSearchMode.expense:
        return entry.expense > 0 ||
            entry.kind == '경비' ||
            isHeavyEquipment(entry);
    }
  }

  List<PriceCatalogEntry> search(
    List<PriceCatalogEntry> entries, {
    required String query,
    String source = '전체',
    String domain = '전체',
    CatalogSearchMode mode = CatalogSearchMode.all,
    int limit = 250,
  }) {
    final terms = query
        .split(RegExp(r'\s+'))
        .map(_normalize)
        .where((term) => term.isNotEmpty)
        .toList(growable: false);
    final results = <PriceCatalogEntry>[];
    for (final entry in entries) {
      if (!matchesMode(entry, mode)) continue;
      if (source != '전체' && entry.source != source) continue;
      if (domain != '전체' && entry.domain != domain) continue;
      if (terms.isNotEmpty &&
          !terms.every((term) => entry.searchText.contains(term))) {
        continue;
      }
      results.add(entry);
      if (mode != CatalogSearchMode.expense && results.length >= limit) break;
    }
    if (mode == CatalogSearchMode.expense) {
      results.sort((a, b) {
        final aHeavy = isHeavyEquipment(a) ? 0 : 1;
        final bHeavy = isHeavyEquipment(b) ? 0 : 1;
        if (aHeavy != bHeavy) return aHeavy.compareTo(bHeavy);
        final aExp = a.expense > 0 ? 0 : 1;
        final bExp = b.expense > 0 ? 0 : 1;
        return aExp.compareTo(bExp);
      });
      if (results.length > limit) {
        return results.sublist(0, limit);
      }
    }
    return results;
  }
}
