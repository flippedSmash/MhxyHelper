import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/storage.dart';
import 'package:mhxy_helper/core/yecha.dart';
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

String _spriteAsset(WidgetTester tester, String key) {
  final image = tester.widget<Image>(
    find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(Image),
    ),
  );
  return (image.image as AssetImage).assetName;
}

bool _spriteHasTint(WidgetTester tester, String key) {
  return find
      .descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(ColorFiltered),
      )
      .evaluate()
      .isNotEmpty;
}

Future<void> _settleUi(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 260));
}

Future<void> _openYecha(WidgetTester tester) async {
  final card = find.byKey(const ValueKey('mini-tool-card-yecha'));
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
  group('Yecha domain', () {
    test('catalog covers wannian, longgui and huahun rewards', () {
      expect(YechaCatalog.wannianOptions.length, 7);
      expect(YechaCatalog.longguiOptions.length, 5);
      expect(YechaCatalog.all.length, 12);
      expect(
        YechaCatalog.wannianOptions.take(2).map((o) => o.key),
        ['wannian_kongche', 'wannian_huahun'],
      );
      final kongche = YechaCatalog.byKey('wannian_kongche')!;
      expect(kongche.name, '空车');
      expect(kongche.rewardDesc, '经验');
      expect(kongche.priceKeys, isEmpty);
      expect(kongche.estimate(yechaDefaultPrices), 0);
      expect(kongche.listName, '空车');
      final kongcheStore = YechaStore(_MemStorage());
      final kongcheEntry = kongcheStore.addEntry(
        dateKey: '2026-12-23',
        option: kongche,
      );
      expect(kongcheEntry.suggestedPrice, 0);
      expect(kongcheEntry.earnings, 0);
      expect(kongcheStore.totalFor('2026-12-23'), 0);
      expect(
        YechaCatalog.all
            .where((option) => option.name.contains('画魂'))
            .map((o) => o.key),
        ['wannian_huahun'],
      );
      expect(YechaCatalog.huahunKey, 'wannian_huahun');
      expect(yechaPriceLabel('huahun'), '画魂现金');
      expect(yechaPriceDefs.any((def) => def.key == 'huahun'), isTrue);

      final youling = YechaCatalog.byKey('wannian_youling')!;
      expect(youling.isHidden, isTrue);
      expect(youling.isHuahun, isFalse);
      expect(youling.estimate(yechaDefaultPrices), 225);
      expect(youling.rewardDesc, '魔兽要诀 ×5');

      final yeluocha = YechaCatalog.byKey('wannian_yeluocha')!;
      expect(yeluocha.estimate(yechaDefaultPrices), 150);
      expect(yeluocha.rewardDesc, '1-4级随机宝石 ×5');
      expect(
        YechaCatalog.byKey('wannian_yanmoshen')!.estimate(yechaDefaultPrices),
        75,
      );
      expect(
        YechaCatalog.byKey('wannian_guijiang')!.estimate(yechaDefaultPrices),
        90,
      );
      expect(
        YechaCatalog.byKey('wannian_xixuegui')!.estimate(yechaDefaultPrices),
        90,
      );

      final huahun = YechaCatalog.byKey('wannian_huahun')!;
      expect(huahun.isHuahun, isTrue);
      expect(huahun.category, YechaCategory.wannian);
      expect(huahun.rewardDesc, '现金 ×5');
      expect(huahun.priceKeys, ['huahun']);
      expect(huahun.estimate(yechaDefaultPrices), 2.5);
      expect(huahun.listName, '画魂');
      expect(
        YechaCatalog.longguiOptions.every((option) => !option.isHuahun),
        isTrue,
      );

      expect(
        YechaCatalog.byKey('longgui_1')!.estimate(yechaDefaultPrices),
        17.5,
      );
      expect(YechaCatalog.byKey('longgui_2')!.estimate(yechaDefaultPrices), 75);
      final three = YechaCatalog.byKey('longgui_3')!;
      expect(three.estimate(yechaDefaultPrices), 110);
      expect(three.goldTurtles, 3);
      expect(three.tierLabel, '三黄');
      final four = YechaCatalog.byKey('longgui_4')!;
      expect(four.estimate(yechaDefaultPrices), 46.67);
      expect(four.goldTurtles, 4);
      expect(four.tierLabel, '四黄');
      expect(four.tierHint, '差一步美满');
      final five = YechaCatalog.byKey('longgui_5')!;
      expect(five.estimate(yechaDefaultPrices), 281.25);
      expect(five.isGod, isTrue);
      expect(five.listName, '携宝龙龟 5只及以上');

      expect(formatYechaAmount(0), '0');
      expect(formatYechaAmount(225), '225');
      expect(formatYechaAmount(17.5), '17.5');
      expect(formatYechaAmount(46.67), '46.67');
      expect(yechaDateKey(DateTime(2026, 3, 5)), '2026-03-05');
      expect(yechaPreviousDateKey('2026-03-01'), '2026-02-28');
      expect(yechaShortDate('2026-12-23'), '12-23');
      expect(yechaParseDateKey('2026-02-30'), isNull);

      expect(yechaTimeLabel(0), '--:--');
      expect(
        yechaTimeLabel(DateTime(2026, 12, 23, 9, 7).millisecondsSinceEpoch),
        '09:07',
      );
      expect(yechaMonthBefore(DateTime(2026, 12, 23)), DateTime(2026, 11, 23));
      expect(yechaMonthBefore(DateTime(2026, 3, 31)), DateTime(2026, 2, 28));
      expect(yechaMonthBefore(DateTime(2026, 1, 15)), DateTime(2025, 12, 15));
      expect(yechaSelectableStartKey(DateTime(2026, 12, 23)), '2026-11-23');
    });

    test('store persists days, prices, edits and survives corrupt payloads', () {
      final storage = _MemStorage();
      final store = YechaStore(storage);
      const today = '2026-12-23';
      final youling = YechaCatalog.byKey('wannian_youling')!;
      final five = YechaCatalog.byKey('longgui_5')!;

      final first = store.addEntry(dateKey: today, option: youling);
      expect(first.suggestedPrice, 225);
      expect(first.earnings, 225);
      expect(first.createdAt, greaterThan(0));
      expect(store.dateKeys, [today]);
      expect(store.dayFor(today)!.isSaved, isFalse);

      store.updatePrices({'shoujue': 50, 'unknown': 999, 'gem1': -3});
      expect(store.priceOf('shoujue'), 50);
      expect(store.priceOf('gem1'), 5);
      final second = store.addEntry(
        dateKey: today,
        option: youling,
        earnings: 52.5,
      );
      expect(second.suggestedPrice, 250);
      expect(second.earnings, 52.5);
      expect(store.entriesFor(today).first.id, second.id);
      expect(store.entriesFor(today).last.id, first.id);
      expect(store.totalFor(today), 277.5);

      expect(store.saveDay(today), isTrue);
      expect(store.dayFor(today)!.isSaved, isTrue);
      expect(store.updateEarnings(today, second.id, 70), isTrue);
      expect(store.totalFor(today), 295);
      expect(store.dayFor(today)!.isSaved, isFalse);

      store.addEntry(dateKey: '2026-12-22', option: five);
      expect(store.dateKeys, [today, '2026-12-22']);

      final restored = YechaStore(storage);
      expect(restored.priceOf('shoujue'), 50);
      expect(restored.dateKeys, [today, '2026-12-22']);
      expect(restored.totalFor(today), 295);
      expect(restored.entriesFor(today).first.earnings, 70);
      expect(restored.entriesFor(today).last.suggestedPrice, 225);
      expect(restored.entriesFor(today).last.createdAt, first.createdAt);

      expect(restored.removeEntry(today, second.id), isTrue);
      expect(restored.totalFor(today), 225);
      expect(restored.totalFor('2026-12-22'), 287.5);
      expect(restored.removeEntry(today, 'missing'), isFalse);

      storage.write(YechaStore.storageKey, '{oops');
      final corrupted = YechaStore(storage);
      expect(corrupted.dateKeys, isEmpty);
      expect(corrupted.priceOf('shoujue'), 45);

      storage.write(
        YechaStore.storageKey,
        '{"version":1,"prices":{"shoujue":"bad","wubao":100},"days":['
        '{"date":"bad","entries":[]},'
        '{"date":"2026-12-21","entries":[{"optionKey":"nope"},{"optionKey":"wannian_youling","earnings":10}]}'
        ']}',
      );
      final tolerant = YechaStore(storage);
      expect(tolerant.priceOf('shoujue'), 45);
      expect(tolerant.priceOf('wubao'), 100);
      expect(tolerant.dateKeys, ['2026-12-21']);
      expect(tolerant.entriesFor('2026-12-21').single.earnings, 50);
      expect(tolerant.entriesFor('2026-12-21').single.createdAt, 0);

      storage.write(
        YechaStore.storageKey,
        '{"version":2,"days":[{"date":"2026-12-21","entries":['
        '{"id":"yc_v2","optionKey":"wannian_youling","suggestedPrice":225,"earnings":230,"createdAt":123}'
        ']}]}',
      );
      final v2 = YechaStore(storage);
      final v2Entry = v2.entriesFor('2026-12-21').single;
      expect(v2Entry.suggestedPrice, 225);
      expect(v2Entry.earnings, 230);
      expect(v2Entry.createdAt, 123);
      v2.updateEarnings('2026-12-21', 'yc_v2', 230);
      expect(storage.memory[YechaStore.storageKey], contains('"version":2'));
    });

    test(
      'huahun day price propagates, persists and combo markers flag streaks',
      () {
        final storage = _MemStorage();
        final store = YechaStore(storage);
        const today = '2026-12-23';
        const other = '2026-12-22';
        final huahun = YechaCatalog.byKey('wannian_huahun')!;
        final five = YechaCatalog.byKey('longgui_5')!;
        expect(store.priceOf('huahun'), 0.5);
        expect(huahun.estimate(store.prices), 2.5);

        final h1 = store.addEntry(dateKey: today, option: huahun);
        expect(h1.suggestedPrice, 2.5);
        expect(h1.earnings, 2.5);
        expect(h1.edited, isFalse);
        final h2 = store.addEntry(dateKey: today, option: huahun);
        expect(yechaHuahunStreak(store.entriesFor(today)), 2);
        final otherEntry = store.addEntry(dateKey: today, option: five);
        expect(yechaHuahunStreak(store.entriesFor(today)), 0);
        expect(store.dayFor(today)!.huahunCount, 2);
        expect(store.dayFor(today)!.huahunPrice, isNull);

        expect(store.updateEarnings(today, h1.id, 3), isTrue);
        expect(store.dayFor(today)!.huahunPrice, 3);
        for (final item
            in store
                .entriesFor(today)
                .where((e) => e.optionKey == huahun.key)) {
          expect(item.earnings, 3);
          expect(item.suggestedPrice, 3);
          expect(item.edited, isTrue);
        }
        final untouched = store
            .entriesFor(today)
            .firstWhere((e) => e.id == otherEntry.id);
        expect(untouched.earnings, 281.25);
        expect(untouched.edited, isFalse);

        final h3 = store.addEntry(dateKey: today, option: huahun);
        expect(h3.earnings, 3);
        expect(h3.suggestedPrice, 3);
        expect(h3.edited, isFalse);
        expect(store.dayFor(today)!.huahunCount, 3);
        expect(store.totalFor(today), 290.25);

        final isolated = store.addEntry(dateKey: other, option: huahun);
        expect(isolated.suggestedPrice, 2.5);
        expect(isolated.earnings, 2.5);
        expect(store.dayFor(other)!.huahunPrice, isNull);
        expect(store.dayFor(other)!.huahunCount, 1);

        final restored = YechaStore(storage);
        expect(restored.dayFor(today)!.huahunPrice, 3);
        expect(restored.dayFor(today)!.huahunCount, 3);
        expect(
          restored.entriesFor(today).firstWhere((e) => e.id == h1.id).edited,
          isTrue,
        );
        expect(
          restored.entriesFor(today).firstWhere((e) => e.id == h2.id).edited,
          isTrue,
        );
        expect(
          restored.entriesFor(today).firstWhere((e) => e.id == h3.id).edited,
          isFalse,
        );
        final h4 = restored.addEntry(dateKey: today, option: huahun);
        expect(h4.earnings, 3);
        expect(restored.dayFor(other)!.huahunPrice, isNull);

        final weekReport = generateYechaReport(
          restored,
          today,
          period: YechaReportPeriod.week,
        );
        expect(weekReport.huahunCount, 5);
        expect(
          weekReport.options.firstWhere((o) => o.option.isHuahun).count,
          5,
        );
        expect(
          weekReport.options.firstWhere((o) => o.option.isHuahun).earnings,
          14.5,
        );

        YechaEntry make(String id, String optionKey) => YechaEntry(
          id: id,
          optionKey: optionKey,
          suggestedPrice: 0,
          earnings: 0,
          createdAt: 0,
        );
        final timeline = <String>[
          'h1',
          'h2',
          'h3',
          'h4',
          'h5',
          'h6',
          'h7',
          'h8',
          'h9',
          'h10',
          'g',
          'h11',
          'h12',
          'h13',
        ];
        final newestFirst = [
          for (final id in timeline.reversed)
            make(id, id == 'g' ? 'longgui_2' : 'wannian_huahun'),
        ];
        expect(yechaHuahunStreak(newestFirst), 3);
        expect(
          yechaHuahunStreak([
            make('g', 'longgui_2'),
            make('h', 'wannian_huahun'),
          ]),
          0,
        );
        expect(yechaHuahunComboMarkers(newestFirst), {
          'h3': 3,
          'h10': 10,
          'h13': 3,
        });
        expect(yechaHuahunComboMarkers([make('g', 'longgui_2')]), isEmpty);
        final longRun = [
          for (var i = 1; i <= 12; i++) make('r$i', 'wannian_huahun'),
        ].reversed.toList();
        expect(yechaHuahunComboMarkers(longRun), {
          'r3': 3,
          'r10': 10,
          'r11': 11,
          'r12': 12,
        });
        expect(yechaHuahunComboLabel(3), '三连击');
        expect(yechaHuahunComboLabel(10), '十连击');
        expect(yechaHuahunComboLabel(11), '十一连击');
        expect(yechaHuahunComboLabel(12), '十二连击');
        expect(yechaHuahunComboLabel(20), '二十连击');
        expect(yechaHuahunComboLabel(21), '二十一连击');
      },
    );

    test(
      'comparison boundaries praise above 20 percent and retain below half',
      () {
        final storage = _MemStorage();
        final store = YechaStore(storage);
        final option = YechaCatalog.byKey('longgui_5')!;
        store.addEntry(dateKey: '2026-12-22', option: option, earnings: 100);

        store.addEntry(dateKey: '2026-12-23', option: option, earnings: 120);
        var cmp = yechaCompareDay(store, '2026-12-23', todayKey: '2026-12-23');
        expect(cmp.hasPrevious, isTrue);
        expect(cmp.ratioLabel, '+20%');
        expect(cmp.isPraise, isFalse);
        expect(cmp.isDropHalf, isFalse);

        store.updateEarnings(
          '2026-12-23',
          store.entriesFor('2026-12-23').single.id,
          120.5,
        );
        cmp = yechaCompareDay(store, '2026-12-23', todayKey: '2026-12-23');
        expect(cmp.isPraise, isTrue);
        expect(cmp.isDropHalf, isFalse);
        expect(yechaPraiseMessage(cmp), contains('21%'));
        expect(yechaPraiseMessage(cmp), contains('手气爆棚'));

        store.updateEarnings(
          '2026-12-23',
          store.entriesFor('2026-12-23').single.id,
          50,
        );
        cmp = yechaCompareDay(store, '2026-12-23', todayKey: '2026-12-23');
        expect(cmp.isDropHalf, isFalse);
        store.updateEarnings(
          '2026-12-23',
          store.entriesFor('2026-12-23').single.id,
          49.5,
        );
        cmp = yechaCompareDay(store, '2026-12-23', todayKey: '2026-12-23');
        expect(cmp.isDropHalf, isTrue);
        expect(cmp.isPraise, isFalse);
        expect(yechaRetainMessage(cmp), contains('少了 51%'));
        expect(yechaRetainMessage(cmp), contains('别灰心'));

        final noPrevious = yechaCompareDay(
          store,
          '2026-12-20',
          todayKey: '2026-12-23',
        );
        expect(noPrevious.hasPrevious, isFalse);
        expect(noPrevious.ratioLabel, '暂无对比');
        expect(noPrevious.isPraise, isFalse);
        expect(noPrevious.isDropHalf, isFalse);
      },
    );

    test('daily and weekly reports aggregate by calendar range', () {
      final storage = _MemStorage();
      final store = YechaStore(storage);
      final youling = YechaCatalog.byKey('wannian_youling')!;
      final three = YechaCatalog.byKey('longgui_3')!;
      final four = YechaCatalog.byKey('longgui_4')!;
      final five = YechaCatalog.byKey('longgui_5')!;

      store.addEntry(dateKey: '2026-03-16', option: youling, earnings: 50);
      store.addEntry(dateKey: '2026-03-18', option: five, earnings: 60);
      store.addEntry(dateKey: '2026-03-18', option: four, earnings: 10);
      store.addEntry(dateKey: '2026-03-22', option: three, earnings: 22);
      store.addEntry(dateKey: '2026-03-23', option: youling, earnings: 45);
      store.addEntry(dateKey: '2026-02-28', option: five, earnings: 90);

      final day = generateYechaReport(
        store,
        '2026-03-18',
        period: YechaReportPeriod.day,
      );
      expect(day.title, '夜叉日报');
      expect(day.rangeLabel, '2026年3月18日');
      expect(day.startKey, '2026-03-18');
      expect(day.endKey, '2026-03-18');
      expect(day.totalEarnings, 70);
      expect(day.entryCount, 2);
      expect(day.activeDayCount, 1);
      expect(day.wannianCount, 0);
      expect(day.longguiCount, 2);
      expect(day.hiddenCount, 0);
      expect(day.turtle3Count, 0);
      expect(day.turtle4Count, 1);
      expect(day.turtle5Count, 1);
      expect(day.averagePerEntry, 35);
      expect(day.averagePerDay, 70);
      expect(day.days.map((d) => d.dateKey), ['2026-03-18']);
      expect(day.options.map((o) => o.option.key), ['longgui_5', 'longgui_4']);

      final week = generateYechaReport(
        store,
        '2026-03-18',
        period: YechaReportPeriod.week,
      );
      expect(week.title, '夜叉周报');
      expect(week.rangeLabel, '03-16 ~ 03-22');
      expect(week.startKey, '2026-03-16');
      expect(week.endKey, '2026-03-22');
      expect(week.totalEarnings, 142);
      expect(week.entryCount, 4);
      expect(week.activeDayCount, 3);
      expect(week.wannianCount, 1);
      expect(week.longguiCount, 3);
      expect(week.hiddenCount, 1);
      expect(week.turtle3Count, 1);
      expect(week.turtle4Count, 1);
      expect(week.turtle5Count, 1);
      expect(week.averagePerEntry, 35.5);
      expect(week.days.map((d) => d.dateKey), [
        '2026-03-16',
        '2026-03-18',
        '2026-03-22',
      ]);
      expect(week.options.map((o) => o.option.key), [
        'longgui_5',
        'wannian_youling',
        'longgui_3',
        'longgui_4',
      ]);

      final emptyDay = generateYechaReport(
        store,
        '2026-05-01',
        period: YechaReportPeriod.day,
      );
      expect(emptyDay.isEmpty, isTrue);
      expect(emptyDay.title, '夜叉日报');
      expect(emptyDay.totalEarnings, 0);
      expect(emptyDay.averagePerDay, 0);

      final empty = generateYechaReport(
        store,
        '2026-05-01',
        period: YechaReportPeriod.week,
      );
      expect(empty.isEmpty, isTrue);
      expect(empty.totalEarnings, 0);
      expect(empty.averagePerDay, 0);
    });
  });

  group('Yecha modal UI', () {
    testWidgets(
      'adds rewards, shows prices, edits earnings, saves and switches dates',
      (tester) async {
        final storage = _MemStorage();
        var ctrl = AppController(storage: storage);
        final todayKey = yechaTodayKey();
        final yesterdayKey = yechaPreviousDateKey(todayKey);
        ctrl.yechaStore.addEntry(
          dateKey: yesterdayKey,
          option: YechaCatalog.byKey('longgui_2')!,
        );
        await _pumpWindow(tester, ctrl);
        await _openYecha(tester);

        expect(find.byKey(const ValueKey('tool-yecha')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('tool-yecha')),
            matching: find.text('五开夜叉记录册'),
          ),
          findsOneWidget,
        );
        expect(find.byKey(ValueKey('yecha-date-$todayKey')), findsOneWidget);
        expect(
          find.byKey(ValueKey('yecha-date-$yesterdayKey')),
          findsOneWidget,
        );

        for (final key in [
          'wannian_kongche',
          'wannian_huahun',
          'wannian_youling',
          'wannian_yeluocha',
          'wannian_yanmoshen',
          'wannian_guijiang',
        ]) {
          expect(find.byKey(ValueKey('yecha-option-$key')), findsOneWidget);
        }
        final optionScrollable = find.descendant(
          of: find.byKey(const ValueKey('yecha-option-list')),
          matching: find.byType(Scrollable),
        );
        final lastOption = find.byKey(
          const ValueKey('yecha-option-wannian_xixuegui'),
        );
        await tester.scrollUntilVisible(
          lastOption,
          80,
          scrollable: optionScrollable,
        );
        expect(lastOption, findsOneWidget);
        await tester.drag(optionScrollable, const Offset(0, 600));
        await tester.pump();
        expect(_textOf(tester, 'yecha-estimate-wannian_kongche'), '约 0w');
        expect(_textOf(tester, 'yecha-estimate-wannian_youling'), '约 225w');
        expect(find.text('经验'), findsOneWidget);
        expect(_textOf(tester, 'yecha-estimate-wannian_yeluocha'), '约 150w');
        expect(_textOf(tester, 'yecha-estimate-wannian_huahun'), '约 2.5w');
        expect(_textOf(tester, 'yecha-huahun-count'), '0 次');
        expect(_textOf(tester, 'yecha-turtle3-count'), '0 次');
        expect(_textOf(tester, 'yecha-turtle4-count'), '0 次');
        expect(_textOf(tester, 'yecha-turtle5-count'), '0 次');
        for (final entry in {
          '三黄': 'yecha-turtle3-count',
          '四黄': 'yecha-turtle4-count',
          '五黄': 'yecha-turtle5-count',
        }.entries) {
          final labelRect = tester.getRect(find.text(entry.key));
          final valueRect = tester.getRect(find.byKey(ValueKey(entry.value)));
          expect(
            (labelRect.center.dx - valueRect.center.dx).abs(),
            lessThan(1.0),
          );
          expect(valueRect.top, greaterThan(labelRect.top));
        }
        expect(
          find.byKey(const ValueKey('yecha-option-longgui_1')),
          findsNothing,
        );

        await _tapKey(tester, 'yecha-option-wannian_youling');
        expect(
          find.byKey(const ValueKey('yecha-hidden-banner')),
          findsOneWidget,
        );
        expect(find.text('你小子真行，隐藏款！'), findsOneWidget);
        expect(ctrl.yechaStore.entriesFor(todayKey).length, 1);
        var entry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(
          find.byKey(ValueKey('yecha-record-${entry.id}')),
          findsOneWidget,
        );
        expect(_textOf(tester, 'yecha-record-earnings-${entry.id}'), '225w');
        expect(
          find.byKey(ValueKey('yecha-record-hint-${entry.id}')),
          findsNothing,
        );
        expect(
          _textOf(tester, 'yecha-record-time-${entry.id}'),
          matches(RegExp(r'^\d{2}:\d{2}$')),
        );
        final earningsRect = tester.getRect(
          find.byKey(ValueKey('yecha-record-earnings-${entry.id}')),
        );
        final timeRect = tester.getRect(
          find.byKey(ValueKey('yecha-record-time-${entry.id}')),
        );
        expect((earningsRect.right - timeRect.right).abs(), lessThan(1.0));
        expect(timeRect.top, greaterThan(earningsRect.top));
        expect(
          find.byKey(ValueKey('yecha-turtle-orbit-${entry.id}')),
          findsNothing,
        );
        expect(
          find.byKey(ValueKey('yecha-hidden-badge-${entry.id}')),
          findsOneWidget,
        );
        expect(_textOf(tester, 'yecha-day-total'), '225');

        await _tapKey(tester, 'yecha-cat-longgui');
        expect(
          find.byKey(const ValueKey('yecha-option-longgui_3')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('yecha-option-wannian_youling')),
          findsNothing,
        );
        expect(find.text('差一步美满'), findsOneWidget);

        await _tapKey(tester, 'yecha-option-longgui_3');
        final threeEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(
          find.byKey(ValueKey('yecha-tier-${threeEntry.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('yecha-turtle-orbit-${threeEntry.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('yecha-turtle-${threeEntry.id}-0')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('yecha-darkgold-banner')),
          findsOneWidget,
        );
        expect(find.text('三黄到手！'), findsOneWidget);
        expect(find.byKey(const ValueKey('yecha-notice')), findsNothing);

        await _tapKey(tester, 'yecha-option-longgui_4');
        final fourEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(
          find.byKey(const ValueKey('yecha-darkgold-banner')),
          findsOneWidget,
        );
        expect(find.text('四黄到手 · 差一步美满'), findsOneWidget);
        expect(find.text('😭'), findsOneWidget);
        expect(find.byKey(const ValueKey('yecha-notice')), findsNothing);
        expect(find.text('差一步美满'), findsWidgets);
        expect(
          find.byKey(ValueKey('yecha-turtle-orbit-${fourEntry.id}')),
          findsOneWidget,
        );

        await _tapKey(tester, 'yecha-option-longgui_5');
        final fiveEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(find.byKey(const ValueKey('yecha-god-banner')), findsOneWidget);
        expect(find.text('狗托五黄！'), findsOneWidget);
        expect(find.text('成群金龟齐出海，这波奖励直接拉满！'), findsOneWidget);
        expect(
          find.byKey(ValueKey('yecha-turtle-orbit-${fiveEntry.id}')),
          findsOneWidget,
        );
        expect(_textOf(tester, 'yecha-day-total'), '662.92');

        await tester.pump(const Duration(milliseconds: 3400));
        expect(find.byKey(const ValueKey('yecha-god-banner')), findsNothing);
        await tester.tap(find.byKey(ValueKey('yecha-record-${fiveEntry.id}')));
        await _settleUi(tester);
        expect(find.byKey(const ValueKey('yecha-god-banner')), findsOneWidget);

        await _tapKey(tester, 'yecha-record-edit-${entry.id}');
        expect(
          find.byKey(const ValueKey('yecha-edit-earnings')),
          findsOneWidget,
        );
        expect(_fieldText(tester, 'yecha-edit-earnings'), '225');
        await _enter(tester, 'yecha-edit-earnings', '60');
        await _tapKey(tester, 'yecha-edit-save');
        expect(ctrl.yechaStore.entriesFor(todayKey).last.earnings, 60);
        expect(_textOf(tester, 'yecha-record-earnings-${entry.id}'), '60w');
        expect(
          find.byKey(ValueKey('yecha-record-hint-${entry.id}')),
          findsNothing,
        );
        expect(_textOf(tester, 'yecha-day-total'), '497.92');

        await _tapKey(tester, 'yecha-record-edit-${entry.id}');
        await _enter(tester, 'yecha-edit-earnings', 'abc');
        await _tapKey(tester, 'yecha-edit-save');
        expect(find.byKey(const ValueKey('yecha-edit-error')), findsOneWidget);
        await _tapKey(tester, 'yecha-edit-cancel');
        expect(find.byKey(const ValueKey('yecha-edit-cancel')), findsNothing);

        await _tapKey(tester, 'yecha-price-button');
        expect(
          find.byKey(const ValueKey('yecha-price-dialog')),
          findsOneWidget,
        );
        expect(_fieldText(tester, 'yecha-price-shoujue'), '45');
        await _enter(tester, 'yecha-price-shoujue', '50');
        await _enter(tester, 'yecha-price-gem1', '10');
        await _tapKey(tester, 'yecha-price-save');
        expect(ctrl.yechaStore.priceOf('shoujue'), 50);
        expect(ctrl.yechaStore.priceOf('gem1'), 10);
        expect(find.byKey(const ValueKey('yecha-price-dialog')), findsNothing);

        await _tapKey(tester, 'yecha-cat-wannian');
        expect(_textOf(tester, 'yecha-estimate-wannian_youling'), '约 250w');
        await _tapKey(tester, 'yecha-option-wannian_youling');
        final added = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(added.suggestedPrice, 250);
        expect(added.earnings, 250);
        expect(ctrl.yechaStore.entriesFor(todayKey).last.suggestedPrice, 225);

        await _tapKey(tester, 'yecha-save-button');
        expect(ctrl.yechaStore.dayFor(todayKey)!.isSaved, isTrue);
        expect(_textOf(tester, 'yecha-save-status'), '已保存');
        expect(find.byKey(const ValueKey('yecha-retain-dialog')), findsNothing);

        await _tapKey(tester, 'yecha-record-delete-${fourEntry.id}');
        expect(
          ctrl.yechaStore.entriesFor(todayKey).any((e) => e.id == fourEntry.id),
          isFalse,
        );
        expect(
          find.byKey(ValueKey('yecha-record-${fourEntry.id}')),
          findsNothing,
        );
        expect(ctrl.yechaStore.dayFor(todayKey)!.isSaved, isFalse);

        await _tapKey(tester, 'yecha-date-$yesterdayKey');
        expect(_textOf(tester, 'yecha-day-total'), '75');
        expect(_textOf(tester, 'yecha-day-count'), '1 条');
        expect(find.byKey(ValueKey('yecha-date-$todayKey')), findsOneWidget);
        expect(
          find.text('昨日收益 · ${yechaShortDate(yesterdayKey)}'),
          findsOneWidget,
        );

        await _tapKey(tester, 'yecha-date-$todayKey');
        expect(_textOf(tester, 'yecha-day-count'), '4 条');

        final savedTotal = ctrl.yechaStore.totalFor(todayKey);
        await _flush(tester, ctrl);
        ctrl = AppController(storage: storage);
        expect(ctrl.yechaStore.priceOf('shoujue'), 50);
        expect(ctrl.yechaStore.totalFor(todayKey), savedTotal);
        expect(ctrl.yechaStore.dateKeys, [todayKey, yesterdayKey]);
        await _pumpWindow(tester, ctrl);
        await _openYecha(tester);
        expect(
          _textOf(tester, 'yecha-day-total'),
          formatYechaAmount(savedTotal),
        );
        expect(
          find.byKey(ValueKey('yecha-record-${added.id}')),
          findsOneWidget,
        );
        await _flush(tester, ctrl);
      },
    );

    testWidgets(
      'praises high earnings and retains before saving when earnings drop',
      (tester) async {
        final storage = _MemStorage();
        final ctrl = AppController(storage: storage);
        final todayKey = yechaTodayKey();
        final yesterdayKey = yechaPreviousDateKey(todayKey);
        ctrl.yechaStore.addEntry(
          dateKey: yesterdayKey,
          option: YechaCatalog.byKey('longgui_5')!,
          earnings: 600,
        );
        await _pumpWindow(tester, ctrl);
        await _openYecha(tester);

        expect(_textOf(tester, 'yecha-yesterday-total'), '600w');
        expect(_textOf(tester, 'yecha-compare-label'), '较昨日 -100%');
        expect(find.byKey(const ValueKey('yecha-praise-banner')), findsNothing);

        await _tapKey(tester, 'yecha-option-wannian_youling');
        expect(_textOf(tester, 'yecha-day-total'), '225');
        expect(_textOf(tester, 'yecha-compare-label'), '较昨日 -63%');
        expect(find.byKey(const ValueKey('yecha-praise-banner')), findsNothing);

        await _tapKey(tester, 'yecha-save-button');
        expect(
          find.byKey(const ValueKey('yecha-retain-dialog')),
          findsOneWidget,
        );
        expect(find.text('别急着收工，再刷一会？'), findsOneWidget);
        expect(_textOf(tester, 'yecha-retain-text'), contains('少了 63%'));
        expect(_textOf(tester, 'yecha-retain-text'), contains('别灰心'));

        await tester.tap(find.text('再刷一会'));
        await _settleUi(tester);
        expect(find.byKey(const ValueKey('yecha-retain-dialog')), findsNothing);
        expect(ctrl.yechaStore.dayFor(todayKey)!.isSaved, isFalse);
        expect(_textOf(tester, 'yecha-save-status'), '未保存');

        await _tapKey(tester, 'yecha-option-wannian_youling');
        await _tapKey(tester, 'yecha-option-wannian_youling');
        await _tapKey(tester, 'yecha-option-wannian_youling');
        expect(_textOf(tester, 'yecha-day-total'), '900');
        expect(_textOf(tester, 'yecha-compare-label'), '较昨日 +50%');
        expect(
          find.byKey(const ValueKey('yecha-praise-banner')),
          findsOneWidget,
        );
        expect(_textOf(tester, 'yecha-praise-text'), contains('高 50%'));
        expect(_textOf(tester, 'yecha-praise-text'), contains('手气爆棚'));

        await _tapKey(tester, 'yecha-save-button');
        expect(find.byKey(const ValueKey('yecha-retain-dialog')), findsNothing);
        expect(ctrl.yechaStore.dayFor(todayKey)!.isSaved, isTrue);
        expect(_textOf(tester, 'yecha-save-status'), '已保存');
        expect(
          find.byKey(const ValueKey('yecha-praise-banner')),
          findsOneWidget,
        );
        await _flush(tester, ctrl);
      },
    );

    testWidgets(
      'daily and weekly report dialogs show aggregated stats and sprites',
      (tester) async {
        final storage = _MemStorage();
        final ctrl = AppController(storage: storage);
        final todayKey = yechaTodayKey();
        final base = yechaParseDateKey(todayKey)!;
        final oldKey = yechaDateKey(base.subtract(const Duration(days: 45)));
        ctrl.yechaStore.addEntry(
          dateKey: todayKey,
          option: YechaCatalog.byKey('wannian_youling')!,
          earnings: 45,
        );
        ctrl.yechaStore.addEntry(
          dateKey: todayKey,
          option: YechaCatalog.byKey('longgui_5')!,
          earnings: 60,
        );
        ctrl.yechaStore.addEntry(
          dateKey: todayKey,
          option: YechaCatalog.byKey('longgui_4')!,
          earnings: 10,
        );
        ctrl.yechaStore.addEntry(
          dateKey: oldKey,
          option: YechaCatalog.byKey('longgui_5')!,
          earnings: 90,
        );
        await _pumpWindow(tester, ctrl);
        await _openYecha(tester);

        expect(
          find.byKey(const ValueKey('yecha-month-report-button')),
          findsNothing,
        );
        await _tapKey(tester, 'yecha-day-report-button');
        expect(
          find.byKey(const ValueKey('yecha-report-dialog-day')),
          findsOneWidget,
        );
        expect(find.text('夜叉日报'), findsOneWidget);
        expect(
          find.text('${base.year}年${base.month}月${base.day}日'),
          findsOneWidget,
        );
        expect(_textOf(tester, 'yecha-report-total'), '115w');
        expect(_textOf(tester, 'yecha-report-entries'), '3 条');
        expect(_textOf(tester, 'yecha-report-days'), '1 天');
        expect(_textOf(tester, 'yecha-report-wannian'), '1 条');
        expect(_textOf(tester, 'yecha-report-longgui'), '2 条');
        expect(_textOf(tester, 'yecha-report-hidden'), '1 次');
        expect(_textOf(tester, 'yecha-report-huahun'), '0 次');
        expect(_textOf(tester, 'yecha-report-turtle3'), '0 次');
        expect(_textOf(tester, 'yecha-report-turtle4'), '1 次');
        expect(_textOf(tester, 'yecha-report-turtle5'), '1 次');
        expect(
          find.byKey(const ValueKey('yecha-report-sprite-longgui')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('yecha-report-sprite-huahun')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('yecha-report-sprite-youling')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('yecha-report-option-longgui_5')),
          findsOneWidget,
        );
        expect(
          find.byKey(ValueKey('yecha-report-day-$todayKey')),
          findsNothing,
        );
        await _tapKey(tester, 'yecha-report-close');
        expect(
          find.byKey(const ValueKey('yecha-report-dialog-day')),
          findsNothing,
        );

        await _tapKey(tester, 'yecha-week-report-button');
        expect(
          find.byKey(const ValueKey('yecha-report-dialog-week')),
          findsOneWidget,
        );
        expect(find.text('夜叉周报'), findsOneWidget);
        expect(_textOf(tester, 'yecha-report-total'), '115w');
        expect(_textOf(tester, 'yecha-report-entries'), '3 条');
        expect(
          find.byKey(ValueKey('yecha-report-day-$todayKey')),
          findsOneWidget,
        );
        expect(find.byKey(ValueKey('yecha-report-day-$oldKey')), findsNothing);
        await _tapKey(tester, 'yecha-report-close');
        await _flush(tester, ctrl);
      },
    );

    testWidgets('empty report and empty save show helpful states', (
      tester,
    ) async {
      final storage = _MemStorage();
      final ctrl = AppController(storage: storage);
      await _pumpWindow(tester, ctrl);
      await _openYecha(tester);

      expect(find.text('还没有夜叉记录'), findsOneWidget);
      expect(_textOf(tester, 'yecha-day-total'), '0');
      expect(_textOf(tester, 'yecha-compare-label'), '较昨日 暂无对比');

      await _tapKey(tester, 'yecha-save-button');
      expect(find.byKey(const ValueKey('yecha-notice')), findsOneWidget);
      expect(find.text('还没有记录，先点左侧奖励添加到列表'), findsOneWidget);

      await _tapKey(tester, 'yecha-day-report-button');
      expect(find.byKey(const ValueKey('yecha-report-empty')), findsOneWidget);
      expect(find.text('该周期还没有夜叉记录，先去左侧添加奖励吧。'), findsOneWidget);
      await _tapKey(tester, 'yecha-report-close');

      await _tapKey(tester, 'yecha-week-report-button');
      expect(find.byKey(const ValueKey('yecha-report-empty')), findsOneWidget);
      await _tapKey(tester, 'yecha-report-close');

      await _tapKey(tester, 'yecha-price-button');
      await _tapKey(tester, 'yecha-price-reset');
      expect(_fieldText(tester, 'yecha-price-shoujue'), '45');
      await _tapKey(tester, 'yecha-price-cancel');
      expect(find.byKey(const ValueKey('yecha-price-dialog')), findsNothing);
      await _flush(tester, ctrl);
    });

    testWidgets(
      'shows join time and scrolls records back to top after adding',
      (tester) async {
        final storage = _MemStorage();
        final ctrl = AppController(storage: storage);
        final todayKey = yechaTodayKey();
        final option = YechaCatalog.byKey('longgui_2')!;
        for (var i = 0; i < 12; i++) {
          ctrl.yechaStore.addEntry(dateKey: todayKey, option: option);
        }
        await _pumpWindow(tester, ctrl);
        await _openYecha(tester);

        final listFinder = find.byKey(const ValueKey('yecha-record-list'));
        expect(listFinder, findsOneWidget);
        final controller = tester.widget<ListView>(listFinder).controller!;
        expect(controller.offset, 0);
        await tester.drag(listFinder, const Offset(0, -320));
        await tester.pump(const Duration(milliseconds: 320));
        expect(controller.offset, greaterThan(0));

        await _tapKey(tester, 'yecha-option-wannian_youling');
        await tester.pump(const Duration(milliseconds: 240));
        expect(controller.offset, closeTo(0, 0.5));
        final newest = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(newest.optionKey, 'wannian_youling');
        expect(
          find.byKey(ValueKey('yecha-record-${newest.id}')),
          findsOneWidget,
        );
        expect(
          _textOf(tester, 'yecha-record-time-${newest.id}'),
          matches(RegExp(r'^\d{2}:\d{2}$')),
        );
        await _flush(tester, ctrl);
      },
    );

    testWidgets(
      'date picker edits records within one month and restricts range',
      (tester) async {
        final storage = _MemStorage();
        final ctrl = AppController(storage: storage);
        final todayDate = yechaParseDateKey(yechaTodayKey())!;
        final todayKey = yechaDateKey(todayDate);
        final targetDate = DateTime(
          todayDate.year,
          todayDate.month,
          todayDate.day - 3,
        );
        final targetKey = yechaDateKey(targetDate);
        ctrl.yechaStore.addEntry(
          dateKey: targetKey,
          option: YechaCatalog.byKey('longgui_2')!,
        );
        await _pumpWindow(tester, ctrl);
        await _openYecha(tester);

        await _tapKey(tester, 'yecha-date-picker-button');
        expect(
          find.byKey(const ValueKey('yecha-date-picker-dialog')),
          findsOneWidget,
        );
        final minDate = yechaMonthBefore(todayDate);
        final minLabel =
            '${minDate.year}年${minDate.month.toString().padLeft(2, '0')}月';
        await _tapKey(tester, 'yecha-date-prev-month');
        expect(_textOf(tester, 'yecha-date-month-label'), minLabel);
        await _tapKey(tester, 'yecha-date-prev-month');
        expect(_textOf(tester, 'yecha-date-month-label'), minLabel);

        final targetLabel =
            '${targetDate.year}年${targetDate.month.toString().padLeft(2, '0')}月';
        if (targetLabel != minLabel) {
          await _tapKey(tester, 'yecha-date-next-month');
        }
        expect(_textOf(tester, 'yecha-date-month-label'), targetLabel);
        await _tapKey(tester, 'yecha-date-pick-$targetKey');
        expect(
          find.byKey(const ValueKey('yecha-date-picker-dialog')),
          findsNothing,
        );
        expect(_textOf(tester, 'yecha-day-total'), '75');
        expect(_textOf(tester, 'yecha-day-count'), '1 条');

        await _tapKey(tester, 'yecha-option-wannian_youling');
        expect(_textOf(tester, 'yecha-day-total'), '300');
        expect(_textOf(tester, 'yecha-day-count'), '2 条');
        expect(ctrl.yechaStore.entriesFor(targetKey).length, 2);

        final second = ctrl.yechaStore.entriesFor(targetKey).first;
        await _tapKey(tester, 'yecha-record-edit-${second.id}');
        await _enter(tester, 'yecha-edit-earnings', '80');
        await _tapKey(tester, 'yecha-edit-save');
        expect(_textOf(tester, 'yecha-day-total'), '155');

        await _tapKey(tester, 'yecha-date-picker-button');
        await _tapKey(tester, 'yecha-date-picker-cancel');
        expect(
          find.byKey(const ValueKey('yecha-date-picker-dialog')),
          findsNothing,
        );
        expect(_textOf(tester, 'yecha-day-total'), '155');

        await _tapKey(tester, 'yecha-date-picker-button');
        await _tapKey(tester, 'yecha-date-pick-today');
        expect(
          find.byKey(const ValueKey('yecha-date-picker-dialog')),
          findsNothing,
        );
        expect(_textOf(tester, 'yecha-day-total'), '0');
        expect(_textOf(tester, 'yecha-day-count'), '0 条');
        expect(find.byKey(ValueKey('yecha-date-$todayKey')), findsOneWidget);
        await _flush(tester, ctrl);
      },
    );

    testWidgets('mini mode mirrors records and restores full view', (
      tester,
    ) async {
      final storage = _MemStorage();
      final ctrl = AppController(storage: storage);
      final todayKey = yechaTodayKey();
      await _pumpWindow(tester, ctrl);
      await _openYecha(tester);

      expect(find.byKey(const ValueKey('yecha-mini-shell')), findsNothing);
      await _tapKey(tester, 'yecha-mini-toggle');
      expect(find.byKey(const ValueKey('yecha-mini-shell')), findsOneWidget);
      expect(find.text('五开夜叉小窗'), findsOneWidget);
      expect(find.text('五开 ×5 · 记录自动保存在本机'), findsNothing);
      expect(find.text('还原'), findsOneWidget);
      expect(find.byKey(const ValueKey('yecha-price-button')), findsNothing);
      expect(
        tester.getRect(find.byKey(const ValueKey('yecha-mini-header'))).height,
        lessThan(48),
      );
      expect(_textOf(tester, 'yecha-estimate-wannian_kongche'), '约 0w');
      expect(_textOf(tester, 'yecha-estimate-wannian_youling'), '约 225w');
      expect(_textOf(tester, 'yecha-huahun-count'), '画魂 0次');
      expect(_textOf(tester, 'yecha-turtle3-count'), '三黄 0次');
      expect(_textOf(tester, 'yecha-turtle4-count'), '四黄 0次');
      expect(_textOf(tester, 'yecha-turtle5-count'), '五黄 0次');
      expect(find.byKey(const ValueKey('yecha-save-status')), findsNothing);
      expect(find.text('未保存'), findsNothing);
      expect(find.byKey(const ValueKey('yecha-save-button')), findsOneWidget);
      final miniTotalRect = tester.getRect(
        find.byKey(const ValueKey('yecha-day-total')),
      );
      final miniCountRect = tester.getRect(
        find.byKey(const ValueKey('yecha-day-count')),
      );
      final miniTurtle3Rect = tester.getRect(
        find.byKey(const ValueKey('yecha-turtle3-count')),
      );
      final miniTurtle4Rect = tester.getRect(
        find.byKey(const ValueKey('yecha-turtle4-count')),
      );
      final miniTurtle5Rect = tester.getRect(
        find.byKey(const ValueKey('yecha-turtle5-count')),
      );
      final miniHuahunRect = tester.getRect(
        find.byKey(const ValueKey('yecha-huahun-count')),
      );
      final miniSaveRect = tester.getRect(
        find.byKey(const ValueKey('yecha-save-button')),
      );
      final miniDateRect = tester.getRect(
        find.byKey(const ValueKey('yecha-mini-date-toggle')),
      );
      expect(miniCountRect.left, greaterThan(miniTotalRect.right));
      expect(miniTurtle3Rect.left, greaterThan(miniCountRect.right));
      expect(miniTurtle4Rect.left, greaterThan(miniTurtle3Rect.right));
      expect(miniTurtle5Rect.left, greaterThan(miniTurtle4Rect.right));
      expect(miniHuahunRect.left, greaterThan(miniTurtle5Rect.right));
      expect(
        (miniTurtle3Rect.center.dy - miniHuahunRect.center.dy).abs(),
        lessThan(1.0),
      );
      expect(miniSaveRect.top, greaterThan(miniHuahunRect.bottom));
      expect(miniDateRect.top, greaterThan(miniHuahunRect.bottom));
      expect(miniDateRect.left, greaterThan(miniSaveRect.right));
      expect(
        (miniSaveRect.center.dy - miniDateRect.center.dy).abs(),
        lessThan(1.0),
      );
      expect((miniDateRect.right - miniHuahunRect.right).abs(), lessThan(1.0));
      Color miniColorOf(String key) =>
          tester.widget<Text>(find.byKey(ValueKey(key))).style!.color!;
      expect(miniColorOf('yecha-turtle3-count'), const Color(0xFF8A6420));
      expect(miniColorOf('yecha-turtle4-count'), const Color(0xFFB07D16));
      expect(miniColorOf('yecha-turtle5-count'), const Color(0xFFD4A017));
      expect(miniColorOf('yecha-huahun-count'), T.green);
      expect(find.byKey(ValueKey('yecha-date-$todayKey')), findsNothing);
      expect(
        find.byKey(const ValueKey('yecha-date-picker-button')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('yecha-save-button')), findsOneWidget);
      expect(
        (tester.getCenter(find.byKey(const ValueKey('yecha-day-total'))).dy -
                tester
                    .getCenter(find.byKey(const ValueKey('yecha-day-count')))
                    .dy)
            .abs(),
        lessThan(8.0),
      );

      final kongcheRect = tester.getRect(
        find.byKey(const ValueKey('yecha-option-wannian_kongche')),
      );
      final huahunRect = tester.getRect(
        find.byKey(const ValueKey('yecha-option-wannian_huahun')),
      );
      final youlingRect = tester.getRect(
        find.byKey(const ValueKey('yecha-option-wannian_youling')),
      );
      final yeluochaRect = tester.getRect(
        find.byKey(const ValueKey('yecha-option-wannian_yeluocha')),
      );
      expect((kongcheRect.top - huahunRect.top).abs(), lessThan(1.0));
      expect((kongcheRect.top - youlingRect.top).abs(), lessThan(1.0));
      expect(kongcheRect.left, lessThan(huahunRect.left));
      expect(huahunRect.left, lessThan(youlingRect.left));
      expect(yeluochaRect.top, greaterThan(kongcheRect.bottom));
      expect((yeluochaRect.left - kongcheRect.left).abs(), lessThan(1.0));

      await _tapKey(tester, 'yecha-option-wannian_youling');
      expect(_textOf(tester, 'yecha-day-total'), '225');
      expect(_textOf(tester, 'yecha-day-count'), '1 条');
      expect(_textOf(tester, 'yecha-huahun-count'), '画魂 0次');
      var latest = ctrl.yechaStore.entriesFor(todayKey).first;
      expect(find.byKey(ValueKey('yecha-record-${latest.id}')), findsOneWidget);
      expect(find.byKey(const ValueKey('yecha-hidden-banner')), findsOneWidget);
      final miniEarningsRect = tester.getRect(
        find.byKey(ValueKey('yecha-record-earnings-${latest.id}')),
      );
      final miniTimeRect = tester.getRect(
        find.byKey(ValueKey('yecha-record-time-${latest.id}')),
      );
      expect(
        (miniEarningsRect.right - miniTimeRect.right).abs(),
        lessThan(1.0),
      );
      expect(miniTimeRect.top, greaterThan(miniEarningsRect.top));

      await _tapKey(tester, 'yecha-cat-longgui');
      expect(
        find.byKey(const ValueKey('yecha-option-longgui_1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('yecha-option-longgui_5')),
        findsOneWidget,
      );
      await _tapKey(tester, 'yecha-option-longgui_5');
      latest = ctrl.yechaStore.entriesFor(todayKey).first;
      expect(
        find.byKey(ValueKey('yecha-turtle-orbit-${latest.id}')),
        findsOneWidget,
      );
      expect(_textOf(tester, 'yecha-day-total'), '506.25');
      await tester.pump(const Duration(milliseconds: 3400));
      expect(find.byKey(const ValueKey('yecha-god-banner')), findsNothing);

      await _tapKey(tester, 'yecha-record-edit-${latest.id}');
      await _enter(tester, 'yecha-edit-earnings', '300');
      await _tapKey(tester, 'yecha-edit-save');
      expect(_textOf(tester, 'yecha-day-total'), '525');

      expect(find.byKey(const ValueKey('yecha-save-button')), findsOneWidget);
      await _tapKey(tester, 'yecha-mini-date-toggle');
      expect(find.byKey(ValueKey('yecha-date-$todayKey')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('yecha-date-picker-button')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('yecha-save-button')), findsOneWidget);
      await _tapKey(tester, 'yecha-save-button');
      expect(ctrl.yechaStore.dayFor(todayKey)!.isSaved, isTrue);
      expect(find.byKey(const ValueKey('yecha-save-status')), findsNothing);
      expect(find.text('已保存'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('yecha-save-button')),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
      await _tapKey(tester, 'yecha-mini-date-toggle');
      expect(find.byKey(ValueKey('yecha-date-$todayKey')), findsNothing);

      await _tapKey(tester, 'yecha-mini-toggle');
      expect(find.byKey(const ValueKey('yecha-mini-shell')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tool-yecha')),
          matching: find.text('五开夜叉记录册'),
        ),
        findsOneWidget,
      );
      expect(_textOf(tester, 'yecha-day-total'), '525');
      expect(_textOf(tester, 'yecha-day-count'), '2 条');
      expect(
        find.byKey(ValueKey('yecha-record-time-${latest.id}')),
        findsOneWidget,
      );
      await _flush(tester, ctrl);
    });

    testWidgets(
      'mini records above ten expand to fill below the header and collapse',
      (tester) async {
        final storage = _MemStorage();
        final ctrl = AppController(storage: storage);
        final todayKey = yechaTodayKey();
        final option = YechaCatalog.byKey('longgui_2')!;
        for (var i = 0; i < 10; i++) {
          ctrl.yechaStore.addEntry(dateKey: todayKey, option: option);
        }
        await _pumpWindow(tester, ctrl);
        await _openYecha(tester);
        await _tapKey(tester, 'yecha-mini-toggle');
        expect(find.byKey(const ValueKey('yecha-mini-shell')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('yecha-mini-expand-toggle')),
          findsNothing,
        );

        await _tapKey(tester, 'yecha-option-wannian_youling');
        expect(ctrl.yechaStore.entriesFor(todayKey).length, 11);
        final expandToggle = find.byKey(
          const ValueKey('yecha-mini-expand-toggle'),
        );
        expect(expandToggle, findsOneWidget);
        expect(find.text('展开全部 11 条'), findsOneWidget);

        await _tapKey(tester, 'yecha-mini-expand-toggle');
        expect(
          find.byKey(const ValueKey('yecha-mini-expanded-panel')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('yecha-record-list')), findsOneWidget);
        expect(find.byKey(const ValueKey('yecha-day-total')), findsNothing);
        final headerRect = tester.getRect(
          find.byKey(const ValueKey('yecha-mini-header')),
        );
        final panelRect = tester.getRect(
          find.byKey(const ValueKey('yecha-mini-expanded-panel')),
        );
        final shellRect = tester.getRect(
          find.byKey(const ValueKey('yecha-mini-shell')),
        );
        expect(panelRect.top, closeTo(headerRect.bottom, 0.5));
        expect(panelRect.bottom, closeTo(shellRect.bottom - 12, 0.5));

        final entries = ctrl.yechaStore.entriesFor(todayKey);
        await tester.drag(
          find.byKey(const ValueKey('yecha-record-list')),
          const Offset(0, -1200),
        );
        await tester.pump(const Duration(milliseconds: 320));
        expect(
          find.byKey(ValueKey('yecha-record-${entries.last.id}')),
          findsOneWidget,
        );

        await _tapKey(tester, 'yecha-mini-collapse-button');
        expect(
          find.byKey(const ValueKey('yecha-mini-expanded-panel')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('yecha-day-total')), findsOneWidget);
        expect(expandToggle, findsOneWidget);
        await _flush(tester, ctrl);
      },
    );

    testWidgets('ships 8-frame gif sprites for longgui, youling and huahun', (
      tester,
    ) async {
      await tester.runAsync(() async {
        Future<(int, int, int)> probe(String path) async {
          final codec = await ui.instantiateImageCodec(
            File(path).readAsBytesSync(),
          );
          final frame = await codec.getNextFrame();
          final result = (
            codec.frameCount,
            frame.image.width,
            frame.image.height,
          );
          frame.image.dispose();
          codec.dispose();
          return result;
        }

        expect(await probe('assets/yecha/longgui.gif'), (8, 176, 140));
        expect(await probe('assets/yecha/youling.gif'), (8, 145, 192));
        expect(await probe('assets/yecha/huahun.gif'), (8, 160, 160));
      });
    });

    testWidgets(
      'renders gif sprites for picker cards, banners and record rows',
      (tester) async {
        final storage = _MemStorage();
        final ctrl = AppController(storage: storage);
        final todayKey = yechaTodayKey();
        await _pumpWindow(tester, ctrl);
        await _openYecha(tester);

        expect(
          _spriteAsset(tester, 'yecha-option-sprite-wannian_youling'),
          'assets/yecha/youling.gif',
        );
        expect(
          _spriteAsset(tester, 'yecha-option-sprite-wannian_huahun'),
          'assets/yecha/huahun.gif',
        );
        expect(
          _spriteHasTint(tester, 'yecha-option-sprite-wannian_huahun'),
          isFalse,
        );
        expect(
          find.byKey(const ValueKey('yecha-option-sprite-wannian_yeluocha')),
          findsNothing,
        );

        await _tapKey(tester, 'yecha-option-wannian_youling');
        final hiddenEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(
          _spriteAsset(tester, 'yecha-hidden-sprite'),
          'assets/yecha/youling.gif',
        );
        expect(
          _spriteAsset(tester, 'yecha-record-sprite-${hiddenEntry.id}'),
          'assets/yecha/youling.gif',
        );

        await _tapKey(tester, 'yecha-option-wannian_huahun');
        var huahunEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(
          _spriteAsset(tester, 'yecha-record-sprite-${huahunEntry.id}'),
          'assets/yecha/huahun.gif',
        );
        expect(
          _spriteHasTint(tester, 'yecha-record-sprite-${huahunEntry.id}'),
          isFalse,
        );
        await _tapKey(tester, 'yecha-option-wannian_huahun');
        await _tapKey(tester, 'yecha-option-wannian_huahun');
        huahunEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(
          find.byKey(const ValueKey('yecha-doomed-banner')),
          findsOneWidget,
        );
        expect(
          _spriteAsset(tester, 'yecha-doomed-sprite'),
          'assets/yecha/huahun.gif',
        );
        await tester.pump(const Duration(milliseconds: 3400));
        for (var i = 0; i < 7; i++) {
          await _tapKey(tester, 'yecha-option-wannian_huahun');
        }
        huahunEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsOneWidget);
        expect(
          _spriteAsset(tester, 'yecha-ten-sprite'),
          'assets/yecha/huahun.gif',
        );
        expect(
          _spriteAsset(tester, 'yecha-record-sprite-${huahunEntry.id}'),
          'assets/yecha/huahun.gif',
        );
        await tester.pump(const Duration(milliseconds: 3400));
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsNothing);

        await _tapKey(tester, 'yecha-cat-longgui');
        for (final key in [
          'longgui_1',
          'longgui_2',
          'longgui_3',
          'longgui_4',
          'longgui_5',
        ]) {
          expect(
            _spriteAsset(tester, 'yecha-option-sprite-$key'),
            'assets/yecha/longgui.gif',
          );
        }
        expect(
          _spriteHasTint(tester, 'yecha-option-sprite-longgui_1'),
          isFalse,
        );
        expect(
          _spriteHasTint(tester, 'yecha-option-sprite-longgui_2'),
          isFalse,
        );
        expect(
          _spriteHasTint(tester, 'yecha-option-sprite-longgui_3'),
          isFalse,
        );
        expect(
          _spriteHasTint(tester, 'yecha-option-sprite-longgui_4'),
          isFalse,
        );
        expect(
          _spriteHasTint(tester, 'yecha-option-sprite-longgui_5'),
          isFalse,
        );

        await _tapKey(tester, 'yecha-option-longgui_1');
        final oneEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(
          find.byKey(ValueKey('yecha-turtle-orbit-${oneEntry.id}')),
          findsNothing,
        );
        expect(
          _spriteAsset(tester, 'yecha-record-sprite-${oneEntry.id}'),
          'assets/yecha/longgui.gif',
        );
        expect(
          _spriteHasTint(tester, 'yecha-record-sprite-${oneEntry.id}'),
          isFalse,
        );

        await _tapKey(tester, 'yecha-option-longgui_3');
        final threeEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(
          find.byKey(ValueKey('yecha-turtle-orbit-${threeEntry.id}')),
          findsOneWidget,
        );
        expect(
          _spriteAsset(tester, 'yecha-record-sprite-${threeEntry.id}'),
          'assets/yecha/longgui.gif',
        );
        expect(
          _spriteHasTint(tester, 'yecha-record-sprite-${threeEntry.id}'),
          isFalse,
        );
        expect(
          _spriteAsset(tester, 'yecha-darkgold-sprite'),
          'assets/yecha/longgui.gif',
        );
        expect(_spriteHasTint(tester, 'yecha-darkgold-sprite'), isFalse);

        await _tapKey(tester, 'yecha-option-longgui_5');
        final fiveEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(find.byKey(const ValueKey('yecha-god-banner')), findsOneWidget);
        expect(
          _spriteAsset(tester, 'yecha-god-sprite'),
          'assets/yecha/longgui.gif',
        );
        expect(_spriteHasTint(tester, 'yecha-god-sprite'), isFalse);
        expect(
          _spriteAsset(tester, 'yecha-record-sprite-${fiveEntry.id}'),
          'assets/yecha/longgui.gif',
        );
        expect(
          _spriteHasTint(tester, 'yecha-record-sprite-${fiveEntry.id}'),
          isFalse,
        );

        await _tapKey(tester, 'yecha-mini-toggle');
        expect(find.byKey(const ValueKey('yecha-mini-shell')), findsOneWidget);
        expect(
          _spriteAsset(tester, 'yecha-option-sprite-longgui_5'),
          'assets/yecha/longgui.gif',
        );
        expect(
          _spriteHasTint(tester, 'yecha-option-sprite-longgui_1'),
          isFalse,
        );
        expect(
          _spriteHasTint(tester, 'yecha-option-sprite-longgui_3'),
          isFalse,
        );
        expect(
          _spriteHasTint(tester, 'yecha-option-sprite-longgui_5'),
          isFalse,
        );
        expect(
          _spriteAsset(tester, 'yecha-record-sprite-${fiveEntry.id}'),
          'assets/yecha/longgui.gif',
        );
        await _tapKey(tester, 'yecha-cat-wannian');
        expect(
          _spriteAsset(tester, 'yecha-option-sprite-wannian_huahun'),
          'assets/yecha/huahun.gif',
        );
        await _flush(tester, ctrl);
      },
    );

    testWidgets(
      'huahun counts, shares day price and triggers streak easter eggs',
      (tester) async {
        final storage = _MemStorage();
        final ctrl = AppController(storage: storage);
        final todayKey = yechaTodayKey();
        await _pumpWindow(tester, ctrl);
        await _openYecha(tester);

        expect(_textOf(tester, 'yecha-huahun-count'), '0 次');
        await tester.ensureVisible(
          find.byKey(const ValueKey('yecha-option-wannian_huahun')),
        );
        await tester.pump(const Duration(milliseconds: 120));
        expect(
          find.byKey(const ValueKey('yecha-option-wannian_huahun')),
          findsOneWidget,
        );
        expect(_textOf(tester, 'yecha-estimate-wannian_huahun'), '约 2.5w');
        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('yecha-estimate-wannian_huahun')),
              )
              .style
              ?.color,
          T.green,
        );

        await _tapKey(tester, 'yecha-option-wannian_huahun');
        await _tapKey(tester, 'yecha-option-wannian_huahun');
        var entries = ctrl.yechaStore.entriesFor(todayKey);
        expect(entries.length, 2);
        expect(_textOf(tester, 'yecha-huahun-count'), '2 次');
        expect(_textOf(tester, 'yecha-day-total'), '5');
        expect(
          _textOf(tester, 'yecha-record-earnings-${entries.first.id}'),
          '2.5w',
        );
        expect(
          find.byKey(ValueKey('yecha-record-hint-${entries.first.id}')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('yecha-doomed-banner')), findsNothing);
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsNothing);

        await _tapKey(tester, 'yecha-option-wannian_huahun');
        entries = ctrl.yechaStore.entriesFor(todayKey);
        final third = entries.first;
        expect(third.earnings, 2.5);
        expect(
          find.byKey(const ValueKey('yecha-doomed-banner')),
          findsOneWidget,
        );
        expect(find.text('你真是个倒霉鬼！'), findsOneWidget);
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsNothing);
        expect(_textOf(tester, 'yecha-huahun-count'), '3 次');
        expect(_textOf(tester, 'yecha-day-total'), '7.5');
        expect(
          tester
              .widget<Text>(
                find.byKey(ValueKey('yecha-record-earnings-${third.id}')),
              )
              .style
              ?.color,
          T.green,
        );
        expect(
          find.descendant(
            of: find.byKey(ValueKey('yecha-combo-${third.id}')),
            matching: find.text('三连击'),
          ),
          findsWidgets,
        );
        expect(
          find.byKey(ValueKey('yecha-combo-${entries[1].id}')),
          findsNothing,
        );
        final thirdRowRect = tester.getRect(
          find.byKey(ValueKey('yecha-record-${third.id}')),
        );
        final comboRect = tester.getRect(
          find.byKey(ValueKey('yecha-combo-${third.id}')),
        );
        expect(
          (comboRect.center.dx - thirdRowRect.center.dx).abs(),
          lessThan(4.0),
        );
        expect(
          (comboRect.center.dy - thirdRowRect.center.dy).abs(),
          lessThan(4.0),
        );
        final thirdDeleteRect = tester.getRect(
          find.byKey(ValueKey('yecha-record-delete-${third.id}')),
        );
        final secondDeleteRect = tester.getRect(
          find.byKey(ValueKey('yecha-record-delete-${entries[1].id}')),
        );
        expect(
          (thirdDeleteRect.left - secondDeleteRect.left).abs(),
          lessThan(0.5),
        );

        await tester.pump(const Duration(milliseconds: 3400));
        expect(find.byKey(const ValueKey('yecha-doomed-banner')), findsNothing);

        await _tapKey(tester, 'yecha-record-edit-${third.id}');
        expect(find.textContaining('当天所有画魂都按这个价格计算'), findsOneWidget);
        await _enter(tester, 'yecha-edit-earnings', '3');
        await _tapKey(tester, 'yecha-edit-save');
        expect(ctrl.yechaStore.dayFor(todayKey)!.huahunPrice, 3);
        expect(_textOf(tester, 'yecha-day-total'), '9');
        expect(_textOf(tester, 'yecha-estimate-wannian_huahun'), '约 3w');
        for (final item in entries) {
          expect(_textOf(tester, 'yecha-record-earnings-${item.id}'), '3w');
          expect(
            find.byKey(ValueKey('yecha-record-hint-${item.id}')),
            findsNothing,
          );
        }

        await _tapKey(tester, 'yecha-option-wannian_huahun');
        entries = ctrl.yechaStore.entriesFor(todayKey);
        final fourth = entries.first;
        expect(_textOf(tester, 'yecha-huahun-count'), '4 次');
        expect(_textOf(tester, 'yecha-day-total'), '12');
        expect(_textOf(tester, 'yecha-record-earnings-${fourth.id}'), '3w');
        expect(
          find.byKey(ValueKey('yecha-record-hint-${fourth.id}')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('yecha-doomed-banner')), findsNothing);
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsNothing);
        expect(find.byKey(ValueKey('yecha-combo-${third.id}')), findsOneWidget);

        for (var i = 0; i < 5; i++) {
          await _tapKey(tester, 'yecha-option-wannian_huahun');
        }
        expect(_textOf(tester, 'yecha-huahun-count'), '9 次');
        expect(_textOf(tester, 'yecha-day-total'), '27');
        expect(find.byKey(const ValueKey('yecha-doomed-banner')), findsNothing);
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsNothing);

        await _tapKey(tester, 'yecha-option-wannian_huahun');
        entries = ctrl.yechaStore.entriesFor(todayKey);
        final tenth = entries.first;
        expect(entries.length, 10);
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsOneWidget);
        expect(find.text('十连画魂！'), findsOneWidget);
        expect(find.textContaining('送温暖'), findsOneWidget);
        expect(find.byKey(const ValueKey('yecha-doomed-banner')), findsNothing);
        expect(_textOf(tester, 'yecha-huahun-count'), '10 次');
        expect(_textOf(tester, 'yecha-day-total'), '30');
        expect(
          find.descendant(
            of: find.byKey(ValueKey('yecha-combo-${tenth.id}')),
            matching: find.text('十连击'),
          ),
          findsWidgets,
        );
        expect(find.textContaining('无物品'), findsNothing);
        await tester.pump(const Duration(milliseconds: 3400));
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsNothing);

        await _tapKey(tester, 'yecha-option-wannian_huahun');
        entries = ctrl.yechaStore.entriesFor(todayKey);
        final eleventh = entries.first;
        expect(entries.length, 11);
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsOneWidget);
        expect(find.text('十一连画魂！'), findsOneWidget);
        expect(find.text('十一连画魂，你是来给网易送温暖的吗？'), findsOneWidget);
        expect(_textOf(tester, 'yecha-huahun-count'), '11 次');
        expect(_textOf(tester, 'yecha-day-total'), '33');
        expect(
          find.descendant(
            of: find.byKey(ValueKey('yecha-combo-${eleventh.id}')),
            matching: find.text('十一连击'),
          ),
          findsWidgets,
        );
        expect(
          find.descendant(
            of: find.byKey(ValueKey('yecha-combo-${tenth.id}')),
            matching: find.text('十连击'),
          ),
          findsWidgets,
        );
        await tester.pump(const Duration(milliseconds: 3400));
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsNothing);

        await _tapKey(tester, 'yecha-option-wannian_huahun');
        entries = ctrl.yechaStore.entriesFor(todayKey);
        final twelfth = entries.first;
        expect(entries.length, 12);
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsOneWidget);
        expect(find.text('十二连画魂！'), findsOneWidget);
        expect(find.text('十二连画魂，你是来给网易送温暖的吗？'), findsOneWidget);
        expect(_textOf(tester, 'yecha-huahun-count'), '12 次');
        expect(_textOf(tester, 'yecha-day-total'), '36');
        expect(
          find.descendant(
            of: find.byKey(ValueKey('yecha-combo-${twelfth.id}')),
            matching: find.text('十二连击'),
          ),
          findsWidgets,
        );
        await tester.pump(const Duration(milliseconds: 3400));
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsNothing);

        for (var i = 0; i < 8; i++) {
          await _tapKey(tester, 'yecha-option-wannian_huahun');
        }
        entries = ctrl.yechaStore.entriesFor(todayKey);
        final twentieth = entries.first;
        expect(entries.length, 20);
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsOneWidget);
        expect(find.text('二十连画魂！'), findsOneWidget);
        expect(find.text('你已经无敌了，大A都没你能绿！'), findsOneWidget);
        expect(find.textContaining('送温暖'), findsNothing);
        expect(_textOf(tester, 'yecha-huahun-count'), '20 次');
        expect(_textOf(tester, 'yecha-day-total'), '60');
        expect(
          find.descendant(
            of: find.byKey(ValueKey('yecha-combo-${twentieth.id}')),
            matching: find.text('二十连击'),
          ),
          findsWidgets,
        );
        await tester.pump(const Duration(milliseconds: 3400));
        expect(find.byKey(const ValueKey('yecha-ten-banner')), findsNothing);

        await tester.drag(
          find.byKey(const ValueKey('yecha-record-list')),
          const Offset(0, -5000),
        );
        await tester.pump(const Duration(milliseconds: 320));
        expect(find.byKey(ValueKey('yecha-combo-${third.id}')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(ValueKey('yecha-combo-${third.id}')),
            matching: find.text('三连击'),
          ),
          findsWidgets,
        );
        expect(
          find.byKey(ValueKey('yecha-combo-${entries[1].id}')),
          findsNothing,
        );

        await _tapKey(tester, 'yecha-mini-toggle');
        expect(find.byKey(const ValueKey('yecha-mini-shell')), findsOneWidget);
        expect(_textOf(tester, 'yecha-huahun-count'), '画魂 20次');
        expect(_textOf(tester, 'yecha-turtle3-count'), '三黄 0次');
        expect(_textOf(tester, 'yecha-turtle4-count'), '四黄 0次');
        expect(_textOf(tester, 'yecha-turtle5-count'), '五黄 0次');
        expect(_textOf(tester, 'yecha-estimate-wannian_huahun'), '约 3w');
        await tester.drag(
          find.byKey(const ValueKey('yecha-record-list')),
          const Offset(0, 5000),
        );
        await tester.pump(const Duration(milliseconds: 320));
        expect(
          find.byKey(ValueKey('yecha-combo-${twentieth.id}')),
          findsOneWidget,
        );
        final miniComboRect = tester.getRect(
          find.byKey(ValueKey('yecha-combo-${twentieth.id}')),
        );
        final miniTwentiethRect = tester.getRect(
          find.byKey(ValueKey('yecha-record-${twentieth.id}')),
        );
        expect(
          (miniComboRect.center.dx - miniTwentiethRect.center.dx).abs(),
          lessThan(4.0),
        );
        await _flush(tester, ctrl);
      },
    );

    testWidgets(
      'three and four yellow show dark gold banners and rows replay them',
      (tester) async {
        final storage = _MemStorage();
        final ctrl = AppController(storage: storage);
        final todayKey = yechaTodayKey();
        await _pumpWindow(tester, ctrl);
        await _openYecha(tester);

        await _tapKey(tester, 'yecha-cat-longgui');
        await _tapKey(tester, 'yecha-option-longgui_3');
        final threeEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(
          find.byKey(const ValueKey('yecha-darkgold-banner')),
          findsOneWidget,
        );
        expect(find.text('三黄到手！'), findsOneWidget);
        expect(find.text('😭'), findsNothing);
        expect(find.byKey(const ValueKey('yecha-notice')), findsNothing);
        expect(
          _spriteAsset(tester, 'yecha-darkgold-sprite'),
          'assets/yecha/longgui.gif',
        );
        await tester.pump(const Duration(milliseconds: 3400));
        expect(
          find.byKey(const ValueKey('yecha-darkgold-banner')),
          findsNothing,
        );

        await _tapKey(tester, 'yecha-option-longgui_4');
        final fourEntry = ctrl.yechaStore.entriesFor(todayKey).first;
        expect(
          find.byKey(const ValueKey('yecha-darkgold-banner')),
          findsOneWidget,
        );
        expect(find.text('四黄到手 · 差一步美满'), findsOneWidget);
        expect(find.text('😭'), findsOneWidget);
        expect(find.byKey(const ValueKey('yecha-notice')), findsNothing);
        await tester.pump(const Duration(milliseconds: 3400));
        expect(
          find.byKey(const ValueKey('yecha-darkgold-banner')),
          findsNothing,
        );

        await tester.tap(find.byKey(ValueKey('yecha-record-${threeEntry.id}')));
        await _settleUi(tester);
        expect(
          find.byKey(const ValueKey('yecha-darkgold-banner')),
          findsOneWidget,
        );
        expect(find.text('三黄到手！'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 3400));

        await tester.tap(find.byKey(ValueKey('yecha-record-${fourEntry.id}')));
        await _settleUi(tester);
        expect(
          find.byKey(const ValueKey('yecha-darkgold-banner')),
          findsOneWidget,
        );
        expect(find.text('四黄到手 · 差一步美满'), findsOneWidget);
        expect(find.text('😭'), findsOneWidget);
        await _flush(tester, ctrl);
      },
    );
  });
}
