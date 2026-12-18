import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/storage.dart';
import 'package:mhxy_helper/core/system_keys.dart';
import 'package:mhxy_helper/models/script.dart';
import 'package:mhxy_helper/models/state.dart';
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
        scrollBehavior: const NoScrollbarBehavior(),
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

Future<void> _startRecording(WidgetTester tester) async {
  await tester.tap(find.text('开始录制'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 60));
}

Future<void> _flush(WidgetTester tester, AppController ctrl) async {
  await tester.pumpWidget(const SizedBox());
  ctrl.dispose();
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets(
    'recording captures operator-defined input including Command + ~ and opens a naming dialog',
    (tester) async {
      final storage = _MemStorage();
      final ctrl = AppController(storage: storage);
      ctrl.openRecorder();
      await _pumpWindow(tester, ctrl);

      // Idle stage: no preset customer form and no canned demo.
      expect(find.text('客户信息录入'), findsNothing);
      expect(find.text('客户姓名'), findsNothing);
      expect(find.text('自动演示一次'), findsNothing);
      expect(find.text('准备好了就开始录制'), findsOneWidget);

      final clickPoint = tester.getCenter(find.text('准备好了就开始录制'));
      await _startRecording(tester);

      // Recording uses a neutral capture surface defined by the operator's actions.
      expect(find.text('客户信息录入'), findsNothing);
      expect(find.text('操作由你定义'), findsOneWidget);
      expect(find.text('录制中'), findsOneWidget);

      await tester.tapAt(clickPoint);
      await tester.pump(const Duration(milliseconds: 120));

      await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('hi'), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.backquote);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump(const Duration(milliseconds: 60));

      expect(find.text('按下 ⌘ + ~'), findsOneWidget);
      expect(find.text('⌘'), findsOneWidget);
      expect(find.text('~'), findsOneWidget);

      // Esc stops recording and pops up the naming dialog.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final review = ctrl.review;
      expect(review, isNotNull);
      expect(find.text('录制完成，请输入脚本名称'), findsOneWidget);
      expect(
        review!.steps.map((s) => s.type).toList(),
        [StepType.click, StepType.text, StepType.key],
      );
      expect(review.steps[1].text, 'hi');
      expect(review.steps[2].key, 'Meta+Backquote');

      // Save with a custom name entered in the dialog.
      await tester.enterText(find.byType(TextField), '我的录制');
      await tester.pump();
      await tester.tap(find.text('保存并生成文件'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(ctrl.review, isNull);
      expect(ctrl.view, isA<ListPageView>());
      final created = ctrl.scripts.first;
      expect(created.name, '我的录制');
      expect(created.steps[2].key, 'Meta+Backquote');
      expect(storage.memory[AppController.storageKey], contains('我的录制'));

      await _flush(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('naming dialog rejects blank names and cancel returns to an idle stage', (tester) async {
    final ctrl = AppController(storage: _MemStorage());
    ctrl.openRecorder();
    await _pumpWindow(tester, ctrl);
    await _startRecording(tester);

    final clickPoint = tester.getCenter(find.text('准备好了就开始录制'));
    await tester.tapAt(clickPoint);
    await tester.pump(const Duration(milliseconds: 80));

    // The on-stage stop button ends recording without being recorded as a click.
    await tester.tap(find.text('结束录制'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(ctrl.review, isNotNull);
    expect(ctrl.review!.steps, hasLength(1));
    expect(ctrl.review!.steps.single.type, StepType.click);
    expect(find.text('录制完成，请输入脚本名称'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('保存并生成文件'));
    await tester.pump();
    expect(find.text('请输入脚本名称，保存后仍可在列表中重命名。'), findsOneWidget);
    expect(ctrl.review, isNotNull);

    await tester.tap(find.text('放弃录制'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(ctrl.review, isNull);
    expect(ctrl.view, isA<RecordView>());
    expect(ctrl.toasts.last.message, '已放弃本次录制');
    expect(find.text('待机'), findsOneWidget);
    expect(find.text('0 步'), findsOneWidget);
    expect(find.text('准备好了就开始录制'), findsOneWidget);

    await _flush(tester, ctrl);
  });

  testWidgets(
    'native system-combo events (Command + Tab) are recorded and the tap toggles with recording',
    (tester) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel(SystemKeyBridge.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'setActive' && call.arguments == true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      ctrl.openRecorder();
      await _pumpWindow(tester, ctrl);
      await _startRecording(tester);

      expect(calls.where((c) => c.method == 'setActive' && c.arguments == true), isNotEmpty);
      expect(ctrl.toasts.any((t) => t.message.contains('输入监控')), isFalse);

      await messenger.handlePlatformMessage(
        SystemKeyBridge.channelName,
        const StandardMethodCodec().encodeMethodCall(const MethodCall('combo', 'Meta+Tab')),
        (_) {},
      );
      await tester.pump(const Duration(milliseconds: 80));

      expect(find.text('按下 ⌘ + Tab'), findsOneWidget);
      expect(find.text('⌘'), findsOneWidget);
      expect(find.text('Tab'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(calls.where((c) => c.method == 'setActive' && c.arguments == false), isNotEmpty);
      final review = ctrl.review;
      expect(review, isNotNull);
      expect(review!.steps.last.type, StepType.key);
      expect(review.steps.last.key, 'Meta+Tab');

      await _flush(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'recording warns once per session when the native system-key tap is unavailable',
    (tester) async {
      const channel = MethodChannel(SystemKeyBridge.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => false);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      ctrl.openRecorder();
      await _pumpWindow(tester, ctrl);
      await _startRecording(tester);
      await tester.pump();

      int warnings() => ctrl.toasts.where((t) => t.message.contains('输入监控')).length;
      expect(warnings(), 1);

      // Esc with no steps ends the attempt; starting again stays quiet.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _startRecording(tester);
      await tester.pump();
      expect(warnings(), 1);

      await _flush(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'Windows recording shows Win shortcut copy and captures native Win + Tab combos',
    (tester) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel(SystemKeyBridge.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return call.method == 'setActive' && call.arguments == true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      ctrl.openRecorder();
      await _pumpWindow(tester, ctrl);

      expect(find.textContaining('按快捷键（如 Win + ~）'), findsOneWidget);
      expect(find.textContaining('按下的按键与快捷键（如 Win + ~）会记录为按键步骤'), findsOneWidget);
      expect(find.text('Win + ~、Ctrl + C、Alt + Tab 等组合键都会单独记录'), findsOneWidget);

      final clickPoint = tester.getCenter(find.text('准备好了就开始录制'));
      await _startRecording(tester);
      expect(calls.where((c) => c.method == 'setActive' && c.arguments == true), isNotEmpty);

      await tester.tapAt(clickPoint);
      await tester.pump(const Duration(milliseconds: 120));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.backquote);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('按下 Win + ~'), findsOneWidget);
      expect(find.text('Win'), findsOneWidget);
      expect(find.text('~'), findsOneWidget);

      await messenger.handlePlatformMessage(
        SystemKeyBridge.channelName,
        const StandardMethodCodec().encodeMethodCall(const MethodCall('combo', 'Meta+Tab')),
        (_) {},
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('按下 Win + Tab'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(calls.where((c) => c.method == 'setActive' && c.arguments == false), isNotEmpty);
      final review = ctrl.review;
      expect(review, isNotNull);
      expect(review!.steps.map((s) => s.type).toList(), [StepType.click, StepType.key, StepType.key]);
      expect(review.steps[1].key, 'Meta+Backquote');
      expect(review.steps[2].key, 'Meta+Tab');

      await _flush(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'Windows recording warns once with Windows-specific copy when the system-key hook is unavailable',
    (tester) async {
      const channel = MethodChannel(SystemKeyBridge.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => false);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      ctrl.openRecorder();
      await _pumpWindow(tester, ctrl);
      await _startRecording(tester);
      await tester.pump();

      int warnings() => ctrl.toasts.where((t) => t.message.contains('系统快捷键监听不可用')).length;
      expect(warnings(), 1);
      expect(ctrl.toasts.any((t) => t.message.contains('输入监控')), isFalse);
      expect(ctrl.toasts.any((t) => t.message.contains('Win 组合键与 Alt + Tab')), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _startRecording(tester);
      await tester.pump();
      expect(warnings(), 1);

      await _flush(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
