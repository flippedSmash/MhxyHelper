import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/utils.dart';
import '../models/script.dart';
import '../models/state.dart';
import '../state/app_controller.dart';
import '../theme/tokens.dart';
import 'controller_scope.dart';
import 'keycaps.dart';

class PlaybackDock extends StatefulWidget {
  final PlaybackInfo playback;
  const PlaybackDock({super.key, required this.playback});

  @override
  State<PlaybackDock> createState() => _PlaybackDockState();
}

class _PlaybackDockState extends State<PlaybackDock> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  AppController? _ctrl;
  Duration? _origin;
  double _elapsedMs = 0;
  bool _doneSent = false;
  Timer? _dismissTimer;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    _prepare(widget.playback);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ctrl = ControllerScope.read(context);
  }

  @override
  void didUpdateWidget(covariant PlaybackDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    final p = widget.playback;
    if (p.id != oldWidget.playback.id || p.totalMs != oldWidget.playback.totalMs) {
      _prepare(p);
    } else if (p.phase == PlaybackPhase.done && oldWidget.playback.phase != PlaybackPhase.done) {
      _elapsedMs = p.totalMs.toDouble();
      _scheduleDismiss(p.id);
    }
  }

  void _prepare(PlaybackInfo p) {
    _origin = null;
    _doneSent = p.phase != PlaybackPhase.playing;
    _elapsedMs = p.phase == PlaybackPhase.done ? p.totalMs.toDouble() : 0;
    _dismissTimer?.cancel();
    _dismissTimer = null;
    if (p.phase == PlaybackPhase.done) _scheduleDismiss(p.id);
  }

  void _scheduleDismiss(int id) {
    _dismissTimer?.cancel();
    _dismissTimer = Timer(const Duration(milliseconds: 2800), () {
      if (mounted) _ctrl?.dismissPlayback(id);
    });
  }

  void _onTick(Duration elapsed) {
    final p = widget.playback;
    if (p.phase != PlaybackPhase.playing) return;
    _origin ??= elapsed;
    final ms = (elapsed - _origin!).inMicroseconds / 1000.0;
    if (ms >= p.totalMs) {
      _elapsedMs = p.totalMs.toDouble();
      if (!_doneSent) {
        _doneSent = true;
        _ctrl?.handlePlaybackDone(p.id);
      }
      if (mounted) setState(() {});
      return;
    }
    setState(() => _elapsedMs = ms);
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.playback;
    final done = p.phase == PlaybackPhase.done;
    final totalMs = p.totalMs;
    final elapsed = (done ? totalMs.toDouble() : _elapsedMs).clamp(0.0, totalMs.toDouble());
    final safeTotal = math.max(1, totalMs);
    final progress = (elapsed / safeTotal).clamp(0.0, 1.0);

    final offsets = stepStartOffsets(p.steps);
    var currentIndex = 0;
    for (var i = 0; i < offsets.length; i++) {
      if (offsets[i] <= elapsed) currentIndex = i;
    }
    currentIndex = currentIndex.clamp(0, math.max(0, p.steps.length - 1));
    final ScriptStep? currentStep = p.steps.isEmpty ? null : p.steps[currentIndex];
    final stepProgress = (currentStep == null || offsets.isEmpty)
        ? 0.0
        : ((elapsed - offsets[currentIndex]) / math.max(1, currentStep.waitMs + actionCostMs(currentStep)))
            .clamp(0.0, 1.0);

    final accentColor = done ? const Color(0xFF8CE3BD) : const Color(0xFFFF9B80);
    final iconColor = done ? const Color(0xFF86E2B8) : const Color(0xFFFF9074);
    final barColor = done ? const Color(0xFF4BB684) : T.accent;

    final Widget stepLine;
    if (done || currentStep == null) {
      stepLine = Text(
        '共 ${p.steps.length} 步，全部操作已执行完毕',
        style: T.sans(size: 11.5, color: T.bone.withValues(alpha: 0.64)),
      );
    } else {
      stepLine = Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: T.bone.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              '步骤 ${currentIndex + 1}/${p.steps.length}',
              style: T.mono(size: 10.5, weight: FontWeight.w500, color: T.bone.withValues(alpha: 0.72), height: 1.3),
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              stepSummary(currentStep),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.sans(size: 11.5, color: T.bone.withValues(alpha: 0.64)),
            ),
          ),
          const SizedBox(width: 5),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var dot = 0; dot < 3; dot++)
                Container(
                  width: 4,
                  height: 4,
                  margin: const EdgeInsets.only(left: 3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: stepProgress > dot / 3
                        ? const Color(0xFFFF8F72)
                        : T.bone.withValues(alpha: 0.18),
                  ),
                ),
            ],
          ),
        ],
      );
    }

    return TweenAnimationBuilder<double>(
      key: ValueKey(p.id),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - v)),
          child: Transform.scale(scale: 0.97 + 0.03 * v, child: child),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: done ? const Color(0xFF1C2520) : T.ink,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: T.bone.withValues(alpha: 0.07)),
          boxShadow: const [
            BoxShadow(
              color: Color(0xB80E0E0B),
              blurRadius: 50,
              offset: Offset(0, 24),
              spreadRadius: -20,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 13),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: (done ? const Color(0xFF4BB684) : T.accent).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    alignment: Alignment.center,
                    child: done
                        ? Icon(Icons.check_rounded, size: 19, color: iconColor)
                        : _Equalizer(color: iconColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              done ? '执行完成' : '正在执行',
                              style: T.sans(
                                size: 10.5,
                                weight: FontWeight.w600,
                                color: accentColor,
                                letterSpacing: 0.84,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                p.scriptName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: T.sans(size: 13.5, weight: FontWeight.w700, color: T.bone),
                              ),
                            ),
                            const Spacer(),
                            if (p.trigger == PlaybackTrigger.shortcut && p.shortcut != null)
                              Keycaps(p.shortcut!, size: KeycapSize.sm, dark: true)
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: T.bone.withValues(alpha: 0.22)),
                                ),
                                child: Text(
                                  '手动触发',
                                  style: T.sans(size: 10.5, color: T.bone.withValues(alpha: 0.55)),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        stepLine,
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatSeconds(elapsed.round()),
                        style: T.mono(
                          size: 11.5,
                          weight: FontWeight.w500,
                          color: T.bone.withValues(alpha: 0.72),
                        ),
                      ),
                      Text(
                        '/',
                        style: T.mono(size: 11.5, weight: FontWeight.w500, color: T.bone.withValues(alpha: 0.3)),
                      ),
                      Text(
                        '${formatSeconds(totalMs)} 秒',
                        style: T.mono(
                          size: 11.5,
                          weight: FontWeight.w500,
                          color: T.bone.withValues(alpha: 0.72),
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (done)
                        _DockButton(
                          label: '关闭',
                          onTap: () => _ctrl?.dismissPlayback(p.id),
                        )
                      else
                        _DockButton(
                          label: '停止',
                          icon: const Icon(Icons.stop_rounded, size: 12, color: T.bone),
                          onTap: () => _ctrl?.stopPlayback(),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 3,
              child: Container(
                color: T.bone.withValues(alpha: 0.08),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress,
                  child: Container(
                    decoration: BoxDecoration(
                      color: barColor,
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(2)),
                      boxShadow: [
                        BoxShadow(color: barColor.withValues(alpha: 0.55), blurRadius: 12),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Equalizer extends StatelessWidget {
  final Color color;
  const _Equalizer({required this.color});

  @override
  Widget build(BuildContext context) {
    final t = DateTime.now().millisecondsSinceEpoch / 1000.0;
    double bar(double phase, double base) {
      final wave = 0.5 + 0.5 * math.sin(t * math.pi * 2 * 1.6 + phase);
      return base * (0.4 + 0.6 * wave);
    }

    return SizedBox(
      height: 14,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _bar(bar(0, 9)),
          _bar(bar(2.1, 14)),
          _bar(bar(4.2, 7)),
        ],
      ),
    );
  }

  Widget _bar(double height) {
    return Container(
      width: 3,
      height: height,
      margin: const EdgeInsets.symmetric(horizontal: 1.25),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
    );
  }
}

class _DockButton extends StatefulWidget {
  final String label;
  final Widget? icon;
  final VoidCallback onTap;
  const _DockButton({required this.label, this.icon, required this.onTap});

  @override
  State<_DockButton> createState() => _DockButtonState();
}

class _DockButtonState extends State<_DockButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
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
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: T.bone.withValues(alpha: _hovered ? 0.14 : 0.06),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: T.bone.withValues(alpha: _hovered ? 0.28 : 0.16)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[widget.icon!, const SizedBox(width: 5)],
              Text(widget.label, style: T.sans(size: 12, weight: FontWeight.w600, color: T.bone)),
            ],
          ),
        ),
      ),
    );
  }
}
