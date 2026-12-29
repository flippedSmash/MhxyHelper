import 'dart:convert';

import 'storage.dart';
import 'utils.dart';

const int yechaAccountCount = 5;

enum YechaCategory {
  wannian(code: 'WANNIAN', label: '万年变异'),
  longgui(code: 'LONGGUI', label: '携宝龙龟');

  const YechaCategory({required this.code, required this.label});

  final String code;
  final String label;

  static YechaCategory? tryParse(Object? value) {
    if (value is! String) return null;
    final upper = value.trim().toUpperCase();
    for (final category in values) {
      if (category.code == upper || category.name.toUpperCase() == upper) {
        return category;
      }
    }
    return null;
  }
}

class YechaPriceDef {
  final String key;
  final String label;
  final double defaultValue;

  const YechaPriceDef(this.key, this.label, this.defaultValue);
}

const List<YechaPriceDef> yechaPriceDefs = [
  YechaPriceDef('shoujue', '魔兽要诀', 45),
  YechaPriceDef('wubao', '五宝', 90),
  YechaPriceDef('gaojibianka', '高级变身卡', 35),
  YechaPriceDef('gem4', '4级宝石', 55),
  YechaPriceDef('gem1', '1级宝石', 5),
  YechaPriceDef('bianka35', '3-5级变身卡', 15),
  YechaPriceDef('huan6080', '60-80级环装', 18),
  YechaPriceDef('huan6070', '60-70级环装', 15),
  YechaPriceDef('huan80', '80级环装', 22),
  YechaPriceDef('neidan', '低级内丹', 12),
  YechaPriceDef('c66', 'C66', 8),
  YechaPriceDef('shumiao', '摇钱树苗', 8),
  YechaPriceDef('jinliulu', '金柳露', 2),
  YechaPriceDef('huahun', '画魂现金', 0.5),
];

const Map<String, double> yechaDefaultPrices = {
  'shoujue': 45,
  'wubao': 90,
  'gaojibianka': 35,
  'gem4': 55,
  'gem1': 5,
  'bianka35': 15,
  'huan6080': 18,
  'huan6070': 15,
  'huan80': 22,
  'neidan': 12,
  'c66': 8,
  'shumiao': 8,
  'jinliulu': 2,
  'huahun': 0.5,
};

double roundYechaMoney(num value) => (value * 100).round() / 100;

String formatYechaAmount(double value) {
  final rounded = roundYechaMoney(value);
  if (rounded == 0) return '0';
  if (rounded == rounded.truncateToDouble()) {
    return rounded.truncate().toString();
  }
  return rounded
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String yechaPriceLabel(String key) {
  for (final def in yechaPriceDefs) {
    if (def.key == key) return def.label;
  }
  return key;
}

double _parseYechaNumber(Object? raw, {double fallback = 0}) {
  final value = raw is num ? raw.toDouble() : double.tryParse('${raw ?? ''}');
  if (value == null || !value.isFinite || value < 0) return fallback;
  return roundYechaMoney(value.clamp(0, 999999).toDouble());
}

String yechaDateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${pad2(date.month)}-${pad2(date.day)}';

DateTime? yechaParseDateKey(String key) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key.trim());
  if (match == null) return null;
  final year = int.tryParse(match.group(1)!);
  final month = int.tryParse(match.group(2)!);
  final day = int.tryParse(match.group(3)!);
  if (year == null || month == null || day == null) return null;
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

String yechaTodayKey([DateTime? now]) => yechaDateKey(now ?? DateTime.now());

String yechaPreviousDateKey(String dateKey) {
  final date = yechaParseDateKey(dateKey);
  if (date == null) return dateKey;
  return yechaDateKey(DateTime(date.year, date.month, date.day - 1));
}

String yechaShortDate(String dateKey) {
  final date = yechaParseDateKey(dateKey);
  if (date == null) return dateKey;
  return '${pad2(date.month)}-${pad2(date.day)}';
}

