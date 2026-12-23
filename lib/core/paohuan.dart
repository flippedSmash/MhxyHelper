import 'dart:convert';
import 'dart:math' as math;

import 'storage.dart';

enum PaohuanMode {
  renwu(code: 'RENWU', label: '任务链'),
  chong(code: 'CHONG', label: '宠环'),
  yu(code: 'YU', label: '铸魂');

  const PaohuanMode({required this.code, required this.label});

  final String code;
  final String label;

  static PaohuanMode? tryParse(Object? value) {
    if (value is! String) return null;
    final upper = value.trim().toUpperCase();
    for (final mode in values) {
      if (mode.code == upper || mode.name.toUpperCase() == upper) return mode;
    }
    return null;
  }
}

enum PaohuanDirection {
  cost(code: 'COST', label: '成本'),
  reward(code: 'REWARD', label: '奖励');

  const PaohuanDirection({required this.code, required this.label});

  final String code;
  final String label;

  static PaohuanDirection? tryParse(Object? value) {
    if (value is! String) return null;
    final upper = value.trim().toUpperCase();
    for (final direction in values) {
      if (direction.code == upper || direction.name.toUpperCase() == upper) return direction;
    }
    return null;
  }
}

class PaohuanItemDef {
  const PaohuanItemDef(
    this.itemKey,
    this.name, {
    this.allowNonePrice = false,
    this.defaultPrice = 0,
  });

  static const Set<String> _iconKeys = {
    '1jia',
    '2jia',
    '3jiatuzhi',
    '50wuqi',
    '50zhuangbei',
    '60wuqi',
    '60zhuangbei',
    '70wuqi',
    '70zhuangbei',
    '80wuqi',
    '80zhuangbei',
    'anqi',
    'baihe',
    'bailianjingtie',
    'bianzhong',
    'bo',
    'by',
    'dizi',
    'douzhaiguo',
    'eryao',
    'kangnaixi',
    'lingshishu',
    'meiguihua',
    'menghuanbi',
    'mojue',
    'mudan',
    'muyu',
    'pipa',
    'qita',
    'sanyao',
    'shuqin',
    'suona',
    'wuselingchen',
    'xianluxiaowanzi',
    'xiao',
    'xiuliandian',
    'xiulianguo',
    'yuanlingjingshi',
    'yuguai',
    'zhanpo',
    'zhaohuanshou',
    'zhizaozhinanshu',
  };

  final String itemKey;
  final String name;
  final bool allowNonePrice;
  final double defaultPrice;

  bool get hasIcon => _iconKeys.contains(itemKey);

  String get iconAsset => 'assets/paohuan/icons/$itemKey.png';

  String get glyph {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final runes = trimmed.runes.toList();
    if (runes.length <= 2) return trimmed;
    return String.fromCharCodes(runes.take(2));
  }
}

const _xunren = PaohuanItemDef('xunren', '寻人', allowNonePrice: true);
const _yuguai = PaohuanItemDef('yuguai', '环怪', allowNonePrice: true);
const _zhandou = PaohuanItemDef('zhandou', '战斗', allowNonePrice: true);
const _youxi = PaohuanItemDef('youxi', '小游戏', allowNonePrice: true);
const _teshu = PaohuanItemDef('teshu', '特殊', allowNonePrice: true);

const _wuqi50 = PaohuanItemDef('50wuqi', '50武器');
const _zhuangbei50 = PaohuanItemDef('50zhuangbei', '50装备');
const _wuqi60 = PaohuanItemDef('60wuqi', '60武器');
const _zhuangbei60 = PaohuanItemDef('60zhuangbei', '60装备');
const _wuqi70 = PaohuanItemDef('70wuqi', '70武器');
const _zhuangbei70 = PaohuanItemDef('70zhuangbei', '70装备');
const _wuqi80 = PaohuanItemDef('80wuqi', '80武器');
const _zhuangbei80 = PaohuanItemDef('80zhuangbei', '80装备');

