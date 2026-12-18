import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/script.dart';

const int maxRecordingMs = 10000;
const int maxWaitMs = 5000;
const String scriptFolder = '~/MhxyHelper/scripts';

int _idSeq = 0;

String uid(String prefix) {
  _idSeq += 1;
  return '${prefix}_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}_$_idSeq';
}

String pad2(int n) => n.toString().padLeft(2, '0');

/* ------------------------------------------------------------------ */
/* Timing                                                              */
/* ------------------------------------------------------------------ */

int actionCostMs(ScriptStep s) {
  switch (s.type) {
    case StepType.click:
      return s.button == ClickButton.double_ ? 160 : 110;
    case StepType.key:
      return 90;
    case StepType.scroll:
      return 180;
    case StepType.text:
      return math.min(1200, 180 + s.text.runes.length * 45);
  }
}

int calcDuration(List<ScriptStep> steps) {
  var total = 0;
  for (final s in steps) {
    total += s.waitMs + actionCostMs(s);
  }
  return total;
}

List<int> stepStartOffsets(List<ScriptStep> steps) {
  var t = 0;
  final out = <int>[];
  for (final s in steps) {
    t += s.waitMs;
    out.add(t);
    t += actionCostMs(s);
  }
  return out;
}

String formatSeconds(int ms) => (ms / 1000).toStringAsFixed(1);

String formatTimer(int ms) {
  final clamped = math.max(0, ms);
  final tenths = clamped ~/ 100;
  final minutes = tenths ~/ 600;
  final seconds = (tenths ~/ 10) % 60;
  final tenth = tenths % 10;
  return '${pad2(minutes)}:${pad2(seconds)}.$tenth';
}

String relativeTime(int ts, int now) {
  final diff = now - ts;
  if (diff < 60000) return '刚刚';
  final minutes = diff ~/ 60000;
  if (minutes < 60) return '$minutes 分钟前';
  final hours = diff ~/ 3600000;
  if (hours < 24) return '$hours 小时前';
  if (hours < 48) return '昨天';
  return '${diff ~/ 86400000} 天前';
}

String formatDateTime(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return '${d.month}月${d.day}日 ${pad2(d.hour)}:${pad2(d.minute)}';
}

String formatClock(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return '${pad2(d.hour)}:${pad2(d.minute)}';
}

List<ScriptStep> shrinkStepsToBudget(List<ScriptStep> steps, int budget) {
  final list = steps.map((s) => s.copyWith()).toList();
  var total = calcDuration(list);
  for (var i = list.length - 1; i >= 1 && total > budget; i--) {
    final excess = total - budget;
    final cut = math.min(list[i].waitMs, excess);
    if (cut > 0) {
      list[i] = list[i].copyWith(waitMs: list[i].waitMs - cut);
      total -= cut;
    }
  }
  return list;
}

/// Scales every step's wait proportionally, snapped to 10 ms and clamped.
List<ScriptStep> scaleStepWaits(List<ScriptStep> steps, double scale) {
  return [
    for (final step in steps)
      step.copyWith(
        waitMs: ((step.waitMs * scale / 10).round() * 10).clamp(0, maxWaitMs).toInt(),
      ),
  ];
}

/// Forces the wait of every step after the first to the same value.
List<ScriptStep> uniformStepWaits(List<ScriptStep> steps, int waitMs) {
  final target = waitMs.clamp(0, maxWaitMs).toInt();
  return [
    for (var i = 0; i < steps.length; i++)
      i == 0 ? steps[i] : steps[i].copyWith(waitMs: target),
  ];
}

/// Number of steps whose wait differs between two step lists.
int countWaitChanges(List<ScriptStep> before, List<ScriptStep> after) {
  var count = 0;
  final len = math.min(before.length, after.length);
  for (var i = 0; i < len; i++) {
    if (before[i].waitMs != after[i].waitMs) count++;
  }
  return count;
}

/* ------------------------------------------------------------------ */
/* Shortcut strings & key events                                       */
/* ------------------------------------------------------------------ */

const Set<String> modifierTokens = {'Ctrl', 'Alt', 'Shift', 'Meta'};

