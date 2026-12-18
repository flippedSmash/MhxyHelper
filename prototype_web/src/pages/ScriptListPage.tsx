import { useEffect, useMemo, useState } from 'react';
import {
  Activity,
  ArrowLeft,
  ChevronRight,
  Clock,
  Download,
  FileText,
  Keyboard,
  MoreHorizontal,
  Pencil,
  Play,
  Plus,
  Search,
  Trash2,
  X,
} from 'lucide-react';
import type { Script } from '../types';
import {
  calcDuration,
  formatSeconds,
  scriptFilePath,
  stepSummary,
} from '../utils';
import { Keycaps } from '../components/ui';
import { STEP_ICON, scriptPrimaryType, toneForScript } from '../stepMeta';

type Filter = 'all' | 'bound' | 'unbound';

interface ScriptListPageProps {
  scripts: Script[];
  playingId: string | null;
  highlightId: string | null;
  onBackHome: () => void;
  onNewRecording: () => void;
  onPlay: (script: Script) => void;
  onEdit: (script: Script) => void;
  onOpenShortcut: (script: Script) => void;
  onRename: (script: Script) => void;
  onDelete: (script: Script) => void;
  onDownload: (script: Script) => void;
}

export function ScriptListPage({
  scripts,
  playingId,
  highlightId,
  onBackHome,
  onNewRecording,
  onPlay,
  onEdit,
  onOpenShortcut,
  onRename,
  onDelete,
  onDownload,
}: ScriptListPageProps) {
  const [filter, setFilter] = useState<Filter>('all');
  const [query, setQuery] = useState('');
  const [openMenuId, setOpenMenuId] = useState<string | null>(null);

  const boundCount = scripts.filter((script) => script.shortcut).length;
  const unboundCount = scripts.length - boundCount;

  useEffect(() => {
    if (!highlightId) return;
    setFilter('all');
    setQuery('');
    const timer = window.setTimeout(() => {
      document
        .getElementById(`script-row-${highlightId}`)
        ?.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
    }, 80);
    return () => window.clearTimeout(timer);
  }, [highlightId]);

  useEffect(() => {
    if (!openMenuId) return;
    const closeMenu = (event: MouseEvent) => {
      const target = event.target as Element | null;
      if (!target?.closest('.more-wrap')) setOpenMenuId(null);
    };
    const closeOnEscape = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setOpenMenuId(null);
    };
    document.addEventListener('mousedown', closeMenu);
    document.addEventListener('keydown', closeOnEscape);
    return () => {
      document.removeEventListener('mousedown', closeMenu);
      document.removeEventListener('keydown', closeOnEscape);
    };
  }, [openMenuId]);

  const filtered = useMemo(() => {
    const keyword = query.trim().toLowerCase();
    return scripts
      .filter((script) => {
        if (filter === 'bound' && !script.shortcut) return false;
        if (filter === 'unbound' && script.shortcut) return false;
        if (!keyword) return true;
        const haystack = [
          script.name,
          script.description,
          script.fileName,
          ...script.steps.map(stepSummary),
        ]
          .join(' ')
          .toLowerCase();
        return haystack.includes(keyword);
      })
      .sort((a, b) => b.createdAt - a.createdAt || b.updatedAt - a.updatedAt);
  }, [filter, query, scripts]);

  const fullIndexById = useMemo(() => {
    const ordered = [...scripts].sort((a, b) => b.createdAt - a.createdAt || b.updatedAt - a.updatedAt);
    const map = new Map<string, number>();
    ordered.forEach((script, index) => map.set(script.id, index));
    return map;
  }, [scripts]);

  const hasScripts = scripts.length > 0;

  return (
    <main className="page page-list">
      <div className="page-inner">
        <nav className="breadcrumb" aria-label="面包屑">
          <button type="button" className="back-link" onClick={onBackHome}>
            <ArrowLeft size={14} />
            工具箱
          </button>
          <ChevronRight size={12} className="crumb-sep" />
          <span className="crumb-current">鼠标键盘录制</span>
        </nav>

        <div className="list-title-row">
          <div>
            <div className="eyebrow">
              <span className="eyebrow-mark" />
              TOOL 01 · RECORDER
            </div>
            <h1 className="page-title">鼠标键盘录制</h1>
            <p className="page-sub">
              录制 10 秒内的键鼠操作并保存为本地脚本；绑定快捷键后，按一下就能执行。
            </p>
          </div>
          <button type="button" className="btn btn-record btn-lg" onClick={onNewRecording}>
            <span className="rec-dot" />
            新建录制
          </button>
        </div>

        {!hasScripts ? (
          <section className="empty-card" aria-label="暂无脚本">
            <div className="empty-orb">
              <div className="empty-orb-icon">
                <Play size={26} fill="currentColor" />
              </div>
            </div>
            <h2>还没有录制脚本</h2>
            <p>
              录制一段最长 10 秒的键鼠操作，保存后会生成本地脚本文件，
              <br />
              你可以在列表里为它设置快捷键，或继续手动编辑步骤与间隔。
            </p>
            <button type="button" className="btn btn-record btn-lg" onClick={onNewRecording}>
              <span className="rec-dot" />
              开始第一次录制
            </button>
            <div className="empty-steps" aria-hidden="true">
              <span>
                <b>01</b> 录制操作
              </span>
              <i />
              <span>
                <b>02</b> 生成本地脚本
              </span>
              <i />
              <span>
                <b>03</b> 绑定快捷键执行
              </span>
            </div>
          </section>
        ) : (
          <>
            <div className="list-toolbar">
              <label className="search-box">
                <Search size={15} />
                <input
                  value={query}
                  onChange={(event) => setQuery(event.target.value)}
                  placeholder="搜索脚本名称、步骤或文件名"
                  aria-label="搜索脚本"
                />
                {query && (
                  <button
                    type="button"
                    className="search-clear"
                    aria-label="清空搜索"
                    onClick={() => setQuery('')}
                  >
                    <X size={13} />
                  </button>
                )}
              </label>

              <div className="segmented" role="tablist" aria-label="筛选脚本">
                <button
                  type="button"
                  role="tab"
                  aria-selected={filter === 'all'}
                  className={filter === 'all' ? 'is-active' : ''}
                  onClick={() => setFilter('all')}
                >
                  全部
                  <span>{scripts.length}</span>
                </button>
                <button
                  type="button"
                  role="tab"
                  aria-selected={filter === 'bound'}
                  className={filter === 'bound' ? 'is-active' : ''}
                  onClick={() => setFilter('bound')}
                >
                  已设快捷键
                  <span>{boundCount}</span>
                </button>
                <button
                  type="button"
                  role="tab"
                  aria-selected={filter === 'unbound'}
                  className={filter === 'unbound' ? 'is-active' : ''}
                  onClick={() => setFilter('unbound')}
                >
                  未设置
                  <span>{unboundCount}</span>
                </button>
              </div>

              <span
                className="toolbar-tip"
                title="在工具箱或脚本列表按下已绑定的组合键即可执行，正在输入文字时不会触发"
              >
                <Keyboard size={14} />
                快捷键在窗口聚焦时可直接执行
              </span>
            </div>

            <section className="list-card" aria-label="脚本列表">
              <div className="list-cols" aria-hidden="true">
                <span>录制脚本</span>
                <span>快捷键</span>
                <span>操作</span>
              </div>

              {filtered.length === 0 ? (
                <div className="list-empty">
                  <div className="list-empty-icon">
                    <Search size={20} />
                  </div>
                  <h3>没有找到匹配的脚本</h3>
                  <p>换个关键词，或者清空当前筛选条件。</p>
                  <button
                    type="button"
                    className="btn btn-secondary"
                    onClick={() => {
                      setQuery('');
                      setFilter('all');
                    }}
                  >
                    清空筛选
                  </button>
                </div>
              ) : (
                <ul className="script-rows">
                  {filtered.map((script) => {
                    const index = fullIndexById.get(script.id) ?? 0;
                    const tone = toneForScript(script, index);
                    const glyphType = scriptPrimaryType(script.steps);
                    const Glyph = STEP_ICON[glyphType];
                    const duration = calcDuration(script.steps);
                    const isPlaying = playingId === script.id;
                    const isNew = highlightId === script.id;
                    const menuOpen = openMenuId === script.id;

                    return (
                      <li
                        key={script.id}
                        id={`script-row-${script.id}`}
                        className={`script-row ${isPlaying ? 'is-playing' : ''} ${isNew ? 'is-new' : ''}`}
                      >
                        <div className="script-cell-info">
                          <div className={`script-icon tone-${tone}`}>
                            <Glyph size={20} />
                          </div>
                          <div className="script-info">
                            <div className="script-name-line">
                              <span className="script-name">{script.name}</span>
                              {isNew && <span className="chip chip-new">刚刚保存</span>}
                              {isPlaying && (
                                <span className="chip chip-running">
                                  <i />
                                  执行中
                                </span>
                              )}
                            </div>
                            <div className="script-desc">{script.description}</div>
                            <div className="script-meta">
                              <span className="meta-item">
                                <Clock size={12} />
                                {formatSeconds(duration)} 秒
                              </span>
                              <span className="meta-sep" />
                              <span className="meta-item">{script.steps.length} 步</span>
                              <span className="meta-sep" />
                              <span
                                className="file-chip"
                                title={scriptFilePath(script.fileName)}
                              >
                                <FileText size={11} />
                                {script.fileName}
                              </span>
                            </div>
                          </div>
                        </div>

                        <div className="script-cell-shortcut">
                          {script.shortcut ? (
                            <button
                              type="button"
                              className="shortcut-btn"
                              onClick={() => onOpenShortcut(script)}
                              title={`点击修改快捷键（${script.shortcut}）`}
                            >
                              <Keycaps combo={script.shortcut} />
                              <Pencil size={12} className="shortcut-pen" />
                            </button>
                          ) : (
                            <button
                              type="button"
                              className={`shortcut-empty ${isNew ? 'is-pulse' : ''}`}
                              onClick={() => onOpenShortcut(script)}
                            >
                              <Plus size={14} />
                              设置快捷键
                            </button>
                          )}
                        </div>

                        <div className="script-cell-actions">
                          <button
                            type="button"
                            className={`btn btn-play ${isPlaying ? 'is-playing' : ''}`}
                            disabled={isPlaying}
                            onClick={() => onPlay(script)}
                          >
                            {isPlaying ? (
                              <Activity size={14} />
                            ) : (
                              <Play size={13} fill="currentColor" strokeWidth={0} />
                            )}
                            {isPlaying ? '执行中' : '执行'}
                          </button>
                          <button
                            type="button"
                            className="btn btn-edit"
                            onClick={() => onEdit(script)}
                          >
                            <Pencil size={13} />
                            编辑
                          </button>
                          <div className={`more-wrap ${menuOpen ? 'is-open' : ''}`}>
                            <button
                              type="button"
                              className="icon-btn more-btn"
                              aria-label={`更多操作：${script.name}`}
                              aria-haspopup="menu"
                              aria-expanded={menuOpen}
                              onClick={() => setOpenMenuId(menuOpen ? null : script.id)}
                            >
                              <MoreHorizontal size={18} />
                            </button>
                            {menuOpen && (
                              <div className="more-menu" role="menu">
                                <button
                                  type="button"
                                  role="menuitem"
                                  onClick={() => {
                                    setOpenMenuId(null);
                                    onDownload(script);
                                  }}
                                >
                                  <Download size={14} />
                                  下载脚本文件
                                </button>
                                <button
                                  type="button"
                                  role="menuitem"
                                  onClick={() => {
                                    setOpenMenuId(null);
                                    onRename(script);
                                  }}
                                >
                                  <Pencil size={14} />
                                  重命名
                                </button>
                                <div className="menu-sep" />
                                <button
                                  type="button"
                                  role="menuitem"
                                  className="danger"
                                  onClick={() => {
                                    setOpenMenuId(null);
                                    onDelete(script);
                                  }}
                                >
                                  <Trash2 size={14} />
                                  删除脚本
                                </button>
                              </div>
                            )}
                          </div>
                        </div>
                      </li>
                    );
                  })}
                </ul>
              )}
            </section>
          </>
        )}
      </div>
    </main>
  );
}
