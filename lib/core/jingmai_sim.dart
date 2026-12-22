import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

const List<int> jingmaiQydLevels = [69, 89, 109, 129, 155, 159, 164, 168, 171];

int jingmaiQydForLevel(int level) {
  var count = 0;
  for (final threshold in jingmaiQydLevels) {
    if (level >= threshold) count++;
  }
  return count;
}

enum JingmaiDescTone { normal, yellow, strong, custom }

class JingmaiDescSegment {
  final String text;
  final JingmaiDescTone tone;
  final int? colorValue;

  const JingmaiDescSegment(this.text, this.tone, [this.colorValue]);
}

List<List<JingmaiDescSegment>> parseJingmaiDesc(String raw) {
  final normalized = raw.replaceAll('\r\n', '#r').replaceAll('\n', '#r').replaceAll('\r', '#r');
  final lines = <List<JingmaiDescSegment>>[];
  var current = <JingmaiDescSegment>[];
  var tone = JingmaiDescTone.normal;
  int? colorValue;
  final buffer = StringBuffer();

  void flush() {
    if (buffer.isEmpty) return;
    current.add(JingmaiDescSegment(buffer.toString(), tone, colorValue));
    buffer.clear();
  }

  void breakLine() {
    flush();
    if (current.isNotEmpty) {
      lines.add(current);
      current = <JingmaiDescSegment>[];
    }
  }

  var i = 0;
  while (i < normalized.length) {
    final ch = normalized[i];
    if (ch == '#' && i + 1 < normalized.length) {
      final code = normalized[i + 1];
      if (code == 'r' || code == 'R') {
        breakLine();
        i += 2;
        continue;
      }
      if (code == 'Y' || code == 'y') {
        flush();
        tone = JingmaiDescTone.yellow;
        colorValue = null;
        i += 2;
        continue;
      }
      if (code == 'W' || code == 'w') {
        flush();
        tone = JingmaiDescTone.strong;
        colorValue = null;
        i += 2;
        continue;
      }
      if (code == 'c' || code == 'C') {
        final match = RegExp(r'^[0-9a-fA-F]{6}').firstMatch(normalized.substring(i + 2));
        if (match != null) {
          flush();
          tone = JingmaiDescTone.custom;
          colorValue = 0xFF000000 | int.parse(match.group(0)!, radix: 16);
          i += 8;
          continue;
        }
        flush();
        tone = JingmaiDescTone.normal;
        colorValue = null;
        i += 2;
        continue;
      }
      if (code == 'l' || code == 'L') {
        flush();
        tone = JingmaiDescTone.normal;
        colorValue = null;
        i += 2;
        continue;
      }
    }
    buffer.write(ch);
    i++;
  }
  breakLine();
  return lines;
}

class JingmaiNode {
  final String id;
  final String imgid;
  final String name;
  final String desc;
  final String mpid;
  final String lpid;
  final int z;
  final int x;
  final String retfName;
  final String rejnName;

  const JingmaiNode({
    required this.id,
    required this.imgid,
    required this.name,
    required this.desc,
    required this.mpid,
    required this.lpid,
    required this.z,
    required this.x,
    required this.retfName,
    required this.rejnName,
  });

  factory JingmaiNode.fromJson(Map<String, dynamic> json) {
    return JingmaiNode(
      id: '${json['id'] ?? ''}',
      imgid: '${json['imgid'] ?? ''}',
      name: '${json['name'] ?? ''}',
      desc: '${json['desc'] ?? ''}',
      mpid: '${json['mpid'] ?? ''}',
      lpid: '${json['lpid'] ?? ''}',
      z: (json['z'] as num?)?.toInt() ?? 0,
      x: (json['x'] as num?)?.toInt() ?? 0,
      retfName: '${json['retf'] ?? ''}',
      rejnName: '${json['rejn'] ?? ''}',
    );
  }

  bool get selectable => z >= 1 && z <= 7;
  bool get isExtraRow => z == 8;
  bool get isTitleRow => z == 9;

  int get row {
    if (z == 8 || z == 9) return 7;
    return z;
  }

  int get col {
    if (z == 8) return 1;
    if (z == 9) return 3;
    return x;
  }

  String get iconAsset => 'assets/jingmai/icons/${imgid.replaceAll('/', '_')}.png';
}

class JingmaiSchool {
  final String mpid;
  final String lpid;
  final String lpname;
  final List<JingmaiNode> nodes;
  late final Map<int, Map<int, JingmaiNode>> _selectable;
  late final List<JingmaiNode> bonusNodes;

  JingmaiSchool({
    required this.mpid,
    required this.lpid,
    required this.lpname,
    required List<JingmaiNode> nodes,
  }) : nodes = List.unmodifiable(nodes) {
    final selectable = <int, Map<int, JingmaiNode>>{};
    final bonus = <JingmaiNode>[];
    for (final node in nodes) {
      if (node.selectable) {
        (selectable[node.z] ??= <int, JingmaiNode>{})[node.x] = node;
      } else {
        bonus.add(node);
      }
    }
    _selectable = selectable;
    bonusNodes = List.unmodifiable(bonus);
  }

  bool get hasExtra => bonusNodes.any((node) => node.isExtraRow);
  bool get hasTitle => bonusNodes.any((node) => node.isTitleRow);

  JingmaiNode? selectableAt(int row, int col) => _selectable[row]?[col];
}

class JingmaiSect {
  final String mpid;
  final String mpname;
  final List<JingmaiSchool> schools;

