import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/tool_calc.dart';

void main() {
  group('material counts and stamina', () {
    test('gem base-2 growth with high-level extra materials', () {
      expect(materialCount(CalcKind.gem, 2), 2);
      expect(materialCount(CalcKind.gem, 7), 64);
      expect(materialCount(CalcKind.gem, 11), 1024);
      expect(materialCount(CalcKind.gem, 12), 2100);
      expect(materialCount(CalcKind.gem, 20), 2392444);

      expect(materialStamina(CalcKind.gem, 2), 10);
      expect(materialStamina(CalcKind.gem, 7), 1200);
      expect(materialStamina(CalcKind.gem, 11), 20360);
      expect(materialStamina(CalcKind.gem, 12), 41700);
      expect(materialStamina(CalcKind.gem, 20), 47554810);

      expect(materialLines(CalcKind.gem, 12), ['2 个 11 级宝石', '1 个 3 级宝石', '1 个 5 级宝石', '1 个 6 级宝石']);
    });

    test('xinghui base-3 growth with high-level extra materials', () {
      expect(materialCount(CalcKind.xinghui, 2), 3);
      expect(materialCount(CalcKind.xinghui, 6), 243);
      expect(materialCount(CalcKind.xinghui, 9), 6642);
      expect(materialCount(CalcKind.xinghui, 11), 69336);

      expect(materialStamina(CalcKind.xinghui, 2), 60);
      expect(materialStamina(CalcKind.xinghui, 6), 9000);
      expect(materialStamina(CalcKind.xinghui, 9), 248820);
      expect(materialStamina(CalcKind.xinghui, 11), 2598060);

      expect(materialLines(CalcKind.xinghui, 9), ['3 个 8 级星辉石', '1 个 5 级星辉石']);
    });

    test('wuse fibonacci growth', () {
      expect(materialCount(CalcKind.wuse, 2), 2);
      expect(materialCount(CalcKind.wuse, 3), 5);
      expect(materialCount(CalcKind.wuse, 8), 408);
      expect(materialCount(CalcKind.wuse, 15), 195025);

      expect(materialStamina(CalcKind.wuse, 2), 60);
      expect(materialStamina(CalcKind.wuse, 3), 210);
      expect(materialStamina(CalcKind.wuse, 8), 23280);
      expect(materialStamina(CalcKind.wuse, 15), 11199330);

      expect(materialLines(CalcKind.wuse, 2), ['2 个 1 级五色灵尘']);
      expect(materialLines(CalcKind.wuse, 3), ['2 个 2 级五色灵尘', '1 个 1 级五色灵尘']);
    });
  });

  group('computeCalcRows', () {
    test('gem rows match reference cost and cny values', () {
      final rows = computeCalcRows(
        CalcKind.gem,
        unitPrice: 100000,
        cbgRatio: 200,
        includeStamina: true,
        staminaPrice: 1000,
      );
      expect(rows.length, 19);
      CalcRow at(int level) => rows.firstWhere((r) => r.level == level);

      expect(at(2).costLabel, '20.1万');
      expect(at(2).cnyLabel, '1.34');
      expect(at(7).costLabel, '652万');
      expect(at(7).cnyLabel, '43.47');
      expect(at(11).costLabel, '1.04亿');
      expect(at(11).cnyLabel, '696.24');
      expect(at(12).costLabel, '2.14亿');
      expect(at(12).cnyLabel, '1427.8');
      expect(at(15).costLabel, '22.15亿');
      expect(at(15).cnyLabel, '1.48万');
      expect(at(20).costLabel, '2440亿');
      expect(at(20).cnyLabel, '162.67万');
    });

    test('xinghui and wuse rows match reference values', () {
      final xinghui = computeCalcRows(
        CalcKind.xinghui,
        unitPrice: 150000,
        cbgRatio: 200,
        includeStamina: true,
        staminaPrice: 1000,
      );
      expect(xinghui.length, 10);
      expect(xinghui.first.level, 2);
      expect(xinghui.last.level, 11);
      expect(xinghui.first.costLabel, '45.6万');
      expect(xinghui.first.cnyLabel, '3.04');
      expect(xinghui.firstWhere((r) => r.level == 9).costLabel, '10.21亿');
      expect(xinghui.last.costLabel, '106.6亿');
      expect(xinghui.last.cnyLabel, '7.11万');

      final wuse = computeCalcRows(
        CalcKind.wuse,
        unitPrice: 400000,
        cbgRatio: 200,
        includeStamina: true,
        staminaPrice: 1000,
      );
      expect(wuse.length, 14);
      expect(wuse.first.level, 2);
      expect(wuse.last.level, 15);
      expect(wuse.first.costLabel, '80.6万');
      expect(wuse.first.cnyLabel, '5.37');
      expect(wuse.firstWhere((r) => r.level == 3).costLabel, '202.1万');
      expect(wuse.firstWhere((r) => r.level == 8).costLabel, '1.66亿');
      expect(wuse.last.costLabel, '791.3亿');
      expect(wuse.last.cnyLabel, '52.75万');
    });

    test('stamina toggle and cbg ratio scaling', () {
      final withoutStamina = computeCalcRows(
        CalcKind.gem,
        unitPrice: 100000,
        cbgRatio: 200,
        includeStamina: false,
        staminaPrice: 1000,
      );
      final level2 = withoutStamina.first;
      expect(level2.level, 2);
      expect(level2.count, 2);
      expect(level2.stamina, 10);
      expect(level2.costLabel, '20万');
      expect(level2.cnyLabel, '1.33');

      final scaled = computeCalcRows(
        CalcKind.gem,
        unitPrice: 100000,
        cbgRatio: 400,
        includeStamina: true,
        staminaPrice: 1000,
      );
      expect(scaled.first.costLabel, '20.1万');
      expect(scaled.first.cnyLabel, '2.68');
    });
  });

  group('formatting', () {
    test('formatLiang trims zeros and picks unit', () {
      expect(formatLiang(0), '0万');
      expect(formatLiang(201000), '20.1万');
      expect(formatLiang(100000000), '1亿');
      expect(formatLiang(104000000), '1.04亿');
      expect(formatLiang(double.nan), '0万');
    });

    test('formatCny trims zeros and promotes to wan', () {
      expect(formatCny(0), '0');
      expect(formatCny(5.37), '5.37');
      expect(formatCny(14800), '1.48万');
      expect(formatCny(1626700), '162.67万');
      expect(formatCny(double.nan), '0');
    });
  });
}