const Map<String, String> keyLabels = {
  'Space': 'Space',
  'Enter': 'Enter',
  'Tab': 'Tab',
  'Escape': 'Esc',
  'Backspace': 'Backspace',
  'Delete': 'Delete',
  'ArrowUp': '↑',
  'ArrowDown': '↓',
  'ArrowLeft': '←',
  'ArrowRight': '→',
  'Home': 'Home',
  'End': 'End',
  'PageUp': 'PageUp',
  'PageDown': 'PageDown',
  'Insert': 'Insert',
  'Comma': ',',
  'Period': '.',
  'Slash': '/',
  'Semicolon': ';',
  'Quote': "'",
  'BracketLeft': '[',
  'BracketRight': ']',
  'Backslash': '\\',
  'Minus': '-',
  'Equal': '=',
  'Backquote': '~',
};

bool get isMacPlatform =>
    defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.iOS;

List<String> shortcutTokens(String combo) =>
    combo.split('+').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();

String shortcutTokenLabel(String token) {
  if (token == 'Meta') return isMacPlatform ? '⌘' : 'Win';
  if (modifierTokens.contains(token)) return token;
  return keyLabels[token] ?? token;
}

String formatShortcut(String? combo) {
  if (combo == null || combo.isEmpty) return '未设置';
  return shortcutTokens(combo).map(shortcutTokenLabel).join(' + ');
}

String formatKeyLabel(String? key) {
  if (key == null || key.isEmpty) return '—';
  if (key.contains('+')) {
    return shortcutTokens(key).map(shortcutTokenLabel).join(' + ');
  }
  return keyLabels[key] ?? key;
}

bool isShortcutComboAllowed(String? combo) {
  if (combo == null || combo.isEmpty) return false;
  final tokens = shortcutTokens(combo);
  if (tokens.isEmpty) return false;
  final primary = tokens.last;
  if (RegExp(r'^F([1-9]|1[0-2])$').hasMatch(primary)) return true;
  return tokens.take(tokens.length - 1).any((t) => t == 'Ctrl' || t == 'Alt' || t == 'Meta');
}

final Map<LogicalKeyboardKey, String> _primaryKeyLabels = _buildPrimaryKeyLabels();

