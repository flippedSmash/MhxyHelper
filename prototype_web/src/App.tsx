import {
  useCallback,
  useEffect,
  useRef,
  useState,
  type FormEvent,
} from 'react';
import { AlertTriangle, Pencil } from 'lucide-react';
import type {
  PlaybackInfo,
  PlaybackTrigger,
  Script,
  ToastItem,
  ToastTone,
  View,
} from './types';
import {
  calcDuration,
  canonicalComboFromEvent,
  downloadScriptFile,
  formatShortcut,
} from './utils';
import { createSeedScripts } from './data';
import { TitleBar, StatusBar } from './components/Chrome';
import { Modal, ToastHost, useAutoFocus } from './components/ui';
import { ShortcutModal } from './components/ShortcutModal';
import { PlaybackDock } from './components/PlaybackDock';
import { HomePage } from './pages/HomePage';
import { ScriptListPage } from './pages/ScriptListPage';
import { RecordingPage } from './pages/RecordingPage';
import { EditorPage } from './pages/EditorPage';

const STORAGE_KEY = 'mhxyhelper.prototype.v1';
const TOAST_MS = 3200;
const HIGHLIGHT_MS = 6000;

type ModalState = {
  type: 'shortcut' | 'rename' | 'delete';
  scriptId: string;
} | null;

function isScriptShaped(value: unknown): value is Script {
  if (!value || typeof value !== 'object') return false;
  const item = value as Partial<Script>;
  return (
    typeof item.id === 'string' &&
    typeof item.name === 'string' &&
    typeof item.fileName === 'string' &&
    Array.isArray(item.steps)
  );
}

function loadScripts(): Script[] {
  if (typeof window === 'undefined') return createSeedScripts();
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY);
    if (!raw) return createSeedScripts();
    const parsed: unknown = JSON.parse(raw);
    if (Array.isArray(parsed) && parsed.every(isScriptShaped)) {
      return parsed;
    }
  } catch {
    // Fall back to the demo scripts when storage is unavailable or corrupted.
  }
  return createSeedScripts();
}

