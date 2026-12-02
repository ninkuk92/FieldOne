class PumpRepairProcessBasis {
  const PumpRepairProcessBasis({
    required this.pumpType,
    required this.capacityLabel,
    required this.process,
    required this.laborQuantities,
    this.craneHours = 0,
    this.craneTon = 0,
  });

  final String pumpType;
  final String capacityLabel;
  final String process;
  final Map<String, double> laborQuantities;
  final double craneHours;
  final double craneTon;

  bool get usesMobileCrane => craneHours > 0 && craneTon > 0;
}

class PumpRepairCatalog {
  const PumpRepairCatalog._();

  static const String reference =
      '한국농어촌공사 양·배수장 펌프 및 전동기 보수 적산기준(2020.11)';

  static const List<double> _smallLimits = <double>[200, 400, 600, 800, 1000];
  static const List<String> _smallLabels = <String>[
    '200CMH(㎥/h) 이하',
    '201~400CMH(㎥/h)',
    '401~600CMH(㎥/h)',
    '601~800CMH(㎥/h)',
    '801~1,000CMH(㎥/h)',
  ];
  static const List<double> _largeLimits = <double>[
    3000,
    5000,
    7000,
    9000,
    12000,
    16000,
    20000,
  ];
  static const List<String> _largeLabels = <String>[
    '1,001~3,000CMH(㎥/h)',
    '3,001~5,000CMH(㎥/h)',
    '5,001~7,000CMH(㎥/h)',
    '7,001~9,000CMH(㎥/h)',
    '9,001~12,000CMH(㎥/h)',
    '12,001~16,000CMH(㎥/h)',
    '16,001~20,000CMH(㎥/h)',
  ];

  static const Map<String, Map<String, List<double>>> _horizontalSmall = {
    '작업준비 및 정리': {
      '플랜트기계설치공': [0.01, 0.03, 0.05, 0.07, 0.16],
      '특별인부': [0.07, 0.11, 0.17, 0.25, 0.33],
    },
    'Coupling 분해조립': {
      '플랜트기계설치공': [0.03, 0.06, 0.10, 0.13, 0.32],
      '특별인부': [0.18, 0.23, 0.36, 0.50, 0.63],
    },
    'Casing 분해조립': {
      '플랜트기계설치공': [0.03, 0.07, 0.10, 0.13, 0.23],
      '특별인부': [0.18, 0.23, 0.36, 0.50, 0.61],
    },
    'Bearing 교체': {
      '플랜트기계설치공': [0.06, 0.10, 0.16, 0.22, 0.26],
      '특별인부': [0.19, 0.38, 0.61, 0.74, 0.90],
    },
    '슬리브 및 웨어링링 교체': {
      '플랜트기계설치공': [0.06, 0.10, 0.16, 0.23, 0.28],
      '특별인부': [0.18, 0.38, 0.54, 0.65, 0.90],
    },
    'Impeller 교체': {
      '플랜트기계설치공': [0.13, 0.34, 0.61, 0.74, 0.95],
      '특별인부': [0.67, 1.47, 2.27, 3.04, 3.41],
    },
    'Centering 작업': {
      '플랜트기계설치공': [0.06, 0.17, 0.33, 0.49, 0.64],
      '특별인부': [0.38, 0.77, 1.23, 1.43, 1.59],
    },
  };