Map<LogicalKeyboardKey, String> _buildPrimaryKeyLabels() {
  final map = <LogicalKeyboardKey, String>{};
  const letterKeys = [
    LogicalKeyboardKey.keyA,
    LogicalKeyboardKey.keyB,
    LogicalKeyboardKey.keyC,
    LogicalKeyboardKey.keyD,
    LogicalKeyboardKey.keyE,
    LogicalKeyboardKey.keyF,
    LogicalKeyboardKey.keyG,
    LogicalKeyboardKey.keyH,
    LogicalKeyboardKey.keyI,
    LogicalKeyboardKey.keyJ,
    LogicalKeyboardKey.keyK,
    LogicalKeyboardKey.keyL,
    LogicalKeyboardKey.keyM,
    LogicalKeyboardKey.keyN,
    LogicalKeyboardKey.keyO,
    LogicalKeyboardKey.keyP,
    LogicalKeyboardKey.keyQ,
    LogicalKeyboardKey.keyR,
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.keyT,
    LogicalKeyboardKey.keyU,
    LogicalKeyboardKey.keyV,
    LogicalKeyboardKey.keyW,
    LogicalKeyboardKey.keyX,
    LogicalKeyboardKey.keyY,
    LogicalKeyboardKey.keyZ,
  ];
  for (var i = 0; i < letterKeys.length; i++) {
    map[letterKeys[i]] = String.fromCharCode(65 + i);
  }
  const digitKeys = [
    LogicalKeyboardKey.digit0,
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];
  for (var i = 0; i < digitKeys.length; i++) {
    map[digitKeys[i]] = '$i';
  }
  const numpadKeys = [
    LogicalKeyboardKey.numpad0,
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
    LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6,
    LogicalKeyboardKey.numpad7,
    LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];
  for (var i = 0; i < numpadKeys.length; i++) {
    map[numpadKeys[i]] = '$i';
  }
  const fnKeys = [
    LogicalKeyboardKey.f1,
    LogicalKeyboardKey.f2,
    LogicalKeyboardKey.f3,
    LogicalKeyboardKey.f4,
    LogicalKeyboardKey.f5,
    LogicalKeyboardKey.f6,
    LogicalKeyboardKey.f7,
    LogicalKeyboardKey.f8,
    LogicalKeyboardKey.f9,
    LogicalKeyboardKey.f10,
    LogicalKeyboardKey.f11,
    LogicalKeyboardKey.f12,
  ];
  for (var i = 0; i < fnKeys.length; i++) {
    map[fnKeys[i]] = 'F${i + 1}';
  }
  map.addAll({
    LogicalKeyboardKey.space: 'Space',
    LogicalKeyboardKey.enter: 'Enter',
    LogicalKeyboardKey.numpadEnter: 'Enter',
    LogicalKeyboardKey.backspace: 'Backspace',
    LogicalKeyboardKey.delete: 'Delete',
    LogicalKeyboardKey.arrowUp: 'ArrowUp',
    LogicalKeyboardKey.arrowDown: 'ArrowDown',
    LogicalKeyboardKey.arrowLeft: 'ArrowLeft',
    LogicalKeyboardKey.arrowRight: 'ArrowRight',
    LogicalKeyboardKey.home: 'Home',
    LogicalKeyboardKey.end: 'End',
    LogicalKeyboardKey.pageUp: 'PageUp',
    LogicalKeyboardKey.pageDown: 'PageDown',
    LogicalKeyboardKey.insert: 'Insert',
    LogicalKeyboardKey.comma: 'Comma',
    LogicalKeyboardKey.period: 'Period',
    LogicalKeyboardKey.slash: 'Slash',
    LogicalKeyboardKey.semicolon: 'Semicolon',
    LogicalKeyboardKey.quote: 'Quote',
    LogicalKeyboardKey.bracketLeft: 'BracketLeft',
    LogicalKeyboardKey.bracketRight: 'BracketRight',
    LogicalKeyboardKey.backslash: 'Backslash',
    LogicalKeyboardKey.minus: 'Minus',
    LogicalKeyboardKey.equal: 'Equal',
    LogicalKeyboardKey.backquote: 'Backquote',
  });
  return map;
}

String? primaryKeyFromLogical(LogicalKeyboardKey logical) => _primaryKeyLabels[logical];

bool isModifierLogicalKey(LogicalKeyboardKey k) =>
    k == LogicalKeyboardKey.controlLeft ||
    k == LogicalKeyboardKey.controlRight ||
    k == LogicalKeyboardKey.altLeft ||
    k == LogicalKeyboardKey.altRight ||
    k == LogicalKeyboardKey.shiftLeft ||
    k == LogicalKeyboardKey.shiftRight ||
    k == LogicalKeyboardKey.metaLeft ||
    k == LogicalKeyboardKey.metaRight ||
    k == LogicalKeyboardKey.capsLock;

String? comboFromParts(
  LogicalKeyboardKey logical, {
  bool ctrl = false,
  bool alt = false,
  bool shift = false,
  bool meta = false,
}) {
  final primary = primaryKeyFromLogical(logical);
  if (primary == null) return null;
  final tokens = <String>[];
  if (ctrl) tokens.add('Ctrl');
  if (alt) tokens.add('Alt');
  if (shift) tokens.add('Shift');
  if (meta) tokens.add('Meta');
  tokens.add(primary);
  return tokens.join('+');
}

/// Canonical combo string for the current keyboard chord (Ctrl, Alt, Shift, Meta order).
String? comboFromKeyEvent(KeyEvent event) {
  final kb = HardwareKeyboard.instance;
  return comboFromParts(
    event.logicalKey,
    ctrl: kb.isControlPressed,
    alt: kb.isAltPressed,
    shift: kb.isShiftPressed,
    meta: kb.isMetaPressed,
  );
}

/* ------------------------------------------------------------------ */
/* Step text                                                           */
/* ------------------------------------------------------------------ */

