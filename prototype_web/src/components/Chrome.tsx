import { FolderClosed, Minus, Square, X } from 'lucide-react';
import { SCRIPT_FOLDER } from '../utils';
import { BrandMark } from './ui';

interface TitleBarProps {
  context: string;
  onBrandClick: () => void;
  onWindowControl: (label: string) => void;
}

export function TitleBar({ context, onBrandClick, onWindowControl }: TitleBarProps) {
  return (
    <header className="titlebar">
      <button type="button" className="brand-btn" onClick={onBrandClick} title="MhxyHelper 工具箱">
        <BrandMark size={22} />
        <span className="brand-name">MhxyHelper</span>
      </button>
      <span className="titlebar-sep" aria-hidden="true">
        /
      </span>
      <span className="titlebar-context">{context}</span>

      <div className="titlebar-spacer" />

      <div className="window-controls" aria-label="窗口控制">
        <button
          type="button"
          className="window-btn"
          aria-label="最小化"
          title="最小化"
          onClick={() => onWindowControl('最小化')}
        >
          <Minus size={15} />
        </button>
        <button
          type="button"
          className="window-btn"
          aria-label="最大化"
          title="最大化"
          onClick={() => onWindowControl('最大化')}
        >
          <Square size={12} />
        </button>
        <button
          type="button"
          className="window-btn window-btn-close"
          aria-label="关闭"
          title="关闭"
          onClick={() => onWindowControl('关闭')}
        >
          <X size={15} />
        </button>
      </div>
    </header>
  );
}

interface StatusBarProps {
  hint?: string;
}

export function StatusBar({ hint }: StatusBarProps) {
  return (
    <footer className="statusbar">
      <div className="status-left">
        <span className="status-dot" />
        <span>本地模式</span>
        <span className="status-sep">·</span>
        <span>脚本与配置仅保存在此设备</span>
        {hint && (
          <>
            <span className="status-sep">·</span>
            <span>{hint}</span>
          </>
        )}
      </div>
      <div className="status-right" title={`${SCRIPT_FOLDER}`}>
        <FolderClosed size={12} />
        <span className="status-path">{SCRIPT_FOLDER}</span>
      </div>
    </footer>
  );
}
