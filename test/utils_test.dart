import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/utils.dart';
import 'package:mhxy_helper/models/script.dart';

ScriptStep _click(String id, int waitMs, {int x = 10, int y = 20}) =>
    ScriptStep(id: id, type: StepType.click, waitMs: waitMs, x: x, y: y);

ScriptStep _text(String id, int waitMs, String text) =>
    ScriptStep(id: id, type: StepType.text, waitMs: waitMs, text: text);

ScriptStep _key(String id, int waitMs, String key) =>
    ScriptStep(id: id, type: StepType.key, waitMs: waitMs, key: key);

ScriptStep _scroll(String id, int waitMs, int amount) =>
    ScriptStep(id: id, type: StepType.scroll, waitMs: waitMs, amount: amount);

void main() {
  group('timing', () {
    test('actionCostMs varies by step type and text length', () {
      expect(actionCostMs(_click('a', 0)), 110);
      expect(actionCostMs(_key('a', 0, 'Enter')), 90);
      expect(actionCostMs(_scroll('a', 0, 2)), 180);
      expect(actionCostMs(_text('a', 0, 'abc')), 180 + 3 * 45);
      expect(actionCostMs(_text('a', 0, '长' * 40)), 1200);
    });

    test('calcDuration sums waits and action costs', () {
      final steps = [_click('a', 100), _text('b', 300, 'hi')];
      expect(calcDuration(steps), 100 + 110 + 300 + (180 + 2 * 45));
      expect(calcDuration(const []), 0);
    });

    test('stepStartOffsets accumulates waits then action cost', () {
      final steps = [_click('a', 100), _key('b', 200, 'Tab')];
      expect(stepStartOffsets(steps), [100, 100 + 110 + 200]);
    });

    test('formatTimer pads minutes, seconds and tenths', () {
      expect(formatTimer(0), '00:00.0');
      expect(formatTimer(9999), '00:09.9');
      expect(formatTimer(10000), '00:10.0');
      expect(formatTimer(-50), '00:00.0');
    });

    test('shrinkStepsToBudget trims waits from the tail to fit budget', () {
      final steps = [
        _click('a', 1000),
        _click('b', 4000),
        _click('c', 4000),
        _click('d', 4000),
      ];
      final shrunk = shrinkStepsToBudget(steps, maxRecordingMs);
      expect(calcDuration(shrunk), lessThanOrEqualTo(maxRecordingMs));
      expect(shrunk[0].waitMs, 1000);
      // Original list untouched.
      expect(steps[3].waitMs, 4000);
    });
  });

  group('interval adjustment', () {
    test('scaleStepWaits scales, snaps to 10ms and clamps', () {
      final steps = [_click('a', 0), _click('b', 460), _click('c', 5000)];
      final fast = scaleStepWaits(steps, 0.5);
      expect([for (final s in fast) s.waitMs], [0, 230, 2500]);
      final faster = scaleStepWaits(steps, 0.25);
      expect([for (final s in faster) s.waitMs], [0, 120, 1250]);
      final slow = scaleStepWaits(steps, 2);
      expect([for (final s in slow) s.waitMs], [0, 920, 5000]);
      // Ids are preserved.
      expect(faster[1].id, 'b');
    });

    test('uniformStepWaits keeps the first step and rewrites the rest', () {
      final steps = [_click('a', 500), _click('b', 100), _text('c', 900, 'x')];
      final uniform = uniformStepWaits(steps, 300);
      expect([for (final s in uniform) s.waitMs], [500, 300, 300]);
      final clamped = uniformStepWaits(steps, 99999);
      expect([for (final s in clamped) s.waitMs], [500, maxWaitMs, maxWaitMs]);
    });

    test('countWaitChanges counts only steps whose wait differs', () {
      final steps = [_click('a', 0), _click('b', 100), _click('c', 200)];
      expect(countWaitChanges(steps, steps), 0);
      final after = [_click('a', 0), _click('b', 100), _click('c', 250)];
      expect(countWaitChanges(steps, after), 1);
    });
  });

  group('shortcuts', () {
    test('isShortcutComboAllowed requires a modifier or function key', () {
      expect(isShortcutComboAllowed('Ctrl+Shift+K'), isTrue);
      expect(isShortcutComboAllowed('Alt+Shift+1'), isTrue);
      expect(isShortcutComboAllowed('Meta+Space'), isTrue);
      expect(isShortcutComboAllowed('F5'), isTrue);
      expect(isShortcutComboAllowed('F12'), isTrue);
      expect(isShortcutComboAllowed('A'), isFalse);
      expect(isShortcutComboAllowed('Shift+A'), isFalse);
      expect(isShortcutComboAllowed('F13'), isFalse);
      expect(isShortcutComboAllowed(null), isFalse);
      expect(isShortcutComboAllowed(''), isFalse);
    });

    test('formatShortcut renders tokens in order', () {
      expect(formatShortcut(null), '未设置');
      expect(formatShortcut(''), '未设置');
      expect(formatShortcut('F5'), 'F5');
      expect(formatShortcut('Alt+Shift+1'), 'Alt + Shift + 1');
      expect(formatShortcut('Ctrl+Enter'), 'Ctrl + Enter');
    });

    test('formatKeyLabel maps known keys and combos', () {
      expect(formatKeyLabel(null), '—');
      expect(formatKeyLabel(''), '—');
      expect(formatKeyLabel('Enter'), 'Enter');
      expect(formatKeyLabel('Escape'), 'Esc');
      expect(formatKeyLabel('ArrowUp'), '↑');
      expect(formatKeyLabel('Ctrl+C'), 'Ctrl + C');
      expect(formatKeyLabel('CustomKey'), 'CustomKey');
    });

    test('comboFromParts builds canonical order', () {
      expect(
        comboFromParts(LogicalKeyboardKey.keyK, ctrl: true, shift: true),
        'Ctrl+Shift+K',
      );
      expect(comboFromParts(LogicalKeyboardKey.keyA), 'A');
      expect(comboFromParts(LogicalKeyboardKey.shiftLeft, shift: true), isNull);
    });

    test('backquote combos (Command + ~) are supported and labelled per platform', () {
      expect(comboFromParts(LogicalKeyboardKey.backquote, meta: true), 'Meta+Backquote');
      expect(
        comboFromParts(LogicalKeyboardKey.backquote, meta: true, shift: true),
        'Shift+Meta+Backquote',
      );
      expect(isShortcutComboAllowed('Meta+Backquote'), isTrue);
      expect(formatKeyLabel('Ctrl+Backquote'), 'Ctrl + ~');
      expect(stepSummary(_key('a', 0, 'Ctrl+Backquote')), '按下 Ctrl + ~');

      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        expect(formatKeyLabel('Meta+Backquote'), '⌘ + ~');
        expect(formatShortcut('Meta+Backquote'), '⌘ + ~');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        expect(formatKeyLabel('Meta+Backquote'), 'Win + ~');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('script export payload', () {
    final script = Script(
      id: 's1',
      name: '示例脚本',
      description: '说明',
      fileName: 'demo-1.mhxy.json',
      shortcut: 'Ctrl+K',
      steps: [
        _click('a', 100),
        _text('b', 300, '你好'),
        _key('c', 0, 'Enter'),
        _scroll('d', 50, 3),
      ],
      createdAt: 0,
      updatedAt: 1000,
    );

    test('buildExportPayload carries metadata and steps without ids', () {
      final payload = buildExportPayload(script);
      expect(payload['format'], 'mhxyhelper.script');
      expect(payload['version'], 1);
      expect(payload['name'], '示例脚本');
      expect(payload['shortcut'], 'Ctrl+K');
      expect(payload['durationMs'], calcDuration(script.steps));
      final steps = payload['steps'] as List;
      expect(steps, hasLength(4));
      for (final s in steps) {
        expect((s as Map).containsKey('id'), isFalse);
      }
      expect((steps[0] as Map)['type'], 'click');
      expect((steps[3] as Map)['direction'], 'down');
    });

    test('scriptFileContent is pretty-printed json', () {
      final content = scriptFileContent(script);
      expect(content, contains('\n  "format": "mhxyhelper.script"'));
      expect(content, contains('"text": "你好"'));
    });

    test('nextRecordingName skips taken names', () {
      Script make(String name) => Script(
            id: name,
            name: name,
            description: '',
            fileName: '$name.mhxy.json',
            steps: const [],
            createdAt: 0,
            updatedAt: 0,
          );
      expect(nextRecordingName(const []), '新建录制 01');
      expect(nextRecordingName([make('新建录制 01')]), '新建录制 02');
      expect(
        nextRecordingName([make('新建录制 01'), make('新建录制 02'), make('新建录制 03')]),
        '新建录制 04',
      );
    });

    test('makeRecordingFileName appends suffix on collision', () {
      final now = DateTime(2026, 12, 18, 9, 5);
      final base = makeRecordingFileName(const [], now);
      expect(base, 'record-1218-0905.mhxy.json');
      final next = makeRecordingFileName([base], now);
      expect(next, 'record-1218-0905-2.mhxy.json');
      final third = makeRecordingFileName([base, next], now);
      expect(third, 'record-1218-0905-3.mhxy.json');
    });
  });

  group('step summaries', () {
    test('stepSummary describes each step type', () {
      expect(stepSummary(_click('a', 0, x: 120, y: 340)), contains('120'));
      expect(stepSummary(_text('a', 0, 'hello')), contains('hello'));
      expect(stepSummary(_key('a', 0, 'Ctrl+C')), contains('Ctrl + C'));
      expect(stepSummary(_scroll('a', 0, 3)), contains('3'));
    });

    test('countStepKinds counts mouse and keyboard steps', () {
      final steps = [
        _click('a', 0),
        _text('b', 0, 'x'),
        _key('c', 0, 'Enter'),
        _scroll('d', 0, 1),
        ScriptStep(id: 'e', type: StepType.click, button: ClickButton.double_, x: 1, y: 2),
      ];
      expect(countMouseSteps(steps), 3);
      expect(countKeyboardSteps(steps), 2);
      final kinds = countStepKinds(steps);
      expect(kinds[StepType.click], 2);
      expect(kinds[StepType.text], 1);
      expect(kinds[StepType.key], 1);
      expect(kinds[StepType.scroll], 1);
    });
  });
}