String stepTypeLabel(StepType type) {
  switch (type) {
    case StepType.click:
      return '鼠标点击';
    case StepType.text:
      return '键盘输入';
    case StepType.key:
      return '按键';
    case StepType.scroll:
      return '滚轮滚动';
  }
}

String clickButtonLabel(ClickButton button) {
  switch (button) {
    case ClickButton.left:
      return '左键';
    case ClickButton.right:
      return '右键';
    case ClickButton.double_:
      return '双击';
  }
}

String scrollDirectionLabel(ScrollDirection direction) => direction == ScrollDirection.up ? '向上' : '向下';

String stepSummary(ScriptStep step) {
  switch (step.type) {
    case StepType.click:
      final coords = '(${step.x}, ${step.y})';
      if (step.button == ClickButton.double_) return '双击 $coords';
      return '${clickButtonLabel(step.button)}点击 $coords';
    case StepType.text:
      return '输入文本「${step.text}」';
    case StepType.key:
      return '按下 ${formatKeyLabel(step.key)}';
    case StepType.scroll:
      return '${scrollDirectionLabel(step.direction)}滚动 ${step.amount} 格';
  }
}

Map<StepType, int> countStepKinds(List<ScriptStep> steps) {
  final counts = {for (final t in StepType.values) t: 0};
  for (final s in steps) {
    counts[s.type] = counts[s.type]! + 1;
  }
  return counts;
}

int countMouseSteps(List<ScriptStep> steps) =>
    steps.where((s) => s.type == StepType.click || s.type == StepType.scroll).length;

int countKeyboardSteps(List<ScriptStep> steps) =>
    steps.where((s) => s.type == StepType.text || s.type == StepType.key).length;

/* ------------------------------------------------------------------ */
/* Files & payloads                                                    */
/* ------------------------------------------------------------------ */

String scriptFilePath(String fileName) => '$scriptFolder/$fileName';

Map<String, dynamic> buildExportPayload(Script script) {
  return {
    'format': 'mhxyhelper.script',
    'version': 1,
    'name': script.name,
    'createdAt': DateTime.fromMillisecondsSinceEpoch(script.createdAt).toUtc().toIso8601String(),
    'updatedAt': DateTime.fromMillisecondsSinceEpoch(script.updatedAt).toUtc().toIso8601String(),
    'durationMs': calcDuration(script.steps),
    'shortcut': script.shortcut,
    'steps': script.steps.map((s) => s.toExportJson()).toList(),
  };
}

String scriptFileContent(Script script) {
  return const JsonEncoder.withIndent('  ').convert(buildExportPayload(script));
}

String nextRecordingName(List<Script> scripts) {
  final used = scripts.map((s) => s.name).toSet();
  for (var i = 1; i < 1000; i++) {
    final candidate = '新建录制 ${pad2(i)}';
    if (!used.contains(candidate)) return candidate;
  }
  final tail = DateTime.now().millisecondsSinceEpoch.toString();
  return '新建录制 ${tail.substring(tail.length - 4)}';
}

String makeRecordingFileName(Iterable<String> existing, DateTime now) {
  final mmdd = '${pad2(now.month)}${pad2(now.day)}';
  final hhmm = '${pad2(now.hour)}${pad2(now.minute)}';
  final base = 'record-$mmdd-$hhmm';
  var candidate = '$base.mhxy.json';
  var index = 2;
  final used = existing.toSet();
  while (used.contains(candidate)) {
    candidate = '$base-$index.mhxy.json';
    index += 1;
  }
  return candidate;
}

List<String> waitKeyOptions() => const [
      'Enter',
      'Tab',
      'Space',
      'Backspace',
      'Delete',
      'Escape',
      'ArrowUp',
      'ArrowDown',
      'ArrowLeft',
      'ArrowRight',
      'Home',
      'End',
      'PageUp',
      'PageDown',
      'Ctrl+A',
      'Ctrl+C',
      'Ctrl+V',
      'Ctrl+X',
      'Ctrl+Z',
      'Ctrl+S',
      'Ctrl+Enter',
    ];
