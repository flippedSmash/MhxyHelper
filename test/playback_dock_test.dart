import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/native_playback.dart';
import 'package:mhxy_helper/core/storage.dart';
import 'package:mhxy_helper/core/utils.dart';
import 'package:mhxy_helper/models/state.dart';
import 'package:mhxy_helper/state/app_controller.dart';
import 'package:mhxy_helper/theme/tokens.dart';
import 'package:mhxy_helper/widgets/controller_scope.dart';
import 'package:mhxy_helper/widgets/playback_dock.dart';

class _MemStorage extends ScriptStorage {
  final Map<String, String> memory = {};

  @override
  String? read(String key) => memory[key];

  @override
  void write(String key, String value) => memory[key] = value;
}

Widget _harness(AppController ctrl) {
  return ControllerScope(
    controller: ctrl,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: Scaffold(
        body: Center(
          child: ListenableBuilder(
            listenable: ctrl,
            builder: (context, _) {
              final playback = ctrl.playback;
              if (playback == null) return const SizedBox.shrink();
              return ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: PlaybackDock(playback: playback),
              );
            },
          ),
        ),
      ),
    ),
  );
}

Future<void> _flush(WidgetTester tester, AppController ctrl) async {
  await tester.pumpWidget(const SizedBox());
  ctrl.dispose();
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('playback dock runs to completion, records the run, then auto-dismisses', (tester) async {
    final storage = _MemStorage();
    final ctrl = AppController(storage: storage);
    final script = ctrl.scriptById('seed-form-fill')!;
    final runsBefore = script.runCount;
    ctrl.triggerShortcut(script);

    await tester.pumpWidget(_harness(ctrl));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('正在执行'), findsOneWidget);
    expect(find.text('表单批量录入'), findsOneWidget);
    expect(find.text('停止'), findsOneWidget);
    expect(find.textContaining('步骤 '), findsOneWidget);
    expect(find.text('关闭'), findsNothing);

    // Still playing midway through the script.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('正在执行'), findsOneWidget);
    expect(ctrl.playback!.phase, PlaybackPhase.playing);

    // Past the total duration the dock flips to its done state.
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('执行完成'), findsOneWidget);
    expect(find.text('共 11 步，全部操作已执行完毕'), findsOneWidget);
    expect(find.text('关闭'), findsOneWidget);
    expect(ctrl.playback!.phase, PlaybackPhase.done);

    final ran = ctrl.scriptById('seed-form-fill')!;
    expect(ran.runCount, runsBefore + 1);
    expect(ran.lastRunAt, isNotNull);
    expect(storage.memory[AppController.storageKey], isNotNull);

    // The dismiss timer keeps the done state on screen briefly, then clears it.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('执行完成'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(ctrl.playback, isNull);
    expect(find.text('执行完成'), findsNothing);

    await _flush(tester, ctrl);
  });

  testWidgets('stop button halts playback immediately and toasts', (tester) async {
    final ctrl = AppController(storage: _MemStorage());
    final script = ctrl.scriptById('seed-weekly-report')!;
    final runsBefore = script.runCount;
    ctrl.triggerShortcut(script);

    await tester.pumpWidget(_harness(ctrl));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('周一报表导出'), findsOneWidget);

    await tester.tap(find.text('停止'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(ctrl.playback, isNull);
    expect(find.text('正在执行'), findsNothing);
    expect(ctrl.toasts.last.message, contains('已停止执行'));
    expect(ctrl.scriptById('seed-weekly-report')!.runCount, runsBefore);

    await _flush(tester, ctrl);
  });

  testWidgets(
    'macOS playback hands every recorded step to the native input bridge',
    (tester) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel(NativePlayback.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'requestAccess':
          case 'play':
            return true;
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      final script = ctrl.scriptById('seed-weekly-report')!;
      ctrl.triggerShortcut(script);

      await tester.pumpWidget(_harness(ctrl));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(calls.map((c) => c.method).toList(), ['requestAccess', 'play']);
      final args = Map<Object?, Object?>.from(calls[1].arguments as Map);
      final steps = (args['steps'] as List)
          .map((s) => Map<Object?, Object?>.from(s as Map))
          .toList();
      expect(steps, hasLength(script.steps.length));
      expect(steps.first['type'], 'click');
      expect(steps.first['x'], 248);
      expect(steps.first['y'], 176);
      expect(steps[4]['type'], 'scroll');
      expect(steps[4]['direction'], 'down');
      expect(steps[4]['amount'], 3);
      expect(steps[6]['type'], 'text');
      expect(steps[6]['text'], '2026-W51');
      expect(steps.last['type'], 'key');
      expect(steps.last['key'], 'Ctrl+C');
      expect(args['offsets'], stepStartOffsets(script.steps));
      expect(args['totalMs'], calcDuration(script.steps));

      // Stopping clears the dock, toasts, and cancels the native queue.
      await tester.tap(find.text('停止'));
      await tester.pump();
      expect(calls.map((c) => c.method).toList(), ['requestAccess', 'play', 'stop']);
      expect(ctrl.playback, isNull);

      await _flush(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'macOS playback aborts with a permission toast when input control access is denied',
    (tester) async {
      final calls = <String>[];
      const channel = MethodChannel(NativePlayback.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return call.method == 'requestAccess' ? false : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      ctrl.startPlayback(ctrl.scriptById('seed-weekly-report')!, PlaybackTrigger.click);

      await tester.pumpWidget(_harness(ctrl));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(calls, ['requestAccess']);
      expect(ctrl.playback, isNull);
      expect(find.text('正在执行'), findsNothing);
      expect(ctrl.toasts.last.tone, ToastTone.error);
      expect(ctrl.toasts.last.message, contains('设备控制和数据访问'));

      await _flush(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'Windows playback hands every recorded step to the native SendInput bridge',
    (tester) async {
      final calls = <MethodCall>[];
      const channel = MethodChannel(NativePlayback.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'requestAccess':
          case 'play':
            return true;
          default:
            return null;
        }
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      final script = ctrl.scriptById('seed-weekly-report')!;
      ctrl.triggerShortcut(script);

      await tester.pumpWidget(_harness(ctrl));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(calls.map((c) => c.method).toList(), ['requestAccess', 'play']);
      final args = Map<Object?, Object?>.from(calls[1].arguments as Map);
      final steps = (args['steps'] as List)
          .map((s) => Map<Object?, Object?>.from(s as Map))
          .toList();
      expect(steps, hasLength(script.steps.length));
      expect(steps.first['type'], 'click');
      expect(steps.last['type'], 'key');
      expect(steps.last['key'], 'Ctrl+C');
      expect(args['offsets'], stepStartOffsets(script.steps));
      expect(args['totalMs'], calcDuration(script.steps));

      await tester.tap(find.text('停止'));
      await tester.pump();
      expect(calls.map((c) => c.method).toList(), ['requestAccess', 'play', 'stop']);
      expect(ctrl.playback, isNull);

      await _flush(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'Windows playback aborts with a Windows-specific toast when the native bridge is unavailable',
    (tester) async {
      const channel = MethodChannel(NativePlayback.channelName);
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        return call.method == 'requestAccess' ? false : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(storage: _MemStorage());
      ctrl.startPlayback(ctrl.scriptById('seed-weekly-report')!, PlaybackTrigger.click);

      await tester.pumpWidget(_harness(ctrl));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(ctrl.playback, isNull);
      expect(find.text('正在执行'), findsNothing);
      expect(ctrl.toasts.last.tone, ToastTone.error);
      expect(ctrl.toasts.last.message, '原生输入回放不可用，无法执行脚本');

      await _flush(tester, ctrl);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