export default function App() {
  const [scripts, setScripts] = useState<Script[]>(loadScripts);
  const [view, setView] = useState<View>({ page: 'home' });
  const [modal, setModal] = useState<ModalState>(null);
  const [highlightId, setHighlightId] = useState<string | null>(null);
  const [playback, setPlayback] = useState<PlaybackInfo | null>(null);
  const [toasts, setToasts] = useState<ToastItem[]>([]);

  const playbackRef = useRef<PlaybackInfo | null>(null);
  const playbackSeqRef = useRef(0);
  const toastSeqRef = useRef(0);
  const toastTimersRef = useRef<Map<number, number>>(new Map());
  const highlightTimerRef = useRef<number | null>(null);

  useEffect(() => {
    try {
      window.localStorage.setItem(STORAGE_KEY, JSON.stringify(scripts));
    } catch {
      // Persistence is best-effort; the in-memory session still works.
    }
  }, [scripts]);

  useEffect(
    () => () => {
      toastTimersRef.current.forEach((timer) => window.clearTimeout(timer));
      toastTimersRef.current.clear();
      if (highlightTimerRef.current) window.clearTimeout(highlightTimerRef.current);
    },
    [],
  );

  const pushToast = useCallback((message: string, tone: ToastTone = 'info') => {
    const id = (toastSeqRef.current += 1);
    setToasts((prev) => [...prev.slice(-2), { id, message, tone }]);
    const timer = window.setTimeout(() => {
      setToasts((prev) => prev.filter((toast) => toast.id !== id));
      toastTimersRef.current.delete(id);
    }, TOAST_MS);
    toastTimersRef.current.set(id, timer);
  }, []);

  const setPlaybackBoth = useCallback((info: PlaybackInfo | null) => {
    playbackRef.current = info;
    setPlayback(info);
  }, []);

  const highlightScript = useCallback((id: string) => {
    setHighlightId(id);
    if (highlightTimerRef.current) window.clearTimeout(highlightTimerRef.current);
    highlightTimerRef.current = window.setTimeout(() => {
      setHighlightId(null);
      highlightTimerRef.current = null;
    }, HIGHLIGHT_MS);
  }, []);

  const startPlayback = useCallback(
    (script: Script, trigger: PlaybackTrigger) => {
      const stepsSnapshot = script.steps.map((step) => ({ ...step }));
      const info: PlaybackInfo = {
        id: (playbackSeqRef.current += 1),
        scriptId: script.id,
        scriptName: script.name,
        steps: stepsSnapshot,
        totalMs: calcDuration(stepsSnapshot),
        trigger,
        shortcut: trigger === 'shortcut' ? script.shortcut : null,
        phase: 'playing',
      };
      setPlaybackBoth(info);
    },
    [setPlaybackBoth],
  );

  const handlePlaybackDone = useCallback(
    (id: number) => {
      const current = playbackRef.current;
      if (!current || current.id !== id || current.phase === 'done') return;
      setPlaybackBoth({ ...current, phase: 'done' });
      const finishedAt = Date.now();
      setScripts((prev) =>
        prev.map((script) =>
          script.id === current.scriptId
            ? { ...script, lastRunAt: finishedAt, runCount: script.runCount + 1 }
            : script,
        ),
      );
    },
    [setPlaybackBoth],
  );

  const handlePlaybackStop = useCallback(
    (id: number) => {
      const current = playbackRef.current;
      if (!current || current.id !== id) return;
      setPlaybackBoth(null);
      pushToast(`已停止执行「${current.scriptName}」`, 'info');
    },
    [pushToast, setPlaybackBoth],
  );

  const handlePlaybackDismiss = useCallback(
    (id: number) => {
      const current = playbackRef.current;
      if (!current || current.id !== id) return;
      setPlaybackBoth(null);
    },
    [setPlaybackBoth],
  );

  useEffect(() => {
    if (view.page !== 'home' && view.page !== 'list') return;
    if (modal) return;

    const handleKeyDown = (event: KeyboardEvent) => {
      if (event.repeat) return;
      const target = event.target as HTMLElement | null;
      if (target) {
        const tag = target.tagName;
        if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT' || target.isContentEditable) {
          return;
        }
      }
      const combo = canonicalComboFromEvent(event);
      if (!combo) return;
      const match = scripts.find((script) => script.shortcut === combo);
      if (!match) return;
      event.preventDefault();
      if (view.page === 'home') setView({ page: 'list' });
      startPlayback(match, 'shortcut');
    };

    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [modal, scripts, startPlayback, view.page]);

  useEffect(() => {
    if (view.page === 'editor' && !scripts.some((script) => script.id === view.scriptId)) {
      setView({ page: 'list' });
    }
  }, [scripts, view]);

  const stopPlayback = () => {
    if (playbackRef.current) setPlaybackBoth(null);
  };

  const openRecorder = () => {
    stopPlayback();
    setView({ page: 'record' });
  };

  const handleRecordingSaved = (script: Script) => {
    setScripts((prev) => [script, ...prev]);
    downloadScriptFile(script);
    setView({ page: 'list' });
    highlightScript(script.id);
    pushToast(`已生成脚本「${script.name}」，本地文件 ${script.fileName}`, 'success');
  };

  const handleEditorSave = (updated: Script) => {
    setScripts((prev) =>
      prev.map((script) => (script.id === updated.id ? updated : script)),
    );
    setView({ page: 'list' });
    highlightScript(updated.id);
    pushToast(`已保存「${updated.name}」的修改`, 'success');
  };

  const handlePlayById = (script: Script) => {
    startPlayback(script, 'click');
  };

  const handleEdit = (script: Script) => {
    setView({ page: 'editor', scriptId: script.id });
  };

  const handleDownload = (script: Script) => {
    downloadScriptFile(script);
    pushToast(`已导出本地脚本文件 ${script.fileName}`, 'success');
  };

  const handleShortcutSave = (shortcut: string | null) => {
    if (!modal || modal.type !== 'shortcut') return;
    const target = scripts.find((script) => script.id === modal.scriptId);
    if (!target) {
      setModal(null);
      return;
    }
    setScripts((prev) =>
      prev.map((script) =>
        script.id === target.id
          ? { ...script, shortcut, updatedAt: Date.now() }
          : script,
      ),
    );
    setModal(null);
    if (shortcut) {
      pushToast(`已为「${target.name}」设置快捷键 ${formatShortcut(shortcut)}`, 'success');
    } else {
      pushToast(`已清除「${target.name}」的快捷键`, 'info');
    }
  };

  const handleRename = (name: string) => {
    if (!modal || modal.type !== 'rename') return;
    const targetId = modal.scriptId;
    setScripts((prev) =>
      prev.map((script) =>
        script.id === targetId ? { ...script, name, updatedAt: Date.now() } : script,
      ),
    );
    setModal(null);
    pushToast(`已重命名为「${name}」`, 'success');
  };

  const handleDelete = (scriptId: string) => {
    const target = scripts.find((script) => script.id === scriptId);
    if (playbackRef.current?.scriptId === scriptId) setPlaybackBoth(null);
    setScripts((prev) => prev.filter((script) => script.id !== scriptId));
    if (highlightId === scriptId) {
      setHighlightId(null);
      if (highlightTimerRef.current) {
        window.clearTimeout(highlightTimerRef.current);
        highlightTimerRef.current = null;
      }
    }
    setModal(null);
    if (target) pushToast(`已删除「${target.name}」及其本地脚本文件`, 'info');
  };

  const handleBackToHome = (fromPage: View['page']) => {
    if (fromPage === 'home') return;
    if (fromPage === 'list') {
      setView({ page: 'home' });
      return;
    }
    if (fromPage === 'editor') {
      pushToast('请先保存或取消当前编辑', 'info');
      return;
    }
    pushToast('请先完成或取消当前录制', 'info');
  };

  const handleWindowControl = (label: string) => {
    pushToast(`「${label}」在原型中仅作展示`, 'info');
  };

  const editingScript =
    view.page === 'editor'
      ? scripts.find((script) => script.id === view.scriptId)
      : undefined;
  const modalScript = modal ? scripts.find((script) => script.id === modal.scriptId) : undefined;

  const contextLabel =
    view.page === 'home'
      ? '工具箱'
      : view.page === 'list'
        ? '鼠标键盘录制'
        : view.page === 'record'
          ? '新建录制'
          : '编辑脚本';

  const statusHint =
    view.page === 'home'
      ? '按已绑定的快捷键可直接执行脚本'
      : view.page === 'list'
        ? '快捷键在当前窗口聚焦时生效'
        : view.page === 'record'
          ? '录制最长 10 秒，到时自动停止'
          : '间隔与步骤修改保存后生效';

  const viewKey =
    view.page === 'editor' ? `editor-${view.scriptId}` : view.page;

  const playingId = playback?.phase === 'playing' ? playback.scriptId : null;

  return (
    <div className="desktop">
      <div className="desktop-glow" aria-hidden="true" />
      <div className="app-window">
        <TitleBar
          context={contextLabel}
          onBrandClick={() => handleBackToHome(view.page)}
          onWindowControl={handleWindowControl}
        />

        <div className="content">
          <div className="page-stage" key={viewKey}>
            {view.page === 'home' && (
              <HomePage
                scripts={scripts}
                onOpenRecorder={() => setView({ page: 'list' })}
                onComingSoon={(name) =>
                  pushToast(`「${name}」正在制作中，敬请期待`, 'info')
                }
              />
            )}

            {view.page === 'list' && (
              <ScriptListPage
                scripts={scripts}
                playingId={playingId}
                highlightId={highlightId}
                onBackHome={handleBackToHome.bind(null, 'list')}
                onNewRecording={openRecorder}
                onPlay={handlePlayById}
                onEdit={handleEdit}
                onOpenShortcut={(script) => setModal({ type: 'shortcut', scriptId: script.id })}
                onRename={(script) => setModal({ type: 'rename', scriptId: script.id })}
                onDelete={(script) => setModal({ type: 'delete', scriptId: script.id })}
                onDownload={handleDownload}
              />
            )}

            {view.page === 'record' && (
              <RecordingPage
                scripts={scripts}
                onBack={() => setView({ page: 'list' })}
                onSaved={handleRecordingSaved}
                pushToast={pushToast}
              />
            )}

            {view.page === 'editor' && editingScript && (
              <EditorPage
                key={editingScript.id}
                script={editingScript}
                onBack={() => setView({ page: 'list' })}
                onSave={handleEditorSave}
                pushToast={pushToast}
              />
            )}
          </div>
        </div>

        <StatusBar hint={statusHint} />

        <div id="overlay-root" className="overlay-root" />
        <ToastHost toasts={toasts} />

        {playback && (
          <PlaybackDock
            playback={playback}
            onDone={handlePlaybackDone}
            onStop={handlePlaybackStop}
            onDismiss={handlePlaybackDismiss}
          />
        )}

        {modal?.type === 'shortcut' && modalScript && (
          <ShortcutModal
            script={modalScript}
            allScripts={scripts}
            onClose={() => setModal(null)}
            onSave={handleShortcutSave}
          />
        )}

        {modal?.type === 'rename' && modalScript && (
          <RenameModal
            script={modalScript}
            onClose={() => setModal(null)}
            onSubmit={handleRename}
          />
        )}

        {modal?.type === 'delete' && modalScript && (
          <ConfirmDeleteDialog
            script={modalScript}
            onCancel={() => setModal(null)}
            onConfirm={() => handleDelete(modalScript.id)}
          />
        )}
      </div>
    </div>
  );
}