  static const Map<String, Map<String, List<double>>> _horizontalLarge = {
    '작업준비 및 정리': {
      '플랜트기계설치공': [0.24, 0.31, 0.33, 0.36, 0.39, 0.41, 0.44],
      '특별인부': [0.41, 0.51, 0.56, 0.58, 0.61, 0.64, 0.67],
      '기계설치공': [0.08, 0.10, 0.11, 0.12, 0.13, 0.14, 0.16],
    },
    'Coupling 분해조립': {
      '플랜트기계설치공': [0.47, 0.59, 0.62, 0.65, 0.69, 0.76, 0.80],
      '특별인부': [0.82, 0.97, 1.07, 1.14, 1.19, 1.27, 1.31],
      '기계설치공': [0.16, 0.20, 0.22, 0.24, 0.26, 0.29, 0.32],
    },
    'Casing 분해조립': {
      '플랜트기계설치공': [0.48, 0.60, 0.63, 0.66, 0.70, 0.76, 0.79],
      '특별인부': [0.83, 0.98, 1.06, 1.11, 1.15, 1.25, 1.30],
      '기계설치공': [0.16, 0.20, 0.22, 0.24, 0.26, 0.29, 0.32],
    },
    'Bearing 교체': {
      '플랜트기계설치공': [0.32, 0.38, 0.42, 0.46, 0.52, 0.58, 0.65],
      '특별인부': [1.04, 1.20, 1.31, 1.38, 1.46, 1.59, 1.76],
      '기계설치공': [0.50, 0.67, 0.76, 0.85, 0.95, 1.07, 1.20],
    },
    '슬리브 및 웨어링링 교체': {
      '플랜트기계설치공': [0.33, 0.39, 0.44, 0.48, 0.53, 0.60, 0.66],
      '특별인부': [1.07, 1.23, 1.33, 1.44, 1.53, 1.63, 1.76],
      '기계설치공': [0.50, 0.65, 0.76, 0.85, 0.95, 1.07, 1.20],
    },
    'Impeller 교체': {
      '플랜트기계설치공': [2.38, 3.14, 3.27, 3.35, 3.45, 3.52, 3.71],
      '특별인부': [4.05, 4.80, 5.29, 5.48, 5.53, 5.69, 5.80],
      '기계설치공': [0.79, 0.98, 1.09, 1.19, 1.30, 1.44, 1.58],
    },
    'Centering 작업': {
      '플랜트기계설치공': [1.21, 1.50, 1.61, 1.66, 1.70, 1.74, 1.76],
      '특별인부': [2.00, 2.40, 2.47, 2.55, 2.59, 2.71, 2.76],
      '기계설치공': [0.40, 0.49, 0.55, 0.59, 0.65, 0.72, 0.79],
    },
  };

  static const Map<String, Map<String, List<double>>> _verticalSmall = {
    '작업준비 및 정리': {
      '플랜트기계설치공': [0.03, 0.10, 0.16, 0.19, 0.33],
      '특별인부': [0.23, 0.36, 0.57, 0.71, 0.76],
    },
    'Coupling 분해조립': {
      '플랜트기계설치공': [0.06, 0.13, 0.19, 0.23, 0.58],
      '특별인부': [0.37, 0.40, 0.65, 0.84, 1.10],
    },
    '베이스 및 곡관 철거설치': {
      '플랜트기계설치공': [0.08, 0.25, 0.45, 0.59, 1.54],
      '특별인부': [0.51, 1.13, 1.73, 2.12, 2.21],
    },
    'Casing 분해조립': {
      '플랜트기계설치공': [0.08, 0.19, 0.32, 0.40, 0.65],
      '특별인부': [0.45, 0.73, 1.14, 1.43, 1.52],
    },
    'Shaft 분해조립': {
      '플랜트기계설치공': [0.25, 0.47, 0.84, 1.03, 1.72],
      '특별인부': [1.15, 1.83, 2.97, 3.74, 3.99],
      '배관공': [0.49, 0.87, 1.33, 1.66, 1.73],
    },
    'Bearing 교체': {
      '플랜트기계설치공': [0.08, 0.16, 0.27, 0.36, 0.43],
      '특별인부': [0.32, 0.65, 1.03, 1.24, 1.50],
    },
    '슬리브 교체': {
      '플랜트기계설치공': [0.10, 0.16, 0.27, 0.34, 0.45],
      '특별인부': [0.31, 0.66, 1.05, 1.26, 1.47],
    },
    'Impeller 교체': {
      '플랜트기계설치공': [0.37, 1.05, 1.78, 2.25, 3.73],
      '특별인부': [2.27, 4.16, 6.56, 8.19, 8.67],
    },
    'Centering 작업': {
      '플랜트기계설치공': [0.18, 0.47, 0.75, 0.94, 1.56],
      '특별인부': [1.05, 1.85, 2.68, 3.41, 3.51],
    },
  };

