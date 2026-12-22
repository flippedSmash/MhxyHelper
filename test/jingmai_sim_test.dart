import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/jingmai_sim.dart';

JingmaiData _loadData() {
  final raw = File('assets/jingmai/jingmai.json').readAsStringSync();
  return JingmaiData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}

void main() {
  group('dataset', () {
    late JingmaiData data;

    setUpAll(() {
      data = _loadData();
    });

    test('loads all sects, schools and nodes', () {
      expect(data.sects.length, 21);
      final schoolCount = data.sects.fold<int>(0, (sum, s) => sum + s.schools.length);
      final nodeCount = data.sects.fold<int>(
        0,
        (sum, s) => sum + s.schools.fold<int>(0, (inner, sc) => inner + sc.nodes.length),
      );
      expect(schoolCount, 59);
      expect(nodeCount, 1227);
    });

    test('school structure matches official layout', () {
      final datang = data.sectById('1')!;
      expect(datang.mpname, '大唐官府');
      expect(datang.schools.map((s) => s.lpname).toList(), ['浴血豪侠', '无双战神', '虎贲上将', '奇谋兵圣']);

      final normal = datang.schools.first;
      expect(normal.nodes.length, 21);
      expect(normal.hasExtra, isTrue);
      expect(normal.hasTitle, isTrue);
      expect(normal.bonusNodes.length, 2);
      expect(normal.nodes.where((n) => n.selectable).length, 19);
      for (var row = 1; row <= 6; row++) {
        for (var col = 1; col <= 3; col++) {
          expect(normal.selectableAt(row, col), isNotNull, reason: 'row $row col $col');
        }
      }
      expect(normal.selectableAt(7, 2), isNotNull);
      expect(normal.selectableAt(7, 1), isNull);
      expect(normal.selectableAt(7, 3), isNull);

      final donghai = data.sectById('19')!;
      expect(donghai.schools.length, 1);
      expect(donghai.schools.first.nodes.length, 9);

      final mile = data.sectById('21')!;
      expect(mile.schools.map((s) => s.lpname).toList(), ['云游四海', '未来法界']);
    });

    test('node icon asset maps slash imgid to underscore file', () {
      final school = data.sectById('1')!.schools.first;
      final node = school.nodes.firstWhere((n) => n.imgid.contains('/'));
      expect(node.iconAsset.contains('_'), isTrue);
      expect(File(node.iconAsset).existsSync(), isTrue);
      for (final sect in data.sects) {
        for (final sc in sect.schools) {
          for (final n in sc.nodes) {
            expect(File(n.iconAsset).existsSync(), isTrue, reason: n.iconAsset);
          }
        }
      }
    });
  });

  group('levels and qyd', () {
    test('qyd thresholds', () {
      expect(jingmaiQydForLevel(1), 0);
      expect(jingmaiQydForLevel(68), 0);
      expect(jingmaiQydForLevel(69), 1);
      expect(jingmaiQydForLevel(88), 1);
      expect(jingmaiQydForLevel(89), 2);
      expect(jingmaiQydForLevel(170), 8);
      expect(jingmaiQydForLevel(171), 9);
      expect(jingmaiQydForLevel(175), 9);
    });
  });

  group('desc parser', () {
    test('handles line breaks and markers', () {
      final lines = parseJingmaiDesc('#Y第一行#r第二行#W强化#l普通\n第五行');
      expect(lines.length, 3);
      expect(lines[0].single.tone, JingmaiDescTone.yellow);
      expect(lines[0].single.text, '第一行');
      expect(lines[1].length, 3);
      expect(lines[1][0].tone, JingmaiDescTone.yellow);
      expect(lines[1][0].text, '第二行');
      expect(lines[1][1].tone, JingmaiDescTone.strong);
      expect(lines[1][1].text, '强化');
      expect(lines[1][2].tone, JingmaiDescTone.normal);
      expect(lines[1][2].text, '普通');
      expect(lines[2].single.text, '第五行');
    });

    test('handles custom color and reset', () {
      final lines = parseJingmaiDesc('前文#cB5B5B5说明#c后文');
      expect(lines.length, 1);
      expect(lines.first.length, 3);
      expect(lines.first[1].tone, JingmaiDescTone.custom);
      expect(lines.first[1].colorValue, 0xFFB5B5B5);
      expect(lines.first[2].tone, JingmaiDescTone.normal);
      expect(lines.first[2].text, '后文');
    });

    test('parses every node description without throwing', () {
      final data = _loadData();
      for (final sect in data.sects) {
        for (final sc in sect.schools) {
          for (final n in sc.nodes) {
            final lines = parseJingmaiDesc(n.desc);
            final joined = lines.expand((l) => l).map((s) => s.text).join();
            expect(joined.contains('#Y'), isFalse);
            expect(joined.contains('#r'), isFalse);
          }
        }
      }
    });
  });

  group('simulator', () {
    late JingmaiData data;
    late JingmaiSchool school;

    setUpAll(() {
      data = _loadData();
      school = data.sectById('1')!.schools.first;
    });

    test('level 175 allows all nine qyd and bonus activations', () {
      final sim = JingmaiSimulator(school: school, level: 175);
      expect(sim.qydTotal, 9);
      expect(sim.remainingQyd, 9);
      expect(sim.extraActive, isTrue);
      expect(sim.titleActive, isTrue);

      final row1 = sim.nextCandidates;
      expect(row1.map((n) => n.col).toList(), [1, 2, 3]);

      final col2 = school.selectableAt(1, 2)!;
      expect(sim.select(col2), isTrue);
      expect(sim.selectedCount, 1);
      expect(sim.usedQyd, 1);
      expect(sim.remainingQyd, 8);
      expect(sim.isSelected(col2), isTrue);

      final next = sim.nextCandidates;
      expect(next.map((n) => n.col).toList(), [1, 2, 3]);
      final row2col3 = school.selectableAt(2, 3)!;
      expect(sim.canSelect(row2col3), isTrue);
      expect(sim.select(row2col3), isTrue);
      expect(sim.selectedCount, 2);
      expect(sim.selectedColAt(1), 2);
      expect(sim.selectedColAt(2), 3);

      final row3 = sim.nextCandidates;
      expect(row3.map((n) => n.col).toList(), [2, 3]);
      expect(sim.canSelect(school.selectableAt(3, 1)!), isFalse);
      expect(sim.select(school.selectableAt(3, 1)!), isFalse);

      // Replacing an earlier row drops deeper picks and enforces adjacency.
      final row1col1 = school.selectableAt(1, 1)!;
      expect(sim.select(row1col1), isTrue);
      expect(sim.selectedCount, 1);
      expect(sim.deepestRow, 1);
      expect(sim.nextCandidates.map((n) => n.col).toList(), [1, 2]);
    });

    test('full path uses all nine qyd and keeps bonus rules', () {
      final sim = JingmaiSimulator(school: school, level: 175);
      sim.select(school.selectableAt(1, 2)!);
      sim.select(school.selectableAt(2, 2)!);
      sim.select(school.selectableAt(3, 2)!);
      sim.select(school.selectableAt(4, 2)!);
      sim.select(school.selectableAt(5, 2)!);
      sim.select(school.selectableAt(6, 2)!);
      expect(sim.selectedCount, 6);
      expect(sim.remainingQyd, 3);

      final row7 = school.selectableAt(7, 2)!;
      expect(sim.canSelect(row7), isTrue);
      expect(sim.select(row7), isTrue);
      expect(sim.selectedCount, 7);
      expect(sim.usedQyd, 9);
      expect(sim.remainingQyd, 0);
      expect(sim.nextCandidates, isEmpty);
      expect(sim.extraActive, isTrue);
      expect(sim.titleActive, isTrue);
      final extra = school.bonusNodes.firstWhere((n) => n.isExtraRow);
      final title = school.bonusNodes.firstWhere((n) => n.isTitleRow);
      expect(sim.isBonusActive(extra), isTrue);
      expect(sim.isBonusActive(title), isTrue);
    });

    test('lower levels limit available qyd and trim selections', () {
      final sim = JingmaiSimulator(school: school, level: 69);
      expect(sim.qydTotal, 1);
      sim.select(school.selectableAt(1, 2)!);
      expect(sim.remainingQyd, 0);
      expect(sim.nextCandidates, isEmpty);
      expect(sim.extraActive, isFalse);
      expect(sim.titleActive, isFalse);

      sim.setLevel(89);
      expect(sim.qydTotal, 2);
      expect(sim.selectedCount, 1);
      expect(sim.nextCandidates.isNotEmpty, isTrue);
      final row2 = sim.nextCandidates.first;
      expect(sim.select(row2), isTrue);
      expect(sim.selectedCount, 2);
      expect(sim.remainingQyd, 0);

      sim.setLevel(68);
      expect(sim.level, 68);
      expect(sim.qydTotal, 0);
      expect(sim.selectedCount, 0);
      expect(sim.remainingQyd, 0);
      expect(sim.extraActive, isFalse);

      sim.setLevel(300);
      expect(sim.level, 175);
      sim.setLevel(0);
      expect(sim.level, 1);
    });

    test('reset clears selection', () {
      final sim = JingmaiSimulator(school: school, level: 175);
      sim.select(school.selectableAt(1, 2)!);
      sim.select(school.selectableAt(2, 2)!);
      sim.reset();
      expect(sim.selectedCount, 0);
      expect(sim.selectedNodes, isEmpty);
      expect(sim.deepestRow, 0);
    });
  });
}
