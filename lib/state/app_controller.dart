import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';

import '../data/seed.dart';
import '../models/script.dart';
import '../models/state.dart';
import '../models/tools.dart';
import '../core/file_export.dart';
import '../core/dungeon_guide.dart';
import '../core/guide_image_repository.dart';
import '../core/native_playback.dart';
import '../core/paohuan.dart';
import '../core/storage.dart';
import '../core/utils.dart';
import '../core/window_mode.dart';
import '../core/yecha.dart';

class AppController extends ChangeNotifier {
  AppController({
    ScriptStorage? storage,
    DungeonGuideRepository? guideRepository,
    GuideImageRepository? guideImageRepository,
    PaohuanStore? paohuanStore,
    YechaStore? yechaStore,
  }) : _storage = storage ?? ScriptStorage(),
       guideImageRepository = guideImageRepository ?? GuideImageRepository() {
    this.guideRepository =
        guideRepository ?? DungeonGuideRepository(storage: _storage);
    _scripts = _loadScripts();
    this.paohuanStore = paohuanStore ?? PaohuanStore(_storage);
    this.yechaStore = yechaStore ?? YechaStore(_storage);
    _homeToolOrder = _loadHomeToolOrder();
  }

  static const String storageKey = 'mhxyhelper.prototype.v1';
  static const String homeToolOrderKey = 'mhxyhelper.homeTools.v2';
  static const Size yechaMiniWindowSize = Size(494, 621);
  static const Size paohuanMiniWindowSize = Size(518, 768);
  static const List<MiniToolKind> defaultHomeToolOrder = [
    MiniToolKind.yecha,
    MiniToolKind.quiz,
    MiniToolKind.wuse,
    MiniToolKind.xinghui,
    MiniToolKind.gem,
    MiniToolKind.jingmai,
    MiniToolKind.dungeon,
    MiniToolKind.paohuan,
  ];

  final ScriptStorage _storage;
  late final DungeonGuideRepository guideRepository;
  final GuideImageRepository guideImageRepository;
  late final PaohuanStore paohuanStore;
  late final YechaStore yechaStore;
  late List<Script> _scripts;
  late List<MiniToolKind> _homeToolOrder;
  AppView _view = const HomeView();
  ModalState? _modal;
  MiniToolKind? _tool;
  bool _toolMini = false;
  int cbgRatio = 200;
  bool _leaveConfirm = false;
  String? _highlightId;
  PlaybackInfo? _playback;
  ReviewData? _review;
  final List<ToastItem> _toasts = [];
  final Map<int, Timer> _toastTimers = {};
  Timer? _highlightTimer;
  int _toastSeq = 0;
  int _playbackSeq = 0;
  bool _disposed = false;

  List<Script> get scripts => _scripts;
  List<MiniToolKind> get homeToolOrder => List.unmodifiable(_homeToolOrder);
  AppView get view => _view;
  ModalState? get modal => _modal;
  MiniToolKind? get activeTool => _tool;
  bool get toolMini => _toolMini;
  bool get leaveConfirm => _leaveConfirm;
  String? get highlightId => _highlightId;
  PlaybackInfo? get playback => _playback;
  ReviewData? get review => _review;
  List<ToastItem> get toasts => _toasts;

  Script? scriptById(String? id) {
    if (id == null) return null;
    for (final s in _scripts) {
      if (s.id == id) return s;
    }
    return null;
  }

  ModalState? get activeModal {
    final m = _modal;
    if (m == null) return null;
    return scriptById(m.scriptId) == null ? null : m;
  }

  List<Script> get sortedScripts {
    final list = [..._scripts];
    list.sort((a, b) {
      final byCreated = b.createdAt.compareTo(a.createdAt);
      return byCreated != 0 ? byCreated : b.updatedAt.compareTo(a.updatedAt);
    });
    return list;
  }

  String get contextLabel {
    final v = _view;
    if (v is ListPageView) return '鼠标键盘录制';
    if (v is RecordView) return '新建录制';
    if (v is EditorView) return '编辑脚本';
    if (v is QuizView) return '梦幻答题器';
    if (v is GuideView) return '副本日常攻略';
    return '工具箱';
  }

  String get statusHint {
    if (_tool == MiniToolKind.paohuan) return '跑环记录只保存在本机 · 点格 +1，右键或「改」编辑';
    if (_tool == MiniToolKind.yecha) return '夜叉记录保存在本机 · 五开收益 ×5 展示，支持小窗、日报与周报';
    final v = _view;
    if (v is ListPageView) return '快捷键在当前窗口聚焦时生效';
    if (v is RecordView) return '录制最长 10 秒，到时自动停止';
    if (v is EditorView) return '间隔与步骤修改保存后生效';
    if (v is QuizView) return '题库来自梦幻西游官方题库 · 支持手动搜索与自动答题';
    if (v is GuideView) return '支持标题模糊搜索与拼音首字母搜索';
    return '所有工具与数据仅保存在本机 · 拖动卡片可调整顺序';
  }