const _sanyao = PaohuanItemDef('sanyao', '三药');
const _eryao = PaohuanItemDef('eryao', '二药');
const _douzhaiguo = PaohuanItemDef('douzhaiguo', '烹饪');
const _zhaohuanshou = PaohuanItemDef('zhaohuanshou', '召唤兽');
const _zhizaozhinanshu = PaohuanItemDef('zhizaozhinanshu', '制造指南书');
const _anqi = PaohuanItemDef('anqi', '暗器');
const _qita = PaohuanItemDef('qita', '其他');
const _mojue = PaohuanItemDef('mojue', '魔兽要诀');

const _meiguihua = PaohuanItemDef('meiguihua', '玫瑰');
const _meiguihuaChong = PaohuanItemDef('meiguihua', '玫瑰花');
const _mudan = PaohuanItemDef('mudan', '牡丹');
const _kangnaixi = PaohuanItemDef('kangnaixi', '康乃馨');
const _baihe = PaohuanItemDef('baihe', '百合');
const _bianzhong = PaohuanItemDef('bianzhong', '编钟');
const _dizi = PaohuanItemDef('dizi', '笛子');
const _suona = PaohuanItemDef('suona', '唢呐');
const _pipa = PaohuanItemDef('pipa', '琵琶');
const _shuqin = PaohuanItemDef('shuqin', '竖琴');
const _muyu = PaohuanItemDef('muyu', '木鱼');
const _xiao = PaohuanItemDef('xiao', '箫', defaultPrice: 0.01);
const _bo = PaohuanItemDef('bo', '钹', defaultPrice: 0.01);

const _menghuanbi = PaohuanItemDef('menghuanbi', '梦幻币消耗');
const _by = PaohuanItemDef('by', '变异召唤兽');
const _jia1 = PaohuanItemDef('1jia', '1级家具');
const _jia2 = PaohuanItemDef('2jia', '2级家具');
const _lianshoudan = PaohuanItemDef('lianshoudan', '炼兽丹');
const _xianluxiaowanzi = PaohuanItemDef('xianluxiaowanzi', '仙露小丸子');

const _bailianjingtie = PaohuanItemDef('bailianjingtie', '百炼精铁');
const _lingshishu = PaohuanItemDef('lingshishu', '灵饰书');
const _yuanlingjingshi = PaohuanItemDef('yuanlingjingshi', '元灵晶石');
const _zhanpo = PaohuanItemDef('zhanpo', '战魄');
const _xiulianguo = PaohuanItemDef('xiulianguo', '修炼果');
const _jiatuzhi3 = PaohuanItemDef('3jiatuzhi', '3级家具图');
const _xiuliandian = PaohuanItemDef('xiuliandian', '修炼点');
const _wuselingchen = PaohuanItemDef('wuselingchen', '五色灵尘');
const _nvwalingqi = PaohuanItemDef('nvwalingqi', '女娲灵契');
const _nvwazhufu = PaohuanItemDef('nvwazhufu', '女娲祝符');
const _shangguyupo = PaohuanItemDef('shangguyupo', '上古玉魄');

const List<PaohuanItemDef> _renwuCost = [
  _xunren,
  _yuguai,
  _wuqi50,
  _zhuangbei50,
  _wuqi60,
  _zhuangbei60,
  _wuqi70,
  _zhuangbei70,
  _wuqi80,
  _zhuangbei80,
  _sanyao,
  _eryao,
  _douzhaiguo,
  _zhaohuanshou,
  _zhizaozhinanshu,
  _teshu,
  _anqi,
  _qita,
  _mojue,
  _baihe,
  _meiguihua,
  _mudan,
  _kangnaixi,
  _bianzhong,
  _dizi,
  _suona,
  _pipa,
  _shuqin,
  _muyu,
  _xiao,
  _bo,
  _menghuanbi,
];

const List<PaohuanItemDef> _renwuReward = [
  _zhizaozhinanshu,
  _bailianjingtie,
  _lingshishu,
  _yuanlingjingshi,
  _zhanpo,
];

const List<PaohuanItemDef> _chongCost = [
  _xunren,
  _wuqi60,
  _zhuangbei60,
  _wuqi70,
  _zhuangbei70,
  _wuqi80,
  _zhuangbei80,
  _sanyao,
  _douzhaiguo,
  _jia1,
  _jia2,
  _meiguihuaChong,
  _mudan,
  _kangnaixi,
  _baihe,
  _bianzhong,
  _dizi,
  _suona,
  _pipa,
  _shuqin,
  _muyu,
  _xiao,
  _bo,
  _by,
  _menghuanbi,
];