DateTime yechaMonthBefore(DateTime date) {
  final year = date.month == 1 ? date.year - 1 : date.year;
  final month = date.month == 1 ? 12 : date.month - 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, date.day > lastDay ? lastDay : date.day);
}

String yechaSelectableStartKey([DateTime? now]) {
  return yechaDateKey(yechaMonthBefore(now ?? DateTime.now()));
}

String yechaTimeLabel(int millis) {
  if (millis <= 0) return '--:--';
  final date = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${pad2(date.hour)}:${pad2(date.minute)}';
}

class YechaRewardOption {
  final String key;
  final YechaCategory category;
  final String name;
  final String rewardDesc;
  final List<String> priceKeys;
  final int goldTurtles;
  final String? tierLabel;
  final String? tierHint;
  final bool isHidden;

  const YechaRewardOption({
    required this.key,
    required this.category,
    required this.name,
    required this.rewardDesc,
    required this.priceKeys,
    this.goldTurtles = 0,
    this.tierLabel,
    this.tierHint,
    this.isHidden = false,
  });

  bool get isGod => goldTurtles >= 5;

  bool get isHuahun => key == YechaCatalog.huahunKey;

  String get listName =>
      category == YechaCategory.longgui ? '携宝龙龟 $name' : name;

  double estimate(Map<String, double> prices) {
    if (priceKeys.isEmpty) return 0;
    var total = 0.0;
    for (final key in priceKeys) {
      total += prices[key] ?? yechaDefaultPrices[key] ?? 0;
    }
    return roundYechaMoney(total / priceKeys.length * yechaAccountCount);
  }

  String get priceFormula {
    final labels = {for (final key in priceKeys) yechaPriceLabel(key)}.toList();
    if (labels.length <= 1) return labels.isEmpty ? '无' : labels.first;
    return '${labels.join(' / ')} 均值';
  }
}

const _wannianOptions = <YechaRewardOption>[
  YechaRewardOption(
    key: 'wannian_kongche',
    category: YechaCategory.wannian,
    name: '空车',
    rewardDesc: '经验',
    priceKeys: [],
  ),
  YechaRewardOption(
    key: 'wannian_huahun',
    category: YechaCategory.wannian,
    name: '画魂',
    rewardDesc: '现金 ×5',
    priceKeys: ['huahun'],
  ),
  YechaRewardOption(
    key: 'wannian_youling',
    category: YechaCategory.wannian,
    name: '变异幽灵',
    rewardDesc: '魔兽要诀 ×5',
    priceKeys: ['shoujue'],
    isHidden: true,
  ),
  YechaRewardOption(
    key: 'wannian_yeluocha',
    category: YechaCategory.wannian,
    name: '变异夜罗刹',
    rewardDesc: '1-4级随机宝石 ×5',
    priceKeys: ['gem1', 'gem4'],
  ),
  YechaRewardOption(
    key: 'wannian_yanmoshen',
    category: YechaCategory.wannian,
    name: '变异炎魔神',
    rewardDesc: '3-5级变身卡 ×5',
    priceKeys: ['bianka35'],
  ),
  YechaRewardOption(
    key: 'wannian_guijiang',
    category: YechaCategory.wannian,
    name: '变异鬼将',
    rewardDesc: '60-80级环装 ×5',
    priceKeys: ['huan6080'],
  ),
  YechaRewardOption(
    key: 'wannian_xixuegui',
    category: YechaCategory.wannian,
    name: '变异吸血鬼',
    rewardDesc: '60-80级环装 ×5',
    priceKeys: ['huan6080'],
  ),
];

