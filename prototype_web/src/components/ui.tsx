import {
  Fragment,
  useEffect,
  useRef,
  useState,
  type CSSProperties,
  type ReactNode,
} from 'react';
import { createPortal } from 'react-dom';
import { AlertTriangle, CheckCircle2, Info } from 'lucide-react';
import type { ToastItem } from '../types';
import { formatShortcut, shortcutTokens, shortcutTokenLabel } from '../utils';

export function BrandMark({ size = 24 }: { size?: number }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      aria-hidden="true"
      className="brand-mark"
    >
      <rect x="1" y="1" width="22" height="22" rx="7" fill="#1B1C19" />
      <path d="M6.2 5.4 16.4 10.6 11.6 12.1 9.3 16.6Z" fill="#FFFDF8" />
      <circle cx="16.9" cy="16.8" r="3.1" fill="#E24B2A" />
    </svg>
  );
}

export function Keycaps({ combo, className = '' }: { combo: string; className?: string }) {
  const tokens = shortcutTokens(combo);
  return (
    <span className={`keycaps ${className}`} aria-label={formatShortcut(combo)}>
      {tokens.map((token, index) => (
        <Fragment key={`${token}-${index}`}>
          {index > 0 && <span className="keycap-plus">+</span>}
          <kbd className="keycap">{shortcutTokenLabel(token)}</kbd>
        </Fragment>
      ))}
    </span>
  );
}

/* ------------------------------------------------------------------ */
/* Modal                                                               */
/* ------------------------------------------------------------------ */

interface ModalProps {
  children: ReactNode;
  onClose?: () => void;
  closeOnBackdrop?: boolean;
  closeOnEscape?: boolean;
  width?: number;
  className?: string;
  labelledBy?: string;
}

export function Modal({
  children,
  onClose,
  closeOnBackdrop = Boolean(onClose),
  closeOnEscape = Boolean(onClose),
  width = 460,
  className = '',
  labelledBy,
}: ModalProps) {
  const host = typeof document !== 'undefined' ? document.getElementById('overlay-root') : null;

  useEffect(() => {
    if (!closeOnEscape || !onClose) return;
    const handler = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        event.preventDefault();
        onClose();
      }
    };
    window.addEventListener('keydown', handler);
    return () => window.removeEventListener('keydown', handler);
  }, [closeOnEscape, onClose]);

  if (!host) return null;

  return createPortal(
    <div
      className="modal-backdrop"
      onMouseDown={(event) => {
        if (closeOnBackdrop && onClose && event.target === event.currentTarget) onClose();
      }}
    >
      <div
        className={`modal-card ${className}`}
        style={{ width }}
        role="dialog"
        aria-modal="true"
        aria-labelledby={labelledBy}
      >
        {children}
      </div>
    </div>,
    host,
  );
}

interface ConfirmDialogProps {
  title: string;
  description?: ReactNode;
  confirmLabel: string;
  cancelLabel?: string;
  tone?: 'danger' | 'default';
  onConfirm: () => void;
  onCancel: () => void;
  children?: ReactNode;
}

export function ConfirmDialog({
  title,
  description,
  confirmLabel,
  cancelLabel = '取消',
  tone = 'danger',
  onConfirm,
  onCancel,
  children,
}: ConfirmDialogProps) {
  return (
    <Modal width={416} onClose={onCancel} className="confirm-card">
      <div className={`confirm-icon confirm-icon-${tone}`}>
        {tone === 'danger' ? <AlertTriangle size={20} /> : <Info size={20} />}
      </div>
      <h3 className="confirm-title">{title}</h3>
      {description && <div className="confirm-desc">{description}</div>}
      {children}
      <div className="modal-actions">
        <button type="button" className="btn btn-secondary" onClick={onCancel}>
          {cancelLabel}
        </button>
        <button
          type="button"
          className={`btn ${tone === 'danger' ? 'btn-danger' : 'btn-ink'}`}
          onClick={onConfirm}
        >
          {confirmLabel}
        </button>
      </div>
    </Modal>
  );
}

/* ------------------------------------------------------------------ */
/* Numeric input with draft editing                                    */
/* ------------------------------------------------------------------ */

interface NumInputProps {
  value: number;
  onCommit: (value: number) => void;
  min?: number;
  max?: number;
  step?: number;
  ariaLabel: string;
  className?: string;
  suffix?: string;
  style?: CSSProperties;
}

export function NumInput({
  value,
  onCommit,
  min = 0,
  max = 9999,
  step = 10,
  ariaLabel,
  className = '',
  suffix,
  style,
}: NumInputProps) {
  const [draft, setDraft] = useState(String(value));
  const [focused, setFocused] = useState(false);

  useEffect(() => {
    if (!focused) setDraft(String(value));
  }, [value, focused]);

  const clampValue = (raw: number) => {
    const safe = Number.isFinite(raw) ? Math.round(raw) : value;
    return Math.min(max, Math.max(min, safe));
  };

  const commit = () => {
    const parsed = draft.trim() === '' ? value : Number(draft);
    const next = clampValue(parsed);
    onCommit(next);
    setDraft(String(next));
  };

  return (
    <span className={`num-field ${className}`} style={style}>
      <input
        className="num-input"
        type="text"
        inputMode="numeric"
        aria-label={ariaLabel}
        value={draft}
        onFocus={(event) => {
          setFocused(true);
          const input = event.currentTarget;
          window.setTimeout(() => input.select(), 0);
        }}
        onChange={(event) => {
          const digits = event.target.value.replace(/[^\d]/g, '');
          setDraft(digits);
        }}
        onBlur={() => {
          setFocused(false);
          commit();
        }}
        onKeyDown={(event) => {
          if (event.key === 'Enter') {
            event.preventDefault();
            event.currentTarget.blur();
          } else if (event.key === 'Escape') {
            event.preventDefault();
            setDraft(String(value));
            setFocused(false);
            event.currentTarget.blur();
          } else if (event.key === 'ArrowUp' || event.key === 'ArrowDown') {
            event.preventDefault();
            const direction = event.key === 'ArrowUp' ? 1 : -1;
            const next = clampValue((Number(draft) || value) + direction * step);
            onCommit(next);
            setDraft(String(next));
          }
        }}
      />
      {suffix && <span className="num-suffix">{suffix}</span>}
    </span>
  );
}

/* ------------------------------------------------------------------ */
/* Toasts                                                              */
/* ------------------------------------------------------------------ */

export function ToastHost({ toasts }: { toasts: ToastItem[] }) {
  return (
    <div className="toast-host" aria-live="polite" aria-atomic="false">
      {toasts.map((toast) => (
        <div key={toast.id} className={`toast toast-${toast.tone}`} role="status">
          {toast.tone === 'success' && <CheckCircle2 size={15} />}
          {toast.tone === 'info' && <Info size={15} />}
          {toast.tone === 'error' && <AlertTriangle size={15} />}
          <span>{toast.message}</span>
        </div>
      ))}
    </div>
  );
}

/** Small hook for auto-focusing an input when a dialog opens. */
export function useAutoFocus<T extends HTMLElement>(active: boolean) {
  const ref = useRef<T>(null);
  useEffect(() => {
    if (!active) return;
    const timer = window.setTimeout(() => {
      ref.current?.focus();
      if (ref.current instanceof HTMLInputElement) ref.current.select();
    }, 40);
    return () => window.clearTimeout(timer);
  }, [active]);
  return ref;
}