const List<PaohuanItemDef> _chongReward = [
  _zhizaozhinanshu,
  _bailianjingtie,
  _xiulianguo,
  _jiatuzhi3,
  _xiuliandian,
  _zhanpo,
];

const List<PaohuanItemDef> _yuCost = [
  _zhandou,
  _youxi,
  _wuqi60,
  _zhuangbei60,
  _wuqi70,
  _zhuangbei70,
  _wuqi80,
  _zhuangbei80,
  _eryao,
  _sanyao,
  _meiguihua,
  _baihe,
  _kangnaixi,
  _bianzhong,
  _dizi,
  _suona,
  _pipa,
  _shuqin,
  _muyu,
  _zhaohuanshou,
  _lianshoudan,
  _xianluxiaowanzi,
];

const List<PaohuanItemDef> _yuReward = [
  _wuselingchen,
  _nvwalingqi,
  _nvwazhufu,
  _shangguyupo,
];

class PaohuanCatalog {
  PaohuanCatalog._();

  static List<PaohuanItemDef> costFor(PaohuanMode mode) {
    return switch (mode) {
      PaohuanMode.renwu => _renwuCost,
      PaohuanMode.chong => _chongCost,
      PaohuanMode.yu => _yuCost,
    };
  }

  static List<PaohuanItemDef> rewardFor(PaohuanMode mode) {
    return switch (mode) {
      PaohuanMode.renwu => _renwuReward,
      PaohuanMode.chong => _chongReward,
      PaohuanMode.yu => _yuReward,
    };
  }

  static PaohuanItemDef? find(PaohuanMode mode, PaohuanDirection direction, String itemKey) {
    final source = direction == PaohuanDirection.cost ? costFor(mode) : rewardFor(mode);
    for (final def in source) {
      if (def.itemKey == itemKey) return def;
    }
    return null;
  }
}

double roundPaohuanMoney(num value) => (value * 100).round() / 100;