  JingmaiSect({
    required this.mpid,
    required this.mpname,
    required List<JingmaiSchool> schools,
  }) : schools = List.unmodifiable(schools);

  JingmaiSchool? schoolById(String lpid) {
    for (final school in schools) {
      if (school.lpid == lpid) return school;
    }
    return null;
  }
}

class JingmaiData {
  final List<JingmaiSect> sects;
  final Map<String, JingmaiSect> _sectsById;

  JingmaiData({required List<JingmaiSect> sects})
    : sects = List.unmodifiable(sects),
      _sectsById = {for (final sect in sects) sect.mpid: sect};

  static const String assetPath = 'assets/jingmai/jingmai.json';
  static Future<JingmaiData>? _cached;

  JingmaiSect? sectById(String mpid) => _sectsById[mpid];

  static Future<JingmaiData> ensureLoaded() {
    final cached = _cached;
    if (cached != null) return cached;
    final future = _load();
    _cached = future;
    return future;
  }

  static Future<JingmaiData> _load() async {
    try {
      final raw = await rootBundle.loadString(assetPath);
      return JingmaiData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      _cached = null;
      rethrow;
    }
  }

  factory JingmaiData.fromJson(Map<String, dynamic> json) {
    final grouped = <String, List<JingmaiNode>>{};
    for (final raw in (json['nodes'] as List<dynamic>? ?? const []).whereType<Map>()) {
      final node = JingmaiNode.fromJson(Map<String, dynamic>.from(raw));
      (grouped['${node.mpid}/${node.lpid}'] ??= <JingmaiNode>[]).add(node);
    }

    final sects = <JingmaiSect>[];
    for (final rawSect in (json['sects'] as List<dynamic>? ?? const []).whereType<Map>()) {
      final mpid = '${rawSect['mpid'] ?? ''}';
      final mpname = '${rawSect['mpname'] ?? ''}';
      final schools = <JingmaiSchool>[];
      for (final rawSchool in (rawSect['schools'] as List<dynamic>? ?? const []).whereType<Map>()) {
        final lpid = '${rawSchool['lpid'] ?? ''}';
        final lpname = '${rawSchool['lpname'] ?? ''}';
        final nodes = grouped['$mpid/$lpid'] ?? <JingmaiNode>[];
        nodes.sort((a, b) {
          final byZ = a.z.compareTo(b.z);
          return byZ != 0 ? byZ : a.x.compareTo(b.x);
        });
        schools.add(JingmaiSchool(mpid: mpid, lpid: lpid, lpname: lpname, nodes: nodes));
      }
      sects.add(JingmaiSect(mpid: mpid, mpname: mpname, schools: schools));
    }
    return JingmaiData(sects: sects);
  }
}

class JingmaiSimulator {
  JingmaiSimulator({required this.school, int level = 175}) : _level = level.clamp(1, 175);

  final JingmaiSchool school;
  int _level;
  final Map<int, int> _selected = {};

  int get level => _level;
  int get qydTotal => jingmaiQydForLevel(_level);
  int get selectedCount => _selected.length;
  int get deepestRow => _selected.isEmpty ? 0 : _selected.keys.reduce((a, b) => a > b ? a : b);

  int get usedQyd => selectedCount == 7 ? qydTotal : selectedCount;
  int get remainingQyd => selectedCount == 7 ? 0 : qydTotal - selectedCount;

  bool get extraActive => school.hasExtra && (qydTotal - selectedCount) >= 1;
  bool get titleActive => school.hasTitle && (qydTotal - selectedCount) >= 2;

  int? selectedColAt(int row) => _selected[row];

  bool isSelected(JingmaiNode node) => node.selectable && _selected[node.z] == node.x;

  JingmaiNode? selectedNodeAt(int row) {
    final col = _selected[row];
    if (col == null) return null;
    return school.selectableAt(row, col);
  }

  List<JingmaiNode> get selectedNodes {
    final result = <JingmaiNode>[];
    final deepest = deepestRow;
    for (var row = 1; row <= deepest; row++) {
      final node = selectedNodeAt(row);
      if (node != null) result.add(node);
    }
    return result;
  }

  bool isBonusActive(JingmaiNode node) {
    if (node.isExtraRow) return extraActive;
    if (node.isTitleRow) return titleActive;
    return false;
  }

  bool canSelect(JingmaiNode node) {
    if (!node.selectable) return false;
    final n = node.z;
    if (n > 7) return false;
    final deepest = deepestRow;
    if (n > deepest + 1) return false;
    if (n == deepest + 1 && remainingQyd <= 0) return false;
    if (n >= 2) {
      final prev = _selected[n - 1];
      if (prev == null || (node.x - prev).abs() > 1) return false;
    }
    return true;
  }

  bool select(JingmaiNode node) {
    if (!canSelect(node)) return false;
    _selected.removeWhere((row, _) => row > node.z);
    _selected[node.z] = node.x;
    return true;
  }

  bool setLevel(int level) {
    final next = level.clamp(1, 175);
    if (next == _level) return false;
    _level = next;
    while (_selected.isNotEmpty && _selected.length > qydTotal) {
      _selected.remove(deepestRow);
    }
    return true;
  }

  void reset() => _selected.clear();

  List<JingmaiNode> get nextCandidates {
    final row = deepestRow + 1;
    if (row < 1 || row > 7) return const [];
    final result = <JingmaiNode>[];
    for (final node in school.nodes) {
      if (node.selectable && node.z == row && canSelect(node)) {
        result.add(node);
      }
    }
    return result;
  }
}
