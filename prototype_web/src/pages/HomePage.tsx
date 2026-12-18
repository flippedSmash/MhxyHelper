import type { KeyboardEvent } from 'react';
import {
  ArrowUpRight,
  ClipboardList,
  Files,
  MousePointerClick,
  TextCursorInput,
} from 'lucide-react';
import type { Script } from '../types';
import { calcDuration, formatSeconds } from '../utils';
import { Keycaps } from '../components/ui';
import { STEP_ICON, scriptPrimaryType, toneForScript } from '../stepMeta';

interface HomePageProps {
  scripts: Script[];
  onOpenRecorder: () => void;
  onComingSoon: (name: string) => void;
}

const SOON_TOOLS = [
  {
    name: '文本片段',
    desc: '把常用话术和长文本存成片段，需要时一键粘贴到任意窗口。',
    icon: TextCursorInput,
    tone: 'blue',
  },
  {
    name: '剪贴板历史',
    desc: '搜索最近复制过的内容，重新置顶或固定常用条目。',
    icon: ClipboardList,
    tone: 'amber',
  },
  {
    name: '批量重命名',
    desc: '按规则一次性整理文件命名，支持预览与撤销。',
    icon: Files,
    tone: 'green',
  },
] as const;

const WAVE_BARS = [22, 38, 52, 30, 66, 44, 74, 58, 34, 48, 80, 62, 40, 54, 28, 70, 46, 36];

export function HomePage({ scripts, onOpenRecorder, onComingSoon }: HomePageProps) {
  const shortcutCount = scripts.filter((script) => script.shortcut).length;
  const recent = [...scripts].sort((a, b) => b.updatedAt - a.updatedAt).slice(0, 2);

  const handleFeaturedKey = (event: KeyboardEvent<HTMLElement>) => {
    if (event.key === 'Enter' || event.key === ' ') {
      event.preventDefault();
      onOpenRecorder();
    }
  };

  return (
    <main className="page page-home">
      <div className="home-wrap">
        <header className="home-head">
          <div className="eyebrow">
            <span className="eyebrow-mark" />
            本地工具箱 · LOCAL TOOLKIT
          </div>
          <div className="home-head-row">
            <div>
              <h1 className="home-title">工具箱</h1>
              <p className="home-sub">
                选择一个工具开始。所有脚本与配置都保存在这台设备上，安静、离线、随取随用。
              </p>
            </div>
            <div className="home-stamp">
              <span className="home-stamp-kicker">LOCAL FIRST</span>
              <span className="home-stamp-text">脚本与设置只保存在本机</span>
            </div>
          </div>
        </header>

        <div className="section-line">
          <span className="section-name">全部工具</span>
          <span className="section-rule" />
          <span className="section-count">04</span>
        </div>

        <article
          className="featured-tool"
          role="button"
          tabIndex={0}
          onClick={onOpenRecorder}
          onKeyDown={handleFeaturedKey}
          aria-label="打开鼠标键盘录制工具"
        >
          <div className="featured-main">
            <div className="featured-top">
              <div className="tool-icon tool-icon-featured">
                <MousePointerClick size={22} />
              </div>
              <span className="badge badge-live">
                <i />
                可用
              </span>
              <span className="badge badge-soft">单次最长 10 秒</span>
              <span className="featured-no">01</span>
            </div>

            <h2 className="featured-title">鼠标键盘录制</h2>
            <p className="featured-desc">
              录下点击、滚动与键盘输入，自动生成本地脚本。为脚本绑定快捷键后，按一下组合键就能回放整套操作。
            </p>

            <div className="featured-stats">
              <div className="featured-stat">
                <strong>{String(scripts.length).padStart(2, '0')}</strong>
                <span>个录制脚本</span>
              </div>
              <div className="featured-stat">
                <strong>{String(shortcutCount).padStart(2, '0')}</strong>
                <span>个已设快捷键</span>
              </div>
              <div className="featured-stat">
                <strong>
                  10<em>秒</em>
                </strong>
                <span>单次录制上限</span>
              </div>
            </div>

            <div className="featured-cta">
              <span className="btn btn-ink btn-featured">
                打开工具
                <ArrowUpRight size={16} />
              </span>
              <span className="featured-cta-note">录制列表 · 快捷键触发 · 脚本编辑</span>
            </div>
          </div>

          <aside className="featured-visual">
            <div className="fv-glow" />
            <div className="fv-head">
              <span className="fv-eyebrow">
                <i />
                脚本队列
              </span>
              <span className="fv-counter">{scripts.length} 个本地脚本</span>
            </div>

            <div className="fv-list">
              {recent.length > 0 ? (
                recent.map((script, index) => {
                  const glyphType = scriptPrimaryType(script.steps);
                  const Glyph = STEP_ICON[glyphType];
                  const tone = toneForScript(script, index);
                  return (
                    <div className="fv-row" key={script.id}>
                      <span className={`fv-row-icon tone-${tone}`}>
                        <Glyph size={15} />
                      </span>
                      <div className="fv-row-main">
                        <span className="fv-row-name">{script.name}</span>
                        <span className="fv-row-meta">
                          {formatSeconds(calcDuration(script.steps))} 秒 · {script.steps.length} 步
                        </span>
                      </div>
                      {script.shortcut ? (
                        <Keycaps combo={script.shortcut} className="keycaps-dark keycaps-sm" />
                      ) : (
                        <span className="fv-nokey">未设快捷键</span>
                      )}
                    </div>
                  );
                })
              ) : (
                <div className="fv-empty">
                  <span>还没有录制脚本</span>
                  <small>点击卡片，开始第一次录制</small>
                </div>
              )}
            </div>

            <div className="fv-foot">
              <div className="fv-wave" aria-hidden="true">
                {WAVE_BARS.map((height, index) => (
                  <i
                    key={index}
                    style={{ height: `${height}%` }}
                    className={index % 5 === 2 ? 'hot' : ''}
                  />
                ))}
              </div>
              <div className="fv-foot-row">
                <span>录制上限 10 秒 · 自动停止</span>
                <span className="fv-mono">.mhxy.json</span>
              </div>
            </div>
          </aside>
        </article>

        <div className="soon-grid">
          {SOON_TOOLS.map((tool, index) => {
            const Icon = tool.icon;
            const handleKey = (event: KeyboardEvent<HTMLElement>) => {
              if (event.key === 'Enter' || event.key === ' ') {
                event.preventDefault();
                onComingSoon(tool.name);
              }
            };
            return (
              <article
                key={tool.name}
                className="soon-card"
                role="button"
                tabIndex={0}
                aria-disabled="true"
                onClick={() => onComingSoon(tool.name)}
                onKeyDown={handleKey}
              >
                <div className="soon-top">
                  <div className={`tool-icon tool-icon-soft tone-${tool.tone}`}>
                    <Icon size={18} />
                  </div>
                  <span className="badge badge-soon">即将上线</span>
                  <span className="soon-no">0{index + 2}</span>
                </div>
                <h3 className="soon-title">{tool.name}</h3>
                <p className="soon-desc">{tool.desc}</p>
                <span className="soon-arrow" aria-hidden="true">
                  <ArrowUpRight size={15} />
                </span>
              </article>
            );
          })}
        </div>
      </div>
    </main>
  );
}
