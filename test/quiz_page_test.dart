import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/festival_quiz.dart';
import 'package:mhxy_helper/core/quiz_ocr.dart';
import 'package:mhxy_helper/core/storage.dart';
import 'package:mhxy_helper/core/tiku_search.dart';
import 'package:mhxy_helper/core/window_ocr.dart';
import 'package:mhxy_helper/models/quiz.dart';
import 'package:mhxy_helper/models/state.dart';
import 'package:mhxy_helper/pages/home_page.dart';
import 'package:mhxy_helper/pages/quiz_page.dart';
import 'package:mhxy_helper/state/app_controller.dart';
import 'package:mhxy_helper/theme/tokens.dart';
import 'package:mhxy_helper/widgets/controller_scope.dart';

class _MemStorage extends ScriptStorage {
  final Map<String, String> _memory = {};

  @override
  String? read(String key) => _memory[key];

  @override
  void write(String key, String value) => _memory[key] = value;
}


class _SyncAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final data = await load(key);
    return utf8.decode(Uint8List.sublistView(data));
  }
}

class _StaticFestivalService extends FestivalQuizService {
  _StaticFestivalService(this.result);
  final AutoAnswerResult result;
  int resolveCalls = 0;

  @override
  Future<QuizBankSummary> loadBank(QuizBank bank) async =>
      const QuizBankSummary(questionCount: 574, skillCount: 320);

  @override
  Future<AutoAnswerResult> resolve(
    QuizBank bank,
    OcrSnapshot snapshot, {
    CapturedImage? image,
  }) async {
    resolveCalls++;
    return result;
  }
}

const Map<String, Object> _questionJson = {
  'category': '古代常识',
  'question': '被称为“七绝圣手”的唐代诗人是',
  'answers': ['王昌龄', '苏轼', '杜甫', '王维'],
};

String _jsonp(List<Map<String, Object>> items) =>
    'show(${jsonEncode({'data': items, 'result': 'ok'})});';

void _useDesktopViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _harness(
  AppController ctrl, {
  TikuSearchService? service,
  FestivalQuizService? festivalService,
  Duration interval = const Duration(milliseconds: 900),
}) {
  return ControllerScope(
    controller: ctrl,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: Scaffold(
        body: SizedBox(
          width: 1280,
          height: 800,
          child: QuizPage(controller: ctrl, searchService: service, festivalService: festivalService, watchInterval: interval),
        ),
      ),
    ),
  );
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxSteps = 30,
  Duration step = const Duration(milliseconds: 20),
}) async {
  for (var i = 0; i < maxSteps && !condition(); i++) {
    await tester.pump(step);
  }
}