/* ------------------------------------------------------------------ */
/* Rename dialog                                                       */
/* ------------------------------------------------------------------ */

function RenameModal({
  script,
  onClose,
  onSubmit,
}: {
  script: Script;
  onClose: () => void;
  onSubmit: (name: string) => void;
}) {
  const [name, setName] = useState(script.name);
  const [error, setError] = useState<string | null>(null);
  const inputRef = useAutoFocus<HTMLInputElement>(true);

  const submit = (event: FormEvent) => {
    event.preventDefault();
    const trimmed = name.trim();
    if (!trimmed) {
      setError('请输入脚本名称');
      inputRef.current?.focus();
      return;
    }
    if (trimmed === script.name) {
      onClose();
      return;
    }
    onSubmit(trimmed);
  };

  return (
    <Modal onClose={onClose} width={420} labelledBy="rename-title">
      <form onSubmit={submit} className="rename-form">
        <div className="modal-head">
          <span className="modal-icon modal-icon-accent">
            <Pencil size={18} />
          </span>
          <div className="modal-head-text">
            <h2 id="rename-title" className="modal-title">
              重命名脚本
            </h2>
            <p className="modal-sub">脚本文件名 {script.fileName} 保持不变</p>
          </div>
        </div>

        <div className="field">
          <label className="field-label" htmlFor="rename-input">
            脚本名称
          </label>
          <input
            ref={inputRef}
            id="rename-input"
            className={`text-input ${error ? 'has-error' : ''}`}
            value={name}
            maxLength={32}
            onChange={(event) => {
              setName(event.target.value);
              if (error) setError(null);
            }}
            placeholder="输入新的脚本名称"
            autoComplete="off"
          />
          {error && <p className="field-error">{error}</p>}
        </div>

        <div className="modal-actions">
          <button type="button" className="btn btn-secondary" onClick={onClose}>
            取消
          </button>
          <button type="submit" className="btn btn-ink">
            保存名称
          </button>
        </div>
      </form>
    </Modal>
  );
}

/* ------------------------------------------------------------------ */
/* Delete dialog                                                       */
/* ------------------------------------------------------------------ */

function ConfirmDeleteDialog({
  script,
  onCancel,
  onConfirm,
}: {
  script: Script;
  onCancel: () => void;
  onConfirm: () => void;
}) {
  const shortcutNote = script.shortcut
    ? `与快捷键 ${formatShortcut(script.shortcut)} 的绑定`
    : '';
  return (
    <Modal width={430} onClose={onCancel} className="confirm-card">
      <div className="confirm-icon confirm-icon-danger">
        <AlertTriangle size={20} />
      </div>
      <h3 className="confirm-title">删除「{script.name}」？</h3>
      <div className="confirm-desc">
        将同时移除本地脚本文件 <strong>{script.fileName}</strong>
        {shortcutNote}，此操作无法撤销。
      </div>
      <div className="modal-actions">
        <button type="button" className="btn btn-secondary" onClick={onCancel}>
          保留脚本
        </button>
        <button type="button" className="btn btn-danger" onClick={onConfirm}>
          删除脚本
        </button>
      </div>
    </Modal>
  );
}