const _longguiOptions = <YechaRewardOption>[
  YechaRewardOption(
    key: 'longgui_1',
    category: YechaCategory.longgui,
    name: '1只',
    rewardDesc: '1级宝石、金柳露等 ×5',
    priceKeys: ['gem1', 'jinliulu'],
  ),
  YechaRewardOption(
    key: 'longgui_2',
    category: YechaCategory.longgui,
    name: '2只',
    rewardDesc: '60-70级环装 ×5',
    priceKeys: ['huan6070'],
  ),
  YechaRewardOption(
    key: 'longgui_3',
    category: YechaCategory.longgui,
    name: '3只',
    rewardDesc: '80级环装 ×5',
    priceKeys: ['huan80'],
    goldTurtles: 3,
    tierLabel: '三黄',
  ),
  YechaRewardOption(
    key: 'longgui_4',
    category: YechaCategory.longgui,
    name: '4只',
    rewardDesc: '低级内丹、C66、摇钱树苗等 ×5',
    priceKeys: ['neidan', 'c66', 'shumiao'],
    goldTurtles: 4,
    tierLabel: '四黄',
    tierHint: '差一步美满',
  ),
  YechaRewardOption(
    key: 'longgui_5',
    category: YechaCategory.longgui,
    name: '5只及以上',
    rewardDesc: '五宝、魔兽要诀、高级变身卡、4级宝石等 ×5',
    priceKeys: ['wubao', 'shoujue', 'gaojibianka', 'gem4'],
    goldTurtles: 5,
    tierLabel: '五黄',
  ),
];

class YechaCatalog {
  YechaCatalog._();

  static const String huahunKey = 'wannian_huahun';

  static const List<YechaRewardOption> wannianOptions = _wannianOptions;
  static const List<YechaRewardOption> longguiOptions = _longguiOptions;

  static List<YechaRewardOption> optionsFor(YechaCategory category) {
    return switch (category) {
      YechaCategory.wannian => _wannianOptions,
      YechaCategory.longgui => _longguiOptions,
    };
  }

  static List<YechaRewardOption> get all => [
    ..._wannianOptions,
    ..._longguiOptions,
  ];

  static YechaRewardOption? byKey(String key) {
    for (final option in all) {
      if (option.key == key) return option;
    }
    return null;
  }
}

class YechaEntry {
  final String id;
  final String optionKey;
  final double suggestedPrice;
  final double earnings;
  final int createdAt;
  final bool edited;

  const YechaEntry({
    required this.id,
    required this.optionKey,
    required this.suggestedPrice,
    required this.earnings,
    required this.createdAt,
    this.edited = false,
  });

  YechaRewardOption? get option => YechaCatalog.byKey(optionKey);

  YechaEntry copyWith({
    double? earnings,
    double? suggestedPrice,
    bool? edited,
  }) {
    return YechaEntry(
      id: id,
      optionKey: optionKey,
      suggestedPrice: suggestedPrice ?? this.suggestedPrice,
      earnings: earnings ?? this.earnings,
      createdAt: createdAt,
      edited: edited ?? this.edited,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'optionKey': optionKey,
    'suggestedPrice': suggestedPrice,
    'earnings': earnings,
    'createdAt': createdAt,
    if (edited) 'edited': true,
  };

  static YechaEntry? tryFromJson(
    Object? raw, {
    int index = 0,
    double scale = 1,
  }) {
    if (raw is! Map) return null;
    final optionKey = raw['optionKey'];
    if (optionKey is! String || YechaCatalog.byKey(optionKey) == null) {
      return null;
    }
    final idRaw = raw['id'];
    final id = idRaw is String && idRaw.isNotEmpty
        ? idRaw
        : 'yc_${optionKey}_$index';
    final suggested = _parseYechaNumber(raw['suggestedPrice']);
    final earningsRaw = raw.containsKey('earnings')
        ? raw['earnings']
        : raw['suggestedPrice'];
    final createdAtRaw = raw['createdAt'];
    final createdAt = createdAtRaw is int
        ? createdAtRaw
        : int.tryParse('${createdAtRaw ?? ''}') ?? 0;
    return YechaEntry(
      id: id,
      optionKey: optionKey,
      suggestedPrice: scale == 1
          ? suggested
          : roundYechaMoney(suggested * scale),
      earnings: scale == 1
          ? _parseYechaNumber(earningsRaw)
          : roundYechaMoney(_parseYechaNumber(earningsRaw) * scale),
      createdAt: createdAt > 0 ? createdAt : 0,
      edited: raw['edited'] == true,
    );
  }
}

class YechaDay {
  final String dateKey;
  final List<YechaEntry> entries;
  final int? savedAt;
  final double? huahunPrice;

