import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/storage.dart';
import 'package:mhxy_helper/models/state.dart';
import 'package:mhxy_helper/pages/editor_page.dart';
import 'package:mhxy_helper/state/app_controller.dart';
import 'package:mhxy_helper/theme/tokens.dart';

class _MemStorage extends ScriptStorage {
  final Map<String, String> _memory = {};

  @override
  String? read(String key) => _memory[key];

  @override
  void write(String key, String value) => _memory[key] = value;
}

Future<AppController> _pumpEditor(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final ctrl = AppController(storage: _MemStorage());
  final script = ctrl.scripts.firstWhere((s) => s.id == 'seed-form-fill');
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      scrollBehavior: const NoScrollbarBehavior(),
      home: Scaffold(body: EditorPage(controller: ctrl, script: script)),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
  return ctrl;
}

Future<void> _flush(WidgetTester tester, AppController ctrl) async {
  await tester.pumpWidget(const SizedBox());
  ctrl.dispose();
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('scale preset adjusts waits and save persists the result', (tester) async {
    final ctrl = await _pumpEditor(tester);

    expect(find.text('已保存'), findsOneWidget);

    await tester.tap(find.text('0.5× 紧凑'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('×0.50'), findsOneWidget);
    expect(find.text('一键应用 · 10 处间隔'), findsOneWidget);
    // Choosing a preset alone does not modify the steps yet.
    expect(find.text('已保存'), findsOneWidget);

    await tester.tap(find.text('一键应用 · 10 处间隔'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(ctrl.toasts.last.message, contains('已调整 10 处间隔'));
    expect(find.text('有未保存修改'), findsOneWidget);
    // Scale resets to 1.0 after applying, so the action button disables.
    expect(find.text('当前倍率无变化'), findsOneWidget);

    await tester.tap(find.text('保存脚本'));
    await tester.pump(const Duration(milliseconds: 300));

    final saved = ctrl.scriptById('seed-form-fill')!;
    expect([for (final s in saved.steps) s.waitMs],
        [0, 230, 210, 190, 180, 150, 260, 320, 380, 440, 460]);
    expect(ctrl.view, isA<ListPageView>());
    expect(saved.steps.length, 11);

    await _flush(tester, ctrl);
  });

  testWidgets('uniform preset applies and cancel asks before discarding', (tester) async {
    final ctrl = await _pumpEditor(tester);

    await tester.tap(find.text('统一设为'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('统一设为 300 ms · 9 处'), findsOneWidget);

    await tester.tap(find.text('500 ms'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('统一设为 500 ms · 10 处'), findsOneWidget);

    await tester.tap(find.text('统一设为 500 ms · 10 处'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(ctrl.toasts.last.message, contains('已调整 10 处间隔'));
    expect(find.text('有未保存修改'), findsOneWidget);

    // Cancel with unsaved edits opens the discard confirmation.
    await tester.tap(find.text('取消'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('放弃未保存的修改？'), findsOneWidget);

    await tester.tap(find.text('继续编辑'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('放弃未保存的修改？'), findsNothing);

    await tester.tap(find.text('取消'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('放弃修改'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(ctrl.view, isA<ListPageView>());
    // Nothing was saved.
    final original = ctrl.scriptById('seed-form-fill')!;
    expect(original.steps[1].waitMs, 460);

    await _flush(tester, ctrl);
  });

  testWidgets('add-step menu appends a key step and saves', (tester) async {
    final ctrl = await _pumpEditor(tester);

    await tester.tap(find.text('添加步骤'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    final clickItem = find.text('在指定屏幕坐标点击鼠标');
    expect(clickItem, findsOneWidget);
    expect(find.text('键入一段文字内容'), findsOneWidget);
    expect(find.text('按下单个按键或组合键'), findsOneWidget);
    expect(find.text('向上或向下滚动滚轮'), findsOneWidget);

    // The menu opens right-aligned below the trigger and finishes its fade-in.
    final triggerRect = tester.getRect(find.text('添加步骤'));
    final menuBox = tester.getRect(
      find
          .ancestor(
            of: clickItem,
            matching: find.byWidgetPredicate(
              (w) => w is Container && w.constraints?.minWidth == 256 && w.constraints?.maxWidth == 256,
            ),
          )
          .first,
    );
    expect(menuBox.width, 256);
    expect(menuBox.top, greaterThanOrEqualTo(triggerRect.bottom));
    expect(menuBox.left, lessThan(triggerRect.left));
    expect(menuBox.right, greaterThan(triggerRect.right));
    final menuOpacity = tester.widget<Opacity>(
      find.ancestor(of: clickItem, matching: find.byType(Opacity)).first,
    );
    expect(menuOpacity.opacity, 1.0);

    await tester.tap(find.text('按下单个按键或组合键'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('在指定屏幕坐标点击鼠标'), findsNothing);

    expect(find.text('有未保存修改'), findsOneWidget);
    expect(find.textContaining('共 12 步'), findsOneWidget);

    await tester.tap(find.text('保存脚本'));
    await tester.pump(const Duration(milliseconds: 300));

    final saved = ctrl.scriptById('seed-form-fill')!;
    expect(saved.steps.length, 12);
    final added = saved.steps.last;
    expect(added.type.name, 'key');
    expect(added.key, 'Enter');
    expect(added.waitMs, 300);
    expect(ctrl.view, isA<ListPageView>());

    await _flush(tester, ctrl);
  });
}