String formatPaohuanAmount(double value) {
  final rounded = roundPaohuanMoney(value);
  if (rounded == 0) return '0';
  if (rounded == rounded.truncateToDouble()) return rounded.truncate().toString();
  return rounded
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

double _parsePrice(Object? raw) {
  final value = raw is num ? raw.toDouble() : double.tryParse('${raw ?? ''}');
  if (value == null || !value.isFinite || value <= 0) return 0;
  return roundPaohuanMoney(value);
}

int? _parsePositiveInt(Object? raw, {int max = 1 << 30}) {
  final value = raw is int ? raw : (raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}'));
  if (value == null || value < 1 || value > max) return null;
  return value;
}

class PaohuanEntry {
  const PaohuanEntry({
    required this.direction,
    required this.itemKey,
    required this.name,
    required this.qty,
    required this.unitPrice,
    this.remark = '',
  });

  final PaohuanDirection direction;
  final String itemKey;
  final String name;
  final int qty;
  final double unitPrice;
  final String remark;

  double get subtotal => roundPaohuanMoney(qty * unitPrice);

  PaohuanEntry copyWith({
    int? qty,
    double? unitPrice,
    String? remark,
  }) {
    return PaohuanEntry(
      direction: direction,
      itemKey: itemKey,
      name: name,
      qty: qty ?? this.qty,
      unitPrice: unitPrice ?? this.unitPrice,
      remark: remark ?? this.remark,
    );
  }

  Map<String, Object?> toJson() => {
        'direction': direction.code,
        'itemKey': itemKey,
        'name': name,
        'qty': qty,
        'unitPrice': unitPrice,
        'remark': remark,
      };

  static PaohuanEntry? tryFromJson(Object? raw, PaohuanMode mode) {
    if (raw is! Map) return null;
    final direction = PaohuanDirection.tryParse(raw['direction']);
    final itemKey = raw['itemKey'];
    if (direction == null || itemKey is! String || itemKey.isEmpty) return null;
    final def = PaohuanCatalog.find(mode, direction, itemKey);
    if (def == null) return null;
    final qty = _parsePositiveInt(raw['qty'], max: 999999) ?? 0;
    if (qty < 1) return null;
    final remarkRaw = raw['remark'];
    final remark = remarkRaw is String ? remarkRaw.trim() : '';
    return PaohuanEntry(
      direction: direction,
      itemKey: itemKey,
      name: def.name,
      qty: qty,
      unitPrice: _parsePrice(raw['unitPrice']),
      remark: remark.length > 15 ? remark.substring(0, 15) : remark,
    );
  }
}

class PaohuanSession {
  const PaohuanSession({
    required this.mode,
    this.huanNum,
    this.entries = const [],
  });

  final PaohuanMode mode;
  final int? huanNum;
  final List<PaohuanEntry> entries;

  factory PaohuanSession.empty(PaohuanMode mode) => PaohuanSession(mode: mode);

  PaohuanEntry? entryFor(PaohuanDirection direction, String itemKey) {
    for (final entry in entries) {
      if (entry.direction == direction && entry.itemKey == itemKey) return entry;
    }
    return null;
  }

  double get rewardTotal {
    var total = 0.0;
    for (final entry in entries) {
      if (entry.direction == PaohuanDirection.reward) {
        total += entry.qty * entry.unitPrice;
      }
    }
    return roundPaohuanMoney(total);
  }

  double get costBase {
    var total = 0.0;
    for (final entry in entries) {
      if (entry.direction == PaohuanDirection.cost) {
        total += entry.qty * entry.unitPrice;
      }
    }
    return roundPaohuanMoney(total);
  }

  double get fixedCost {
    final huan = huanNum;
    if (mode != PaohuanMode.chong || huan == null) return 0;
    return roundPaohuanMoney(huan * 10);
  }

  double get costTotal => roundPaohuanMoney(costBase + fixedCost);

  double get netIncome => roundPaohuanMoney(rewardTotal - costTotal);

  int get unpricedCount => entries.where((entry) => entry.unitPrice <= 0).length;

  int get recordedTaskCount {
    var count = 0;
    for (final entry in entries) {
      if (entry.direction == PaohuanDirection.cost) count += entry.qty;
    }
    return count;
  }

  PaohuanSession copyWith({
    PaohuanMode? mode,
    int? huanNum,
    bool clearHuanNum = false,
    List<PaohuanEntry>? entries,
  }) {
    return PaohuanSession(
      mode: mode ?? this.mode,
      huanNum: clearHuanNum ? null : (huanNum ?? this.huanNum),
      entries: entries ?? this.entries,
    );
  }

  Map<String, Object?> toJson() => {
        'mode': mode.code,
        'huanNum': huanNum,
        'entries': entries.map((entry) => entry.toJson()).toList(),
      };

  static List<PaohuanEntry> parseEntries(Object? raw, PaohuanMode mode) {
    final result = <PaohuanEntry>[];
    if (raw is! List) return result;
    final seen = <String>{};
    for (final item in raw) {
      final entry = PaohuanEntry.tryFromJson(item, mode);
      if (entry == null) continue;
      final key = '${entry.direction.code}:${entry.itemKey}';
      if (!seen.add(key)) continue;
      result.add(entry);
    }
    return result;
  }

  static PaohuanSession? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final mode = PaohuanMode.tryParse(raw['mode']);
    if (mode == null) return null;
    return PaohuanSession(
      mode: mode,
      huanNum: _parsePositiveInt(raw['huanNum'], max: 9999),
      entries: List.unmodifiable(PaohuanSession.parseEntries(raw['entries'], mode)),
    );
  }
}

class PaohuanRecord {
  const PaohuanRecord({
    required this.id,
    required this.mode,
    required this.huanNum,
    required this.rewardTotal,
    required this.costBase,
    required this.fixedCost,
    required this.costTotal,
    required this.netIncome,
    required this.entries,
    required this.remark,
    required this.createdAt,
  });

  final String id;
  final PaohuanMode mode;
  final int? huanNum;
  final double rewardTotal;
  final double costBase;
  final double fixedCost;
  final double costTotal;
  final double netIncome;
  final List<PaohuanEntry> entries;
  final String remark;
  final int createdAt;