  const YechaDay({
    required this.dateKey,
    required this.entries,
    this.savedAt,
    this.huahunPrice,
  });

  double get total {
    var sum = 0.0;
    for (final entry in entries) {
      sum += entry.earnings;
    }
    return roundYechaMoney(sum);
  }

  int get count => entries.length;
  bool get isSaved => savedAt != null;

  int get wannianCount {
    var count = 0;
    for (final entry in entries) {
      if (entry.option?.category == YechaCategory.wannian) count++;
    }
    return count;
  }

  int get longguiCount {
    var count = 0;
    for (final entry in entries) {
      if (entry.option?.category == YechaCategory.longgui) count++;
    }
    return count;
  }

  int get turtle3Count => _countTurtles(3);
  int get turtle4Count => _countTurtles(4);
  int get turtle5Count => _countTurtles(5);

  int get hiddenCount {
    var count = 0;
    for (final entry in entries) {
      if (entry.option?.isHidden ?? false) count++;
    }
    return count;
  }

  int get huahunCount {
    var count = 0;
    for (final entry in entries) {
      if (entry.option?.isHuahun ?? false) count++;
    }
    return count;
  }

  int _countTurtles(int tier) {
    var count = 0;
    for (final entry in entries) {
      if ((entry.option?.goldTurtles ?? 0) == tier) count++;
    }
    return count;
  }

  YechaDay copyWith({
    List<YechaEntry>? entries,
    int? savedAt,
    bool clearSavedAt = false,
    double? huahunPrice,
  }) {
    return YechaDay(
      dateKey: dateKey,
      entries: entries ?? this.entries,
      savedAt: clearSavedAt ? null : (savedAt ?? this.savedAt),
      huahunPrice: huahunPrice ?? this.huahunPrice,
    );
  }

  Map<String, Object?> toJson() => {
    'date': dateKey,
    'entries': entries.map((entry) => entry.toJson()).toList(),
    'savedAt': savedAt,
    if (huahunPrice != null) 'huahunPrice': huahunPrice,
  };

  static YechaDay? tryFromJson(Object? raw, {double scale = 1}) {
    if (raw is! Map) return null;
    final dateRaw = raw['date'];
    if (dateRaw is! String) return null;
    final date = yechaParseDateKey(dateRaw);
    if (date == null) return null;
    final rawEntries = raw['entries'];
    if (rawEntries is! List) return null;
    final entries = <YechaEntry>[];
    final seen = <String>{};
    for (var i = 0; i < rawEntries.length; i++) {
      final entry = YechaEntry.tryFromJson(
        rawEntries[i],
        index: i,
        scale: scale,
      );
      if (entry == null || !seen.add(entry.id)) continue;
      entries.add(entry);
    }
    if (entries.isEmpty) return null;
    final savedRaw = raw['savedAt'];
    final savedAt = savedRaw is int
        ? savedRaw
        : int.tryParse('${savedRaw ?? ''}');
    double? huahunPrice;
    final huahunRaw = raw['huahunPrice'];
    if (huahunRaw != null) {
      final value = huahunRaw is num
          ? huahunRaw.toDouble()
          : double.tryParse('$huahunRaw');
      if (value != null && value.isFinite && value >= 0) {
        huahunPrice = roundYechaMoney(value.clamp(0, 999999).toDouble());
      }
    }
    return YechaDay(
      dateKey: yechaDateKey(date),
      entries: List.unmodifiable(entries),
      savedAt: savedAt != null && savedAt > 0 ? savedAt : null,
      huahunPrice: huahunPrice,
    );
  }
}

class YechaStore {
  YechaStore(this._storage, {this.maxDays = 366}) {
    _prices.addAll(yechaDefaultPrices);
    _load();
  }

