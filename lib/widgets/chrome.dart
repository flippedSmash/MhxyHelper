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
import 'controller_scope.dart';
import 'delete_dialog.dart';
import 'modal_shell.dart';
import 'playback_dock.dart';
import 'rename_modal.dart';
import 'review_modal.dart';
import 'shortcut_modal.dart';
import 'tool_modal.dart';

/* ------------------------------------------------------------------ */
/* Scaled desktop / compact window host                                */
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
          final fitScale = math.min(
            constraints.maxWidth / stageW,
            constraints.maxHeight / stageH,
          );
          final scale = fitScale.isFinite && fitScale > 0 ? fitScale : 1.0;
          final logicalW = constraints.maxWidth / scale;
          final logicalH = constraints.maxHeight / scale;
          return SizedBox(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            child: FittedBox(
              fit: BoxFit.fill,
              child: SizedBox(
                width: logicalW,
                height: logicalH,
                child: const AppWindow(),
              ),
            ),
          );
        },
      ),
    );
  }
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
          top: 12,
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
    return ColoredBox(
      color: T.paper,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fullW = compact ? 1280.0 : math.max(1280.0, constraints.maxWidth);
          final fullH = compact ? 800.0 : math.max(800.0, constraints.maxHeight);
          return Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: compact,
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: fullW,
                  maxWidth: fullW,
                  minHeight: fullH,
                  maxHeight: fullH,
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
          );
        },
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
