import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/paohuan.dart';
import 'package:mhxy_helper/core/storage.dart';
import 'package:mhxy_helper/state/app_controller.dart';
import 'package:mhxy_helper/theme/tokens.dart';
import 'package:mhxy_helper/widgets/chrome.dart';
import 'package:mhxy_helper/widgets/controller_scope.dart';

class _MemStorage extends ScriptStorage {
  final Map<String, String> memory = {};

  @override
  String? read(String key) => memory[key];

  @override
  void write(String key, String value) => memory[key] = value;
}

Future<void> _pumpWindow(WidgetTester tester, AppController ctrl) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ControllerScope(
      controller: ctrl,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const Scaffold(
          body: Center(
            child: SizedBox(width: 1280, height: 800, child: AppWindow()),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Finder _field(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(TextField),
);

String _textOf(WidgetTester tester, String key) {
  return tester.widget<Text>(find.byKey(ValueKey(key))).data ?? '';
}

String _fieldText(WidgetTester tester, String key) {
  return tester.widget<TextField>(_field(key)).controller?.text ?? '';
}

Future<void> _settleUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 260));
}

Future<void> _openPaohuan(WidgetTester tester) async {
  final card = find.byKey(const ValueKey('mini-tool-card-paohuan'));
  await tester.ensureVisible(card);
  await tester.pump(const Duration(milliseconds: 250));
  await tester.tap(card);
  await _settleUi(tester);
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 80));
  await tester.tap(finder);
  await _settleUi(tester);
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await tester.enterText(_field(key), text);
  await tester.pump();
}