  static const String storageKey = 'mhxyhelper.yecha.v1';

  final ScriptStorage _storage;
  final int maxDays;

  final Map<String, YechaDay> _days = {};
  final Map<String, double> _prices = {};

  Map<String, double> get prices => Map.unmodifiable(_prices);

  List<String> get dateKeys {
    final keys = _days.keys
        .where((key) => _days[key]!.entries.isNotEmpty)
        .toList();
    keys.sort((a, b) => b.compareTo(a));
    return keys;
  }

  YechaDay? dayFor(String dateKey) => _days[dateKey];

  List<YechaEntry> entriesFor(String dateKey) =>
      _days[dateKey]?.entries ?? const [];

  double totalFor(String dateKey) => _days[dateKey]?.total ?? 0;

  double priceOf(String key) => _prices[key] ?? yechaDefaultPrices[key] ?? 0;

  String _normalizeDateKey(String dateKey) {
    final date = yechaParseDateKey(dateKey);
    return yechaDateKey(date ?? DateTime.now());
  }

  YechaEntry addEntry({
    required String dateKey,
    required YechaRewardOption option,
    double? earnings,
  }) {
    final key = _normalizeDateKey(dateKey);
    final existing = _days[key];
    final dayPrice = option.isHuahun ? existing?.huahunPrice : null;
    final suggested = dayPrice ?? option.estimate(_prices);
    final entry = YechaEntry(
      id: uid('yc'),
      optionKey: option.key,
      suggestedPrice: suggested,
      earnings: earnings == null ? suggested : _parseYechaNumber(earnings),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    final entries = [entry, ...?existing?.entries];
    _days[key] = YechaDay(
      dateKey: key,
      entries: List.unmodifiable(entries),
      huahunPrice: existing?.huahunPrice,
    );
    _trimDays();
    _persist();
    return entry;
  }

  bool updateEarnings(String dateKey, String entryId, double earnings) {
    final day = _days[dateKey];
    if (day == null) return false;
    final index = day.entries.indexWhere((entry) => entry.id == entryId);
    if (index == -1) return false;
    final parsed = _parseYechaNumber(earnings);
    final target = day.entries[index];
    final nextEntries = [...day.entries];
    final isHuahun = target.option?.isHuahun ?? false;
    if (isHuahun) {
      for (var i = 0; i < nextEntries.length; i++) {
        final item = nextEntries[i];
        if (item.option?.isHuahun ?? false) {
          nextEntries[i] = item.copyWith(
            earnings: parsed,
            suggestedPrice: parsed,
            edited: true,
          );
        }
      }
    } else {
      nextEntries[index] = target.copyWith(earnings: parsed, edited: true);
    }
    _days[dateKey] = day.copyWith(
      entries: List.unmodifiable(nextEntries),
      huahunPrice: isHuahun ? parsed : null,
      clearSavedAt: true,
    );
    _persist();
    return true;
  }

  bool removeEntry(String dateKey, String entryId) {
    final day = _days[dateKey];
    if (day == null) return false;
    final nextEntries = day.entries
        .where((entry) => entry.id != entryId)
        .toList(growable: false);
    if (nextEntries.length == day.entries.length) return false;
    if (nextEntries.isEmpty) {
      _days.remove(dateKey);
    } else {
      _days[dateKey] = day.copyWith(
        entries: List.unmodifiable(nextEntries),
        clearSavedAt: true,
      );
    }
    _persist();
    return true;
  }

  bool saveDay(String dateKey) {
    final day = _days[dateKey];
    if (day == null || day.entries.isEmpty) return false;
    _days[dateKey] = day.copyWith(
      savedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _persist();
    return true;
  }

  void updatePrices(Map<String, double> values) {
    for (final def in yechaPriceDefs) {
      if (!values.containsKey(def.key)) continue;
      _prices[def.key] = _parseYechaNumber(
        values[def.key],
        fallback: yechaDefaultPrices[def.key]!,
      );
    }
    _persist();
  }

  void resetPrices() {
    _prices
      ..clear()
      ..addAll(yechaDefaultPrices);
    _persist();
  }

  void _trimDays() {
    final keys = dateKeys;
    if (keys.length <= maxDays) return;
    for (final key in keys.sublist(maxDays)) {
      _days.remove(key);
    }
  }

  void _load() {
    final raw = _storage.read(storageKey);
    if (raw == null || raw.trim().isEmpty) return;
    final prices = Map<String, double>.from(yechaDefaultPrices);
    final days = <String, YechaDay>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final rawPrices = decoded['prices'];
      if (rawPrices is Map) {
        for (final def in yechaPriceDefs) {
          if (!rawPrices.containsKey(def.key)) continue;
          prices[def.key] = _parseYechaNumber(
            rawPrices[def.key],
            fallback: yechaDefaultPrices[def.key]!,
          );
        }
      }
      final rawDays = decoded['days'];
      if (rawDays is List) {
        final versionRaw = decoded['version'];
        final version = versionRaw is int
            ? versionRaw
            : int.tryParse('${versionRaw ?? ''}') ?? 1;
        // v1 记的是单号收益，v2 起统一按五开展示。
        final scale = version < 2 ? yechaAccountCount.toDouble() : 1.0;
        for (final item in rawDays) {
          final day = YechaDay.tryFromJson(item, scale: scale);
          if (day == null || days.containsKey(day.dateKey)) continue;
          days[day.dateKey] = day;
        }
      }
    } catch (_) {
      return;
    }
    _prices
      ..clear()
      ..addAll(prices);
    _days
      ..clear()
      ..addAll(days);
    _trimDays();
  }

  void _persist() {
    try {
      _storage.write(
        storageKey,
        jsonEncode({
          'version': 2,
          'prices': _prices,
          'days': _days.values.map((day) => day.toJson()).toList(),
        }),
      );
    } catch (_) {
      // Keep the current notebook in memory when local persistence fails.
    }
  }
}

int yechaHuahunStreak(List<YechaEntry> entries) {
  var streak = 0;
  for (final entry in entries) {
    if (!(entry.option?.isHuahun ?? false)) break;
    streak++;
  }
  return streak;
}

Map<String, int> yechaHuahunComboMarkers(List<YechaEntry> entries) {
  final markers = <String, int>{};
  var run = 0;
  for (final entry in entries.reversed) {
    if (entry.option?.isHuahun ?? false) {
      run++;
      if (run == 3) {
        markers[entry.id] = 3;
      } else if (run >= 10) {
        markers[entry.id] = run;
      }
    } else {
      run = 0;
    }
  }
  return markers;
}

String yechaChineseNumber(int value) {
  const digits = ['零', '一', '二', '三', '四', '五', '六', '七', '八', '九'];
  if (value <= 0) return '$value';
  if (value < 10) return digits[value];
  if (value < 100) {
    final tens = value ~/ 10;
    final ones = value % 10;
    final head = tens == 1 ? '十' : '${digits[tens]}十';
    return ones == 0 ? head : '$head${digits[ones]}';
  }
  return '$value';
}

String yechaHuahunComboLabel(int combo) {
  return '${yechaChineseNumber(combo)}连击';
}

class YechaComparison {
  final String dateKey;
  final double total;
  final double previousTotal;
  final String previousDateKey;
  final String todayKey;