  factory PaohuanRecord.fromSession({
    required String id,
    required PaohuanSession session,
    required String remark,
    required int createdAt,
  }) {
    return PaohuanRecord(
      id: id,
      mode: session.mode,
      huanNum: session.huanNum,
      rewardTotal: session.rewardTotal,
      costBase: session.costBase,
      fixedCost: session.fixedCost,
      costTotal: session.costTotal,
      netIncome: session.netIncome,
      entries: List.unmodifiable(session.entries),
      remark: remark,
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'mode': mode.code,
        'huanNum': huanNum,
        'rewardTotal': rewardTotal,
        'costBase': costBase,
        'fixedCost': fixedCost,
        'costTotal': costTotal,
        'netIncome': netIncome,
        'entries': entries.map((entry) => entry.toJson()).toList(),
        'remark': remark,
        'createdAt': createdAt,
      };

  static PaohuanRecord? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final mode = PaohuanMode.tryParse(raw['mode']);
    if (mode == null) return null;
    final createdAt = raw['createdAt'] is int
        ? raw['createdAt'] as int
        : int.tryParse('${raw['createdAt'] ?? ''}') ?? 0;
    final session = PaohuanSession(
      mode: mode,
      huanNum: _parsePositiveInt(raw['huanNum'], max: 9999),
      entries: List.unmodifiable(PaohuanSession.parseEntries(raw['entries'], mode)),
    );
    final remarkRaw = raw['remark'];
    final remark = remarkRaw is String ? remarkRaw.trim() : '';
    final idRaw = raw['id'];
    final id = idRaw is String && idRaw.isNotEmpty ? idRaw : 'ring_$createdAt';
    return PaohuanRecord.fromSession(
      id: id,
      session: session,
      remark: remark.length > 15 ? remark.substring(0, 15) : remark,
      createdAt: createdAt,
    );
  }
}

class PaohuanStore {
  PaohuanStore(this._storage, {this.maxRecords = 120}) {
    _load();
  }

  static const String storageKey = 'mhxyhelper.paohuan.v1';

  final ScriptStorage _storage;
  final int maxRecords;

  PaohuanSession _session = const PaohuanSession(mode: PaohuanMode.renwu);
  List<PaohuanRecord> _records = [];
  final Map<String, double> _prices = {};

  PaohuanSession get session => _session;
  List<PaohuanRecord> get records => List.unmodifiable(_records);
  Map<String, double> get prices => Map.unmodifiable(_prices);

  PaohuanEntry? entryFor(PaohuanDirection direction, String itemKey) {
    return _session.entryFor(direction, itemKey);
  }

  double? effectivePriceFor(PaohuanItemDef def) {
    if (def.allowNonePrice) return 0;
    final saved = _prices[def.itemKey];
    if (saved != null && saved > 0) return saved;
    if (def.defaultPrice > 0) return def.defaultPrice;
    return null;
  }

  void setMode(PaohuanMode mode) {
    if (_session.mode == mode) return;
    _session = PaohuanSession.empty(mode);
    _persist();
  }

  void setHuanNum(int? value) {
    final normalized = value == null || value < 1 ? null : value.clamp(1, 9999);
    if (_session.huanNum == normalized) return;
    _session = _session.copyWith(
      huanNum: normalized,
      clearHuanNum: normalized == null,
    );
    _persist();
  }

  void incrementEntry(PaohuanDirection direction, PaohuanItemDef def) {
    final index = _session.entries.indexWhere(
      (entry) => entry.direction == direction && entry.itemKey == def.itemKey,
    );
    if (index == -1) return;
    final current = _session.entries[index];
    final nextQty = math.min(999999, current.qty + 1);
    if (nextQty == current.qty) return;
    final nextEntries = [..._session.entries];
    nextEntries[index] = current.copyWith(qty: nextQty);
    _session = _session.copyWith(entries: List.unmodifiable(nextEntries));
    _persist();
  }

