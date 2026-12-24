import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/storage.dart';
import 'package:mhxy_helper/core/utils.dart';
import 'package:mhxy_helper/models/script.dart';
import 'package:mhxy_helper/models/state.dart';
import 'package:mhxy_helper/models/tools.dart';
import 'package:mhxy_helper/state/app_controller.dart';

class _MemStorage extends ScriptStorage {
  final Map<String, String> _memory = {};

  @override
  String? read(String key) => _memory[key];

  @override
  void write(String key, String value) => _memory[key] = value;
}

AppController _make([_MemStorage? storage]) {
  final ctrl = AppController(storage: storage ?? _MemStorage());
  addTearDown(ctrl.dispose);
  return ctrl;
}

void main() {
  group('navigation guards', () {
    test('starts on home with seed scripts persisted', () {
      final storage = _MemStorage();
      final ctrl = _make(storage);
      expect(ctrl.view, isA<HomeView>());
      expect(ctrl.scripts, isNotEmpty);
      expect(storage.read(AppController.storageKey), isNotNull);
    });

    test('recording leave flow toggles leaveConfirm and returns to list', () {
      final ctrl = _make();
      ctrl.openRecorder();
      expect(ctrl.view, isA<RecordView>());

      ctrl.requestLeaveRecording();
      expect(ctrl.leaveConfirm, isTrue);

      ctrl.dismissLeaveConfirm();
      expect(ctrl.leaveConfirm, isFalse);
      expect(ctrl.view, isA<RecordView>());

      ctrl.requestLeaveRecording();
      ctrl.confirmLeaveRecording();
      expect(ctrl.leaveConfirm, isFalse);
      expect(ctrl.view, isA<ListPageView>());
    });

    test('backToHome is blocked while editing or recording', () {
      final ctrl = _make();
      final id = ctrl.scripts.first.id;
      ctrl.openEditor(id);
      expect(ctrl.view, isA<EditorView>());
      ctrl.backToHome();
      expect(ctrl.view, isA<EditorView>());
      expect(ctrl.toasts.last.message, '请先保存或取消当前编辑');

      ctrl.openRecorder();
      ctrl.backToHome();
      expect(ctrl.view, isA<RecordView>());
      expect(ctrl.toasts.last.message, '请先完成或取消当前录制');

      ctrl.openList();
      ctrl.backToHome();
      expect(ctrl.view, isA<HomeView>());
    });

    test('openQuiz switches to the quiz page and backToHome returns', () {
      final ctrl = _make();
      ctrl.openQuiz();
      expect(ctrl.view, isA<QuizView>());
      expect(ctrl.contextLabel, '梦幻答题器');
      expect(ctrl.statusHint, contains('官方题库'));

      ctrl.backToHome();
      expect(ctrl.view, isA<HomeView>());
      expect(ctrl.contextLabel, '工具箱');
    });

    test('openEditor ignores unknown script ids', () {
      final ctrl = _make();
      ctrl.openEditor('nope');
      expect(ctrl.view, isA<HomeView>());
    });

    test(
      'home tool order defaults, reorders, persists and recovers from bad storage',
      () {
        final storage = _MemStorage();
        final ctrl = _make(storage);
        expect(ctrl.homeToolOrder, AppController.defaultHomeToolOrder);
        expect(ctrl.homeToolOrder.first, MiniToolKind.yecha);

        ctrl.reorderHomeTool(MiniToolKind.wuse, MiniToolKind.gem);
        const expected = [
          MiniToolKind.yecha,
          MiniToolKind.quiz,
          MiniToolKind.xinghui,
          MiniToolKind.gem,
          MiniToolKind.wuse,
          MiniToolKind.jingmai,
          MiniToolKind.dungeon,
          MiniToolKind.paohuan,
        ];
        expect(ctrl.homeToolOrder, expected);
        final restored = _make(storage);
        expect(restored.homeToolOrder, expected);

        storage.write(AppController.homeToolOrderKey, '{oops');
        expect(
          _make(storage).homeToolOrder,
          AppController.defaultHomeToolOrder,
        );

        storage.write(
          AppController.homeToolOrderKey,
          '["paohuan", "unknown", "paohuan"]',
        );
        final partial = _make(storage).homeToolOrder;
        expect(partial.first, MiniToolKind.paohuan);
        expect(partial.toSet().length, MiniToolKind.values.length);
      },
    );
  });

  group('shortcuts and playback', () {
    test('saveShortcut updates the script and persists', () {
      final storage = _MemStorage();
      final ctrl = _make(storage);
      final script = ctrl.scripts.first;

      ctrl.openShortcutModal(script.id);
      expect(ctrl.activeModal?.kind, ModalKind.shortcut);
      ctrl.saveShortcut(script.id, 'Ctrl+Shift+K');

      expect(ctrl.activeModal, isNull);
      expect(ctrl.scriptById(script.id)!.shortcut, 'Ctrl+Shift+K');
      expect(ctrl.toasts.last.message, contains('Ctrl + Shift + K'));

      final restored = AppController(storage: storage);
      addTearDown(restored.dispose);
      expect(restored.scriptById(script.id)!.shortcut, 'Ctrl+Shift+K');
    });

    test('saveShortcut with null clears the binding', () {
      final ctrl = _make();
      final script = ctrl.scripts.firstWhere((s) => s.shortcut != null);
      ctrl.saveShortcut(script.id, null);
      expect(ctrl.scriptById(script.id)!.shortcut, isNull);
      expect(ctrl.toasts.last.message, contains('已清除'));
    });

    test(
      'triggerShortcut starts a shortcut playback and done increments runCount',
      () {
        final storage = _MemStorage();
        final ctrl = _make(storage);
        final script = ctrl.scripts.firstWhere((s) => s.shortcut != null);
        final beforeRuns = script.runCount;
        final beforeLastRun = script.lastRunAt;

        ctrl.triggerShortcut(script);
        final playback = ctrl.playback;
        expect(playback, isNotNull);
        expect(playback!.trigger, PlaybackTrigger.shortcut);
        expect(playback.phase, PlaybackPhase.playing);
        expect(playback.totalMs, calcDuration(script.steps));

        ctrl.handlePlaybackDone(playback.id);
        final updated = ctrl.scriptById(script.id)!;
        expect(updated.runCount, beforeRuns + 1);
        expect(updated.lastRunAt, isNotNull);
        expect(updated.lastRunAt, isNot(beforeLastRun));
        expect(ctrl.playback!.phase, PlaybackPhase.done);

        // Done is only counted once.
        ctrl.handlePlaybackDone(playback.id);
        expect(ctrl.scriptById(script.id)!.runCount, beforeRuns + 1);

        ctrl.dismissPlayback(playback.id);
        expect(ctrl.playback, isNull);

        final restored = AppController(storage: storage);
        addTearDown(restored.dispose);
        expect(restored.scriptById(script.id)!.runCount, beforeRuns + 1);
      },
    );

    test('shortcut playback from home switches to the list page', () {
      final ctrl = _make();
      final script = ctrl.scripts.firstWhere((s) => s.shortcut != null);
      ctrl.triggerShortcut(script);
      expect(ctrl.view, isA<ListPageView>());
    });

    test('stopPlayback clears the dock and toasts', () {
      final ctrl = _make();
      final script = ctrl.scripts.first;
      ctrl.startPlayback(script, PlaybackTrigger.click);
      ctrl.stopPlayback();
      expect(ctrl.playback, isNull);
      expect(ctrl.toasts.last.message, contains('已停止执行'));
    });
  });

  group('editor and persistence', () {
    test('saveEditor updates name/steps, persists and returns to list', () {
      final storage = _MemStorage();
      final ctrl = _make(storage);
      final script = ctrl.scripts.first;
      final newSteps = [
        ScriptStep(id: 'n1', type: StepType.click, waitMs: 0, x: 1, y: 2),
        ScriptStep(id: 'n2', type: StepType.key, waitMs: 500, key: 'Ctrl+C'),
      ];

      ctrl.openEditor(script.id);
      ctrl.saveEditor(script.id, '改名后的脚本', newSteps);

      final updated = ctrl.scriptById(script.id)!;
      expect(updated.name, '改名后的脚本');
      expect(updated.steps.length, 2);
      expect(updated.steps[1].waitMs, 500);
      expect(updated.steps[1].key, 'Ctrl+C');
      expect(ctrl.view, isA<ListPageView>());
      expect(ctrl.highlightId, script.id);
      expect(ctrl.toasts.last.message, '已保存「改名后的脚本」的修改');

      final restored = AppController(storage: storage);
      addTearDown(restored.dispose);
      expect(restored.scriptById(script.id)!.name, '改名后的脚本');
      expect(restored.scriptById(script.id)!.steps[1].key, 'Ctrl+C');
    });

    test('renameScript and deleteScript mutate and persist', () {
      final storage = _MemStorage();
      final ctrl = _make(storage);
      final script = ctrl.scripts.first;

      ctrl.openRenameModal(script.id);
      expect(ctrl.activeModal?.kind, ModalKind.rename);
      ctrl.renameScript(script.id, '新名字');
      expect(ctrl.scriptById(script.id)!.name, '新名字');

      ctrl.startPlayback(ctrl.scriptById(script.id)!, PlaybackTrigger.click);
      ctrl.openDeleteDialog(script.id);
      ctrl.deleteScript(script.id);
      expect(ctrl.scriptById(script.id), isNull);
      expect(ctrl.playback, isNull);
      expect(ctrl.activeModal, isNull);

      final restored = AppController(storage: storage);
      addTearDown(restored.dispose);
      expect(restored.scriptById(script.id), isNull);
    });

    test('corrupted storage falls back to seed scripts', () {
      final storage = _MemStorage();
      storage.write(AppController.storageKey, '{not valid json');
      final ctrl = _make(storage);
      expect(ctrl.scripts, isNotEmpty);
      expect(ctrl.scripts.first.sample, isTrue);
    });
  });

  group('recording review', () {
    test('saveReview creates a script at the top and clears review', () {
      final storage = _MemStorage();
      final ctrl = _make(storage);
      final beforeCount = ctrl.scripts.length;

      ctrl.openRecorder();
      ctrl.openReview(
        const ReviewData(
          steps: [
            ScriptStep(id: 'r1', type: StepType.click, waitMs: 0, x: 20, y: 30),
            ScriptStep(id: 'r2', type: StepType.text, waitMs: 200, text: '你好'),
          ],
          initialName: '新建录制 01',
          fileName: 'record-1218-0905.mhxy.json',
        ),
      );
      expect(ctrl.review, isNotNull);

      ctrl.saveReview('我的录制');
      expect(ctrl.review, isNull);
      expect(ctrl.view, isA<ListPageView>());
      expect(ctrl.scripts.length, beforeCount + 1);
      final created = ctrl.scripts.first;
      expect(created.name, '我的录制');
      expect(created.fileName, 'record-1218-0905.mhxy.json');
      expect(created.steps.map((s) => s.id), ['r1', 'r2']);
      expect(created.steps[1].text, '你好');
      expect(created.sample, isFalse);

      final restored = AppController(storage: storage);
      addTearDown(restored.dispose);
      expect(restored.scripts.first.name, '我的录制');
      expect(restored.scripts.length, beforeCount + 1);
    });

    test('steps without ids receive generated ids when saved', () {
      final ctrl = _make();
      ctrl.openReview(
        const ReviewData(
          steps: [ScriptStep(id: '', type: StepType.key, key: 'Enter')],
          initialName: '录制 01',
          fileName: 'record-0000.mhxy.json',
        ),
      );
      ctrl.saveReview('无 id 步骤');
      final created = ctrl.scripts.first;
      expect(created.steps.single.id, isNotEmpty);
    });

    test('cancelReview drops the recording and toasts', () {
      final ctrl = _make();
      final before = ctrl.scripts.length;
      ctrl.openReview(
        const ReviewData(
          steps: [ScriptStep(id: 'r1', type: StepType.click)],
          initialName: '新建录制 01',
          fileName: 'record-1218-0905.mhxy.json',
        ),
      );
      ctrl.cancelReview();
      expect(ctrl.review, isNull);
      expect(ctrl.scripts.length, before);
      expect(ctrl.toasts.last.message, '已放弃本次录制');
    });
  });
}
