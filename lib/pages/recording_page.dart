import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart'
    show kPrimaryButton, kSecondaryButton, PointerScrollEvent, PointerSignalEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/step_meta.dart';
import '../core/system_keys.dart';
import '../core/utils.dart';
import '../models/script.dart';
import '../models/state.dart';
import '../state/app_controller.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/buttons.dart';
import '../widgets/keycaps.dart';

int _clampInt(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

double _clampDouble(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

enum _Phase { idle, recording }

class _Ripple {
  final int id;
  final double x;
  final double y;
  const _Ripple({required this.id, required this.x, required this.y});
}

class RecordingPage extends StatefulWidget {
  final AppController controller;
  const RecordingPage({super.key, required this.controller});

  @override
  State<RecordingPage> createState() => _RecordingPageState();
}

class _RecordingPageState extends State<RecordingPage> {
  bool _inputMonitoringWarned = false;

  late final AppController _c;

  _Phase _phase = _Phase.idle;
  int _elapsedMs = 0;
  List<ScriptStep> _steps = [];
  final List<_Ripple> _ripples = [];
  final Map<int, Timer> _rippleTimers = {};
  int _rippleSeq = 0;

  final Stopwatch _watch = Stopwatch();
  int _busyUntil = 0;
  ({String id, int lastAt})? _activeText;
  ({String id, int lastAt})? _lastScroll;
  Timer? _tickTimer;

  bool _hadReview = false;
  bool _hadLeaveConfirm = false;

  final GlobalKey _stageKey = GlobalKey();
  final GlobalKey _stopKey = GlobalKey();
  final FocusNode _stageFocus = FocusNode(debugLabel: 'capture-stage');
  final ScrollController _liveScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _c = widget.controller;
    _hadReview = _c.review != null;
    _hadLeaveConfirm = _c.leaveConfirm;
    _c.addListener(_onControllerChanged);
    SystemKeyBridge.listen(_handleSystemCombo);
  }

  @override
  void dispose() {
    SystemKeyBridge.removeListener(_handleSystemCombo);
    SystemKeyBridge.setActive(false);
    _c.removeListener(_onControllerChanged);
    _tickTimer?.cancel();
    _clearRippleTimers();
    _watch.stop();
    _stageFocus.dispose();
    _liveScroll.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final review = _c.review;
    if (_hadReview && review == null && mounted) {
      // Review was cancelled: reset the capture surface for another attempt.
      _activeText = null;
      _lastScroll = null;
      _watch.stop();
      setState(() {
        _steps = [];
        _ripples.clear();
        _elapsedMs = 0;
        _phase = _Phase.idle;
      });
    }
    _hadReview = review != null;

    final leave = _c.leaveConfirm;
    if (_hadLeaveConfirm && !leave && _phase == _Phase.recording && mounted) {
      // Leave-confirm dialog closed via "继续录制" / Esc / backdrop: give keys back to the stage.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _phase == _Phase.recording) _stageFocus.requestFocus();
      });
    }
    _hadLeaveConfirm = leave;
  }

  /* ------------------------------------------------------------------ */
  /* Recording core                                                      */
  /* ------------------------------------------------------------------ */

  int _elapsedNow() {
    final ms = _watch.elapsedMilliseconds;
    return ms < 0 ? 0 : ms;
  }

  void _syncSteps(List<ScriptStep> next) {
    if (!mounted) return;
    setState(() => _steps = next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_liveScroll.hasClients) return;
      _liveScroll.jumpTo(_liveScroll.position.maxScrollExtent);
    });
  }

  void _clearRippleTimers() {
    for (final t in _rippleTimers.values) {
      t.cancel();
    }
    _rippleTimers.clear();
  }

  void _addRipple(double px, double py) {
    final id = ++_rippleSeq;
    setState(() {
      if (_ripples.length >= 5) {
        _ripples.removeRange(0, _ripples.length - 4);
      }
      _ripples.add(_Ripple(id: id, x: px, y: py));
    });
    final timer = Timer(const Duration(milliseconds: 650), () {
      _rippleTimers.remove(id);
      if (!mounted) return;
      setState(() => _ripples.removeWhere((item) => item.id == id));
    });
    _rippleTimers[id] = timer;
  }

  ScriptStep _pushStep(ScriptStep partial, int elapsedAt) {
    final previous = _steps;
    var waitMs = 0;
    var startAt = elapsedAt;
    if (previous.isNotEmpty) {
      final gap = elapsedAt - _busyUntil;
      if (gap >= 40) {
        waitMs = _clampInt((gap / 10).round() * 10, 0, maxWaitMs);
        startAt = elapsedAt;
      } else {
        waitMs = 40;
        startAt = _busyUntil + 40;
      }
    }
    final step = partial.copyWith(
      id: partial.id.isEmpty ? uid('step') : partial.id,
      waitMs: waitMs,
    );
    _syncSteps([...previous, step]);
    _busyUntil = startAt + actionCostMs(step);
    return step;
  }

  void _recordClick(int x, int y, ClickButton button, int elapsedAt) {
    _activeText = null;
    _lastScroll = null;
    _pushStep(ScriptStep(id: '', type: StepType.click, x: x, y: y, button: button), elapsedAt);
  }

  void _recordText(String chunk, int elapsedAt) {
    _lastScroll = null;
    final active = _activeText;
    final previous = _steps;
    final last = previous.isNotEmpty ? previous.last : null;

    if (active != null && last != null && last.id == active.id && elapsedAt - active.lastAt <= 1500) {
      final oldCost = actionCostMs(last);
      final updated = last.copyWith(text: '${last.text}$chunk');
      final newCost = actionCostMs(updated);
      _syncSteps([
        for (final item in previous)
          if (item.id == last.id) updated else item,
      ]);
      _busyUntil += newCost - oldCost;
      _activeText = (id: active.id, lastAt: elapsedAt);
      return;
    }

    final step = _pushStep(ScriptStep(id: '', type: StepType.text, text: chunk), elapsedAt);
    _activeText = (id: step.id, lastAt: elapsedAt);
  }

  void _eraseText(int elapsedAt) {
    final active = _activeText;
    final previous = _steps;
    final last = previous.isNotEmpty ? previous.last : null;

    if (active != null && last != null && last.id == active.id && last.type == StepType.text) {
      final oldCost = actionCostMs(last);
      final runes = last.text.runes.toList();
      if (runes.isNotEmpty) runes.removeLast();
      final nextText = String.fromCharCodes(runes);
      if (nextText.isEmpty) {
        _syncSteps(previous.sublist(0, previous.length - 1));
        _activeText = null;
        _busyUntil = math.min(_busyUntil, elapsedAt);
      } else {
        final updated = last.copyWith(text: nextText);
        final newCost = actionCostMs(updated);
        _syncSteps([
          for (final item in previous)
            if (item.id == last.id) updated else item,
        ]);
        _busyUntil = math.max(elapsedAt, _busyUntil - (oldCost - newCost));
        _activeText = (id: active.id, lastAt: elapsedAt);
      }
      return;
    }

    _activeText = null;
    _lastScroll = null;
    _pushStep(ScriptStep(id: '', type: StepType.key, key: 'Backspace'), elapsedAt);
  }

  void _recordKey(String key, int elapsedAt) {
    _activeText = null;
    _lastScroll = null;
    _pushStep(ScriptStep(id: '', type: StepType.key, key: key), elapsedAt);
  }

  void _recordScroll(ScrollDirection direction, int amount, int elapsedAt) {
    _activeText = null;
    final previous = _steps;
    final last = previous.isNotEmpty ? previous.last : null;
    final scrollRef = _lastScroll;

    if (last != null &&
        last.type == StepType.scroll &&
        last.direction == direction &&
        scrollRef != null &&
        scrollRef.id == last.id &&
        elapsedAt - scrollRef.lastAt <= 450) {
      final updated = last.copyWith(amount: _clampInt(last.amount + amount, 1, 30));
      _syncSteps([
        for (final item in previous)
          if (item.id == last.id) updated else item,
      ]);
      _lastScroll = (id: last.id, lastAt: elapsedAt);
      return;
    }

    final step = _pushStep(
      ScriptStep(
        id: '',
        type: StepType.scroll,
        direction: direction,
        amount: _clampInt(amount, 1, 30),
      ),
      elapsedAt,
    );
    _lastScroll = (id: step.id, lastAt: elapsedAt);
  }

  void _finishRecording(String reason) {
    if (_phase != _Phase.recording) return;
    SystemKeyBridge.setActive(false);
    _tickTimer?.cancel();
    _tickTimer = null;
    _watch.stop();
    _activeText = null;
    _lastScroll = null;

    final captured = [for (final step in _steps) step.copyWith()];
    if (!mounted) return;
    setState(() {
      _phase = _Phase.idle;
      if (captured.isEmpty) _elapsedMs = 0;
    });

    if (captured.isEmpty) {
      _c.pushToast(
        reason == 'auto' ? '10 秒内没有捕获到操作，可以再试一次' : '还没有录制到操作，点击或输入后再结束',
        ToastTone.info,
      );
      return;
    }

    final finalSteps = shrinkStepsToBudget(captured, maxRecordingMs);
    final now = DateTime.now();
    final initialName = nextRecordingName(_c.scripts);
    final fileName = makeRecordingFileName(_c.scripts.map((s) => s.fileName), now);
    setState(() => _elapsedMs = calcDuration(finalSteps));
    _c.openReview(ReviewData(steps: finalSteps, initialName: initialName, fileName: fileName));
  }

  void _tick() {
    if (!mounted || _phase != _Phase.recording) return;
    final current = _elapsedNow();
    if (current >= maxRecordingMs) {
      setState(() => _elapsedMs = maxRecordingMs);
      _finishRecording('auto');
      return;
    }
    setState(() => _elapsedMs = current);
  }

  /* ------------------------------------------------------------------ */
  /* Start                                                               */
  /* ------------------------------------------------------------------ */

  void _startRecording() {
    _clearRippleTimers();
    _activeText = null;
    _lastScroll = null;
    _busyUntil = 0;
    _watch
      ..reset()
      ..start();
    setState(() {
      _steps = [];
      _ripples.clear();
      _elapsedMs = 0;
      _phase = _Phase.recording;
    });
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(milliseconds: 50), (_) => _tick());
    _tick();
    SystemKeyBridge.setActive(true).then((ready) {
      if (!mounted || _phase != _Phase.recording || ready) return;
      if (!SystemKeyBridge.supported || _inputMonitoringWarned) return;
      _inputMonitoringWarned = true;
      final isWindows = defaultTargetPlatform == TargetPlatform.windows;
      _c.pushToast(
        isWindows
            ? '系统快捷键监听不可用，Win 组合键与 Alt + Tab 暂无法记录'
            : '未开启「输入监控」权限，⌘ + Tab 等系统快捷键暂无法记录（系统设置 → 隐私与安全性 → 输入监控）',
        ToastTone.info,
      );
    });
    Future.delayed(const Duration(milliseconds: 30), () {
      if (mounted && _phase == _Phase.recording) _stageFocus.requestFocus();
    });
  }

  String? get _liveTypedText {
    final active = _activeText;
    if (active == null) return null;
    for (final s in _steps.reversed) {
      if (s.id == active.id) return s.type == StepType.text ? s.text : null;
    }
    return null;
  }

  String get _shortcutExample => isMacPlatform ? '⌘ + ~' : 'Win + ~';

  String get _shortcutRuleText => isMacPlatform
      ? '⌘ + ~、⌘ + C、⌘ + Tab 等组合键都会单独记录'
      : 'Win + ~、Ctrl + C、Alt + Tab 等组合键都会单独记录';

  ScriptStep? get _lastKeyStep {
    for (final s in _steps.reversed) {
      if (s.type == StepType.key) return s;
    }
    return null;
  }

  /* ------------------------------------------------------------------ */
  /* Real capture listeners                                              */
  /* ------------------------------------------------------------------ */

  bool _hitStopButton(Offset globalPosition) {
    final box = _stopKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    return rect.contains(globalPosition);
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_phase != _Phase.recording) return;
    if (_hitStopButton(event.position)) return;
    final primary = (event.buttons & kPrimaryButton) != 0;
    final secondary = (event.buttons & kSecondaryButton) != 0;
    if (!primary && !secondary) return;
    final box = _stageKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final local = box.globalToLocal(event.position);
    final px = _clampDouble(local.dx / box.size.width, 0, 1);
    final py = _clampDouble(local.dy / box.size.height, 0, 1);
    final vx = _clampInt((px * 1920).round(), 0, 1920);
    final vy = _clampInt((py * 1080).round(), 0, 1080);

    _addRipple(px, py);
    _recordClick(vx, vy, secondary ? ClickButton.right : ClickButton.left, _elapsedNow());
    _stageFocus.requestFocus();
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (_phase != _Phase.recording) return;
    if (_hitStopButton(event.position)) return;
    final dy = event.scrollDelta.dy;
    if (dy.abs() < 1) return;
    final direction = dy < 0 ? ScrollDirection.up : ScrollDirection.down;
    final raw = (dy.abs() / 100).round();
    final amount = _clampInt(raw == 0 ? 1 : raw, 1, 5);
    _recordScroll(direction, amount, _elapsedNow());
  }

  void _handleSystemCombo(String combo) {
    if (!mounted || _phase != _Phase.recording) return;
    _recordKey(combo, _elapsedNow());
  }

  KeyEventResult _handleStageKey(FocusNode node, KeyEvent event) {
    if (_phase != _Phase.recording) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent || event is KeyRepeatEvent) {
        _finishRecording('manual');
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (isModifierLogicalKey(key)) return KeyEventResult.ignored;

    final kb = HardwareKeyboard.instance;
    final modded = kb.isControlPressed || kb.isMetaPressed || kb.isAltPressed;
    final elapsedAt = _elapsedNow();

    if (modded) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      final combo = comboFromKeyEvent(event);
      if (combo != null) _recordKey(combo, elapsedAt);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.backspace) {
      _eraseText(elapsedAt);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.tab) {
      _recordKey('Tab', elapsedAt);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      _recordKey('Enter', elapsedAt);
      return KeyEventResult.handled;
    }

    final ch = event.character;
    if (ch != null && ch.isNotEmpty) {
      final code = ch.codeUnitAt(0);
      if (code >= 0x20 && code != 0x7F) {
        _recordText(ch, elapsedAt);
        return KeyEventResult.handled;
      }
    }

    final combo = comboFromKeyEvent(event);
    if (combo != null) {
      _recordKey(combo, elapsedAt);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /* ------------------------------------------------------------------ */
  /* Header actions                                                      */
  /* ------------------------------------------------------------------ */

  void _handleBack() {
    if (_phase == _Phase.recording) {
      _c.requestLeaveRecording();
      return;
    }
    _c.openList();
  }

  /* ------------------------------------------------------------------ */
  /* Build                                                               */
  /* ------------------------------------------------------------------ */

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 16, 26, 22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHead(),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _buildStage()),
                    const SizedBox(width: 14),
                    SizedBox(width: 300, child: _buildLivePanel()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHead() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
      child: Row(
        children: [
          _BackLink(onTap: _handleBack),
          const SizedBox(width: 12),
          Container(width: 1, height: 28, color: T.lineStrong),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Eyebrow('NEW RECORDING'),
              const SizedBox(height: 2),
              Text(
                '新建录制',
                style: T.sans(size: 20, weight: FontWeight.w700, letterSpacing: -0.3, height: 1.25),
              ),
            ],
          ),
          const Spacer(),
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: T.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: T.lineStrong),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.timer_outlined, size: 14, color: T.ink2),
                const SizedBox(width: 6),
                Text('单次最长 10 秒', style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.ink2)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          CustomPaint(
            foregroundPainter: const _DashedPillPainter(color: T.lineStrong),
            child: Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              child: Text('到时自动停止', style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.muted)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStage() {
    final isRecording = _phase == _Phase.recording;
    final isUrgent = isRecording && (maxRecordingMs - _elapsedMs) <= 3000;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final progress = _clampDouble(_elapsedMs / maxRecordingMs, 0, 1);
        return Listener(
          onPointerDown: _handlePointerDown,
          onPointerSignal: _handlePointerSignal,
          child: Focus(
            focusNode: _stageFocus,
            onKeyEvent: _handleStageKey,
            child: MouseRegion(
              cursor: isRecording ? SystemMouseCursors.precise : SystemMouseCursors.basic,
              child: AnimatedContainer(
                key: _stageKey,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: T.stage,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    if (isRecording) const BoxShadow(color: Color(0x73E24B2A), spreadRadius: 1),
                    const BoxShadow(
                      color: Color(0x99171815),
                      blurRadius: 48,
                      offset: Offset(0, 24),
                      spreadRadius: -28,
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: IgnorePointer(child: CustomPaint(painter: _StageBackdropPainter())),
                    ),
                    const Positioned.fill(
                      child: IgnorePointer(child: CustomPaint(painter: _StageGridPainter())),
                    ),
                    Positioned(
                      left: w * 0.5 - 240,
                      top: h * 0.44 - 240,
                      width: 480,
                      height: 480,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: isRecording ? 0.45 : 1,
                          duration: const Duration(milliseconds: 400),
                          curve: Curves.easeOut,
                          child: ImageFiltered(
                            imageFilter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [T.accent.withValues(alpha: 0.24), T.accent.withValues(alpha: 0)],
                                  stops: const [0, 0.66],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    _buildIdleOverlay(isRecording),
                    _buildCaptureSurface(isRecording, w),
                    for (final r in _ripples)
                      Positioned(
                        left: r.x * w - 7,
                        top: r.y * h - 7,
                        width: 14,
                        height: 14,
                        child: IgnorePointer(
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey('ripple-${r.id}'),
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 720),
                            curve: Curves.easeOut,
                            builder: (context, t, _) => Opacity(
                              opacity: _clampDouble(1 - t, 0, 1),
                              child: Transform.scale(
                                scale: 0.4 + 4.0 * t,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(color: T.bone.withValues(alpha: 0.85), width: 2),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    _buildHud(isRecording, isUrgent),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 4,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: isRecording ? 1 : 0,
                          duration: const Duration(milliseconds: 250),
                          child: DecoratedBox(
                            decoration: BoxDecoration(color: T.bone.withValues(alpha: 0.08)),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: progress,
                                heightFactor: 1,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [Color(0xFFFF7D5B), T.accent]),
                                    borderRadius: const BorderRadius.horizontal(right: Radius.circular(3)),
                                    boxShadow: [BoxShadow(color: T.accent.withValues(alpha: 0.7), blurRadius: 14)],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 14,
                      child: IgnorePointer(
                        child: Center(
                          child: AnimatedOpacity(
                            opacity: isRecording ? 1 : 0,
                            duration: const Duration(milliseconds: 250),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xBD171815),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: T.bone.withValues(alpha: 0.12)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '点击 · 输入 · 快捷键都会被记录',
                                    style: T.sans(size: 11, color: T.bone.withValues(alpha: 0.72)),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    width: 3,
                                    height: 3,
                                    decoration: BoxDecoration(
                                      color: T.bone.withValues(alpha: 0.4),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Esc 提前结束',
                                    style: T.sans(size: 11, color: T.bone.withValues(alpha: 0.72)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildIdleOverlay(bool isRecording) {
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: isRecording,
        child: AnimatedOpacity(
          opacity: isRecording ? 0 : 1,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
          child: AnimatedScale(
            scale: isRecording ? 0.96 : 1,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(40, 26, 40, 38),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'CAPTURE STAGE · 捕获区',
                    style: T.mono(
                      size: 10.5,
                      weight: FontWeight.w600,
                      color: T.bone.withValues(alpha: 0.46),
                      letterSpacing: 1.89,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 4),
                    child: SizedBox(
                      width: 140,
                      height: 140,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          const _PulseRing(size: 140),
                          const _PulseRing(size: 104, delayMs: 1400),
                          _RecOrb(onTap: _startRecording),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '准备好了就开始录制',
                      style: T.sans(size: 24, weight: FontWeight.w700, color: T.bone, letterSpacing: -0.48, height: 1.25),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: Text(
                        '录制内容完全由你的操作决定：点击、输入文字、按快捷键（如 $_shortcutExample）都会按顺序记下来。单次最长 10 秒，倒计时结束自动停止。',
                        textAlign: TextAlign.center,
                        style: T.sans(size: 13, color: T.bone.withValues(alpha: 0.62), height: 1.65),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: AppButton(
                      label: '开始录制',
                      variant: BtnVariant.accent,
                      large: true,
                      leading: const RecDot(light: true),
                      onPressed: _startRecording,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCaptureSurface(bool isRecording, double stageW) {
    final surfaceW = math.min(460.0, stageW * 0.74);
    final typed = _liveTypedText;
    final lastKey = _lastKeyStep;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !isRecording,
        child: Align(
          alignment: const Alignment(0, 0.05),
          child: AnimatedSlide(
            offset: isRecording ? const Offset(0, -0.02) : Offset.zero,
            duration: const Duration(milliseconds: 340),
            curve: Curves.easeOutCubic,
            child: AnimatedScale(
              scale: isRecording ? 1 : 0.94,
              duration: const Duration(milliseconds: 340),
              curve: Curves.easeOutBack,
              child: AnimatedOpacity(
                opacity: isRecording ? 1 : 0,
                duration: const Duration(milliseconds: 280),
                child: Container(
                  width: surfaceW,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFBFAF7),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x1A1B1C19)),
                    boxShadow: const [
                      BoxShadow(color: Color(0xB8000000), blurRadius: 72, offset: Offset(0, 36), spreadRadius: -24),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildCaptureTitlebar(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('当前输入', style: T.sans(size: 11, weight: FontWeight.w600, color: T.muted)),
                            const SizedBox(height: 6),
                            Container(
                              constraints: const BoxConstraints(minHeight: 46),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              decoration: BoxDecoration(
                                color: T.surface,
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(color: typed != null ? T.accent : T.lineStrong),
                                boxShadow: typed != null
                                    ? [BoxShadow(color: T.accent.withValues(alpha: 0.15), spreadRadius: 3)]
                                    : null,
                              ),
                              child: typed != null
                                  ? Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            typed,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: T.sans(
                                              size: 14.5,
                                              weight: FontWeight.w600,
                                              color: T.ink,
                                              height: 1.4,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          width: 2,
                                          height: 16,
                                          margin: const EdgeInsets.only(left: 2),
                                          color: T.accent,
                                        ),
                                      ],
                                    )
                                  : Text(
                                      '直接键入文字，内容会按顺序记录',
                                      style: T.sans(size: 13, color: T.muted2),
                                    ),
                            ),
                            const SizedBox(height: 14),
                            Text('最近按键', style: T.sans(size: 11, weight: FontWeight.w600, color: T.muted)),
                            const SizedBox(height: 6),
                            Container(
                              width: double.infinity,
                              constraints: const BoxConstraints(minHeight: 52),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              alignment: Alignment.centerLeft,
                              decoration: BoxDecoration(
                                color: T.surface,
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(color: lastKey != null ? T.lineEm : T.lineStrong),
                              ),
                              child: lastKey != null
                                  ? Keycaps(lastKey.key, size: KeycapSize.md)
                                  : Text(
                                      '按下的按键与快捷键（如 $_shortcutExample）会记录为按键步骤',
                                      style: T.sans(size: 12, color: T.muted2),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCaptureTitlebar() {
    Widget dot(Color color) => Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        );
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: T.line))),
      child: Row(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              dot(const Color(0xFFE8A08F)),
              const SizedBox(width: 5),
              dot(const Color(0xFFE9CF94)),
              const SizedBox(width: 5),
              dot(const Color(0xFFA7D0BA)),
            ],
          ),
          const SizedBox(width: 12),
          Text('操作由你定义', style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.muted)),
          const Spacer(),
          const _BlinkDot(size: 6, color: T.accent),
          const SizedBox(width: 5),
          Text('记录中', style: T.sans(size: 11, weight: FontWeight.w600, color: T.accentDeep)),
        ],
      ),
    );
  }

  Widget _buildHud(bool isRecording, bool isUrgent) {
    final remaining = math.max(0, maxRecordingMs - _elapsedMs);
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: IgnorePointer(
        ignoring: !isRecording,
        child: AnimatedOpacity(
          opacity: isRecording ? 1 : 0,
          duration: const Duration(milliseconds: 250),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 28),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xE6171815), Color(0x00171815)],
              ),
            ),
            child: Row(
              children: [
                Container(
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  decoration: BoxDecoration(
                    color: const Color(0x29E24B2A),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0x6BE24B2A)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _BlinkDot(size: 6, color: Color(0xFFFF6A48)),
                      const SizedBox(width: 6),
                      Text(
                        'REC',
                        style: T.mono(
                          size: 10.5,
                          weight: FontWeight.w700,
                          color: const Color(0xFFFF9276),
                          letterSpacing: 1.26,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _UrgentBlink(
                  active: isUrgent,
                  child: Text(
                    formatTimer(_elapsedMs),
                    style: T.mono(
                      size: 19,
                      weight: FontWeight.w600,
                      color: isUrgent ? const Color(0xFFFF8D70) : T.bone,
                      letterSpacing: 0.38,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '/ 00:10.0',
                  style: T.mono(size: 12, weight: FontWeight.w400, color: T.bone.withValues(alpha: 0.45)),
                ),
                const Spacer(),
                if (isUrgent) ...[
                  _UrgentBlink(
                    active: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0x3DE24B2A),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '即将自动停止',
                        style: T.sans(size: 11, weight: FontWeight.w600, color: const Color(0xFFFFB59F)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  '剩余 ${formatSeconds(remaining)} 秒',
                  style: T.sans(size: 11.5, color: T.bone.withValues(alpha: 0.65), tabular: true),
                ),
                const SizedBox(width: 8),
                _StopButton(key: _stopKey, onTap: () => _finishRecording('manual')),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLivePanel() {
    final isRecording = _phase == _Phase.recording;
    final duration = calcDuration(_steps);
    final offsets = stepStartOffsets(_steps);
    final counts = countStepKinds(_steps);
    final mouseCount = counts[StepType.click]! + counts[StepType.scroll]!;
    final keyboardCount = counts[StepType.text]! + counts[StepType.key]!;

    return Container(
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        boxShadow: const [
          BoxShadow(color: Color(0x4D1B1C19), blurRadius: 44, offset: Offset(0, 20), spreadRadius: -32),
          ...T.shadowSm,
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: T.line))),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: T.ink, borderRadius: BorderRadius.circular(8)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.timer_outlined, size: 15, color: T.bone),
                ),
                const SizedBox(width: 8),
                Text('实时步骤', style: T.sans(size: 13.5, weight: FontWeight.w700)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0x0F1B1C19), borderRadius: BorderRadius.circular(999)),
                  child: Text('${_steps.length} 步', style: T.mono(size: 10.5, weight: FontWeight.w600, color: T.muted)),
                ),
                const Spacer(),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isRecording)
                      const _BlinkDot(size: 6, color: T.accent)
                    else
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(color: T.muted2, shape: BoxShape.circle),
                      ),
                    const SizedBox(width: 5),
                    Text(
                      isRecording ? '录制中' : '待机',
                      style: T.sans(size: 11, weight: FontWeight.w600, color: isRecording ? T.accentDeep : T.muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _steps.isEmpty
                ? (isRecording ? _buildWaiting() : _buildRules())
                : SingleChildScrollView(
                    controller: _liveScroll,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < _steps.length; i++)
                          Padding(
                            padding: EdgeInsets.only(bottom: i == _steps.length - 1 ? 0 : 6),
                            child: _LiveStepItem(
                              key: ValueKey('live-${_steps[i].id}'),
                              step: _steps[i],
                              index: i,
                              startMs: offsets[i],
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: T.surfaceSoft,
              border: Border(top: BorderSide(color: T.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: T.sans(size: 11.5, color: T.muted),
                      children: [
                        const TextSpan(text: '已录制 '),
                        TextSpan(
                          text: formatSeconds(duration),
                          style: T.sans(size: 11.5, color: T.ink, weight: FontWeight.w600, tabular: true),
                        ),
                        const TextSpan(text: ' / 10.0 秒'),
                      ],
                    ),
                  ),
                ),
                Text(
                  '鼠标 $mouseCount · 键盘 $keyboardCount',
                  style: T.sans(size: 11, color: T.muted2),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWaiting() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 58,
              height: 58,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const _PulseRing(size: 58, periodMs: 2100, color: Color(0x4DE24B2A)),
                  const _PulseRing(size: 40, periodMs: 2100, delayMs: 600, color: Color(0x4DE24B2A)),
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: T.accent.withValues(alpha: 0.14),
                      border: Border.all(color: T.accent.withValues(alpha: 0.45)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text('等待第一个操作…', style: T.sans(size: 13, weight: FontWeight.w600, color: T.ink)),
            const SizedBox(height: 6),
            Text('在左侧捕获区点击、输入或按快捷键', style: T.sans(size: 11.5, color: T.muted)),
          ],
        ),
      ),
    );
  }

  Widget _buildRules() {
    Widget rule(Tone tone, IconData icon, String title, String desc) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(8)),
            alignment: Alignment.center,
            child: Icon(icon, size: 14, color: tone.fg),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink)),
                const SizedBox(height: 1),
                Text(desc, style: T.sans(size: 11.5, color: T.muted, height: 1.55)),
              ],
            ),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2, 2, 2, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '如何录制',
              style: T.mono(size: 10.5, weight: FontWeight.w600, color: T.muted2, letterSpacing: 1.47),
            ),
            const SizedBox(height: 12),
            rule(Tone.accent, stepIcon(StepType.click), '鼠标点击', '在捕获区点击任意位置，记录为桌面坐标'),
            const SizedBox(height: 12),
            rule(Tone.blue, stepIcon(StepType.text), '键盘输入', '连续文字自动合并，Enter、Tab 单独成步'),
            const SizedBox(height: 12),
            rule(Tone.amber, Icons.keyboard_command_key_rounded, '快捷键', _shortcutRuleText),
            const SizedBox(height: 12),
            rule(Tone.green, stepIcon(StepType.scroll), '滚轮滚动', '连续滚动会合并为一条滚轮步骤'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: T.surfaceSoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: T.line),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.info_outline_rounded, size: 13, color: T.muted),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '只记录点击坐标、滚轮与键盘操作，不记录鼠标移动轨迹。录制内容完全由你的操作决定，最长 10 秒，到时自动停止。',
                      style: T.sans(size: 11, color: T.muted, height: 1.55),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Small building blocks                                               */
/* ------------------------------------------------------------------ */

class _BackLink extends StatelessWidget {
  final VoidCallback onTap;
  const _BackLink({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: const Offset(-7, 0),
      child: HoverBuilder(
        onTap: onTap,
        builder: (context, hovered) => AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: hovered ? const Color(0x0F1B1C19) : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back_rounded, size: 14, color: hovered ? T.ink : T.ink3),
              const SizedBox(width: 5),
              Text(
                '脚本列表',
                style: T.sans(size: 12.5, weight: FontWeight.w600, color: hovered ? T.ink : T.ink3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PulseRing extends StatefulWidget {
  final double size;
  final Color color;
  final int periodMs;
  final int delayMs;
  const _PulseRing({
    required this.size,
    this.color = const Color(0x66E24B2A),
    this.periodMs = 2800,
    this.delayMs = 0,
  });

  @override
  State<_PulseRing> createState() => _PulseRingState();
}

class _PulseRingState extends State<_PulseRing> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration(milliseconds: widget.periodMs));
    if (widget.delayMs <= 0) {
      _controller.repeat();
    } else {
      _delayTimer = Timer(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _controller.repeat();
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = Curves.easeOut.transform(_controller.value.clamp(0.0, 1.0));
            return Opacity(
              opacity: _clampDouble(0.9 * (1 - t), 0, 1),
              child: Transform.scale(
                scale: 0.68 + 0.6 * t,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: widget.color),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RecOrb extends StatefulWidget {
  final VoidCallback onTap;
  const _RecOrb({required this.onTap});

  @override
  State<_RecOrb> createState() => _RecOrbState();
}

class _RecOrbState extends State<_RecOrb> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed ? 0.96 : (_hovered ? 1.06 : 1.0);
    return Tooltip(
      message: '开始录制',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: scale,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: T.accent,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: T.accent.withValues(alpha: _hovered ? 0.2 : 0.16), spreadRadius: _hovered ? 10 : 8),
                  BoxShadow(
                    color: T.accent.withValues(alpha: _hovered ? 0.75 : 0.65),
                    blurRadius: _hovered ? 38 : 34,
                    offset: Offset(0, _hovered ? 20 : 18),
                    spreadRadius: -10,
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Container(
                width: 24,
                height: 24,
                decoration: const BoxDecoration(
                  color: T.bone,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 2, offset: Offset(0, 1))],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BlinkDot extends StatefulWidget {
  final double size;
  final Color color;
  const _BlinkDot({required this.size, required this.color});

  @override
  State<_BlinkDot> createState() => _BlinkDotState();
}

class _BlinkDotState extends State<_BlinkDot> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Opacity(
        opacity: _controller.value < 0.5 ? 0.25 : 1.0,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

class _UrgentBlink extends StatefulWidget {
  final bool active;
  final Widget child;
  const _UrgentBlink({required this.active, required this.child});

  @override
  State<_UrgentBlink> createState() => _UrgentBlinkState();
}

class _UrgentBlinkState extends State<_UrgentBlink> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
    _opacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.55).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 0.55, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 50,
      ),
    ]).animate(_controller);
    if (widget.active) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _UrgentBlink oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    return FadeTransition(opacity: _opacity, child: widget.child);
  }
}

class _StopButton extends StatefulWidget {
  final VoidCallback onTap;
  const _StopButton({super.key, required this.onTap});

  @override
  State<_StopButton> createState() => _StopButtonState();
}

class _StopButtonState extends State<_StopButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered ? T.accent : T.bone;
    final fg = _hovered ? T.bone : T.ink;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(9),
            boxShadow: const [
              BoxShadow(color: Color(0x8C000000), blurRadius: 16, offset: Offset(0, 8), spreadRadius: -8),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.square_rounded, size: 11, color: fg),
              const SizedBox(width: 6),
              Text('结束录制', style: T.sans(size: 12.5, weight: FontWeight.w600, color: fg, height: 1.2)),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveStepItem extends StatefulWidget {
  final ScriptStep step;
  final int index;
  final int startMs;

  const _LiveStepItem({super.key, required this.step, required this.index, required this.startMs});

  @override
  State<_LiveStepItem> createState() => _LiveStepItemState();
}

class _LiveStepItemState extends State<_LiveStepItem> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 280))..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.step;
    final tone = stepTone(step.type);
    final subStyle = T.sans(size: 10.5, color: T.muted);
    Widget miniDot() => Container(
          width: 2,
          height: 2,
          decoration: const BoxDecoration(color: T.muted2, shape: BoxShape.circle),
        );

    final content = Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: T.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 18,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                pad2(widget.index + 1),
                style: T.mono(size: 10.5, weight: FontWeight.w600, color: T.muted2),
              ),
            ),
          ),
          const SizedBox(width: 7),
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(7)),
            alignment: Alignment.center,
            child: Icon(stepIcon(step.type), size: 14, color: tone.fg),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stepSummary(step),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(size: 12, weight: FontWeight.w600, color: T.ink2, height: 1.4),
                ),
                const SizedBox(height: 2),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  runSpacing: 2,
                  children: [
                    Text(stepTypeLabel(step.type), style: subStyle),
                    miniDot(),
                    Text('间隔 ${formatSeconds(step.waitMs)} 秒', style: subStyle),
                    miniDot(),
                    Text('动作 ${formatSeconds(actionCostMs(step))} 秒', style: subStyle),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              '${formatSeconds(widget.startMs)}s',
              style: T.mono(size: 10.5, weight: FontWeight.w500, color: T.muted2),
            ),
          ),
        ],
      ),
    );

    return AnimatedBuilder(
      animation: _controller,
      child: content,
      builder: (context, child) {
        final t = _controller.value.clamp(0.0, 1.0);
        final eased = Curves.easeOutBack.transform(t);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 6 * (1 - eased)),
            child: Transform.scale(scale: 0.98 + 0.02 * eased, child: child),
          ),
        );
      },
    );
  }
}