Future<void> _pumpUntilReal(
  WidgetTester tester,
  bool Function() condition, {
  int maxSteps = 80,
}) async {
  for (var i = 0; i < maxSteps && !condition(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _teardown(WidgetTester tester, AppController ctrl) async {
  await tester.pumpWidget(const SizedBox());
  ctrl.dispose();
  await tester.pump(const Duration(milliseconds: 300));
}


Future<void> _pickWindowAndStart(WidgetTester tester) async {
  await tester.tap(find.text('选择答题窗口'));
  await _pumpUntil(tester, () => find.text('屏幕上的窗口').evaluate().isNotEmpty);
  await tester.tap(find.text('梦幻西游 ONLINE'));
  await tester.pump();
  await tester.tap(find.text('开始监视'));
}

void main() {
  testWidgets('manual search queries the official endpoint and highlights the answer', (tester) async {
    _useDesktopViewport(tester);
    final uris = <Uri>[];
    final service = TikuSearchService(fetcher: (uri) async {
      uris.add(uri);
      final q = uri.queryParameters['q'] ?? '';
      if (q.contains('七绝圣手')) return _jsonp([_questionJson]);
      return _jsonp(const []);
    });
    final ctrl = AppController(storage: _MemStorage());
    await tester.pumpWidget(_harness(ctrl, service: service));
    await tester.pump();

    expect(find.text('查询结果'), findsOneWidget);
    expect(find.text('输入关键词开始查题'), findsOneWidget);
    expect(find.textContaining('仅支持 macOS 与 Windows 桌面版'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '七绝圣手');
    await tester.pump();
    await tester.tap(find.text('搜索'));
    await _pumpUntil(tester, () => find.text('王昌龄').evaluate().isNotEmpty);

    expect(uris, hasLength(1));
    expect(uris.single.host, 'xyqtbq.webapp.163.com');
    expect(uris.single.queryParameters['q'], '七绝圣手');
    expect(uris.single.queryParameters['c'], '');
    expect(uris.single.queryParameters['f'], 'show');
    expect(find.text('最佳匹配'), findsOneWidget);
    expect(find.text('精确匹配'), findsOneWidget);
    expect(find.textContaining('七绝圣手'), findsWidgets);
    expect(find.text('王昌龄'), findsOneWidget);
    expect(find.text('苏轼'), findsOneWidget);
    expect(find.text('答案'), findsOneWidget);
    expect(find.text('古代常识'), findsNWidgets(2));

    await _teardown(tester, ctrl);
  });

  testWidgets('typing a keyword searches automatically without tapping the search button', (tester) async {
    _useDesktopViewport(tester);
    final queries = <String>[];
    final service = TikuSearchService(fetcher: (uri) async {
      final q = uri.queryParameters['q'] ?? '';
      queries.add(q);
      if (q.contains('七绝圣手')) return _jsonp([_questionJson]);
      return _jsonp(const []);
    });
    final ctrl = AppController(storage: _MemStorage());
    await tester.pumpWidget(_harness(ctrl, service: service));
    await tester.pump();

    await tester.enterText(find.byType(TextField), '七绝');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.enterText(find.byType(TextField), '七绝圣手');
    await tester.pump(const Duration(milliseconds: 200));
    expect(queries, isEmpty);
    expect(find.text('正在搜索官方题库…'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 200));
    await _pumpUntil(tester, () => find.text('王昌龄').evaluate().isNotEmpty);
    expect(queries, ['七绝圣手']);
    expect(find.text('王昌龄'), findsOneWidget);

    // Clearing the field resets the result state without issuing a request.
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.text('输入关键词开始查题'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(queries, ['七绝圣手']);

    await _teardown(tester, ctrl);
  });

  testWidgets('category chip re-runs the search and shows the scoped empty state', (tester) async {
    _useDesktopViewport(tester);
    final uris = <Uri>[];
    final service = TikuSearchService(fetcher: (uri) async {
      uris.add(uri);
      final c = uri.queryParameters['c'] ?? '';
      if (c == '历史知识') return _jsonp(const []);
      return _jsonp([_questionJson]);
    });
    final ctrl = AppController(storage: _MemStorage());
    await tester.pumpWidget(_harness(ctrl, service: service));
    await tester.enterText(find.byType(TextField), '七绝圣手');
    await tester.pump();
    await tester.tap(find.text('搜索'));
    await _pumpUntil(tester, () => find.text('王昌龄').evaluate().isNotEmpty);
    expect(find.text('王昌龄'), findsOneWidget);

    await tester.tap(find.text('历史知识'));
    await _pumpUntil(tester, () => find.text('没有找到相关题目').evaluate().isNotEmpty);
    expect(uris.last.queryParameters['c'], '历史知识');
    expect(find.textContaining('当前分类「历史知识」下没有结果'), findsOneWidget);
    final requestsBeforeAll = uris.length;

    await tester.tap(find.text('全部'));
    await _pumpUntil(tester, () => find.text('王昌龄').evaluate().isNotEmpty);
    expect(uris.length, requestsBeforeAll);
    expect(find.text('王昌龄'), findsOneWidget);

    await _teardown(tester, ctrl);
  });

  testWidgets('typo query falls back to fuzzy matching and shows confidence', (tester) async {
    _useDesktopViewport(tester);
    final queries = <String>[];
    final service = TikuSearchService(fetcher: (uri) async {
      final q = uri.queryParameters['q'] ?? '';
      queries.add(q);
      if (q.contains('七绝圣手') || q == '的唐代诗人是') return _jsonp([_questionJson]);
      return _jsonp(const []);
    });
    final ctrl = AppController(storage: _MemStorage());
    await tester.pumpWidget(_harness(ctrl, service: service));
    await tester.enterText(find.byType(TextField), '被称为七绝胜手的唐代诗人是');
    await tester.pump();
    await tester.tap(find.text('搜索'));
    await _pumpUntil(tester, () => find.text('王昌龄').evaluate().isNotEmpty);

    expect(find.text('王昌龄'), findsOneWidget);
    expect(find.text('模糊匹配'), findsOneWidget);
    expect(find.textContaining('模糊匹配 '), findsOneWidget);
    expect(queries.length, greaterThan(1));
    expect(queries.first, '被称为七绝胜手的唐代诗人是');

    await _teardown(tester, ctrl);
  });

  testWidgets('search failure shows the error state and retry recovers', (tester) async {
    _useDesktopViewport(tester);
    var calls = 0;
    final service = TikuSearchService(fetcher: (uri) async {
      calls++;
      if (calls == 1) throw Exception('network down');
      return _jsonp([_questionJson]);
    });
    final ctrl = AppController(storage: _MemStorage());
    await tester.pumpWidget(_harness(ctrl, service: service));
    await tester.enterText(find.byType(TextField), '七绝圣手');
    await tester.pump();
    await tester.tap(find.text('搜索'));
    await _pumpUntil(tester, () => find.text('搜索失败').evaluate().isNotEmpty);

    expect(find.text('搜索失败'), findsOneWidget);
    expect(find.text('无法连接官方题库，请检查网络后重试'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await _pumpUntil(tester, () => find.text('王昌龄').evaluate().isNotEmpty);
    expect(find.text('王昌龄'), findsOneWidget);

    await _teardown(tester, ctrl);
  });

  testWidgets('home hides the quiz tool card while the quiz page still returns home via breadcrumb', (tester) async {
    _useDesktopViewport(tester);
    final ctrl = AppController(storage: _MemStorage());
    final service = TikuSearchService(fetcher: (_) async => _jsonp(const []));
    await tester.pumpWidget(ControllerScope(
      controller: ctrl,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) => SizedBox(
              width: 1280,
              height: 800,
              child: ctrl.view is QuizView
                  ? QuizPage(controller: ctrl, searchService: service)
                  : HomePage(controller: ctrl),
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    expect(find.byKey(const ValueKey('mini-tool-card-quiz')), findsNothing);
    expect(find.text('梦幻答题器'), findsNothing);
    expect(find.text('剪贴板历史'), findsNothing);
    expect(find.text('批量重命名'), findsNothing);
    expect(find.text('文本片段'), findsNothing);

    ctrl.openQuiz();
    await tester.pump();
    expect(ctrl.view, isA<QuizView>());
    await tester.pump();
    expect(find.text('查询结果'), findsOneWidget);

    await tester.tap(find.text('工具箱'));
    await tester.pump();
    expect(ctrl.view, isA<HomeView>());
    expect(find.text('梦幻答题器'), findsNothing);
    expect(find.text('剪贴板历史'), findsNothing);

    await _teardown(tester, ctrl);
  });

  testWidgets(
    'macOS auto search lists windows, OCRs the chosen window and shows the answer',
    (tester) async {
      _useDesktopViewport(tester);
      const channel = MethodChannel(WindowOcr.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      var ocrCount = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'requestAccess':
            return true;
          case 'openSettings':
            return null;
          case 'listWindows':
            return [
              {'id': 42, 'title': '梦幻西游 ONLINE', 'owner': '梦幻西游', 'width': 1280, 'height': 720},
              {'id': 43, 'title': '访达', 'owner': 'Finder', 'width': 800, 'height': 600},
            ];
          case 'ocrWindow':
            ocrCount++;
            return {
              'width': 1280,
              'height': 720,
              'lines': [
                {'text': '梦幻西游', 'x': 0.1, 'y': 0.02, 'w': 0.1, 'h': 0.03},
                {'text': '第 1 题', 'x': 0.1, 'y': 0.1, 'w': 0.1, 'h': 0.03},
                {'text': '被称为“七绝圣手”的唐代诗人是？', 'x': 0.1, 'y': 0.2, 'w': 0.8, 'h': 0.05},
                {'text': 'A. 王昌龄', 'x': 0.1, 'y': 0.3, 'w': 0.2, 'h': 0.04},
                {'text': 'B. 苏轼', 'x': 0.1, 'y': 0.36, 'w': 0.2, 'h': 0.04},
              ],
            };
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final fetched = <String>[];
      final service = TikuSearchService(fetcher: (uri) async {
        final q = uri.queryParameters['q'] ?? '';
        fetched.add(q);
        if (q.contains('七绝圣手')) return _jsonp([_questionJson]);
        return _jsonp(const []);
      });
      final ctrl = AppController(storage: _MemStorage());
      await tester.pumpWidget(_harness(
        ctrl,
        service: service,
        interval: const Duration(milliseconds: 50),
      ));
      await tester.pump();
      expect(find.text('尚未选择答题窗口'), findsOneWidget);

      await tester.tap(find.text('选择答题窗口'));
      await _pumpUntil(tester, () => find.text('屏幕上的窗口').evaluate().isNotEmpty);
      expect(find.text('屏幕上的窗口'), findsOneWidget);
      expect(find.text('梦幻西游 ONLINE'), findsOneWidget);
      expect(find.text('梦幻西游 · 1280 × 720'), findsOneWidget);

      await tester.tap(find.text('梦幻西游 ONLINE'));
      await tester.pump();
      await tester.tap(find.text('开始监视'));
      await _pumpUntil(tester, () => find.text('王昌龄').evaluate().isNotEmpty);

      expect(find.text('监视中'), findsOneWidget);
      expect(find.text('正确答案'), findsOneWidget);
      expect(find.text('王昌龄'), findsOneWidget);
      expect(find.text('已找到匹配答案'), findsOneWidget);
      expect(find.text('识别到：被称为“七绝圣手”的唐代诗人是？'), findsOneWidget);
      final ocrCalls = calls.where((c) => c.method == 'ocrWindow').toList();
      expect(ocrCalls, isNotEmpty);
      final args = Map<Object?, Object?>.from(ocrCalls.first.arguments as Map);
      expect(args['windowId'], 42);
      expect(fetched, isNotEmpty);
      expect(fetched.first, contains('七绝圣手'));

      final fetchedBefore = fetched.length;
      final ocrBefore = ocrCount;
      await tester.pump(const Duration(milliseconds: 70));
      await tester.pump(const Duration(milliseconds: 20));
      expect(ocrCount, greaterThan(ocrBefore));
      expect(fetched.length, fetchedBefore);

      await tester.tap(find.text('停止监视'));
      await tester.pump();
      expect(find.text('未启动'), findsOneWidget);
      final ocrAfterStop = ocrCount;
      await tester.pump(const Duration(milliseconds: 200));
      expect(ocrCount, ocrAfterStop);

      await _teardown(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'macOS auto search explains missing screen recording access and re-checks after granting',
    (tester) async {
      _useDesktopViewport(tester);
      const channel = MethodChannel(WindowOcr.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var granted = false;
      var openedSettings = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'requestAccess':
            return granted;
          case 'openSettings':
            openedSettings++;
            return null;
          case 'listWindows':
            return granted
                ? [
                    {'id': 7, 'title': '梦幻西游', 'owner': 'Game', 'width': 1024, 'height': 768},
                  ]
                : <Object?>[];
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      await tester.pumpWidget(_harness(
        ctrl,
        service: TikuSearchService(fetcher: (_) async => _jsonp(const [])),
      ));
      await tester.pump();
      await tester.tap(find.text('选择答题窗口'));
      await _pumpUntil(tester, () => find.text('需要「屏幕录制」权限').evaluate().isNotEmpty);

      expect(find.text('需要「屏幕录制」权限'), findsOneWidget);
      expect(find.textContaining('隐私与安全性 → 屏幕录制'), findsOneWidget);
      await tester.tap(find.text('打开系统设置'));
      await tester.pump();
      expect(openedSettings, 1);

      granted = true;
      await tester.tap(find.text('重新检测'));
      await _pumpUntil(tester, () => find.text('屏幕上的窗口').evaluate().isNotEmpty);
      expect(find.text('屏幕上的窗口'), findsOneWidget);
      expect(find.text('梦幻西游'), findsOneWidget);

      await tester.tap(find.text('开始监视'));
      await tester.pump();
      expect(find.text('屏幕上的窗口'), findsOneWidget);
      expect(find.text('尚未选择答题窗口'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pump();
      expect(find.text('屏幕上的窗口'), findsNothing);

      await _teardown(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'Windows auto search recovers from a blocked window capture without macOS permission UI',
    (tester) async {
      _useDesktopViewport(tester);
      const channel = MethodChannel(WindowOcr.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var granted = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'requestAccess':
            return granted;
          case 'openSettings':
            fail('Windows should never open macOS privacy settings');
          case 'listWindows':
            return granted
                ? [
                    {'id': 9, 'title': '梦幻西游 ONLINE', 'owner': 'mhxy', 'width': 1280, 'height': 720},
                  ]
                : <Object?>[];
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      await tester.pumpWidget(_harness(
        ctrl,
        service: TikuSearchService(fetcher: (_) async => _jsonp(const [])),
      ));
      await tester.pump();
      await tester.tap(find.text('选择答题窗口'));
      await _pumpUntil(tester, () => find.text('无法开启窗口截屏').evaluate().isNotEmpty);

      expect(find.text('无法开启窗口截屏'), findsOneWidget);
      expect(find.textContaining('请确认要答题的窗口没有被最小化'), findsOneWidget);
      expect(find.text('打开系统设置'), findsNothing);
      expect(find.text('重新检测'), findsOneWidget);

      granted = true;
      await tester.tap(find.text('重新检测'));
      await _pumpUntil(tester, () => find.text('屏幕上的窗口').evaluate().isNotEmpty);
      expect(find.text('屏幕上的窗口'), findsOneWidget);
      expect(find.text('梦幻西游 ONLINE'), findsOneWidget);
      expect(find.text('mhxy · 1280 × 720'), findsOneWidget);

      await _teardown(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'Windows auto search OCRs the chosen window and shows the matched answer',
    (tester) async {
      _useDesktopViewport(tester);
      const channel = MethodChannel(WindowOcr.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'requestAccess':
            return true;
          case 'listWindows':
            return [
              {'id': 4201, 'title': '梦幻西游 ONLINE', 'owner': 'mhxy', 'width': 1280, 'height': 720},
            ];
          case 'ocrWindow':
            return {
              'width': 1280,
              'height': 720,
              'lines': [
                {'text': '第 1 题', 'x': 0.1, 'y': 0.08, 'w': 0.1, 'h': 0.03},
                {'text': '被称为“七绝圣手”的唐代诗人是？', 'x': 0.1, 'y': 0.18, 'w': 0.8, 'h': 0.05},
                {'text': 'A. 王昌龄', 'x': 0.1, 'y': 0.28, 'w': 0.2, 'h': 0.04},
              ],
            };
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final service = TikuSearchService(fetcher: (uri) async {
        final q = uri.queryParameters['q'] ?? '';
        if (q.contains('七绝圣手')) return _jsonp([_questionJson]);
        return _jsonp(const []);
      });
      final ctrl = AppController(storage: _MemStorage());
      await tester.pumpWidget(_harness(
        ctrl,
        service: service,
        interval: const Duration(milliseconds: 50),
      ));
      await tester.pump();

      await tester.tap(find.text('选择答题窗口'));
      await _pumpUntil(tester, () => find.text('屏幕上的窗口').evaluate().isNotEmpty);
      await tester.tap(find.text('梦幻西游 ONLINE'));
      await tester.pump();
      await tester.tap(find.text('开始监视'));
      await _pumpUntil(tester, () => find.text('王昌龄').evaluate().isNotEmpty);

      expect(find.text('监视中'), findsOneWidget);
      expect(find.text('正确答案'), findsOneWidget);
      expect(find.text('王昌龄'), findsOneWidget);
      final ocrCalls = calls.where((c) => c.method == 'ocrWindow').toList();
      expect(ocrCalls, isNotEmpty);
      final args = Map<Object?, Object?>.from(ocrCalls.first.arguments as Map);
      expect(args['windowId'], 4201);
      expect(calls.any((c) => c.method == 'openSettings'), isFalse);

      await tester.tap(find.text('停止监视'));
      await tester.pump();
      expect(find.text('未启动'), findsOneWidget);

      await _teardown(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets('bank selector switches between keju and festival banks and hides search for festivals', (tester) async {
    _useDesktopViewport(tester);
    final ctrl = AppController(storage: _MemStorage());
    await tester.pumpWidget(_harness(
      ctrl,
      service: TikuSearchService(fetcher: (_) async => _jsonp(const [])),
      festivalService: FestivalQuizService(bundle: _SyncAssetBundle()),
    ));
    await tester.pump();

    expect(find.text('科举会试'), findsOneWidget);
    expect(find.text('教师节'), findsOneWidget);
    expect(find.text('元宵节'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('查询结果'), findsOneWidget);

    await tester.tap(find.text('教师节'));
    await tester.pump();
    expect(find.text('教师节题库'), findsOneWidget);
    expect(find.text('仅自动答题'), findsOneWidget);
    expect(find.text('自动答题'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('查询结果'), findsNothing);
    expect(find.text('搜索'), findsNothing);
    await _pumpUntilReal(tester, () => find.text('看图说话 320 个技能图标').evaluate().isNotEmpty);
    expect(find.text('看图说话 320 个技能图标'), findsOneWidget);
    expect(find.text('谁是学霸 574 道题'), findsOneWidget);

    await tester.tap(find.text('元宵节'));
    await tester.pump();
    expect(find.text('元宵节题库'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('查询结果'), findsNothing);
    await _pumpUntilReal(tester, () => find.text('元宵灯谜 383 道题').evaluate().isNotEmpty);
    expect(find.text('元宵灯谜 383 道题'), findsOneWidget);

    await tester.tap(find.text('科举会试'));
    await tester.pump();
    expect(find.text('查询结果'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('自动搜索'), findsOneWidget);

    await _teardown(tester, ctrl);
  });

  testWidgets(
    'macOS yuanxiao bank OCRs the chosen window and shows the local official answer',
    (tester) async {
      _useDesktopViewport(tester);
      const channel = MethodChannel(WindowOcr.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'requestAccess':
            return true;
          case 'listWindows':
            return [
              {'id': 42, 'title': '梦幻西游 ONLINE', 'owner': '梦幻西游', 'width': 1280, 'height': 720},
            ];
          case 'ocrWindow':
            return {
              'width': 1280,
              'height': 720,
              'lines': [
                {'text': '元宵灯谜', 'x': 0.1, 'y': 0.05, 'w': 0.1, 'h': 0.03},
                {'text': '连答模式', 'x': 0.1, 'y': 0.09, 'w': 0.1, 'h': 0.03},
                {'text': '灯谜：陶渊明号', 'x': 0.1, 'y': 0.2, 'w': 0.8, 'h': 0.05},
              ],
            };
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      await tester.pumpWidget(_harness(
        ctrl,
        service: TikuSearchService(fetcher: (_) async => _jsonp(const [])),
        festivalService: FestivalQuizService(bundle: _SyncAssetBundle()),
        interval: const Duration(milliseconds: 50),
      ));
      await tester.pump();

      await tester.tap(find.text('元宵节'));
      await tester.pump();
      await _pickWindowAndStart(tester);
      await _pumpUntilReal(tester, () => find.text('五柳先生').evaluate().isNotEmpty);

      expect(find.text('监视中'), findsOneWidget);
      expect(find.text('正确答案'), findsOneWidget);
      expect(find.text('五柳先生'), findsOneWidget);
      expect(find.text('元宵灯谜'), findsOneWidget);
      expect(find.text('识别到：陶渊明号'), findsOneWidget);
      final ocrCalls = calls.where((c) => c.method == 'ocrWindow').toList();
      expect(ocrCalls, isNotEmpty);
      final args = Map<Object?, Object?>.from(ocrCalls.first.arguments as Map);
      expect(args['windowId'], 42);
      expect(args.containsKey('needImage'), isFalse);

      await tester.tap(find.text('停止监视'));
      await tester.pump();
      expect(find.text('未启动'), findsOneWidget);

      await _teardown(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'macOS teacher bank answers xueba statements with true or false locally',
    (tester) async {
      _useDesktopViewport(tester);
      const channel = MethodChannel(WindowOcr.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'requestAccess':
            return true;
          case 'listWindows':
            return [
              {'id': 42, 'title': '梦幻西游 ONLINE', 'owner': '梦幻西游', 'width': 1280, 'height': 720},
            ];
          case 'ocrWindow':
            return {
              'width': 1280,
              'height': 720,
              'lines': [
                {'text': '谁是学霸', 'x': 0.1, 'y': 0.05, 'w': 0.1, 'h': 0.03},
                {'text': '连答模式', 'x': 0.1, 'y': 0.09, 'w': 0.1, 'h': 0.03},
                {'text': '成语昙花一现原本出自佛经？', 'x': 0.1, 'y': 0.2, 'w': 0.8, 'h': 0.05},
              ],
            };
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      await tester.pumpWidget(_harness(
        ctrl,
        service: TikuSearchService(fetcher: (_) async => _jsonp(const [])),
        festivalService: FestivalQuizService(bundle: _SyncAssetBundle()),
        interval: const Duration(milliseconds: 50),
      ));
      await tester.pump();

      await tester.tap(find.text('教师节'));
      await tester.pump();
      await _pickWindowAndStart(tester);
      await _pumpUntilReal(tester, () => find.text('√ 正确').evaluate().isNotEmpty);

      expect(find.text('正确答案'), findsOneWidget);
      expect(find.text('√ 正确'), findsOneWidget);
      expect(find.text('谁是学霸'), findsOneWidget);
      expect(find.text('成语昙花一现原本出自佛经?'), findsWidgets);
      final ocrCalls = calls.where((c) => c.method == 'ocrWindow').toList();
      expect(ocrCalls, isNotEmpty);
      final args = Map<Object?, Object?>.from(ocrCalls.first.arguments as Map);
      expect(args['windowId'], 42);
      expect(args['needImage'], isTrue);

      await tester.tap(find.text('停止监视'));
      await tester.pump();
      await _teardown(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'macOS teacher bank requests the screenshot image and renders the matched icon answer',
    (tester) async {
      _useDesktopViewport(tester);
      final festival = _StaticFestivalService(
        AutoAnswerResult(
          hit: const QuizHit(
            question: QuizQuestion(
              question: '看图说话 · 选项：龙吟 / 活血 / 巨岩破 / 莲步轻舞',
              answers: ['巨岩破'],
              category: '普陀山',
            ),
            score: 0.92,
            direct: true,
          ),
          iconAsset: 'assets/quiz/teacher/204.png',
          matchNote: '图标识别匹配 92%',
          recognized: '龙吟 / 活血 / 巨岩破 / 莲步轻舞',
        ),
      );
      const channel = MethodChannel(WindowOcr.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'requestAccess':
            return true;
          case 'listWindows':
            return [
              {'id': 42, 'title': '梦幻西游 ONLINE', 'owner': '梦幻西游', 'width': 320, 'height': 200},
            ];
          case 'ocrWindow':
            return {
              'width': 320,
              'height': 200,
              'lines': [
                {'text': '连答模式', 'x': 0.05, 'y': 0.02, 'w': 0.12, 'h': 0.05},
                {
                  'text': '请指出下图中所对应的技能或法术名称:',
                  'x': 190 / 320,
                  'y': 80 / 200,
                  'w': 120 / 320,
                  'h': 14 / 200,
                },
                {'text': '龙吟', 'x': 0.48, 'y': 0.68, 'w': 0.12, 'h': 0.06},
                {'text': '活血', 'x': 0.65, 'y': 0.68, 'w': 0.12, 'h': 0.06},
                {'text': '巨岩破', 'x': 0.48, 'y': 0.82, 'w': 0.12, 'h': 0.06},
                {'text': '莲步轻舞', 'x': 0.65, 'y': 0.82, 'w': 0.12, 'h': 0.06},
              ],
              'image': {'width': 2, 'height': 2, 'rgba': Uint8List(16)},
            };
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      await tester.pumpWidget(_harness(
        ctrl,
        service: TikuSearchService(fetcher: (_) async => _jsonp(const [])),
        festivalService: festival,
        interval: const Duration(milliseconds: 50),
      ));
      await tester.pump();

      await tester.tap(find.text('教师节'));
      await tester.pump();
      await _pickWindowAndStart(tester);
      await _pumpUntil(tester, () => find.text('巨岩破').evaluate().isNotEmpty);

      expect(festival.resolveCalls, greaterThan(0));
      expect(find.text('监视中'), findsOneWidget);
      expect(find.text('正确答案'), findsOneWidget);
      expect(find.text('巨岩破'), findsOneWidget);
      expect(find.text('普陀山'), findsOneWidget);
      expect(find.textContaining('图标识别匹配 92%'), findsOneWidget);
      expect(find.textContaining('识别到：龙吟 / 活血 / 巨岩破 / 莲步轻舞'), findsOneWidget);
      final ocrCalls = calls.where((c) => c.method == 'ocrWindow').toList();
      expect(ocrCalls, isNotEmpty);
      final args = Map<Object?, Object?>.from(ocrCalls.first.arguments as Map);
      expect(args['windowId'], 42);
      expect(args['needImage'], isTrue);

      await tester.tap(find.text('停止监视'));
      await tester.pump();
      await _teardown(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );
}