  static const Map<String, Map<String, List<double>>> _verticalLarge = {
    '작업준비 및 정리': {
      '플랜트기계설치공': [0.56, 0.68, 0.78, 0.84, 0.92, 1.03, 1.14],
      '특별인부': [0.93, 1.10, 1.24, 1.34, 1.45, 1.65, 1.78],
      '기계설치공': [0.18, 0.23, 0.25, 0.27, 0.30, 0.33, 0.36],
    },
    'Coupling 분해조립': {
      '플랜트기계설치공': [0.83, 1.01, 1.06, 1.13, 1.18, 1.28, 1.35],
      '특별인부': [1.31, 1.65, 1.78, 1.85, 1.95, 2.10, 2.19],
      '기계설치공': [0.28, 0.35, 0.38, 0.42, 0.45, 0.50, 0.55],
    },
    '베이스 및 곡관 철거설치': {
      '플랜트기계설치공': [1.89, 2.33, 2.58, 2.79, 3.07, 3.30, 3.79],
      '특별인부': [2.66, 3.23, 3.57, 3.87, 4.18, 4.70, 5.13],
      '기계설치공': [0.55, 0.66, 0.74, 0.79, 0.87, 0.95, 1.06],
    },
    'Casing 분해조립': {
      '플랜트기계설치공': [1.09, 1.37, 1.52, 1.63, 1.78, 1.97, 2.19],
      '특별인부': [1.82, 2.17, 2.45, 2.63, 2.85, 3.19, 3.49],
      '기계설치공': [0.36, 0.44, 0.49, 0.53, 0.57, 0.64, 0.72],
    },
    'Shaft 분해조립': {
      '플랜트기계설치공': [3.74, 4.61, 4.95, 5.56, 6.09, 6.74, 7.43],
      '특별인부': [6.06, 7.44, 8.05, 9.08, 9.84, 10.98, 12.03],
      '기계설치공': [1.23, 1.54, 1.64, 1.82, 2.20, 2.38, 2.54],
      '배관공': [4.29, 5.16, 5.48, 6.29, 6.84, 7.63, 8.37],
    },
    'Bearing 교체': {
      '플랜트기계설치공': [0.52, 0.62, 0.68, 0.80, 0.85, 1.01, 1.13],
      '특별인부': [1.76, 2.02, 2.15, 2.33, 2.48, 2.68, 2.98],
      '기계설치공': [0.86, 1.14, 1.25, 1.46, 1.64, 1.84, 2.05],
    },
    '슬리브 교체': {
      '플랜트기계설치공': [0.52, 0.63, 0.67, 0.81, 0.86, 1.02, 1.13],
      '특별인부': [1.73, 2.01, 2.16, 2.34, 2.48, 2.70, 2.93],
      '기계설치공': [0.86, 1.13, 1.24, 1.46, 1.64, 1.83, 2.05],
    },
    'Impeller 교체': {
      '플랜트기계설치공': [6.08, 7.57, 8.08, 9.07, 9.96, 11.03, 12.26],
      '특별인부': [10.11, 12.17, 13.17, 14.85, 16.13, 17.99, 19.72],
      '기계설치공': [2.02, 2.51, 2.69, 3.07, 3.29, 3.65, 4.02],
    },
    'Centering 작업': {
      '플랜트기계설치공': [2.67, 3.31, 3.55, 4.00, 4.36, 4.82, 5.32],
      '특별인부': [4.42, 5.37, 5.86, 6.49, 7.05, 7.90, 8.66],
      '기계설치공': [0.88, 1.09, 1.18, 1.32, 1.45, 1.59, 1.76],
    },
  };