/* ------------------------------------------------------------------ */
/* Painters                                                            */
/* ------------------------------------------------------------------ */

class _StageBackdropPainter extends CustomPainter {
  const _StageBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.44);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1, 360 / 520);
    const radius = 520.0;
    final rect = Rect.fromCircle(center: Offset.zero, radius: radius);
    final paint = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFF272923), Color(0x00272923)],
        stops: [0, 0.72],
      ).createShader(rect);
    canvas.drawCircle(Offset.zero, radius, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StageBackdropPainter oldDelegate) => false;
}

class _StageGridPainter extends CustomPainter {
  const _StageGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shader = RadialGradient(
      colors: [T.bone.withValues(alpha: 0.045), T.bone.withValues(alpha: 0)],
      stops: const [0.25, 0.88],
    ).createShader(rect);
    final paint = Paint()
      ..shader = shader
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += 34) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += 34) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StageGridPainter oldDelegate) => false;
}

class _DashedPillPainter extends CustomPainter {
  final Color color;
  const _DashedPillPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.5, 0.5, math.max(0, size.width - 1), math.max(0, size.height - 1)),
      Radius.circular((size.height - 1) / 2),
    );
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final end = math.min(dist + 4, metric.length);
        canvas.drawPath(metric.extractPath(dist, end), paint);
        dist += 7;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPillPainter oldDelegate) => oldDelegate.color != color;
}
