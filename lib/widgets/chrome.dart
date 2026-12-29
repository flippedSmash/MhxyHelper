import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/utils.dart';
import '../models/script.dart';
import '../models/state.dart';
import '../models/tools.dart';
import '../pages/editor_page.dart';
import '../pages/guide_page.dart';
import '../pages/home_page.dart';
import '../pages/quiz_page.dart';
import '../pages/recording_page.dart';
import '../pages/script_list_page.dart';
import '../state/app_controller.dart';
import '../theme/tokens.dart';
import 'bits.dart';
import 'brand_mark.dart';
import 'controller_scope.dart';
import 'delete_dialog.dart';
import 'modal_shell.dart';
import 'playback_dock.dart';
import 'rename_modal.dart';
import 'review_modal.dart';
import 'shortcut_modal.dart';
import 'tool_modal.dart';

/* ------------------------------------------------------------------ */
/* Desktop backdrop + scaled window                                    */
/* ------------------------------------------------------------------ */

class DesktopHost extends StatelessWidget {
  const DesktopHost({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = ControllerScope.of(context);
    final compact =
        ctrl.toolMini &&
        (ctrl.activeTool == MiniToolKind.yecha ||
            ctrl.activeTool == MiniToolKind.paohuan);
    return Scaffold(
      backgroundColor: T.paper,
      body: LayoutBuilder(
        builder: (context, constraints) {
          const designW = 1280.0;
          const designH = 800.0;
          final compactSize = ctrl.activeTool == MiniToolKind.paohuan
              ? AppController.paohuanMiniWindowSize
              : AppController.yechaMiniWindowSize;
          final stageW = compact ? compactSize.width : designW;
          final stageH = compact ? compactSize.height : designH;
          final availW = compact
              ? constraints.maxWidth
              : math.max(0.0, constraints.maxWidth - 48);
          final availH = compact
              ? constraints.maxHeight
              : math.max(0.0, constraints.maxHeight - 48);
          final fitScale = math.min(availW / stageW, availH / stageH);
          final scale = compact ? fitScale : math.min(1.0, fitScale);
          final frameW = stageW * scale;
          final frameH = stageH * scale;
          return Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: compact ? 0 : 1,
                child: const RepaintBoundary(
                  child: CustomPaint(painter: _BackdropPainter()),
                ),
              ),
              Center(
                child: SizedBox(
                  width: frameW,
                  height: frameH,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: SizedBox(
                      width: stageW,
                      height: stageH,
                      child: const AppWindow(),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF1EEE5), Color(0xFFE4DFD2), Color(0xFFD8D2C3)],
          stops: [0, 0.55, 1],
        ).createShader(rect),
    );

    void glow(Offset center, double radius, Color color) {
      final r = Rect.fromCircle(center: center, radius: radius);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ).createShader(r),
      );
    }

    glow(Offset(size.width * 0.16, size.height * 0.1), size.shortestSide * 0.95, const Color(0xB8FFFDF8));
    glow(Offset(size.width * 0.94, size.height * 0.04), size.shortestSide * 0.8, const Color(0x36E24B2A));
    glow(Offset(size.width * 0.06, size.height * 0.98), size.shortestSide * 0.8, const Color(0x4DE9F0F8));

    const spacing = 24.0;
    final dotPaint = Paint();
    for (double y = spacing / 2; y < size.height; y += spacing) {
      for (double x = spacing / 2; x < size.width; x += spacing) {
        final dx = (x / size.width) - 0.12;
        final dy = (y / size.height) - 0.06;
        final d = math.sqrt(dx * dx + dy * dy);
        final fade = (1 - d / 1.05).clamp(0.0, 1.0);
        if (fade <= 0.02) continue;
        dotPaint.color = T.ink.withValues(alpha: 0.17 * fade);
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BackdropPainter oldDelegate) => false;
}

/* ------------------------------------------------------------------ */
/* App window shell                                                    */
/* ------------------------------------------------------------------ */

class AppWindow extends StatefulWidget {
  const AppWindow({super.key});

  @override
  State<AppWindow> createState() => _AppWindowState();
}

class _AppWindowState extends State<AppWindow> {
  AppController? _ctrl;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ctrl = ControllerScope.read(context);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    super.dispose();
  }

  bool _onHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final ctrl = _ctrl;
    if (ctrl == null) return false;
    if (ctrl.modal != null || ctrl.review != null || ctrl.activeTool != null) return false;
    final view = ctrl.view;
    if (view is! HomeView && view is! ListPageView) return false;

    final primary = FocusManager.instance.primaryFocus;
    final focusCtx = primary?.context;
    if (focusCtx != null) {
      if (focusCtx.widget is EditableText) return false;
      if (focusCtx.findAncestorWidgetOfExactType<EditableText>() != null) return false;
    }

    final combo = comboFromKeyEvent(event);
    if (combo == null) return false;
    Script? match;
    for (final s in ctrl.scripts) {
      if (s.shortcut == combo) {
        match = s;
        break;
      }
    }
    if (match == null) return false;
    ctrl.triggerShortcut(match);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = ControllerScope.of(context);
    final view = ctrl.view;
    final modal = ctrl.activeModal;
    final review = ctrl.review;
    final playback = ctrl.playback;
    final tool = ctrl.activeTool;

    final viewKey = switch (view) {
      HomeView() => 'home',
      ListPageView() => 'list',
      RecordView() => 'record',
      EditorView(:final scriptId) => 'editor-$scriptId',
      QuizView() => 'quiz',
      GuideView() => 'guide',
    };

    String? uniqueKey;
    Widget page;
    switch (view) {
      case HomeView():
        page = HomePage(controller: ctrl);
      case ListPageView():
        page = ScriptListPage(controller: ctrl);
      case RecordView():
        page = RecordingPage(key: const ValueKey('recording-page'), controller: ctrl);
      case QuizView():
        page = QuizPage(key: const ValueKey('quiz-page'), controller: ctrl);
      case GuideView():
        page = GuidePage(key: const ValueKey('guide-page'), controller: ctrl);
      case EditorView(:final scriptId):
        final script = ctrl.scriptById(scriptId);
        if (script == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) ctrl.openList();
          });
          uniqueKey = 'missing-$scriptId';
          page = const SizedBox.shrink();
        } else {
          uniqueKey = 'editor-$scriptId';
          page = EditorPage(key: ValueKey('editor-$scriptId'), controller: ctrl, script: script);
        }
    }

    Widget? modalWidget;
    if (modal != null) {
      final script = ctrl.scriptById(modal.scriptId);
      if (script != null) {
        switch (modal.kind) {
          case ModalKind.shortcut:
            modalWidget = ShortcutModal(key: ValueKey('shortcut-${script.id}'), script: script);
          case ModalKind.rename:
            modalWidget = RenameModal(key: ValueKey('rename-${script.id}'), script: script);
          case ModalKind.delete:
            modalWidget = DeleteScriptDialog(key: ValueKey('delete-${script.id}'), script: script);
        }
      }
    }

    final compact =
        tool != null &&
        ctrl.toolMini &&
        (tool == MiniToolKind.yecha || tool == MiniToolKind.paohuan);
    final fullShell = Stack(
      fit: StackFit.expand,
      children: [
        Column(
          children: [
            TitleBar(controller: ctrl),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.82, -1.08),
                    radius: 1.25,
                    colors: const [Color(0xFFFFFFFF), T.paper],
                    stops: const [0, 0.78],
                  ),
                ),
                child: _PageStage(
                  key: ValueKey('stage-$viewKey-$uniqueKey'),
                  child: page,
                ),
              ),
            ),
            StatusBar(controller: ctrl),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 58,
          child: Center(child: ToastHost(toasts: ctrl.toasts)),
        ),
        if (playback != null)
          Positioned(
            left: 22,
            right: 22,
            bottom: 42,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: PlaybackDock(playback: playback),
              ),
            ),
          ),
        if (ctrl.leaveConfirm && view is RecordView)
          Positioned.fill(
            child: ConfirmDialog(
              title: '正在录制中，确定返回吗？',
              description: const Text('返回脚本列表会丢弃当前已经捕获的步骤，且不会生成脚本文件。'),
              confirmLabel: '丢弃并返回',
              cancelLabel: '继续录制',
              onConfirm: ctrl.confirmLeaveRecording,
              onCancel: ctrl.dismissLeaveConfirm,
            ),
          ),
        if (modalWidget != null) Positioned.fill(child: modalWidget),
        if (review != null)
          Positioned.fill(
            child: ReviewModal(
              key: ValueKey('review-${review.fileName}'),
              steps: review.steps,
              initialName: review.initialName,
              fileName: review.fileName,
            ),
          ),
      ],
    );
    return DecoratedBox(
      decoration: compact
          ? const BoxDecoration(color: T.paper)
          : BoxDecoration(
              color: T.paper,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x5C1B1C19),
                  blurRadius: 90,
                  offset: Offset(0, 44),
                  spreadRadius: -24,
                ),
                BoxShadow(
                  color: Color(0x1F1B1C19),
                  blurRadius: 26,
                  offset: Offset(0, 12),
                  spreadRadius: -12,
                ),
              ],
            ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(compact ? 0 : 18),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: compact ? null : 1280,
          height: compact ? null : 800,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: compact,
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: 1280,
                  maxWidth: 1280,
                  minHeight: 800,
                  maxHeight: 800,
                  child: TickerMode(enabled: !compact, child: fullShell),
                ),
              ),
              Positioned.fill(
                child: tool == null
                    ? const SizedBox.shrink()
                    : ToolModal(
                        key: ValueKey('tool-${tool.name}'),
                        kind: tool,
                        paohuanStore: ctrl.paohuanStore,
                        yechaStore: ctrl.yechaStore,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageStage extends StatelessWidget {
  final Widget child;
  const _PageStage({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 7 * (1 - v)), child: child),
      ),
      child: child,
    );
  }
}

