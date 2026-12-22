import 'script.dart';

sealed class AppView {
  const AppView();
}

class HomeView extends AppView {
  const HomeView();
}

class ListPageView extends AppView {
  const ListPageView();
}

class RecordView extends AppView {
  const RecordView();
}

class EditorView extends AppView {
  final String scriptId;
  const EditorView(this.scriptId);
}

class QuizView extends AppView {
  const QuizView();
}

class GuideView extends AppView {
  const GuideView();
}

enum ModalKind { shortcut, rename, delete }

class ModalState {
  final ModalKind kind;
  final String scriptId;
  const ModalState(this.kind, this.scriptId);
}

enum PlaybackTrigger { click, shortcut }

enum PlaybackPhase { playing, done }

class PlaybackInfo {
  final int id;
  final String scriptId;
  final String scriptName;
  final List<ScriptStep> steps;
  final int totalMs;
  final PlaybackTrigger trigger;
  final String? shortcut;
  final PlaybackPhase phase;

  const PlaybackInfo({
    required this.id,
    required this.scriptId,
    required this.scriptName,
    required this.steps,
    required this.totalMs,
    required this.trigger,
    this.shortcut,
    this.phase = PlaybackPhase.playing,
  });

  PlaybackInfo copyWith({PlaybackPhase? phase}) {
    return PlaybackInfo(
      id: id,
      scriptId: scriptId,
      scriptName: scriptName,
      steps: steps,
      totalMs: totalMs,
      trigger: trigger,
      shortcut: shortcut,
      phase: phase ?? this.phase,
    );
  }
}

enum ToastTone { success, info, error }

class ToastItem {
  final int id;
  final String message;
  final ToastTone tone;
  const ToastItem({required this.id, required this.message, required this.tone});
}

class ReviewData {
  final List<ScriptStep> steps;
  final String initialName;
  final String fileName;
  const ReviewData({required this.steps, required this.initialName, required this.fileName});
}
