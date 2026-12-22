enum CalcKind { gem, xinghui, wuse }

extension CalcKindSpec on CalcKind {
  String get itemName => switch (this) {
    CalcKind.gem => '宝石',
    CalcKind.xinghui => '星辉石',
    CalcKind.wuse => '五色灵尘',
  };

  String get title => '$itemName成本计算器';

  int get defaultUnitPrice => switch (this) {
    CalcKind.gem => 100000,
    CalcKind.xinghui => 150000,
    CalcKind.wuse => 400000,
  };

  int get maxLevel => switch (this) {
    CalcKind.gem => 20,
    CalcKind.xinghui => 11,
    CalcKind.wuse => 15,
  };

  String get note => switch (this) {
    CalcKind.gem => '宝石合成必定成功，但12至20级需额外提交材料',
    CalcKind.xinghui => '星辉石合成必定成功，但9至11级需额外提交材料',
    CalcKind.wuse => '五色灵尘合成必定成功',
  };
}

class _Extra {
  final int level;
  final int count;
  const _Extra(this.level, this.count);
}

const Map<int, List<_Extra>> _gemExtras = {
  12: [_Extra(3, 1), _Extra(5, 1), _Extra(6, 1)],
  13: [_Extra(9, 1)],
  14: [_Extra(9, 1), _Extra(10, 1)],
  15: [_Extra(9, 1), _Extra(12, 1)],
  16: [_Extra(11, 1), _Extra(12, 1), _Extra(13, 1)],
  17: [_Extra(15, 1)],
  18: [_Extra(13, 1), _Extra(14, 1), _Extra(16, 1)],
  19: [_Extra(15, 1), _Extra(16, 1), _Extra(17, 1)],
  20: [_Extra(17, 1), _Extra(18, 2)],
};

const Map<int, List<_Extra>> _xinghuiExtras = {
  9: [_Extra(5, 1)],
  10: [_Extra(6, 1), _Extra(7, 1)],
  11: [_Extra(9, 1)],
};

final Map<int, int> _gemCountMemo = {};
final Map<int, int> _gemStaminaMemo = {};
final Map<int, int> _xinghuiCountMemo = {};
final Map<int, int> _xinghuiStaminaMemo = {};
final Map<int, int> _wuseCountMemo = {};
final Map<int, int> _wuseStaminaMemo = {};

int gemCount(int level) {
  if (level <= 1) return 1;
  return _gemCountMemo.putIfAbsent(level, () {
    var total = 2 * gemCount(level - 1);
    for (final extra in _gemExtras[level] ?? const <_Extra>[]) {
      total += extra.count * gemCount(extra.level);
    }
    return total;
  });
}

int gemStamina(int level) {
  if (level <= 1) return 0;
  return _gemStaminaMemo.putIfAbsent(level, () {
    var total = 2 * gemStamina(level - 1);
    for (final extra in _gemExtras[level] ?? const <_Extra>[]) {
      total += extra.count * gemStamina(extra.level);
    }
    total += 10 * (level - 1);
    return total;
  });
}

int xinghuiCount(int level) {
  if (level <= 1) return 1;
  return _xinghuiCountMemo.putIfAbsent(level, () {
    var total = 3 * xinghuiCount(level - 1);
    for (final extra in _xinghuiExtras[level] ?? const <_Extra>[]) {
      total += extra.count * xinghuiCount(extra.level);
    }
    return total;
  });
}

int xinghuiStamina(int level) {
  if (level <= 1) return 0;
  return _xinghuiStaminaMemo.putIfAbsent(level, () {
    var total = 3 * xinghuiStamina(level - 1);
    for (final extra in _xinghuiExtras[level] ?? const <_Extra>[]) {
      total += extra.count * xinghuiStamina(extra.level);
    }
    total += 30 * level;
    return total;
  });
}

int wuseCount(int level) {
  if (level <= 1) return 1;
  if (level == 2) return 2;
  return _wuseCountMemo.putIfAbsent(level, () => 2 * wuseCount(level - 1) + wuseCount(level - 2));
}

int wuseStamina(int level) {
  if (level <= 1) return 0;
  if (level == 2) return 60;
  return _wuseStaminaMemo.putIfAbsent(
    level,
    () => 2 * wuseStamina(level - 1) + wuseStamina(level - 2) + 30 * level,
  );
}

int materialCount(CalcKind kind, int level) => switch (kind) {
  CalcKind.gem => gemCount(level),
  CalcKind.xinghui => xinghuiCount(level),
  CalcKind.wuse => wuseCount(level),
};

int materialStamina(CalcKind kind, int level) => switch (kind) {
  CalcKind.gem => gemStamina(level),
  CalcKind.xinghui => xinghuiStamina(level),
  CalcKind.wuse => wuseStamina(level),
};

List<String> materialLines(CalcKind kind, int level) {
  switch (kind) {
    case CalcKind.gem:
      return [
        '2 个 ${level - 1} 级宝石',
        for (final extra in _gemExtras[level] ?? const <_Extra>[])
          '${extra.count} 个 ${extra.level} 级宝石',
      ];
    case CalcKind.xinghui:
      return [
        '3 个 ${level - 1} 级星辉石',
        for (final extra in _xinghuiExtras[level] ?? const <_Extra>[])
          '${extra.count} 个 ${extra.level} 级星辉石',
      ];
    case CalcKind.wuse:
      if (level == 2) return const ['2 个 1 级五色灵尘'];
      return ['2 个 ${level - 1} 级五色灵尘', '1 个 ${level - 2} 级五色灵尘'];
  }
}

class CalcRow {
  final int level;
  final List<String> materials;
  final int count;
  final int stamina;
  final double cost;
  final double cny;

  const CalcRow({
    required this.level,
    required this.materials,
    required this.count,
    required this.stamina,
    required this.cost,
    required this.cny,
  });

  String get costLabel => formatLiang(cost);
  String get cnyLabel => formatCny(cny);
}

List<CalcRow> computeCalcRows(
  CalcKind kind, {
  required int unitPrice,
  required int cbgRatio,
  required bool includeStamina,
  required int staminaPrice,
}) {
  final rows = <CalcRow>[];
  for (var level = 2; level <= kind.maxLevel; level++) {
    final count = materialCount(kind, level);
    final stamina = materialStamina(kind, level);
    final staminaCost = includeStamina ? (stamina / 10) * staminaPrice : 0.0;
    final cost = count * unitPrice.toDouble() + staminaCost;
    final cny = cost / 3e7 * cbgRatio;
    rows.add(
      CalcRow(
        level: level,
        materials: materialLines(kind, level),
        count: count,
        stamina: stamina,
        cost: cost,
        cny: cny,
      ),
    );
  }
  return rows;
}

String _trimZeros(String fixed) {
  if (!fixed.contains('.')) return fixed;
  var value = fixed.replaceFirst(RegExp(r'0+$'), '');
  if (value.endsWith('.')) value = value.substring(0, value.length - 1);
  return value;
}

String formatLiang(double value) {
  if (value.isNaN) return '0万';
  if (value >= 1e8) return '${_trimZeros((value / 1e8).toStringAsFixed(2))}亿';
  return '${_trimZeros((value / 1e4).toStringAsFixed(2))}万';
}

String formatCny(double value) {
  if (value.isNaN) return '0';
  if (value >= 1e4) return '${_trimZeros((value / 1e4).toStringAsFixed(2))}万';
  return _trimZeros(value.toStringAsFixed(2));
}