/* ------------------------------------------------------------------ */
/* Title bar                                                           */
/* ------------------------------------------------------------------ */

class TitleBar extends StatelessWidget {
  final AppController controller;
  const TitleBar({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.only(left: 14, right: 12),
      decoration: const BoxDecoration(
        color: Color(0xC7FCFBF8),
        border: Border(bottom: BorderSide(color: T.line)),
      ),
      child: Row(
        children: [
          HoverBuilder(
            onTap: controller.backToHome,
            builder: (context, hovered) => AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                color: hovered ? const Color(0x0D1B1C19) : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BrandMark(size: 22),
                  const SizedBox(width: 8),
                  Text(
                    'MhxyHelper',
                    style: T.sans(size: 13.5, weight: FontWeight.w700, color: T.ink, letterSpacing: -0.1),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text('/', style: T.sans(size: 13.5, color: T.muted2)),
          ),
          Container(
            height: 24,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: const Color(0x0E1B1C19),
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.center,
            child: Text(
              controller.contextLabel,
              style: T.sans(size: 12, weight: FontWeight.w500, color: T.ink3),
            ),
          ),
          const Spacer(),
          _WindowButton(glyph: _WinGlyph.minimize, label: '最小化', onTap: () => controller.windowControl('最小化')),
          const SizedBox(width: 2),
          _WindowButton(glyph: _WinGlyph.maximize, label: '最大化', onTap: () => controller.windowControl('最大化')),
          const SizedBox(width: 2),
          _WindowButton(glyph: _WinGlyph.close, label: '关闭', onTap: () => controller.windowControl('关闭')),
        ],
      ),
    );
  }
}

enum _WinGlyph { minimize, maximize, close }

class _WindowButton extends StatefulWidget {
  final _WinGlyph glyph;
  final String label;
  final VoidCallback onTap;
  const _WindowButton({required this.glyph, required this.label, required this.onTap});

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isClose = widget.glyph == _WinGlyph.close;
    final Color bg;
    final Color fg;
    if (isClose && _hovered) {
      bg = T.accent;
      fg = T.bone;
    } else if (_hovered) {
      bg = const Color(0x0F1B1C19);
      fg = T.ink;
    } else {
      bg = Colors.transparent;
      fg = T.ink3;
    }

