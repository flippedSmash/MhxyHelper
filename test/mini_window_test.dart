import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/storage.dart';
import 'package:mhxy_helper/core/window_mode.dart';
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

void main() {
  test('mini mode and titlebar controls call the native window channel', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel(NativeWindow.channelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    final ctrl = AppController(storage: _MemStorage());
    addTearDown(ctrl.dispose);

    ctrl.openTool(MiniToolKind.yecha);
    ctrl.setToolMini(true);
    expect(ctrl.toolMini, isTrue);
    await pumpEventQueue();
    expect(calls.single.method, 'enterMini');
    expect(calls.single.arguments, {'width': 494.0, 'height': 621.0});

    ctrl.setToolMini(false);
    await pumpEventQueue();
    expect(calls.last.method, 'exitMini');

    ctrl.setToolMini(true);
    await pumpEventQueue();
    ctrl.closeTool();
    expect(ctrl.toolMini, isFalse);
    await pumpEventQueue();
    expect(calls.last.method, 'exitMini');

    ctrl.openTool(MiniToolKind.paohuan);
    ctrl.setToolMini(true);
    await pumpEventQueue();
    expect(calls.last.method, 'enterMini');
    expect(calls.last.arguments, {'width': 518.0, 'height': 768.0});

    ctrl.setToolMini(false);
    await pumpEventQueue();
    ctrl.openTool(MiniToolKind.wuse);
    ctrl.setToolMini(true);
    expect(ctrl.toolMini, isFalse);

    ctrl.windowControl('最小化');
    await pumpEventQueue();
    expect(calls.last.method, 'minimize');
    ctrl.windowControl('最大化');
    await pumpEventQueue();
    expect(calls.last.method, 'toggleMaximize');
    ctrl.windowControl('关闭');
    await pumpEventQueue();
    expect(calls.last.method, 'close');
  });

  testWidgets('compact mini mode hides the main shell and restores it', (
    tester,
  ) async {
    final ctrl = AppController(storage: _MemStorage());
    addTearDown(ctrl.dispose);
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
          home: const DesktopHost(),
        ),
      ),
    );
    await tester.pump();

    final card = find.byKey(const ValueKey('mini-tool-card-yecha'));
    await tester.ensureVisible(card);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byType(StatusBar), findsOneWidget);
    var appRect = tester.getRect(find.byType(AppWindow));
    expect(appRect.left, closeTo(0, 0.1));
    expect(appRect.top, closeTo(0, 0.1));
    expect(appRect.width, closeTo(1400, 0.1));
    expect(appRect.height, closeTo(900, 0.1));
    var appSize = tester.getSize(find.byType(AppWindow));
    expect(appSize.width, closeTo(1280, 0.1));
    expect(appSize.height, closeTo(900 / (1400 / 1280), 0.1));

    tester.view.physicalSize = const Size(1000, 700);
    await tester.pump();
    appRect = tester.getRect(find.byType(AppWindow));
    expect(appRect.left, closeTo(0, 0.1));
    expect(appRect.top, closeTo(0, 0.1));
    expect(appRect.width, closeTo(1000, 0.1));
    expect(appRect.height, closeTo(700, 0.1));
    appSize = tester.getSize(find.byType(AppWindow));
    expect(appSize.width, closeTo(1280, 0.1));
    expect(appSize.height, closeTo(896, 0.1));

    tester.view.physicalSize = const Size(1600, 900);
    await tester.pump();
    appRect = tester.getRect(find.byType(AppWindow));
    expect(appRect.left, closeTo(0, 0.1));
    expect(appRect.top, closeTo(0, 0.1));
    expect(appRect.width, closeTo(1600, 0.1));
    expect(appRect.height, closeTo(900, 0.1));
    appSize = tester.getSize(find.byType(AppWindow));
    expect(appSize.width, closeTo(1600 / (900 / 800), 0.1));
    expect(appSize.height, closeTo(800, 0.1));

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('yecha-mini-toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(ctrl.toolMini, isTrue);
    expect(find.byType(StatusBar), findsNothing);
    expect(find.byKey(const ValueKey('yecha-mini-shell')), findsOneWidget);

    tester.view.physicalSize = const Size(494, 621);
    await tester.pump();
    appRect = tester.getRect(find.byType(AppWindow));
    expect(appRect.left, closeTo(0, 0.1));
    expect(appRect.top, closeTo(0, 0.1));
    expect(appRect.width, closeTo(494, 0.1));
    expect(appRect.height, closeTo(621, 0.1));
    var shellRect = tester.getRect(find.byKey(const ValueKey('yecha-mini-shell')));
    expect(shellRect.width, closeTo(494, 0.1));
    expect(shellRect.height, closeTo(621, 0.1));

    tester.view.physicalSize = const Size(988, 1242);
    await tester.pump();
    appRect = tester.getRect(find.byType(AppWindow));
    expect(appRect.left, closeTo(0, 0.1));
    expect(appRect.top, closeTo(0, 0.1));
    expect(appRect.width, closeTo(988, 0.1));
    expect(appRect.height, closeTo(1242, 0.1));

    tester.view.physicalSize = const Size(371, 466);
    await tester.pump();
    appRect = tester.getRect(find.byType(AppWindow));
    expect(appRect.left, closeTo(0, 0.1));
    expect(appRect.top, closeTo(0, 0.1));
    expect(appRect.width, closeTo(371, 0.1));
    expect(appRect.height, closeTo(466, 0.1));
    shellRect = tester.getRect(find.byKey(const ValueKey('yecha-mini-shell')));
    expect(shellRect.width, closeTo(371, 0.1));
    expect(shellRect.height, closeTo(466, 0.1));

    tester.view.physicalSize = const Size(720, 500);
    await tester.pump();
    appRect = tester.getRect(find.byType(AppWindow));
    expect(appRect.left, closeTo(0, 0.1));
    expect(appRect.top, closeTo(0, 0.1));
    expect(appRect.width, closeTo(720, 0.1));
    expect(appRect.height, closeTo(500, 0.1));

    tester.view.physicalSize = const Size(494, 621);
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('yecha-mini-toggle')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(ctrl.toolMini, isFalse);
    expect(find.byType(StatusBar), findsOneWidget);
    expect(find.byKey(const ValueKey('yecha-mini-shell')), findsNothing);
  });
}