  static const Map<String, Map<String, List<double>>> _submersibleSmall = {
    '작업준비 및 정리': {
      '플랜트기계설치공': [0.01, 0.03, 0.09, 0.18, 0.31],
      '특별인부': [0.27, 0.35, 0.56, 0.70, 0.74],
    },
    '칼럼관 분해조립': {
      '플랜트기계설치공': [0.04, 0.14, 0.25, 0.32, 0.87],
      '특별인부': [0.25, 0.61, 1.01, 1.28, 1.40],
    },
    'Casing 분해조립': {
      '플랜트기계설치공': [0.07, 0.18, 0.31, 0.39, 0.64],
      '특별인부': [0.47, 0.73, 1.13, 1.42, 1.51],
    },
    'Shaft 분해조립': {
      '플랜트기계설치공': [0.15, 0.46, 0.84, 1.03, 1.72],
      '특별인부': [0.73, 1.83, 2.97, 3.72, 4.01],
    },
    'Bearing 교체': {
      '플랜트기계설치공': [0.07, 0.16, 0.26, 0.35, 0.42],
      '특별인부': [0.32, 0.64, 1.02, 1.23, 1.50],
    },
    'Impeller 교체': {
      '플랜트기계설치공': [0.36, 1.04, 1.78, 2.24, 3.72],
      '특별인부': [2.26, 4.17, 6.58, 8.19, 8.68],
    },
    '전원케이블 교체': {
      '플랜트기계설치공': [0.09, 0.24, 0.38, 0.49, 0.84],
      '특별인부': [0.54, 0.97, 1.45, 1.82, 2.00],
    },
  };

  static const Map<String, Map<String, List<double>>> _submersibleLarge = {
    '작업준비 및 정리': {
      '플랜트기계설치공': [0.54, 0.68, 0.76, 0.82, 0.92, 1.03, 1.13],
      '특별인부': [0.97, 1.09, 1.22, 1.33, 1.46, 1.67, 1.76],
    },
    '칼럼관 분해조립': {
      '플랜트기계설치공': [1.16, 1.44, 1.58, 1.70, 1.86, 2.05, 2.25],
      '특별인부': [1.70, 2.12, 2.29, 2.42, 2.65, 2.94, 3.18],
      '기계설치공': [0.53, 0.65, 0.72, 0.78, 0.86, 0.95, 1.05],
    },
    'Casing 분해조립': {
      '플랜트기계설치공': [1.08, 1.37, 1.53, 1.62, 1.78, 1.96, 2.18],
      '특별인부': [1.83, 2.17, 2.45, 2.63, 2.85, 3.18, 3.48],
      '기계설치공': [0.35, 0.43, 0.48, 0.52, 0.57, 0.63, 0.70],
    },
    'Shaft 분해조립': {
      '플랜트기계설치공': [3.74, 4.61, 4.85, 5.57, 6.08, 6.74, 7.42],
      '특별인부': [6.01, 7.44, 7.88, 9.08, 9.84, 10.98, 12.02],
      '기계설치공': [1.22, 1.51, 1.51, 1.82, 2.00, 2.22, 2.45],
    },
    'Bearing 교체': {
      '플랜트기계설치공': [0.52, 0.61, 0.66, 0.80, 0.85, 1.02, 1.12],
      '특별인부': [1.76, 2.01, 2.11, 2.32, 2.48, 2.68, 3.00],
      '기계설치공': [0.85, 1.14, 1.14, 1.45, 1.62, 1.82, 2.04],
    },
    'Impeller 교체': {
      '플랜트기계설치공': [6.08, 7.59, 7.93, 9.06, 9.98, 11.04, 12.31],
      '특별인부': [10.11, 12.17, 12.91, 14.84, 16.13, 17.99, 19.72],
      '기계설치공': [2.01, 2.48, 2.48, 3.00, 3.28, 3.63, 4.01],
    },
    '전원케이블 교체': {
      '플랜트기계설치공': [1.47, 1.84, 1.87, 2.24, 2.47, 2.72, 3.00],
      '특별인부': [2.51, 3.00, 3.08, 3.67, 4.01, 4.45, 4.85],
      '기계설치공': [0.87, 1.08, 1.08, 1.30, 1.43, 1.58, 1.75],
    },
  };