  const YechaComparison({
    required this.dateKey,
    required this.total,
    required this.previousTotal,
    required this.previousDateKey,
    required this.todayKey,
  });

  bool get isToday => dateKey == todayKey;
  bool get hasPrevious => previousTotal > 0;
  double? get ratio =>
      previousTotal > 0 ? (total - previousTotal) / previousTotal : null;
  bool get isPraise => hasPrevious && total > previousTotal * 1.2;
  bool get isDropHalf => hasPrevious && total < previousTotal * 0.5;

  String get dayWord => isToday ? '今日' : '当日';
  String get previousWord => isToday ? '昨日' : '前一日';

  String get ratioLabel {
    final value = ratio;
    if (value == null) return '暂无对比';
    final pct = (value * 100).round();
    return '${pct >= 0 ? '+' : ''}$pct%';
  }
}

YechaComparison yechaCompareDay(
  YechaStore store,
  String dateKey, {
  String? todayKey,
}) {
  final normalized = yechaDateKey(yechaParseDateKey(dateKey) ?? DateTime.now());
  final previousKey = yechaPreviousDateKey(normalized);
  return YechaComparison(
    dateKey: normalized,
    total: store.totalFor(normalized),
    previousTotal: store.totalFor(previousKey),
    previousDateKey: previousKey,
    todayKey: todayKey ?? yechaTodayKey(),
  );
}

String yechaPraiseMessage(YechaComparison comparison) {
  if (!comparison.hasPrevious) return '${comparison.dayWord}收益已记录，继续保持！';
  final pct =
      ((comparison.total - comparison.previousTotal) *
              100 /
              comparison.previousTotal)
          .ceil();
  return '${comparison.dayWord}收益比${comparison.previousWord}高 $pct%，太强了，手气爆棚！继续保持！';
}

String yechaRetainMessage(YechaComparison comparison) {
  if (!comparison.hasPrevious) return '${comparison.dayWord}收益已记录，明天继续加油！';
  final pct =
      ((comparison.previousTotal - comparison.total) *
              100 /
              comparison.previousTotal)
          .ceil();
  return '${comparison.dayWord}收益比${comparison.previousWord}少了 $pct%，别灰心，手气只是暂时打盹。下一只五黄说不定就在下一场，再刷一会吧！';
}

enum YechaReportPeriod { day, week }

class YechaReportOptionStat {
  final YechaRewardOption option;
  final int count;
  final double earnings;