    Widget glyph;
    switch (widget.glyph) {
      case _WinGlyph.minimize:
        glyph = Container(width: 11, height: 1.5, color: fg);
      case _WinGlyph.maximize:
        glyph = Container(
          width: 10.5,
          height: 10.5,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2.5),
            border: Border.all(color: fg, width: 1.4),
          ),
        );
      case _WinGlyph.close:
        glyph = Icon(Icons.close_rounded, size: 15, color: fg);
    }

    return Tooltip(
      message: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            width: 34,
            height: 28,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
            alignment: Alignment.center,
            child: glyph,
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Status bar                                                          */
/* ------------------------------------------------------------------ */

class StatusBar extends StatelessWidget {
  final AppController controller;
  const StatusBar({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final style = T.sans(size: 11.5, color: T.muted);
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Color(0xD1FAF9F6),
        border: Border(top: BorderSide(color: T.line)),
      ),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: const Color(0xFF2F8A66),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: const Color(0xFF2F8A66).withValues(alpha: 0.16), spreadRadius: 2.5),
              ],
            ),
          ),
          const SizedBox(width: 7),
          Text('本地模式', style: style),
          const SizedBox(width: 7),
          const MetaSep(),
          const SizedBox(width: 7),
          Text('脚本与配置仅保存在此设备', style: style),
          const SizedBox(width: 7),
          const MetaSep(),
          const SizedBox(width: 7),
          Text(controller.statusHint, style: style),
          const Spacer(),
          const Icon(Icons.folder_outlined, size: 12, color: T.ink3),
          const SizedBox(width: 5),
          Text(scriptFolder, style: T.mono(size: 11, weight: FontWeight.w500, color: T.ink3)),
        ],
      ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Toasts                                                              */
/* ------------------------------------------------------------------ */

class ToastHost extends StatelessWidget {
  final List<ToastItem> toasts;
  const ToastHost({super.key, required this.toasts});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < toasts.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: _Toast(key: ValueKey(toasts[i].id), toast: toasts[i]),
          ),
      ],
    );
  }
}

class _Toast extends StatelessWidget {
  final ToastItem toast;
  const _Toast({super.key, required this.toast});

  @override
  Widget build(BuildContext context) {
    final Widget icon;
    switch (toast.tone) {
      case ToastTone.success:
        icon = const Icon(Icons.check_circle_outline_rounded, size: 15, color: Color(0xFF74D6A6));
      case ToastTone.info:
        icon = const Icon(Icons.info_outline_rounded, size: 15, color: Color(0xFFF0CD8A));
      case ToastTone.error:
        icon = const Icon(Icons.warning_amber_rounded, size: 15, color: Color(0xFFFF8F72));
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, -4 * (1 - v)), child: child),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: T.ink.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(11),
          boxShadow: const [
            BoxShadow(
              color: Color(0x661B1C19),
              blurRadius: 24,
              offset: Offset(0, 10),
              spreadRadius: -10,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                toast.message,
                style: T.sans(size: 12.5, weight: FontWeight.w500, color: T.bone),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