Future<void> _flush(WidgetTester tester, AppController ctrl) async {
  await tester.pumpWidget(const SizedBox());
  ctrl.dispose();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group('Paohuan domain', () {
    test('catalogs match the three reference modes', () {
      expect(PaohuanCatalog.costFor(PaohuanMode.renwu).length, 32);
      expect(PaohuanCatalog.rewardFor(PaohuanMode.renwu).length, 5);
      expect(PaohuanCatalog.costFor(PaohuanMode.chong).length, 25);
      expect(PaohuanCatalog.rewardFor(PaohuanMode.chong).length, 6);
      expect(PaohuanCatalog.costFor(PaohuanMode.yu).length, 22);
      expect(PaohuanCatalog.rewardFor(PaohuanMode.yu).length, 4);

      final xunren = PaohuanCatalog.find(
        PaohuanMode.renwu,
        PaohuanDirection.cost,
        'xunren',
      )!;
      expect(xunren.name, '寻人');
      expect(xunren.allowNonePrice, isTrue);
      expect(
        PaohuanCatalog.find(PaohuanMode.renwu, PaohuanDirection.cost, 'xiao')!.defaultPrice,
        0.01,
      );
      expect(
        PaohuanCatalog.find(PaohuanMode.chong, PaohuanDirection.cost, 'meiguihua')!.name,
        '玫瑰花',
      );
      expect(
        PaohuanCatalog.find(PaohuanMode.renwu, PaohuanDirection.reward, 'zhanpo')!.name,
        '战魄',
      );
      expect(
        PaohuanCatalog.find(PaohuanMode.yu, PaohuanDirection.reward, 'shangguyupo')!.name,
        '上古玉魄',
      );
    });

    test('session totals apply fixed cost, rounding and counters', () {
      const session = PaohuanSession(
        mode: PaohuanMode.chong,
        huanNum: 5,
        entries: [
          PaohuanEntry(
            direction: PaohuanDirection.cost,
            itemKey: 'sanyao',
            name: '三药',
            qty: 2,
            unitPrice: 12.5,
          ),
          PaohuanEntry(
            direction: PaohuanDirection.reward,
            itemKey: 'zhizaozhinanshu',
            name: '制造指南书',
            qty: 1,
            unitPrice: 100,
          ),
          PaohuanEntry(
            direction: PaohuanDirection.cost,
            itemKey: 'xunren',
            name: '寻人',
            qty: 1,
            unitPrice: 0,
          ),
        ],
      );
      expect(session.costBase, 25);
      expect(session.fixedCost, 50);
      expect(session.costTotal, 75);
      expect(session.rewardTotal, 100);
      expect(session.netIncome, 25);
      expect(session.unpricedCount, 1);
      expect(session.recordedTaskCount, 3);

      final noHuan = session.copyWith(clearHuanNum: true);
      expect(noHuan.fixedCost, 0);
      expect(noHuan.costTotal, 25);
      expect(noHuan.netIncome, 75);

      final yu = session.copyWith(mode: PaohuanMode.yu, clearHuanNum: true);
      expect(yu.fixedCost, 0);
      expect(yu.costTotal, 25);
    });

    test('money formatting keeps up to two decimals without trailing zeros', () {
      expect(formatPaohuanAmount(10), '10');
      expect(formatPaohuanAmount(10.50), '10.5');
      expect(formatPaohuanAmount(0.01), '0.01');
      expect(formatPaohuanAmount(-7.50), '-7.5');
      expect(formatPaohuanAmount(roundPaohuanMoney(0.1 + 0.2)), '0.3');
      expect(formatPaohuanAmount(roundPaohuanMoney(10.006)), '10.01');
    });
  });

  group('PaohuanStore', () {
    test('records entries, remembers prices and persists active session', () {
      final storage = _MemStorage();
      final store = PaohuanStore(storage);
      expect(store.session.mode, PaohuanMode.renwu);
      expect(store.session.entries, isEmpty);
      expect(store.records, isEmpty);

      final sanyao = PaohuanCatalog.find(PaohuanMode.renwu, PaohuanDirection.cost, 'sanyao')!;
      final xiao = PaohuanCatalog.find(PaohuanMode.renwu, PaohuanDirection.cost, 'xiao')!;
      final xunren = PaohuanCatalog.find(PaohuanMode.renwu, PaohuanDirection.cost, 'xunren')!;

      expect(store.effectivePriceFor(xunren), 0);
      expect(store.effectivePriceFor(xiao), 0.01);
      expect(store.effectivePriceFor(sanyao), isNull);

      store.incrementOrAdd(PaohuanDirection.cost, sanyao, unitPrice: 12.5);
      expect(store.entryFor(PaohuanDirection.cost, 'sanyao')!.qty, 1);
      store.incrementEntry(PaohuanDirection.cost, sanyao);
      expect(store.entryFor(PaohuanDirection.cost, 'sanyao')!.qty, 2);
      expect(store.session.costBase, 25);
      expect(store.effectivePriceFor(sanyao), 12.5);

      store.upsertEntry(
        direction: PaohuanDirection.cost,
        def: xunren,
        qty: 2,
        unitPrice: 0,
        remark: '',
      );
      store.upsertEntry(
        direction: PaohuanDirection.cost,
        def: sanyao,
        qty: 3,
        unitPrice: 14.25,
        remark: ' 收购价 ',
      );
      final updated = store.entryFor(PaohuanDirection.cost, 'sanyao')!;
      expect(updated.qty, 3);
      expect(updated.remark, '收购价');
      expect(store.effectivePriceFor(sanyao), 14.25);
      expect(store.session.entries.length, 2);

      store.removeEntry(PaohuanDirection.cost, 'xunren');
      expect(store.session.entries.length, 1);

      final reloaded = PaohuanStore(storage);
      expect(reloaded.session.mode, PaohuanMode.renwu);
      expect(reloaded.entryFor(PaohuanDirection.cost, 'sanyao')!.qty, 3);
      expect(reloaded.effectivePriceFor(sanyao), 14.25);
      expect(reloaded.records, isEmpty);
    });

    test('settles into history, resets active session and keeps prices', () {
      final storage = _MemStorage();
      final store = PaohuanStore(storage);
      final sanyao = PaohuanCatalog.find(PaohuanMode.chong, PaohuanDirection.cost, 'sanyao')!;
      final xunren = PaohuanCatalog.find(PaohuanMode.chong, PaohuanDirection.cost, 'xunren')!;
      final xiulianguo =
          PaohuanCatalog.find(PaohuanMode.chong, PaohuanDirection.reward, 'xiulianguo')!;

      store.setMode(PaohuanMode.chong);
      store.setHuanNum(4);
      store.upsertEntry(
        direction: PaohuanDirection.cost,
        def: xunren,
        qty: 1,
        unitPrice: 0,
        remark: '',
      );
      store.upsertEntry(
        direction: PaohuanDirection.cost,
        def: sanyao,
        qty: 2,
        unitPrice: 10,
        remark: '',
      );
      store.upsertEntry(
        direction: PaohuanDirection.reward,
        def: xiulianguo,
        qty: 1,
        unitPrice: 80,
        remark: '',
      );
      expect(store.session.costBase, 20);
      expect(store.session.fixedCost, 40);
      expect(store.session.costTotal, 60);
      expect(store.session.netIncome, 20);

      final record = store.settle(remark: '  测试结算  ');
      expect(record.mode, PaohuanMode.chong);
      expect(record.huanNum, 4);
      expect(record.costTotal, 60);
      expect(record.netIncome, 20);
      expect(record.remark, '测试结算');
      expect(store.records.length, 1);
      expect(store.records.first.id, record.id);
      expect(store.session.mode, PaohuanMode.chong);
      expect(store.session.entries, isEmpty);
      expect(store.session.huanNum, isNull);
      expect(store.effectivePriceFor(sanyao), 10);
      expect(() => store.settle(), throwsStateError);

      final reloaded = PaohuanStore(storage);
      expect(reloaded.records.length, 1);
      expect(reloaded.records.first.remark, '测试结算');
      expect(reloaded.records.first.netIncome, 20);
      expect(reloaded.session.mode, PaohuanMode.chong);
      expect(reloaded.session.entries, isEmpty);
      expect(reloaded.effectivePriceFor(sanyao), 10);
    });

    test('recovers from corrupted storage and drops invalid entries', () {
      final storage = _MemStorage();
      storage.write(PaohuanStore.storageKey, '{not-json');
      final fallback = PaohuanStore(storage);
      expect(fallback.session.mode, PaohuanMode.renwu);
      expect(fallback.session.entries, isEmpty);
      expect(fallback.records, isEmpty);
      expect(fallback.prices, isEmpty);

      storage.write(
        PaohuanStore.storageKey,
        jsonEncode({
          'session': {
            'mode': 'RENWU',
            'huanNum': 0,
            'entries': [
              {'direction': 'COST', 'itemKey': 'sanyao', 'qty': 2, 'unitPrice': 5},
              {'direction': 'COST', 'itemKey': 'not-real', 'qty': 1, 'unitPrice': 3},
              {'direction': 'REWARD', 'itemKey': 'zhizaozhinanshu', 'qty': 0, 'unitPrice': 10},
            ],
          },
          'prices': {'sanyao': 5, 'bad': 'x'},
        }),
      );
      final recovered = PaohuanStore(storage);
      expect(recovered.session.mode, PaohuanMode.renwu);
      expect(recovered.session.huanNum, isNull);
      expect(recovered.session.entries.length, 1);
      expect(recovered.session.entries.first.itemKey, 'sanyao');
      expect(recovered.session.entries.first.qty, 2);
      expect(recovered.session.costBase, 10);
      expect(recovered.prices, {'sanyao': 5.0});
    });
  });

  testWidgets('full recording flow supports edit, price memory, mode switch and chong settlement',
      (tester) async {
    final storage = _MemStorage();
    var ctrl = AppController(storage: storage);
    await _pumpWindow(tester, ctrl);
    await _openPaohuan(tester);

    expect(find.byKey(const ValueKey('tool-paohuan')), findsOneWidget);
    expect(find.text('跑环记录'), findsOneWidget);
    expect(_textOf(tester, 'ring-total-reward'), '0');
    expect(_textOf(tester, 'ring-total-cost'), '0');
    expect(find.text('还没有记录，点上方格子 +1'), findsOneWidget);
    expect(find.text('还没有结算记录'), findsOneWidget);

    await _tapKey(tester, 'ring-end-button');
    expect(find.textContaining('还没有记一笔'), findsOneWidget);

    await _tapKey(tester, 'ring-cost-cell-xunren');
    expect(find.byKey(const ValueKey('ring-cost-cell-xunren')), findsOneWidget);
    expect(find.byKey(const ValueKey('ring-cost-cell-sanyao')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('ring-cost-cell-sanyao')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('ring-reward-cell-zhizaozhinanshu')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('ring-cost-cell-xunren')),
        matching: find.byType(Image),
      ),
      findsNothing,
    );
    await _tapKey(tester, 'ring-cost-cell-xunren');
    expect(_textOf(tester, 'ring-total-cost'), '0');
    expect(find.byKey(const ValueKey('ring-detail-cost-xunren')), findsOneWidget);
    expect(find.text('×2'), findsWidgets);

    await _tapKey(tester, 'ring-cost-cell-sanyao');
    expect(find.text('记录 — 三药'), findsOneWidget);
    await _enter(tester, 'ring-edit-qty', '0');
    await _enter(tester, 'ring-edit-price', '1.234');
    await _tapKey(tester, 'ring-edit-save');
    expect(find.text('数量需为 1~999999 的整数'), findsOneWidget);

    await _enter(tester, 'ring-edit-qty', '2');
    await _tapKey(tester, 'ring-edit-save');
    expect(find.text('单价格式不正确，最多保留两位小数'), findsOneWidget);

    await _enter(tester, 'ring-edit-price', '12.5');
    await _enter(tester, 'ring-edit-remark', '跨服');
    await _tapKey(tester, 'ring-edit-save');
    expect(find.text('记录 — 三药'), findsNothing);
    expect(_textOf(tester, 'ring-total-cost'), '25');
    expect(find.text('12.5万'), findsWidgets);
    expect(find.textContaining('备注：跨服'), findsOneWidget);

    await _tapKey(tester, 'ring-reward-cell-zhizaozhinanshu');
    expect(find.text('记录 — 制造指南书'), findsOneWidget);
    await _enter(tester, 'ring-edit-qty', '1');
    await _enter(tester, 'ring-edit-price', '100');
    await _tapKey(tester, 'ring-edit-save');
    expect(_textOf(tester, 'ring-total-reward'), '100');
    expect(_textOf(tester, 'ring-total-cost'), '25');

    await _tapKey(tester, 'ring-cost-cell-sanyao');
    expect(_textOf(tester, 'ring-total-cost'), '37.5');

    await _tapKey(tester, 'ring-detail-cost-sanyao');
    expect(find.text('编辑 — 三药'), findsOneWidget);
    expect(_fieldText(tester, 'ring-edit-qty'), '3');
    expect(_fieldText(tester, 'ring-edit-price'), '12.5');
    expect(_fieldText(tester, 'ring-edit-remark'), '跨服');
    await _tapKey(tester, 'ring-edit-delete');
    expect(_textOf(tester, 'ring-total-cost'), '0');
    expect(find.byKey(const ValueKey('ring-detail-cost-sanyao')), findsNothing);

    await _tapKey(tester, 'ring-cost-cell-sanyao');
    expect(find.text('记录 — 三药'), findsNothing);
    expect(_textOf(tester, 'ring-total-cost'), '12.5');

    await _tapKey(tester, 'ring-mode-chong');
    expect(find.text('切换模式会清空当前记录'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await _settleUi(tester);
    expect(find.text('切换模式会清空当前记录'), findsNothing);
    expect(_textOf(tester, 'ring-total-cost'), '12.5');

    await _tapKey(tester, 'ring-mode-chong');
    await tester.tap(find.text('清空并切换'));
    await _settleUi(tester);
    expect(_textOf(tester, 'ring-total-reward'), '0');
    expect(_textOf(tester, 'ring-total-cost'), '0');
    expect(find.byKey(const ValueKey('ring-detail-cost-xunren')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('ring-reward-cell-xiulianguo')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );

    await _tapKey(tester, 'ring-cost-cell-sanyao');
    expect(_textOf(tester, 'ring-total-cost'), '12.5');
    await _tapKey(tester, 'ring-cost-cell-xunren');
    expect(_textOf(tester, 'ring-total-cost'), '12.5');
    await _enter(tester, 'ring-huan-num', '3');
    expect(find.text('未含固定'), findsOneWidget);
    expect(_textOf(tester, 'ring-total-cost'), '12.5');

    await _tapKey(tester, 'ring-reward-cell-xiulianguo');
    await _enter(tester, 'ring-edit-qty', '1');
    await _enter(tester, 'ring-edit-price', '50');
    await _tapKey(tester, 'ring-edit-save');
    expect(_textOf(tester, 'ring-total-reward'), '50');

    await _tapKey(tester, 'ring-end-button');
    expect(find.byKey(const ValueKey('ring-settle-dialog')), findsOneWidget);
    expect(_textOf(tester, 'ring-settle-reward'), '50');
    expect(_textOf(tester, 'ring-settle-cost'), '42.5');
    expect(_textOf(tester, 'ring-settle-net'), '7.5');
    expect(find.textContaining('3 环 × 10 万/环'), findsOneWidget);
    expect(find.textContaining('1 项未填单价'), findsOneWidget);
    await _enter(tester, 'ring-settle-remark', '测试结算');
    await _tapKey(tester, 'ring-settle-confirm');
    expect(find.byKey(const ValueKey('ring-settle-dialog')), findsNothing);
    expect(find.textContaining('净收益 7.5 万'), findsOneWidget);
    expect(_fieldText(tester, 'ring-huan-num'), '');
    expect(_textOf(tester, 'ring-total-reward'), '0');
    expect(_textOf(tester, 'ring-total-cost'), '0');
    expect(find.byKey(const ValueKey('ring-detail-cost-sanyao')), findsNothing);
    expect(find.text('1 条'), findsOneWidget);
    expect(find.textContaining('备注：测试结算'), findsOneWidget);
    expect(find.text('7.5万'), findsOneWidget);

    await _flush(tester, ctrl);

    ctrl = AppController(storage: storage);
    await _pumpWindow(tester, ctrl);
    await _openPaohuan(tester);
    expect(find.text('1 条'), findsOneWidget);
    expect(find.textContaining('备注：测试结算'), findsOneWidget);
    expect(find.text('7.5万'), findsOneWidget);
    expect(find.text('未含固定'), findsOneWidget);
    expect(find.text('还没有记录，点上方格子 +1'), findsOneWidget);
    await _tapKey(tester, 'ring-cost-cell-sanyao');
    expect(_textOf(tester, 'ring-total-cost'), '12.5');

    await _flush(tester, ctrl);
  });

  testWidgets('mini mode shares recording state, hides history and can settle', (tester) async {
    final ctrl = AppController(storage: _MemStorage());
    await _pumpWindow(tester, ctrl);
    await _openPaohuan(tester);

    await _tapKey(tester, 'ring-cost-cell-xunren');
    await _tapKey(tester, 'ring-mini-toggle');
    expect(find.byKey(const ValueKey('ring-mini-shell')), findsOneWidget);
    expect(find.text('跑环小窗'), findsOneWidget);
    expect(find.text('跑环记录'), findsNothing);
    expect(find.text('历史记录'), findsNothing);
    expect(find.byKey(const ValueKey('ring-mini-toggle')), findsOneWidget);
    expect(find.text('×1'), findsWidgets);

    await _tapKey(tester, 'ring-cost-cell-sanyao');
    await _enter(tester, 'ring-edit-price', '10');
    await _tapKey(tester, 'ring-edit-save');
    expect(_textOf(tester, 'ring-total-cost'), '10');
    expect(find.byKey(const ValueKey('ring-detail-cost-sanyao')), findsOneWidget);

    await _tapKey(tester, 'tool-modal-close');
    expect(find.byKey(const ValueKey('tool-paohuan')), findsNothing);
    await _openPaohuan(tester);
    expect(find.byKey(const ValueKey('ring-mini-shell')), findsNothing);
    expect(_textOf(tester, 'ring-total-cost'), '10');
    expect(find.byKey(const ValueKey('ring-detail-cost-xunren')), findsOneWidget);

    await _tapKey(tester, 'ring-mini-toggle');
    await _tapKey(tester, 'ring-end-button');
    expect(_textOf(tester, 'ring-settle-reward'), '0');
    expect(_textOf(tester, 'ring-settle-cost'), '10');
    expect(_textOf(tester, 'ring-settle-net'), '-10');
    await _tapKey(tester, 'ring-settle-confirm');
    expect(find.byKey(const ValueKey('ring-settle-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('ring-mini-shell')), findsOneWidget);
    expect(_textOf(tester, 'ring-total-cost'), '0');
    expect(find.textContaining('净收益 -10 万'), findsOneWidget);

    await _tapKey(tester, 'ring-mini-toggle');
    expect(find.byKey(const ValueKey('ring-mini-shell')), findsNothing);
    expect(find.text('1 条'), findsOneWidget);
    expect(find.text('-10万'), findsOneWidget);

    await _flush(tester, ctrl);
  });

  testWidgets('yu mode tracks cost task count and settles without huan input', (tester) async {
    final ctrl = AppController(storage: _MemStorage());
    await _pumpWindow(tester, ctrl);
    await _openPaohuan(tester);

    await _tapKey(tester, 'ring-mode-yu');
    expect(find.byKey(const ValueKey('ring-huan-num')), findsNothing);
    expect(_textOf(tester, 'ring-task-count'), '已记 0 个任务');

    await _tapKey(tester, 'ring-cost-cell-zhandou');
    expect(_textOf(tester, 'ring-task-count'), '已记 1 个任务');
    await _tapKey(tester, 'ring-cost-cell-zhandou');
    expect(_textOf(tester, 'ring-task-count'), '已记 2 个任务');
    expect(_textOf(tester, 'ring-total-cost'), '0');

    await _tapKey(tester, 'ring-reward-cell-wuselingchen');
    await _enter(tester, 'ring-edit-price', '80');
    await _tapKey(tester, 'ring-edit-save');
    expect(_textOf(tester, 'ring-total-reward'), '80');

    await _tapKey(tester, 'ring-end-button');
    expect(find.byKey(const ValueKey('ring-settle-dialog')), findsOneWidget);
    expect(_textOf(tester, 'ring-settle-reward'), '80');
    expect(_textOf(tester, 'ring-settle-cost'), '0');
    expect(_textOf(tester, 'ring-settle-net'), '80');
    expect(find.byKey(const ValueKey('ring-settle-fixed')), findsNothing);
    await _tapKey(tester, 'ring-settle-confirm');
    expect(_textOf(tester, 'ring-task-count'), '已记 0 个任务');
    expect(_textOf(tester, 'ring-total-reward'), '0');
    expect(find.text('80万'), findsWidgets);
    expect(find.byKey(const ValueKey('ring-huan-num')), findsNothing);
    expect(find.text('1 条'), findsOneWidget);

    await _flush(tester, ctrl);
  });
}