  void incrementOrAdd(
    PaohuanDirection direction,
    PaohuanItemDef def, {
    required double unitPrice,
  }) {
    if (_session.entryFor(direction, def.itemKey) != null) {
      incrementEntry(direction, def);
      return;
    }
    upsertEntry(
      direction: direction,
      def: def,
      qty: 1,
      unitPrice: unitPrice,
      remark: '',
    );
  }

  void upsertEntry({
    required PaohuanDirection direction,
    required PaohuanItemDef def,
    required int qty,
    required double unitPrice,
    required String remark,
  }) {
    final safeQty = qty.clamp(1, 999999).toInt();
    final normalizedPrice = unitPrice.isFinite && unitPrice > 0 ? roundPaohuanMoney(unitPrice) : 0.0;
    var normalizedRemark = remark.trim();
    if (normalizedRemark.length > 15) normalizedRemark = normalizedRemark.substring(0, 15);
    final entry = PaohuanEntry(
      direction: direction,
      itemKey: def.itemKey,
      name: def.name,
      qty: safeQty,
      unitPrice: normalizedPrice,
      remark: normalizedRemark,
    );
    final nextEntries = [..._session.entries];
    final index = nextEntries.indexWhere(
      (item) => item.direction == direction && item.itemKey == def.itemKey,
    );
    if (index == -1) {
      nextEntries.add(entry);
    } else {
      nextEntries[index] = entry;
    }
    _session = _session.copyWith(entries: List.unmodifiable(nextEntries));
    if (normalizedPrice > 0) {
      _prices[def.itemKey] = normalizedPrice;
    } else if (!def.allowNonePrice) {
      _prices.remove(def.itemKey);
    }
    _persist();
  }

  void removeEntry(PaohuanDirection direction, String itemKey) {
    final nextEntries = _session.entries
        .where((entry) => !(entry.direction == direction && entry.itemKey == itemKey))
        .toList(growable: false);
    if (nextEntries.length == _session.entries.length) return;
    _session = _session.copyWith(entries: List.unmodifiable(nextEntries));
    _persist();
  }

  PaohuanRecord settle({String remark = ''}) {
    final current = _session;
    if (current.entries.isEmpty) {
      throw StateError('cannot settle an empty session');
    }
    var normalizedRemark = remark.trim();
    if (normalizedRemark.length > 15) normalizedRemark = normalizedRemark.substring(0, 15);
    final now = DateTime.now().millisecondsSinceEpoch;
    final record = PaohuanRecord.fromSession(
      id: 'ring_${now}_${_records.length}',
      session: current,
      remark: normalizedRemark,
      createdAt: now,
    );
    _records = [record, ..._records];
    if (_records.length > maxRecords) {
      _records = _records.sublist(0, maxRecords);
    }
    _session = PaohuanSession.empty(current.mode);
    _persist();
    return record;
  }

  void _load() {
    final raw = _storage.read(storageKey);
    if (raw == null || raw.trim().isEmpty) return;

    var session = const PaohuanSession(mode: PaohuanMode.renwu);
    final records = <PaohuanRecord>[];
    final prices = <String, double>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final parsedSession = PaohuanSession.tryFromJson(decoded['session']);
      if (parsedSession != null) session = parsedSession;

      final rawRecords = decoded['records'] ?? decoded['history'];
      if (rawRecords is List) {
        for (final item in rawRecords) {
          final record = PaohuanRecord.tryFromJson(item);
          if (record == null) continue;
          records.add(record);
          if (records.length >= maxRecords) break;
        }
      }

      final rawPrices = decoded['prices'];
      if (rawPrices is Map) {
        rawPrices.forEach((key, value) {
          if (key is! String || key.isEmpty) return;
          final price = _parsePrice(value);
          if (price > 0) prices[key] = price;
        });
      }
    } catch (_) {
      return;
    }

    _session = session;
    _records = records;
    _prices
      ..clear()
      ..addAll(prices);
  }

  void _persist() {
    try {
      _storage.write(
        storageKey,
        jsonEncode({
          'version': 1,
          'session': _session.toJson(),
          'records': _records.map((record) => record.toJson()).toList(),
          'prices': _prices,
        }),
      );
    } catch (_) {
      // Keep the current recording in memory when local persistence fails.
    }
  }
}
