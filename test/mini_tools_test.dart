import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/dungeon_guide.dart';
import 'package:mhxy_helper/core/external_link.dart';
import 'package:mhxy_helper/core/guide_image_repository.dart';
import 'package:mhxy_helper/core/jingmai_sim.dart';
import 'package:mhxy_helper/core/storage.dart';
import 'package:mhxy_helper/models/state.dart';
import 'package:mhxy_helper/models/tools.dart';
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

Future<void> _openMiniTool(WidgetTester tester, String kind) async {
  final card = find.byKey(ValueKey('mini-tool-card-$kind'));
  await tester.ensureVisible(card);
  await tester.pump(const Duration(milliseconds: 250));
  await tester.tap(card);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _flush(WidgetTester tester, AppController ctrl) async {
  await tester.pumpWidget(const SizedBox());
  ctrl.dispose();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets(
    'home shows mini tool cards and wuse calculator responds to inputs',
    (tester) async {
      final ctrl = AppController(storage: _MemStorage());
      await _pumpWindow(tester, ctrl);

      for (final kind in [
        'wuse',
        'xinghui',
        'gem',
        'jingmai',
        'dungeon',
        'paohuan',
        'yecha',
      ]) {
        expect(find.byKey(ValueKey('mini-tool-card-$kind')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('mini-tool-card-quiz')), findsNothing);
      expect(find.text('梦幻答题器'), findsNothing);
      expect(find.text('全部工具'), findsOneWidget);
      expect(find.text('小工具合集'), findsNothing);
      expect(find.text('即将上线'), findsNothing);

      await _openMiniTool(tester, 'wuse');
      expect(find.text('五色灵尘成本计算器'), findsOneWidget);
      expect(_textOf(tester, 'calc-row-2-count'), '2');
      expect(_textOf(tester, 'calc-row-2-stamina'), '60');
      expect(_textOf(tester, 'calc-row-2-cost'), '80.6万');
      expect(_textOf(tester, 'calc-row-2-cny'), '5.37');

      await tester.enterText(_field('calc-cbg-ratio'), '300');
      await tester.pump();
      expect(ctrl.cbgRatio, 300);
      expect(_textOf(tester, 'calc-row-2-cny'), '8.06');

      await tester.enterText(_field('calc-unit-price'), '500000');
      await tester.pump();
      expect(_textOf(tester, 'calc-row-2-cost'), '100.6万');

      await tester.tap(find.byKey(const ValueKey('calc-show-level1')));
      await tester.pump();
      expect(find.byKey(const ValueKey('calc-row-2-count')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('calc-include-stamina')));
      await tester.pump();
      expect(_textOf(tester, 'calc-row-2-cost'), '100万');

      await tester.tap(find.byKey(const ValueKey('tool-modal-close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('五色灵尘成本计算器'), findsNothing);

      await _flush(tester, ctrl);
    },
  );

  testWidgets(
    'gem calculator shows extra materials and keeps cbg ratio between tools',
    (tester) async {
      final ctrl = AppController(storage: _MemStorage());
      await _pumpWindow(tester, ctrl);
      await _openMiniTool(tester, 'gem');
      expect(find.text('宝石成本计算器'), findsOneWidget);
      expect(_textOf(tester, 'calc-row-2-cost'), '20.1万');

      await tester.enterText(_field('calc-unit-price'), '200000');
      await tester.pump();
      expect(_textOf(tester, 'calc-row-2-cost'), '40.1万');

      await tester.drag(find.byType(ListView), const Offset(0, -420));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const ValueKey('calc-row-12')), findsOneWidget);
      expect(find.text('2 个 11 级宝石'), findsOneWidget);
      expect(find.text('1 个 3 级宝石'), findsOneWidget);
      expect(find.text('1 个 5 级宝石'), findsOneWidget);
      expect(find.text('1 个 6 级宝石'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('tool-modal-close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      ctrl.cbgRatio = 300;
      await _openMiniTool(tester, 'xinghui');
      expect(find.text('星辉石成本计算器'), findsOneWidget);
      final ratioText = tester
          .widget<TextField>(_field('calc-cbg-ratio'))
          .controller
          ?.text;
      expect(ratioText, '300');
      expect(_textOf(tester, 'calc-row-2-cost'), '45.6万');

      await _flush(tester, ctrl);
    },
  );

  testWidgets(
    'jingmai simulator opens from home and updates selection, level and sect',
    (tester) async {
      final loaded = await tester.runAsync(() => JingmaiData.ensureLoaded());
      expect(loaded, isNotNull);
      final data = loaded!;
      final ctrl = AppController(storage: _MemStorage());
      await _pumpWindow(tester, ctrl);
      await _openMiniTool(tester, 'jingmai');
      for (
        var i = 0;
        i < 20 &&
            find.byKey(const ValueKey('jingmai-qyd-total')).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }

      expect(find.text('奇经八脉模拟器'), findsOneWidget);
      expect(find.text('大唐官府 · 浴血豪侠'), findsOneWidget);
      expect(_textOf(tester, 'jingmai-qyd-total'), '9');
      expect(_textOf(tester, 'jingmai-qyd-used'), '0');
      expect(_textOf(tester, 'jingmai-qyd-remaining'), '9');

      final school = data.sectById('1')!.schools.first;
      final row1col2 = school.selectableAt(1, 2)!;
      await tester.tap(find.byKey(ValueKey('jingmai-node-${row1col2.id}')));
      await tester.pump(const Duration(milliseconds: 80));
      expect(_textOf(tester, 'jingmai-qyd-used'), '1');
      expect(_textOf(tester, 'jingmai-qyd-remaining'), '8');
      expect(find.text('已选'), findsOneWidget);
      expect(find.text('已选择 · 点击同排可更换，点击上排可重新规划'), findsOneWidget);

      final row2col1 = school.selectableAt(2, 1)!;
      await tester.tap(find.byKey(ValueKey('jingmai-node-${row2col1.id}')));
      await tester.pump(const Duration(milliseconds: 80));
      expect(_textOf(tester, 'jingmai-qyd-used'), '2');

      final row3col3 = school.selectableAt(3, 3)!;
      await tester.tap(find.byKey(ValueKey('jingmai-node-${row3col3.id}')));
      await tester.pump(const Duration(milliseconds: 80));
      expect(_textOf(tester, 'jingmai-qyd-used'), '2');

      await tester.enterText(_field('jingmai-level-input'), '68');
      await tester.pump(const Duration(milliseconds: 80));
      expect(_textOf(tester, 'jingmai-qyd-total'), '0');
      expect(_textOf(tester, 'jingmai-qyd-used'), '0');
      expect(_textOf(tester, 'jingmai-qyd-remaining'), '0');

      await tester.enterText(_field('jingmai-level-input'), '200');
      await tester.pump(const Duration(milliseconds: 80));
      final levelText = tester
          .widget<TextField>(_field('jingmai-level-input'))
          .controller
          ?.text;
      expect(levelText, '175');
      expect(_textOf(tester, 'jingmai-qyd-total'), '9');

      await tester.tap(find.byKey(const ValueKey('jingmai-sect-picker')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.text('龙宫').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('龙宫 · '), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('jingmai-reset-button')));
      await tester.pump(const Duration(milliseconds: 80));
      expect(_textOf(tester, 'jingmai-qyd-used'), '0');

      await tester.tap(find.byKey(const ValueKey('tool-modal-close')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('奇经八脉模拟器'), findsNothing);

      await _flush(tester, ctrl);
    },
  );

  testWidgets(
    'dungeon guide opens native page with sections 01-05 and search',
    (tester) async {
      final ctrl = AppController(
        storage: _MemStorage(),
        guideRepository: _guideRepo(),
      );
      await _pumpWindow(tester, ctrl);
      await _openMiniTool(tester, 'dungeon');
      await _waitForGuide(tester);

      expect(ctrl.view, isA<GuideView>());
      expect(find.byKey(const ValueKey('guide-page')), findsOneWidget);
      expect(find.byKey(const ValueKey('tool-dungeon')), findsNothing);
      expect(find.text('副本日常攻略'), findsWidgets);
      expect(find.textContaining('资源来自大神小金金'), findsOneWidget);
      expect(find.text('5 大分类 · 本地缓存'), findsOneWidget);
      expect(_textOf(tester, 'guide-count'), '共 5 条');

      expect(
        find.byKey(const ValueKey('guide-section-summary')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('guide-section-01')), findsOneWidget);
      expect(find.byKey(const ValueKey('guide-section-02')), findsOneWidget);
      expect(find.byKey(const ValueKey('guide-section-05')), findsOneWidget);
      expect(find.byKey(const ValueKey('guide-section-06')), findsNothing);
      expect(find.text('玩家之家'), findsNothing);
      expect(find.text('六艺修行'), findsNothing);
      expect(find.text('石猴授徒'), findsOneWidget);
      expect(find.text('未发布'), findsOneWidget);

      await tester.enterText(_field('guide-search'), '皇宫');
      await tester.pump();
      expect(_textOf(tester, 'guide-count'), '找到 1 条');
      expect(find.text('皇宫飞贼'), findsOneWidget);
      expect(find.text('石猴授徒'), findsNothing);
      expect(find.byKey(const ValueKey('guide-section-02')), findsNothing);

      await tester.enterText(_field('guide-search'), 'shst');
      await tester.pump();
      expect(_textOf(tester, 'guide-count'), '找到 1 条');
      expect(find.text('石猴授徒'), findsOneWidget);
      expect(find.text('皇宫飞贼'), findsNothing);
      expect(find.byKey(const ValueKey('guide-section-02')), findsOneWidget);

      await tester.enterText(_field('guide-search'), 'zzzzzz');
      await tester.pump();
      expect(_textOf(tester, 'guide-count'), '找到 0 条');
      expect(find.byKey(const ValueKey('guide-empty')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('guide-empty-clear')));
      await tester.pump();
      expect(_textOf(tester, 'guide-count'), '共 5 条');
      expect(
        tester.widget<TextField>(_field('guide-search')).controller?.text,
        '',
      );

      await tester.tap(find.text('工具箱'));
      await tester.pump();
      expect(ctrl.view, isA<HomeView>());
      expect(
        find.byKey(const ValueKey('mini-tool-card-dungeon')),
        findsOneWidget,
      );

      await _flush(tester, ctrl);
    },
  );

  testWidgets(
    'dungeon guide renders linked guide in-app with nested link and preserves search',
    (tester) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel(ExternalLink.channelName);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final imageRequests = <String>[];
      final imageRepo = GuideImageRepository(
        fetcher: (url) async {
          imageRequests.add(url);
          return base64Decode(_tinyPngBase64);
        },
        processor: (bytes) async => bytes,
      );
      final ctrl = AppController(
        storage: _MemStorage(),
        guideRepository: _guideRepo(),
        guideImageRepository: imageRepo,
      );
      await _pumpWindow(tester, ctrl);
      await _openMiniTool(tester, 'dungeon');
      await _waitForGuide(tester);

      await tester.enterText(_field('guide-search'), '校场');
      await tester.pump();
      await tester.tap(find.text('校场演兵（暂无）'));
      await tester.pump();
      expect(find.textContaining('还没发布'), findsOneWidget);
      expect(calls, isEmpty);
      expect(find.byKey(const ValueKey('guide-detail-content')), findsNothing);

      await tester.enterText(_field('guide-search'), '石猴');
      await tester.pump();
      await tester.tap(find.text('石猴授徒'));
      await tester.pump();
      await _waitForFinder(
        tester,
        find.byKey(const ValueKey('guide-detail-title')),
      );
      await tester.pump(const Duration(milliseconds: 40));

      expect(
        find.byKey(const ValueKey('guide-detail-content')),
        findsOneWidget,
      );
      expect(_textOf(tester, 'guide-detail-title'), '石猴授徒');
      expect(find.textContaining('#话题#'), findsNothing);
      expect(calls, isEmpty);

      await _waitForFinder(tester, find.byType(Image));
      await tester.pump(const Duration(milliseconds: 80));
      expect(imageRequests, ['https://ok.166.net/demo/a.png']);
      expect(find.byKey(const ValueKey('guide-image-error-3')), findsNothing);

      final nestedLink = find.byKey(const ValueKey('guide-link-$_nestedId'));
      expect(nestedLink, findsOneWidget);
      await tester.ensureVisible(nestedLink);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(nestedLink);
      await tester.pump();
      await _waitForFinder(
        tester,
        find.byKey(const ValueKey('guide-detail-title')),
      );
      await tester.pump(const Duration(milliseconds: 30));
      expect(_textOf(tester, 'guide-detail-title'), '分支攻略');
      expect(find.text('返回'), findsOneWidget);
      expect(calls, isEmpty);

      await tester.tap(find.byKey(const ValueKey('guide-detail-back')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_textOf(tester, 'guide-detail-title'), '石猴授徒');

      await tester.tap(find.byKey(const ValueKey('guide-detail-back')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const ValueKey('guide-page')), findsOneWidget);
      expect(
        tester.widget<TextField>(_field('guide-search')).controller?.text,
        '石猴',
      );
      expect(_textOf(tester, 'guide-count'), '找到 1 条');
      expect(find.text('石猴授徒'), findsOneWidget);
      expect(calls, isEmpty);

      await _flush(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'dungeon guide reuses local cache across launches and refreshes on demand',
    (tester) async {
      final storage = _MemStorage();
      var feedCalls = 0;
      var articleCalls = 0;
      DungeonGuideRepository buildRepo() {
        return DungeonGuideRepository(
          storage: storage,
          fetcher: () async {
            feedCalls++;
            return _guideFeedJson();
          },
          articleFetcher: (feedId) async {
            articleCalls++;
            if (feedId == _hgfzId) {
              return _articleJson(
                id: feedId,
                title: articleCalls == 1 ? '皇宫飞贼' : '皇宫飞贼（更新）',
                longText: '<p>皇宫飞贼正文</p>',
              );
            }
            return _defaultArticleJson(feedId);
          },
        );
      }

      final first = AppController(storage: storage, guideRepository: buildRepo());
      expect(identical(first.guideRepository.storage, storage), isTrue);
      await _pumpWindow(tester, first);
      await _openMiniTool(tester, 'dungeon');
      await _waitForGuide(tester);
      expect(feedCalls, 1);

      await tester.enterText(_field('guide-search'), '皇宫');
      await tester.pump();
      await tester.tap(find.text('皇宫飞贼'));
      await tester.pump();
      await _waitForFinder(
        tester,
        find.byKey(const ValueKey('guide-detail-title')),
      );
      await tester.pump(const Duration(milliseconds: 30));
      expect(_textOf(tester, 'guide-detail-title'), '皇宫飞贼');
      expect(articleCalls, 1);
      await _flush(tester, first);

      final reopened = AppController(storage: storage, guideRepository: buildRepo());
      await _pumpWindow(tester, reopened);
      await _openMiniTool(tester, 'dungeon');
      await _waitForGuide(tester);
      expect(feedCalls, 1);
      expect(_textOf(tester, 'guide-count'), '共 5 条');

      await tester.enterText(_field('guide-search'), '皇宫');
      await tester.pump();
      await tester.tap(find.text('皇宫飞贼'));
      await tester.pump();
      await _waitForFinder(
        tester,
        find.byKey(const ValueKey('guide-detail-title')),
      );
      await tester.pump(const Duration(milliseconds: 30));
      expect(_textOf(tester, 'guide-detail-title'), '皇宫飞贼');
      expect(articleCalls, 1);

      await tester.tap(find.byKey(const ValueKey('guide-detail-refresh')));
      await tester.pump();
      await _waitForFinder(tester, find.text('皇宫飞贼（更新）'));
      await tester.pump(const Duration(milliseconds: 30));
      expect(articleCalls, 2);
      expect(_textOf(tester, 'guide-detail-title'), '皇宫飞贼（更新）');

      await tester.tap(find.byKey(const ValueKey('guide-detail-back')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.byKey(const ValueKey('guide-refresh')));
      await tester.pump();
      for (var i = 0; i < 20 && feedCalls < 2; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(feedCalls, 2);
      expect(_textOf(tester, 'guide-count'), '找到 1 条');

      await _flush(tester, reopened);
    },
  );

  testWidgets('dungeon guide detail error retries in place', (tester) async {
    var articleCalls = 0;
    final repo = DungeonGuideRepository(
      fetcher: () async => _guideFeedJson(),
      articleFetcher: (feedId) async {
        if (feedId == _shihouId) {
          articleCalls++;
          if (articleCalls == 1) throw const FormatException('正文临时失败');
        }
        return _defaultArticleJson(feedId);
      },
    );
    final ctrl = AppController(
      storage: _MemStorage(),
      guideRepository: repo,
      guideImageRepository: GuideImageRepository(
        fetcher: (url) async => base64Decode(_tinyPngBase64),
        processor: (bytes) async => bytes,
      ),
    );
    await _pumpWindow(tester, ctrl);
    await _openMiniTool(tester, 'dungeon');
    await _waitForGuide(tester);

    await tester.enterText(_field('guide-search'), '石猴');
    await tester.pump();
    await tester.tap(find.text('石猴授徒'));
    await tester.pump();
    await _waitForFinder(
      tester,
      find.byKey(const ValueKey('guide-detail-error')),
    );
    expect(find.text('攻略加载失败'), findsOneWidget);
    expect(find.text('正文临时失败'), findsOneWidget);
    expect(find.byKey(const ValueKey('guide-detail-retry')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('guide-detail-retry')));
    await tester.pump();
    await _waitForFinder(
      tester,
      find.byKey(const ValueKey('guide-detail-title')),
    );
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.byKey(const ValueKey('guide-detail-error')), findsNothing);
    expect(_textOf(tester, 'guide-detail-title'), '石猴授徒');
    expect(articleCalls, 2);

    await tester.tap(find.byKey(const ValueKey('guide-detail-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_textOf(tester, 'guide-count'), '找到 1 条');

    await _flush(tester, ctrl);
  });

  testWidgets('dungeon guide shows error and retries loading', (tester) async {
    var calls = 0;
    final repo = DungeonGuideRepository(
      fetcher: () async {
        calls++;
        if (calls == 1) throw const FormatException('模拟网络错误');
        return _guideFeedJson();
      },
    );
    final ctrl = AppController(storage: _MemStorage(), guideRepository: repo);
    await _pumpWindow(tester, ctrl);
    await _openMiniTool(tester, 'dungeon');
    await _waitForGuide(tester);

    expect(find.byKey(const ValueKey('guide-error')), findsOneWidget);
    expect(find.text('模拟网络错误'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('guide-retry')));
    await _waitForGuide(tester);
    expect(find.byKey(const ValueKey('guide-error')), findsNothing);
    expect(_textOf(tester, 'guide-count'), '共 5 条');

    await _flush(tester, ctrl);
  });

  testWidgets(
    'home tools hide recorder and quiz, show yecha first in one row and drag reorder',
    (tester) async {
      final storage = _MemStorage();
      var ctrl = AppController(storage: storage);
      await _pumpWindow(tester, ctrl);

      expect(find.byKey(const ValueKey('home-recorder-card')), findsNothing);
      expect(find.text('全部工具'), findsOneWidget);
      expect(find.text('07'), findsOneWidget);
      expect(find.byKey(const ValueKey('mini-tool-card-quiz')), findsNothing);
      expect(find.text('梦幻答题器'), findsNothing);
      expect(find.text('小工具合集'), findsNothing);
      expect(find.text('即将上线'), findsNothing);
      expect(find.text('剪贴板历史'), findsNothing);
      expect(find.text('批量重命名'), findsNothing);

      const kinds = [
        'yecha',
        'wuse',
        'xinghui',
        'gem',
        'jingmai',
        'dungeon',
        'paohuan',
      ];
      final tops = <String, double>{};
      final lefts = <String, double>{};
      for (final kind in kinds) {
        final card = find.byKey(ValueKey('mini-tool-card-$kind'));
        expect(card, findsOneWidget);
        tops[kind] = tester.getTopLeft(card).dy;
        lefts[kind] = tester.getTopLeft(card).dx;
        expect(tops[kind], tops['yecha']);
      }
      for (var i = 1; i < kinds.length; i++) {
        expect(lefts[kinds[i]]!, greaterThan(lefts[kinds[i - 1]]!));
      }

      final wuse = find.byKey(const ValueKey('mini-tool-card-wuse'));
      await tester.ensureVisible(wuse);
      await tester.pump(const Duration(milliseconds: 150));
      final gem = find.byKey(const ValueKey('mini-tool-card-gem'));
      final start = tester.getCenter(wuse);
      final end = tester.getCenter(gem);
      final gesture = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 40));
      for (var i = 1; i <= 8; i++) {
        await gesture.moveTo(Offset.lerp(start, end, i / 8)!);
        await tester.pump(const Duration(milliseconds: 30));
      }
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      const expected = [
        MiniToolKind.yecha,
        MiniToolKind.quiz,
        MiniToolKind.xinghui,
        MiniToolKind.gem,
        MiniToolKind.wuse,
        MiniToolKind.jingmai,
        MiniToolKind.dungeon,
        MiniToolKind.paohuan,
      ];
      expect(ctrl.homeToolOrder, expected);

      await _flush(tester, ctrl);
      ctrl = AppController(storage: storage);
      await _pumpWindow(tester, ctrl);
      expect(ctrl.homeToolOrder, expected);
      expect(find.byKey(const ValueKey('mini-tool-card-wuse')), findsOneWidget);
      await _flush(tester, ctrl);
    },
  );
}

const _summaryId = '5f32266166636f0e24d11e7a';
const _hgfzId = '61ad6095849ee200016d0c11';
const _shihouId = '61ad6095849ee200016d0c12';
const _hjjId = '61ad6095849ee200016d0c13';
const _nestedId = '61ad6095849ee200016d0c14';
const _lyxxId = '61ad6095849ee200016d0c15';

const _tinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAE0lEQVR4nGM8/+IMAwMDEwMYAAAeUQKHr3+v9AAAAABJRU5ErkJggg==';

const _guideTestHtml =
    """
<ul>
  <li><a href="https://ds.163.com/article/$_summaryId/?x=1&amp;y=2" target="_blank">副本任务汇总（副本攻略库）</a></li>
</ul>
<p align="center"><img src="https://img.example/20200811/031352-ustbdr6he8.png"></p>
<p>01<a href="https://ds.163.com/article/$_hgfzId/" target="_blank">皇宫飞贼</a></p>
<p>07校场演兵（暂无）</p>
<p align="center"><img src="https://img.example/20200811/031438-yq4lw85hfo.png"></p>
<p align="center"><img src="https://img.example/20201229/110153-p73nzghfd2.png"></p>
<p>01<a href="https://ds.163.com/article/$_shihouId/" target="_blank">石猴授徒</a></p>
<p align="center"><img src="https://img.example/20200829/230236-mkc1in8t2d.png"></p>
<p>01<a href="https://ds.163.com/article/$_hjjId/" target="_blank">黄金甲之谜</a></p>
<p align="center"><img src="https://img.example/20200829/230313-736wkh9n0z.png"></p>
<p>01<a href="https://ds.163.com/article/$_lyxxId/" target="_blank">六艺修行</a></p>
""";

String _guideFeedJson() {
  final content = jsonEncode({
    'body': {'longText': _guideTestHtml},
  });
  return jsonEncode({
    'code': 200,
    'errmsg': 'OK',
    'result': {
      'feed': {'content': content},
    },
  });
}

String _articleJson({
  required String id,
  required String title,
  required String longText,
  String subtitle = '',
}) {
  final content = jsonEncode({
    'body': {
      'title': title,
      'subTitle': subtitle,
      'longText': longText,
      'text': '#话题# 不应展示',
    },
  });
  return jsonEncode({
    'code': 200,
    'errmsg': 'OK',
    'result': {
      'feed': {'id': id, 'type': 6, 'content': content},
    },
  });
}

String _defaultArticleJson(String feedId) {
  switch (feedId) {
    case _shihouId:
      return _articleJson(
        id: feedId,
        title: '石猴授徒',
        subtitle: '副本任务流程',
        longText:
            """
<p align="center"><strong>一、任务说明</strong></p>
<p>点击<a href="https://ds.163.com/article/$_nestedId/" target="_blank">分支攻略</a>查看，<strong>重点</strong>注意事项。</p>
<p align="center"><img src="https://ok.166.net/demo/a.png" width="120" height="120"></p>
""",
      );
    case _nestedId:
      return _articleJson(id: feedId, title: '分支攻略', longText: '<p>分支正文内容</p>');
    case _hgfzId:
      return _articleJson(id: feedId, title: '皇宫飞贼', longText: '<p>皇宫飞贼正文</p>');
    case _hjjId:
      return _articleJson(
        id: feedId,
        title: '黄金甲之谜',
        longText: '<p>黄金甲之谜正文</p>',
      );
    case _summaryId:
      return _articleJson(
        id: feedId,
        title: '副本任务汇总（副本攻略库）',
        longText: '<p>汇总正文</p>',
      );
    default:
      return _articleJson(id: feedId, title: '攻略详情', longText: '<p>默认正文</p>');
  }
}

DungeonGuideRepository _guideRepo({
  Future<String> Function(String feedId)? articleFetcher,
}) {
  return DungeonGuideRepository(
    fetcher: () async => _guideFeedJson(),
    articleFetcher:
        articleFetcher ?? (feedId) async => _defaultArticleJson(feedId),
  );
}

Future<void> _waitForGuide(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 30));
    final count = find.byKey(const ValueKey('guide-count'));
    if (count.evaluate().isNotEmpty) {
      final text = tester.widget<Text>(count).data;
      if (text == null || !text.contains('加载中')) return;
    }
  }
}

Future<void> _waitForFinder(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 30));
    if (finder.evaluate().isNotEmpty) return;
  }
}