  const YechaReportOptionStat({
    required this.option,
    required this.count,
    required this.earnings,
  });
}

class YechaReportDayStat {
  final String dateKey;
  final int count;
  final double earnings;

  const YechaReportDayStat({
    required this.dateKey,
    required this.count,
    required this.earnings,
  });
}

class YechaReport {
  final YechaReportPeriod period;
  final String title;
  final String rangeLabel;
  final String startKey;
  final String endKey;
  final double totalEarnings;
  final int entryCount;
  final int activeDayCount;
  final int wannianCount;
  final int longguiCount;
  final int turtle3Count;
  final int turtle4Count;
  final int turtle5Count;
  final int hiddenCount;
  final int huahunCount;
  final List<YechaReportOptionStat> options;
  final List<YechaReportDayStat> days;

  const YechaReport({
    required this.period,
    required this.title,
    required this.rangeLabel,
    required this.startKey,
    required this.endKey,
    required this.totalEarnings,
    required this.entryCount,
    required this.activeDayCount,
    required this.wannianCount,
    required this.longguiCount,
    required this.turtle3Count,
    required this.turtle4Count,
    required this.turtle5Count,
    required this.hiddenCount,
    required this.huahunCount,
    required this.options,
    required this.days,
  });

  double get averagePerEntry =>
      entryCount == 0 ? 0 : roundYechaMoney(totalEarnings / entryCount);

  double get averagePerDay =>
      activeDayCount == 0 ? 0 : roundYechaMoney(totalEarnings / activeDayCount);