  static const List<double> _submersibleSmallCraneTons = <double>[2, 2, 3, 5, 10];
  static const List<double> _submersibleLargeCraneTons = <double>[15, 18, 25, 35, 45, 60, 80];

  static String pumpTypeFor(String equipmentName) {
    final value = equipmentName.replaceAll(' ', '');
    if (value.contains('수중')) return '수중펌프';
    if (value.contains('입축')) return '입축펌프';
    return '횡축원심펌프';
  }

  static List<String> processNamesFor(String equipmentName) {
    final type = pumpTypeFor(equipmentName);
    if (type == '수중펌프') {
      return const <String>[
        '작업준비 및 정리',
        '분해 및 설치',
        '칼럼관 분해조립',
        'Casing 분해조립',
        'Shaft 분해조립',
        'Bearing 교체',
        'Impeller 교체',
        '전원케이블 교체',
      ];
    }
    if (type == '입축펌프') {
      return const <String>[
        '작업준비 및 정리',
        'Coupling 분해조립',
        '베이스 및 곡관 철거설치',
        'Casing 분해조립',
        'Shaft 분해조립',
        'Bearing 교체',
        '슬리브 교체',
        'Impeller 교체',
        'Centering 작업',
      ];
    }
    return const <String>[
      '작업준비 및 정리',
      'Coupling 분해조립',
      'Casing 분해조립',
      'Bearing 교체',
      '슬리브 및 웨어링링 교체',
      'Impeller 교체',
      'Centering 작업',
    ];
  }

  static List<String> defaultProcessesFor(String equipmentName) {
    if (pumpTypeFor(equipmentName) == '수중펌프') {
      return const <String>['작업준비 및 정리', '분해 및 설치'];
    }
    return const <String>['작업준비 및 정리'];
  }

  static String? materialNameForProcess(String process) {
    if (process.contains('Bearing')) return '베어링 자재';
    if (process.contains('슬리브') || process.contains('웨어링링')) {
      return '슬리브 및 웨어링링 자재';
    }
    if (process.contains('Impeller')) return '임펠러 자재';
    if (process.contains('전원케이블')) return '전원케이블 자재';
    return null;
  }

  static PumpRepairProcessBasis? basisFor({
    required String equipmentName,
    required double flowM3h,
    required String process,
  }) {
    final type = pumpTypeFor(equipmentName);
    final large = flowM3h > 1000;
    final index = _capacityIndex(flowM3h, large ? _largeLimits : _smallLimits);
    final labels = large ? _largeLabels : _smallLabels;

    if (type == '수중펌프' && process == '분해 및 설치') {
      final craneTons = large
          ? _submersibleLargeCraneTons
          : _submersibleSmallCraneTons;
      return PumpRepairProcessBasis(
        pumpType: type,
        capacityLabel: labels[index],
        process: process,
        laborQuantities: const <String, double>{},
        craneHours: 8,
        craneTon: craneTons[index],
      );
    }

    final table = switch ((type, large)) {
      ('수중펌프', false) => _submersibleSmall,
      ('수중펌프', true) => _submersibleLarge,
      ('입축펌프', false) => _verticalSmall,
      ('입축펌프', true) => _verticalLarge,
      ('횡축원심펌프', false) => _horizontalSmall,
      _ => _horizontalLarge,
    };
    final processRows = table[process];
    if (processRows == null) return null;
    return PumpRepairProcessBasis(
      pumpType: type,
      capacityLabel: labels[index],
      process: process,
      laborQuantities: <String, double>{
        for (final entry in processRows.entries) entry.key: entry.value[index],
      },
    );
  }

  static int _capacityIndex(double flowM3h, List<double> limits) {
    final value = flowM3h > 0 ? flowM3h : limits.first;
    for (var index = 0; index < limits.length; index++) {
      if (value <= limits[index]) return index;
    }
    return limits.length - 1;
  }
}
