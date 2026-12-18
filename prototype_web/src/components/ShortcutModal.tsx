import { useEffect, useMemo, useState } from 'react';
import { AlertTriangle, Keyboard, Trash2 } from 'lucide-react';
import type { Script } from '../types';
import {
  canonicalComboFromEvent,
  formatShortcut,
  isShortcutComboAllowed,
} from '../utils';
import { Keycaps, Modal } from './ui';

interface ShortcutModalProps {
  script: Script;
  allScripts: Script[];
  onClose: () => void;
  onSave: (shortcut: string | null) => void;
}

const SUGGESTION_POOL = [
  'Alt+Shift+1',
  'Alt+Shift+2',
  'Alt+Shift+3',
  'Alt+Shift+4',
  'Ctrl+Alt+R',
  'Ctrl+Alt+E',
  'F8',
  'F9',
];

export function ShortcutModal({ script, allScripts, onClose, onSave }: ShortcutModalProps) {
  const [candidate, setCandidate] = useState<string | null>(script.shortcut);
  const [error, setError] = useState<string | null>(null);
  const [pressedPulse, setPressedPulse] = useState(0);

  const conflict = useMemo(() => {
    if (!candidate) return null;
    return allScripts.find((item) => item.id !== script.id && item.shortcut === candidate) ?? null;
  }, [allScripts, candidate, script.id]);

  const suggestions = useMemo(() => {
    const usedByOthers = new Set(
      allScripts
        .filter((item) => item.id !== script.id && item.shortcut)
        .map((item) => item.shortcut as string),
    );
    return SUGGESTION_POOL.filter((combo) => !usedByOthers.has(combo) && combo !== candidate).slice(0, 4);
  }, [allScripts, candidate, script.id]);

  const canSave = Boolean(candidate) && !conflict && !error;

  useEffect(() => {
    const handler = (event: KeyboardEvent) => {
      if (event.repeat) return;

      if (event.key === 'Escape') {
        event.preventDefault();
        event.stopPropagation();
        onClose();
        return;
      }

      if (event.key === 'Enter' && !event.ctrlKey && !event.altKey && !event.metaKey && !event.shiftKey) {
        event.preventDefault();
        event.stopPropagation();
        if (candidate && !conflict && !error) onSave(candidate);
        return;
      }

      const combo = canonicalComboFromEvent(event);
      if (!combo) return;

      event.preventDefault();
      event.stopPropagation();
      setPressedPulse((value) => value + 1);

      if (!isShortcutComboAllowed(combo)) {
        setCandidate(null);
        setError('快捷键需要包含 Ctrl、Alt 或 Meta 中的至少一个（F1–F12 除外）。');
        return;
      }

      const occupied = allScripts.find(
        (item) => item.id !== script.id && item.shortcut === combo,
      );
      setCandidate(combo);
      if (occupied) {
        setError(`该快捷键已被「${occupied.name}」占用，请换一个组合。`);
      } else {
        setError(null);
      }
    };

    window.addEventListener('keydown', handler, true);
    return () => window.removeEventListener('keydown', handler, true);
  }, [allScripts, candidate, conflict, error, onClose, onSave, script.id]);

  const pickSuggestion = (combo: string) => {
    setCandidate(combo);
    setError(null);
    setPressedPulse((value) => value + 1);
  };

  return (
    <Modal
      width={476}
      onClose={onClose}
      closeOnBackdrop
      closeOnEscape={false}
      labelledBy="shortcut-modal-title"
      className="shortcut-modal"
    >
      <div className="modal-head">
        <div className="modal-icon modal-icon-accent">
          <Keyboard size={20} />
        </div>
        <div>
          <h3 id="shortcut-modal-title" className="modal-title">
            设置快捷键
          </h3>
          <p className="modal-sub">
            为「{script.name}」绑定一个触发组合，在工具箱或脚本列表按下即可执行。
          </p>
        </div>
      </div>

      <div
        key={pressedPulse}
        className={`capture-pad ${error ? 'has-error' : ''} ${candidate ? 'has-value' : ''}`}
      >
        <div className="capture-pad-top">
          <span className="listening-dot" />
          <span>正在监听键盘输入</span>
        </div>
        {candidate ? (
          <Keycaps combo={candidate} className="keycaps-xl" />
        ) : (
          <div className="capture-empty">
            <Keyboard size={24} />
            <span>请按下快捷键组合…</span>
          </div>
        )}
        <p className="capture-hint">
          {candidate
            ? '按下新的组合键即可替换；直接按 Enter 保存'
            : '例如 Ctrl + Alt + 1 或 F8，Esc 取消'}
        </p>
      </div>

      {error && (
        <div className="field-error" role="alert">
          <AlertTriangle size={14} />
          <span>{error}</span>
        </div>
      )}

      {conflict && !error && (
        <div className="field-error" role="alert">
          <AlertTriangle size={14} />
          <span>该快捷键已被「{conflict.name}」占用，请换一个组合。</span>
        </div>
      )}

      {suggestions.length > 0 && (
        <div className="suggestions">
          <span className="suggestions-label">可用推荐</span>
          <div className="suggestion-list">
            {suggestions.map((combo) => (
              <button
                key={combo}
                type="button"
                className="suggestion-chip"
                onClick={() => pickSuggestion(combo)}
                title={`使用 ${formatShortcut(combo)}`}
              >
                <Keycaps combo={combo} />
              </button>
            ))}
          </div>
        </div>
      )}

      <div className="modal-actions modal-actions-split">
        <div>
          {(script.shortcut || candidate) && (
            <button
              type="button"
              className="btn btn-ghost btn-ghost-danger"
              onClick={() => onSave(null)}
            >
              <Trash2 size={14} />
              清除快捷键
            </button>
          )}
        </div>
        <div className="modal-actions-right">
          <button type="button" className="btn btn-secondary" onClick={onClose}>
            取消
          </button>
          <button
            type="button"
            className="btn btn-ink"
            disabled={!canSave}
            onClick={() => candidate && onSave(candidate)}
          >
            保存快捷键
          </button>
        </div>
      </div>
    </Modal>
  );
}