  bool get isEmpty => entryCount == 0;
}

YechaReport generateYechaReport(
  YechaStore store,
  String dateKey, {
  required YechaReportPeriod period,
}) {
  final base = yechaParseDateKey(dateKey) ?? DateTime.now();
  final DateTime start;
  final DateTime end;
  switch (period) {
    case YechaReportPeriod.day:
      start = DateTime(base.year, base.month, base.day);
      end = start;
    case YechaReportPeriod.week:
      start = DateTime(base.year, base.month, base.day - (base.weekday - 1));
      end = DateTime(start.year, start.month, start.day + 6);
  }
  final startKey = yechaDateKey(start);
  final endKey = yechaDateKey(end);

  var total = 0.0;
  var entryCount = 0;
  var activeDayCount = 0;
  var wannianCount = 0;
  var longguiCount = 0;
  var turtle3Count = 0;
  var turtle4Count = 0;
  var turtle5Count = 0;
  var hiddenCount = 0;
  var huahunCount = 0;
  final optionCounts = <String, int>{};
  final optionEarnings = <String, double>{};
  final dayStats = <YechaReportDayStat>[];

  for (final key in store.dateKeys) {
    if (key.compareTo(startKey) < 0 || key.compareTo(endKey) > 0) continue;
    final day = store.dayFor(key);
    if (day == null || day.entries.isEmpty) continue;
    activeDayCount++;
    total += day.total;
    dayStats.add(
      YechaReportDayStat(dateKey: key, count: day.count, earnings: day.total),
    );
    for (final entry in day.entries) {
      final option = entry.option;
      if (option == null) continue;
      entryCount++;
      wannianCount += option.category == YechaCategory.wannian ? 1 : 0;
      longguiCount += option.category == YechaCategory.longgui ? 1 : 0;
      if (option.goldTurtles == 3) turtle3Count++;
      if (option.goldTurtles == 4) turtle4Count++;
      if (option.goldTurtles >= 5) turtle5Count++;
      if (option.isHidden) hiddenCount++;
      if (option.isHuahun) huahunCount++;
      optionCounts[option.key] = (optionCounts[option.key] ?? 0) + 1;
      optionEarnings[option.key] =
          (optionEarnings[option.key] ?? 0) + entry.earnings;
    }
  }

  final options = <YechaReportOptionStat>[];
  for (final key in optionCounts.keys) {
    final option = YechaCatalog.byKey(key);
    if (option == null) continue;
    options.add(
      YechaReportOptionStat(
        option: option,
        count: optionCounts[key]!,
        earnings: roundYechaMoney(optionEarnings[key] ?? 0),
      ),
    );
  }
  options.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    if (byCount != 0) return byCount;
    final byEarnings = b.earnings.compareTo(a.earnings);
    if (byEarnings != 0) return byEarnings;
    return a.option.key.compareTo(b.option.key);
  });
  dayStats.sort((a, b) => a.dateKey.compareTo(b.dateKey));

  final String title;
  final String rangeLabel;
  switch (period) {
    case YechaReportPeriod.day:
      title = '夜叉日报';
      rangeLabel = '${start.year}年${start.month}月${start.day}日';
    case YechaReportPeriod.week:
      title = '夜叉周报';
      rangeLabel = '${yechaShortDate(startKey)} ~ ${yechaShortDate(endKey)}';
  }

  return YechaReport(
    period: period,
    title: title,
    rangeLabel: rangeLabel,
    startKey: startKey,
    endKey: endKey,
    totalEarnings: roundYechaMoney(total),
    entryCount: entryCount,
    activeDayCount: activeDayCount,
    wannianCount: wannianCount,
    longguiCount: longguiCount,
    turtle3Count: turtle3Count,
    turtle4Count: turtle4Count,
    turtle5Count: turtle5Count,
    hiddenCount: hiddenCount,
    huahunCount: huahunCount,
    options: List.unmodifiable(options),
    days: List.unmodifiable(dayStats),
  );
}