  /* ---------------------------------------------------------------- */
  /* Persistence                                                       */
  /* ---------------------------------------------------------------- */

  List<Script> _loadScripts() {
    final raw = _storage.read(storageKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .whereType<Map>()
              .map((m) => Script.fromJson(Map<String, dynamic>.from(m)))
              .toList();
        }
      } catch (_) {
        // Fall through to seed data when stored payload is corrupted.
      }
    }
    final seeds = createSeedScripts();
    _writeScripts(seeds);
    return seeds;
  }

  void _writeScripts(List<Script> scripts) {
    try {
      _storage.write(
        storageKey,
        jsonEncode(scripts.map((s) => s.toJson()).toList()),
      );
    } catch (_) {
      // Prototype keeps running in memory when persistence fails.
    }
  }

  void _persist() => _writeScripts(_scripts);

  List<MiniToolKind> _loadHomeToolOrder() {
    final defaults = defaultHomeToolOrder;
    final raw = _storage.read(homeToolOrderKey);
    if (raw == null) return [...defaults];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [...defaults];
      final order = <MiniToolKind>[];
      for (final item in decoded) {
        if (item is! String) continue;
        for (final kind in defaults) {
          if (kind.name == item && !order.contains(kind)) {
            order.add(kind);
            break;
          }
        }
      }
      for (final kind in defaults) {
        if (!order.contains(kind)) order.add(kind);
      }
      return order;
    } catch (_) {
      return [...defaults];
    }
  }

  void reorderHomeTool(MiniToolKind from, MiniToolKind to) {
    final fromIndex = _homeToolOrder.indexOf(from);
    final toIndex = _homeToolOrder.indexOf(to);
    if (fromIndex < 0 || toIndex < 0 || fromIndex == toIndex) return;
    final next = [..._homeToolOrder];
    final moving = next.removeAt(fromIndex);
    next.insert(toIndex, moving);
    _homeToolOrder = next;
    try {
      _storage.write(
        homeToolOrderKey,
        jsonEncode(next.map((kind) => kind.name).toList()),
      );
    } catch (_) {
      // Keep the new order in memory when persistence is unavailable.
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_playback != null) unawaited(NativePlayback.stop());
    _highlightTimer?.cancel();
    for (final timer in _toastTimers.values) {
      timer.cancel();
    }
    _toastTimers.clear();
    super.dispose();
  }

  /* ---------------------------------------------------------------- */
  /* Toasts                                                            */
  /* ---------------------------------------------------------------- */

  void pushToast(String message, [ToastTone tone = ToastTone.info]) {
    final item = ToastItem(id: ++_toastSeq, message: message, tone: tone);
    _toasts.add(item);
    while (_toasts.length > 3) {
      final removed = _toasts.removeAt(0);
      _toastTimers.remove(removed.id)?.cancel();
    }
    _toastTimers[item.id] = Timer(const Duration(milliseconds: 3200), () {
      _toastTimers.remove(item.id);
      _toasts.removeWhere((t) => t.id == item.id);
      _notify();
    });
    _notify();
  }

  /* ---------------------------------------------------------------- */
  /* Navigation                                                        */
  /* ---------------------------------------------------------------- */

  void _setView(AppView view) {
    _view = view;
    _leaveConfirm = false;
    _notify();
  }

  void requestLeaveRecording() {
    if (_view is! RecordView || _leaveConfirm) return;
    _leaveConfirm = true;
    _notify();
  }

  void dismissLeaveConfirm() {
    if (!_leaveConfirm) return;
    _leaveConfirm = false;
    _notify();
  }

  void confirmLeaveRecording() {
    if (!_leaveConfirm) return;
    _leaveConfirm = false;
    _setView(const ListPageView());
  }

  void openList() => _setView(const ListPageView());

  void backToHome() {
    if (_view is ListPageView || _view is QuizView || _view is GuideView) {
      _setView(const HomeView());
    } else if (_view is EditorView) {
      pushToast('请先保存或取消当前编辑', ToastTone.info);
    } else if (_view is RecordView) {
      pushToast('请先完成或取消当前录制', ToastTone.info);
    }
  }

  void openRecorder() {
    if (_playback != null) {
      _playback = null;
      unawaited(NativePlayback.stop());
    }
    _setView(const RecordView());
  }

  void openQuiz() {
    if (_playback != null) {
      _playback = null;
      unawaited(NativePlayback.stop());
    }
    _setView(const QuizView());
  }

  void openGuide() {
    if (_playback != null) {
      _playback = null;
      unawaited(NativePlayback.stop());
    }
    _modal = null;
    _tool = null;
    _setView(const GuideView());
  }

  void openEditor(String scriptId) {
    if (scriptById(scriptId) == null) return;
    _modal = null;
    _setView(EditorView(scriptId));
  }

  void openTool(MiniToolKind kind) {
    _exitMiniWindow();
    if (kind == MiniToolKind.quiz) {
      _modal = null;
      _tool = null;
      openQuiz();
      return;
    }
    if (kind == MiniToolKind.dungeon) {
      openGuide();
      return;
    }
    _modal = null;
    _tool = kind;
    _notify();
  }

  void closeTool() {
    if (_tool == null) return;
    _exitMiniWindow();
    _tool = null;
    _notify();
  }

  void setToolMini(bool mini) {
    if (_tool != MiniToolKind.yecha && _tool != MiniToolKind.paohuan) return;
    if (_toolMini == mini) return;
    _toolMini = mini;
    if (mini) {
      final size = _tool == MiniToolKind.paohuan
          ? paohuanMiniWindowSize
          : yechaMiniWindowSize;
      unawaited(
        NativeWindow.enterMini(width: size.width, height: size.height),
      );
    } else {
      unawaited(NativeWindow.exitMini());
    }
    _notify();
  }

  void _exitMiniWindow() {
    if (!_toolMini) return;
    _toolMini = false;
    unawaited(NativeWindow.exitMini());
  }

  void windowControl(String label) {
    if (label == '最小化') {
      unawaited(NativeWindow.minimize());
      return;
    }
    if (label == '最大化') {
      unawaited(NativeWindow.toggleMaximize());
      return;
    }
    if (label == '关闭') {
      unawaited(NativeWindow.close());
      return;
    }
    pushToast('「$label」在原型中仅作展示', ToastTone.info);
  }

  /* ---------------------------------------------------------------- */
  /* Playback                                                          */
  /* ---------------------------------------------------------------- */

  void startPlayback(Script script, PlaybackTrigger trigger) {
    if (trigger == PlaybackTrigger.shortcut && _view is HomeView) {
      _view = const ListPageView();
    }
    final info = PlaybackInfo(
      id: ++_playbackSeq,
      scriptId: script.id,
      scriptName: script.name,
      steps: List.unmodifiable(script.steps),
      totalMs: calcDuration(script.steps),
      trigger: trigger,
      shortcut: trigger == PlaybackTrigger.shortcut ? script.shortcut : null,
    );
    _playback = info;
    _notify();
    unawaited(_dispatchNativePlayback(info));
  }

  /// 把录制步骤交给原生侧真实回放（macOS CGEvent / Windows SendInput）；其他平台保持界面进度演示。
  Future<void> _dispatchNativePlayback(PlaybackInfo info) async {
    if (!NativePlayback.supported) return;
    final access = await NativePlayback.requestAccess();
    if (_disposed || _playback?.id != info.id) return;
    if (access == null) return;
    if (!access) {
      _abortPlaybackForAccess();
      return;
    }
    final started = await NativePlayback.play(info);
    if (_disposed || _playback?.id != info.id) return;
    if (!started) _abortPlaybackForAccess();
  }

  void _abortPlaybackForAccess() {
    _playback = null;
    final message = defaultTargetPlatform == TargetPlatform.windows
        ? '原生输入回放不可用，无法执行脚本'
        : '未开启「设备控制和数据访问」权限，无法执行脚本（系统设置 → 隐私与安全性 → 设备控制和数据访问）';
    pushToast(message, ToastTone.error);
  }

  void handlePlaybackDone(int id) {
    final p = _playback;
    if (p == null || p.id != id || p.phase != PlaybackPhase.playing) return;
    _playback = p.copyWith(phase: PlaybackPhase.done);
    final index = _scripts.indexWhere((s) => s.id == p.scriptId);
    if (index != -1) {
      final now = DateTime.now().millisecondsSinceEpoch;
      _scripts[index] = _scripts[index].copyWith(
        runCount: _scripts[index].runCount + 1,
        lastRunAt: now,
      );
      _persist();
    }
    _notify();
  }

  void stopPlayback() {
    final p = _playback;
    if (p == null) return;
    _playback = null;
    unawaited(NativePlayback.stop());
    pushToast('已停止执行「${p.scriptName}」', ToastTone.info);
  }

  void dismissPlayback(int id) {
    if (_playback?.id != id) return;
    _playback = null;
    _notify();
  }

  /// Global shortcut hit: only active on the home / list pages without dialogs.
  void triggerShortcut(Script script) {
    startPlayback(script, PlaybackTrigger.shortcut);
  }

  /* ---------------------------------------------------------------- */
  /* Highlight                                                         */
  /* ---------------------------------------------------------------- */

  void _highlight(String id) {
    _highlightId = id;
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 6000), () {
      if (_highlightId == id) {
        _highlightId = null;
        _notify();
      }
    });
  }

  /* ---------------------------------------------------------------- */
  /* Modal actions                                                     */
  /* ---------------------------------------------------------------- */

  void openShortcutModal(String scriptId) {
    _modal = ModalState(ModalKind.shortcut, scriptId);
    _notify();
  }

  void openRenameModal(String scriptId) {
    _modal = ModalState(ModalKind.rename, scriptId);
    _notify();
  }

  void openDeleteDialog(String scriptId) {
    _modal = ModalState(ModalKind.delete, scriptId);
    _notify();
  }

  void closeModal() {
    if (_modal == null) return;
    _modal = null;
    _notify();
  }

  void saveShortcut(String scriptId, String? shortcut) {
    final index = _scripts.indexWhere((s) => s.id == scriptId);
    if (index == -1) {
      _modal = null;
      _notify();
      return;
    }
    final current = _scripts[index];
    _scripts[index] = current.copyWith(
      shortcut: shortcut,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _persist();
    _modal = null;
    pushToast(
      shortcut == null
          ? '已清除「${current.name}」的快捷键'
          : '已为「${current.name}」设置快捷键 ${formatShortcut(shortcut)}',
      shortcut == null ? ToastTone.info : ToastTone.success,
    );
  }

  void renameScript(String scriptId, String name) {
    final index = _scripts.indexWhere((s) => s.id == scriptId);
    _modal = null;
    if (index == -1) {
      _notify();
      return;
    }
    _scripts[index] = _scripts[index].copyWith(
      name: name,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _persist();
    pushToast('已重命名为「$name」', ToastTone.success);
  }

  void deleteScript(String scriptId) {
    final target = scriptById(scriptId);
    _modal = null;
    if (target == null) {
      _notify();
      return;
    }
    _scripts = _scripts.where((s) => s.id != scriptId).toList();
    _persist();
    if (_playback?.scriptId == scriptId) {
      _playback = null;
      unawaited(NativePlayback.stop());
    }
    if (_highlightId == scriptId) _highlightId = null;
    pushToast('已删除「${target.name}」及其本地脚本文件', ToastTone.info);
  }

  /* ---------------------------------------------------------------- */
  /* Editor & downloads                                                */
  /* ---------------------------------------------------------------- */

  void saveEditor(String scriptId, String name, List<ScriptStep> steps) {
    final index = _scripts.indexWhere((s) => s.id == scriptId);
    if (index == -1) {
      _view = const ListPageView();
      _notify();
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = _scripts[index].copyWith(
      name: name,
      steps: steps,
      updatedAt: now,
    );
    _scripts[index] = updated;
    _persist();
    _highlight(scriptId);
    _view = const ListPageView();
    pushToast('已保存「${updated.name}」的修改', ToastTone.success);
  }

  void downloadScript(Script script) {
    saveScriptFile(script.fileName, scriptFileContent(script));
    pushToast('已导出本地脚本文件 ${script.fileName}', ToastTone.success);
  }

  /* ---------------------------------------------------------------- */
  /* Recording review                                                  */
  /* ---------------------------------------------------------------- */

  void openReview(ReviewData data) {
    _review = data;
    _notify();
  }

  void cancelReview() {
    if (_review == null) return;
    _review = null;
    pushToast('已放弃本次录制', ToastTone.info);
  }

  void saveReview(String name) {
    final review = _review;
    if (review == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final script = Script(
      id: uid('script'),
      name: name,
      description: '录制的键鼠操作 · ${formatDateTime(now)}',
      fileName: review.fileName,
      steps: review.steps
          .map((s) => s.id.isEmpty ? s.copyWith(id: uid('step')) : s)
          .toList(),
      shortcut: null,
      createdAt: now,
      updatedAt: now,
      runCount: 0,
      sample: false,
    );
    _scripts = [script, ..._scripts];
    _persist();
    _review = null;
    _highlight(script.id);
    _view = const ListPageView();
    saveScriptFile(script.fileName, scriptFileContent(script));
    pushToast(
      '已生成脚本「${script.name}」，本地文件 ${script.fileName}',
      ToastTone.success,
    );
  }
}
