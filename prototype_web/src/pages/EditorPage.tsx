import {
  useEffect,
  useMemo,
  useRef,
  useState,
  type CSSProperties,
} from 'react';
import {
  ArrowLeft,
  ArrowRight,
  Check,
  ChevronDown,
  ChevronRight,
  ChevronUp,
  FileText,
  Plus,
  Trash2,
  Wand2,
} from 'lucide-react';
import type {
  ClickButton,
  ScrollDirection,
  Script,
  ScriptStep,
  StepType,
  ToastTone,
} from '../types';
import {
  MAX_WAIT_MS,
  STEP_TYPE_LABEL,
  actionCostMs,
  calcDuration,
  clamp,
  formatDateTime,
  formatKeyLabel,
  formatSeconds,
  uid,
  waitKeyOptions,
} from '../utils';
import { STEP_ICON, STEP_TONE } from '../stepMeta';
import { ConfirmDialog, Keycaps, NumInput } from '../components/ui';

interface EditorPageProps {
  script: Script;
  onBack: () => void;
  onSave: (script: Script) => void;
  pushToast: (message: string, tone?: ToastTone) => void;
}

type IntervalMode = 'scale' | 'uniform';

const ADD_OPTIONS: { type: StepType; desc: string }[] = [
  { type: 'click', desc: '在指定屏幕坐标点击鼠标' },
  { type: 'text', desc: '键入一段文字内容' },
  { type: 'key', desc: '按下单个按键或组合键' },
  { type: 'scroll', desc: '向上或向下滚动滚轮' },
];

const SCALE_PRESETS = [
  { value: 0.5, label: '0.5× 紧凑' },
  { value: 0.75, label: '0.75× 稍快' },
  { value: 1.5, label: '1.5× 舒缓' },
  { value: 2, label: '2× 慢速' },
];

const UNIFORM_PRESETS = [100, 300, 500, 800];

function cloneSteps(steps: ScriptStep[]): ScriptStep[] {
  return steps.map((step) => ({ ...step }));
}

export function EditorPage({ script, onBack, onSave, pushToast }: EditorPageProps) {
  const [draftName, setDraftName] = useState(script.name);
  const [steps, setSteps] = useState<ScriptStep[]>(() => cloneSteps(script.steps));
  const [intervalMode, setIntervalMode] = useState<IntervalMode>('scale');
  const [scale, setScale] = useState(1);
  const [uniformMs, setUniformMs] = useState(300);
  const [addMenuOpen, setAddMenuOpen] = useState(false);
  const [focusId, setFocusId] = useState<string | null>(null);
  const [discardOpen, setDiscardOpen] = useState(false);

  const nameRef = useRef<HTMLInputElement>(null);
  const addWrapRef = useRef<HTMLDivElement>(null);

  const baseline = useMemo(
    () => JSON.stringify({ name: script.name, steps: script.steps }),
    [script],
  );
  const dirty = JSON.stringify({ name: draftName, steps }) !== baseline;
  const duration = useMemo(() => calcDuration(steps), [steps]);
  const waitTotal = useMemo(() => steps.reduce((sum, step) => sum + step.waitMs, 0), [steps]);
  const actionTotal = Math.max(0, duration - waitTotal);

  const scaleAdjusted = useMemo(
    () =>
      steps.map((step) => ({
        ...step,
        waitMs: clamp(Math.round((step.waitMs * scale) / 10) * 10, 0, MAX_WAIT_MS),
      })),
    [scale, steps],
  );
  const uniformAdjusted = useMemo(
    () =>
      steps.map((step, index) =>
        index === 0
          ? { ...step }
          : { ...step, waitMs: clamp(Math.round(uniformMs), 0, MAX_WAIT_MS) },
      ),
    [steps, uniformMs],
  );

  const scaleChanges = scaleAdjusted.filter((step, index) => step.waitMs !== steps[index].waitMs).length;
  const uniformChanges = uniformAdjusted.filter((step, index) => step.waitMs !== steps[index].waitMs).length;
  const scaleTotal = calcDuration(scaleAdjusted);
  const uniformTotal = calcDuration(uniformAdjusted);

  useEffect(() => {
    if (!addMenuOpen) return;
    const closeMenu = (event: MouseEvent) => {
      const target = event.target as Element | null;
      if (!target?.closest('.add-step-wrap')) setAddMenuOpen(false);
    };
    const closeOnEscape = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setAddMenuOpen(false);
    };
    document.addEventListener('mousedown', closeMenu);
    document.addEventListener('keydown', closeOnEscape);
    return () => {
      document.removeEventListener('mousedown', closeMenu);
      document.removeEventListener('keydown', closeOnEscape);
    };
  }, [addMenuOpen]);

  const updateStep = (id: string, patch: Partial<ScriptStep>) => {
    setSteps((prev) => prev.map((step) => (step.id === id ? { ...step, ...patch } : step)));
  };

  const removeStep = (id: string) => {
    setSteps((prev) => prev.filter((step) => step.id !== id));
  };

  const moveStep = (id: string, direction: -1 | 1) => {
    setSteps((prev) => {
      const index = prev.findIndex((step) => step.id === id);
      const target = index + direction;
      if (index < 0 || target < 0 || target >= prev.length) return prev;
      const next = [...prev];
      [next[index], next[target]] = [next[target], next[index]];
      return next;
    });
  };

  const addStep = (type: StepType) => {
    const id = uid('step');
    const waitMs = steps.length === 0 ? 0 : 300;
    let step: ScriptStep;
    if (type === 'click') {
      step = { id, type, waitMs, x: 960, y: 540, button: 'left' };
    } else if (type === 'text') {
      step = { id, type, waitMs, text: '' };
    } else if (type === 'key') {
      step = { id, type, waitMs, key: 'Enter' };
    } else {
      step = { id, type, waitMs, direction: 'down', amount: 3 };
    }
    setSteps((prev) => [...prev, step]);
    setAddMenuOpen(false);
    setFocusId(id);
    window.setTimeout(() => {
      document
        .getElementById(`step-card-${id}`)
        ?.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
    }, 50);
  };

  const applyAdjustment = () => {
    const adjusted = intervalMode === 'scale' ? scaleAdjusted : uniformAdjusted;
    const changes = intervalMode === 'scale' ? scaleChanges : uniformChanges;
    if (changes === 0) return;
    const nextDuration = calcDuration(adjusted);
    setSteps(adjusted);
    if (intervalMode === 'scale') setScale(1);
    pushToast(
      `已调整 ${changes} 处间隔，总时长 ${formatSeconds(duration)} 秒 → ${formatSeconds(nextDuration)} 秒`,
      'success',
    );
  };

  const requestBack = () => {
    if (dirty) {
      setDiscardOpen(true);
      return;
    }
    onBack();
  };

  const handleSave = () => {
    const trimmedName = draftName.trim();
    if (!trimmedName) {
      pushToast('请填写脚本名称', 'error');
      nameRef.current?.focus();
      return;
    }
    if (steps.length === 0) {
      pushToast('脚本至少需要一个步骤，点击「添加步骤」开始编辑', 'error');
      return;
    }

    const invalidIndex = steps.findIndex((step) => {
      if (step.type === 'text') return (step.text ?? '').trim().length === 0;
      if (step.type === 'key') return (step.key ?? '').trim().length === 0;
      if (step.type === 'click') return !Number.isFinite(step.x) || !Number.isFinite(step.y);
      if (step.type === 'scroll') return !step.amount || step.amount < 1;
      return false;
    });

    if (invalidIndex >= 0) {
      const bad = steps[invalidIndex];
      const message =
        bad.type === 'text'
          ? `第 ${invalidIndex + 1} 步还没有填写输入文本`
          : bad.type === 'key'
            ? `第 ${invalidIndex + 1} 步还没有填写按键`
            : `第 ${invalidIndex + 1} 步的配置不完整`;
      pushToast(message, 'error');
      document
        .getElementById(`step-card-${bad.id}`)
        ?.scrollIntoView({ block: 'center', behavior: 'smooth' });
      return;
    }

    const cleaned: ScriptStep[] = steps.map((step) => {
      const waitMs = clamp(Math.round(step.waitMs), 0, MAX_WAIT_MS);
      if (step.type === 'click') {
        return {
          id: step.id,
          type: 'click',
          waitMs,
          x: clamp(Math.round(step.x ?? 0), 0, 9999),
          y: clamp(Math.round(step.y ?? 0), 0, 9999),
          button: step.button ?? 'left',
        };
      }
      if (step.type === 'text') {
        return { id: step.id, type: 'text', waitMs, text: step.text ?? '' };
      }
      if (step.type === 'key') {
        return { id: step.id, type: 'key', waitMs, key: (step.key ?? '').trim() };
      }
      return {
        id: step.id,
        type: 'scroll',
        waitMs,
        direction: step.direction ?? 'down',
        amount: clamp(Math.round(step.amount ?? 1), 1, 20),
      };
    });

    onSave({
      ...script,
      name: trimmedName,
      steps: cleaned,
      updatedAt: Date.now(),
    });
  };

  return (
    <main className="page page-editor">
      <div className="editor-inner">
        <nav className="breadcrumb" aria-label="面包屑">
          <button type="button" className="back-link" onClick={requestBack}>
            <ArrowLeft size={14} />
            脚本列表
          </button>
          <ChevronRight size={12} className="crumb-sep" />
          <span className="crumb-current">编辑脚本</span>
        </nav>

        <div className="editor-head">
          <div className="editor-title-block">
            <div className="eyebrow">
              <span className="eyebrow-mark" />
              EDIT SCRIPT
              <span className={`dirty-badge ${dirty ? 'is-dirty' : ''}`}>
                <i />
                {dirty ? '有未保存修改' : '已保存'}
              </span>
            </div>
            <input
              ref={nameRef}
              className="editor-name-input"
              value={draftName}
              maxLength={32}
              onChange={(event) => setDraftName(event.target.value)}
              aria-label="脚本名称"
              placeholder="脚本名称"
            />
            <div className="editor-meta">
              <span className="file-chip" title={script.fileName}>
                <FileText size={11} />
                {script.fileName}
              </span>
              {script.shortcut && <Keycaps combo={script.shortcut} className="keycaps-sm" />}
              <span className="meta-sep" />
              <span>{steps.length} 步</span>
              <span className="meta-sep" />
              <span>总时长 {formatSeconds(duration)} 秒</span>
              <span className="meta-sep" />
              <span>上次保存 {formatDateTime(script.updatedAt)}</span>
            </div>
          </div>

          <div className="editor-actions">
            <button type="button" className="btn btn-secondary" onClick={requestBack}>
              取消
            </button>
            <button type="button" className="btn btn-ink" onClick={handleSave}>
              <Check size={15} />
              保存脚本
            </button>
          </div>
        </div>

        <div className="editor-layout">
          <section className="steps-panel" aria-label="操作步骤">
            <div className="panel-head">
              <div>
                <h2>操作步骤</h2>
                <p>直接修改每一步的内容与等待时间，或手动添加新的键鼠步骤。</p>
              </div>
              <div className="panel-head-right">
                <span className="steps-total">
                  共 {steps.length} 步 · {formatSeconds(duration)} 秒
                </span>
                <div className={`add-step-wrap ${addMenuOpen ? 'is-open' : ''}`} ref={addWrapRef}>
                  <button
                    type="button"
                    className="btn btn-secondary btn-add-step"
                    aria-haspopup="menu"
                    aria-expanded={addMenuOpen}
                    onClick={() => setAddMenuOpen((value) => !value)}
                  >
                    <Plus size={14} />
                    添加步骤
                    <ChevronDown size={13} />
                  </button>
                  {addMenuOpen && (
                    <div className="add-menu" role="menu">
                      {ADD_OPTIONS.map((option) => {
                        const Icon = STEP_ICON[option.type];
                        const tone = STEP_TONE[option.type];
                        return (
                          <button
                            key={option.type}
                            type="button"
                            role="menuitem"
                            onClick={() => addStep(option.type)}
                          >
                            <span className={`add-menu-icon tone-${tone}`}>
                              <Icon size={15} />
                            </span>
                            <span className="add-menu-text">
                              <strong>{STEP_TYPE_LABEL[option.type]}</strong>
                              <small>{option.desc}</small>
                            </span>
                          </button>
                        );
                      })}
                    </div>
                  )}
                </div>
              </div>
            </div>

            <div className="steps-body">
              {steps.length === 0 ? (
                <div className="steps-empty">
                  <div className="steps-empty-icon">
                    <Plus size={22} />
                  </div>
                  <h3>还没有步骤</h3>
                  <p>手动添加一个鼠标点击、键盘输入或按键步骤，开始编排脚本。</p>
                  <button
                    type="button"
                    className="btn btn-ink"
                    onClick={() => addStep('click')}
                  >
                    <Plus size={14} />
                    添加第一个步骤
                  </button>
                </div>
              ) : (
                <ol className="step-list">
                  {steps.map((step, index) => (
                    <StepRow
                      key={step.id}
                      step={step}
                      index={index}
                      total={steps.length}
                      onUpdate={updateStep}
                      onRemove={removeStep}
                      onMove={moveStep}
                      autoFocusField={focusId === step.id}
                    />
                  ))}
                </ol>
              )}
            </div>
          </section>

          <aside className="interval-panel" aria-label="一键调整间隔">
            <div className="interval-head">
              <span className="interval-head-icon">
                <Wand2 size={16} />
              </span>
              <div>
                <h2>一键调整间隔</h2>
                <p>批量修改每一步「与上一步间隔」的等待时间。</p>
              </div>
            </div>

            <div className="interval-body">
              <div className="mode-tabs" role="tablist" aria-label="间隔调整方式">
                <button
                  type="button"
                  role="tab"
                  aria-selected={intervalMode === 'scale'}
                  className={intervalMode === 'scale' ? 'is-active' : ''}
                  onClick={() => setIntervalMode('scale')}
                >
                  按比例缩放
                </button>
                <button
                  type="button"
                  role="tab"
                  aria-selected={intervalMode === 'uniform'}
                  className={intervalMode === 'uniform' ? 'is-active' : ''}
                  onClick={() => setIntervalMode('uniform')}
                >
                  统一设为
                </button>
              </div>

              {intervalMode === 'scale' ? (
                <div className="interval-section">
                  <div className="scale-readout">
                    <span>调速倍率</span>
                    <strong>×{scale.toFixed(2)}</strong>
                  </div>
                  <input
                    type="range"
                    className="scale-slider"
                    min={0.25}
                    max={2}
                    step={0.05}
                    value={scale}
                    onChange={(event) => setScale(Number(event.target.value))}
                    aria-label="间隔缩放倍率"
                    style={
                      {
                        '--slider-fill': `${((scale - 0.25) / (2 - 0.25)) * 100}%`,
                      } as CSSProperties
                    }
                  />
                  <div className="slider-ticks">
                    <span>0.25× 更快</span>
                    <span>1× 原速</span>
                    <span>2× 更慢</span>
                  </div>

                  <div className="preset-grid">
                    {SCALE_PRESETS.map((preset) => (
                      <button
                        key={preset.value}
                        type="button"
                        className={`preset-btn ${Math.abs(scale - preset.value) < 0.001 ? 'is-active' : ''}`}
                        onClick={() => setScale(preset.value)}
                      >
                        {preset.label}
                      </button>
                    ))}
                  </div>

                  <IntervalPreview current={duration} next={scaleTotal} />

                  <button
                    type="button"
                    className="btn btn-ink btn-block"
                    disabled={scaleChanges === 0}
                    onClick={applyAdjustment}
                  >
                    <Wand2 size={15} />
                    {scaleChanges > 0 ? `一键应用 · ${scaleChanges} 处间隔` : '当前倍率无变化'}
                  </button>
                  <p className="interval-note">
                    按比例缩放每一步的等待时间，动作本身的耗时保持不变。应用后再点击右上角「保存脚本」生效。
                  </p>
                </div>
              ) : (
                <div className="interval-section">
                  <label className="field-label" htmlFor="uniform-wait">
                    每步之间等待
                  </label>
                  <div className="uniform-row">
                    <NumInput
                      value={uniformMs}
                      min={0}
                      max={MAX_WAIT_MS}
                      step={50}
                      suffix="ms"
                      ariaLabel="统一间隔毫秒"
                      onCommit={setUniformMs}
                      className="uniform-input"
                    />
                  </div>

                  <div className="preset-grid">
                    {UNIFORM_PRESETS.map((value) => (
                      <button
                        key={value}
                        type="button"
                        className={`preset-btn ${uniformMs === value ? 'is-active' : ''}`}
                        onClick={() => setUniformMs(value)}
                      >
                        {value} ms
                      </button>
                    ))}
                  </div>

                  <IntervalPreview current={duration} next={uniformTotal} />

                  <button
                    type="button"
                    className="btn btn-ink btn-block"
                    disabled={uniformChanges === 0}
                    onClick={applyAdjustment}
                  >
                    <Wand2 size={15} />
                    {uniformChanges > 0
                      ? `统一设为 ${uniformMs} ms · ${uniformChanges} 处`
                      : '当前间隔已一致'}
                  </button>
                  <p className="interval-note">
                    会把第 2 步起的所有间隔统一为同一个值，第 1 步的「开始前等待」保持原样。
                  </p>
                </div>
              )}

              <div className="interval-summary">
                <div>
                  <span>步骤总数</span>
                  <strong>{steps.length} 步</strong>
                </div>
                <div>
                  <span>等待合计</span>
                  <strong>{formatSeconds(waitTotal)} 秒</strong>
                </div>
                <div>
                  <span>动作合计</span>
                  <strong>{formatSeconds(actionTotal)} 秒</strong>
                </div>
              </div>
            </div>
          </aside>
        </div>
      </div>

      <datalist id="key-suggestions">
        {waitKeyOptions().map((key) => (
          <option key={key} value={key} />
        ))}
      </datalist>

      {discardOpen && (
        <ConfirmDialog
          title="放弃未保存的修改？"
          description="返回脚本列表后，本次对名称、步骤、间隔和手动输入的修改都不会保存。"
          confirmLabel="放弃修改"
          cancelLabel="继续编辑"
          tone="danger"
          onConfirm={() => {
            setDiscardOpen(false);
            onBack();
          }}
          onCancel={() => setDiscardOpen(false)}
        />
      )}
    </main>
  );
}

/* ------------------------------------------------------------------ */
/* Interval preview                                                    */
/* ------------------------------------------------------------------ */

function IntervalPreview({ current, next }: { current: number; next: number }) {
  const diff = next - current;
  const maxValue = Math.max(current, next, 1);
  const nowWidth = (current / maxValue) * 100;
  const nextWidth = (next / maxValue) * 100;

  let deltaText = '保持不变';
  let deltaClass = 'is-flat';
  if (Math.abs(diff) >= 1) {
    deltaText = `${diff > 0 ? '+' : '−'}${formatSeconds(Math.abs(diff))} 秒`;
    deltaClass = diff > 0 ? 'is-up' : 'is-down';
  }

  return (
    <div className="interval-preview">
      <div className="preview-head">
        <span>总时长预览</span>
        <span className={`preview-delta ${deltaClass}`}>{deltaText}</span>
      </div>
      <div className="preview-times">
        <span className="preview-now">
          {formatSeconds(current)}
          <small>s</small>
        </span>
        <ArrowRight size={15} />
        <strong className="preview-next">
          {formatSeconds(next)}
          <small>s</small>
        </strong>
      </div>
      <div className="preview-bars" aria-hidden="true">
        <i className="bar-now" style={{ width: `${nowWidth}%` }} />
        <i className="bar-next" style={{ width: `${nextWidth}%` }} />
      </div>
      <div className="preview-legend">
        <span>
          <i className="legend-now" />
          当前
        </span>
        <span>
          <i className="legend-next" />
          调整后
        </span>
      </div>
    </div>
  );
}

/* ------------------------------------------------------------------ */
/* Step row                                                            */
/* ------------------------------------------------------------------ */

interface StepRowProps {
  step: ScriptStep;
  index: number;
  total: number;
  autoFocusField: boolean;
  onUpdate: (id: string, patch: Partial<ScriptStep>) => void;
  onRemove: (id: string) => void;
  onMove: (id: string, direction: -1 | 1) => void;
}

function StepRow({
  step,
  index,
  total,
  autoFocusField,
  onUpdate,
  onRemove,
  onMove,
}: StepRowProps) {
  const Icon = STEP_ICON[step.type];
  const tone = STEP_TONE[step.type];
  const isFirst = index === 0;
  const keyPreview = step.type === 'key' ? formatKeyLabel(step.key) : '';
  const showKeyPreview = Boolean(step.type === 'key' && step.key && keyPreview !== step.key);

  return (
    <li className="step-card" id={`step-card-${step.id}`}>
      <span className="step-num">{String(index + 1).padStart(2, '0')}</span>
      <span className={`step-type-icon tone-${tone}`}>
        <Icon size={15} />
      </span>

      <div className="step-main">
        <div className="step-fields">
          <span className="step-type-label">{STEP_TYPE_LABEL[step.type]}</span>
          <div className="step-inputs">
            {step.type === 'click' && (
              <>
                <select
                  className="mini-select"
                  aria-label="鼠标按键"
                  value={step.button ?? 'left'}
                  onChange={(event) =>
                    onUpdate(step.id, { button: event.target.value as ClickButton })
                  }
                >
                  <option value="left">左键</option>
                  <option value="right">右键</option>
                  <option value="double">双击</option>
                </select>
                <span className="coord-field">
                  <em>X</em>
                  <NumInput
                    value={step.x ?? 0}
                    min={0}
                    max={9999}
                    step={10}
                    ariaLabel="点击 X 坐标"
                    onCommit={(value) => onUpdate(step.id, { x: value })}
                  />
                </span>
                <span className="coord-field">
                  <em>Y</em>
                  <NumInput
                    value={step.y ?? 0}
                    min={0}
                    max={9999}
                    step={10}
                    ariaLabel="点击 Y 坐标"
                    onCommit={(value) => onUpdate(step.id, { y: value })}
                  />
                </span>
              </>
            )}

            {step.type === 'text' && (
              <input
                className="text-input step-text-input"
                value={step.text ?? ''}
                onChange={(event) => onUpdate(step.id, { text: event.target.value })}
                placeholder="输入要键入的文本内容"
                aria-label="输入文本"
                autoFocus={autoFocusField}
                spellCheck={false}
              />
            )}

            {step.type === 'key' && (
              <>
                <input
                  className="text-input step-key-input"
                  list="key-suggestions"
                  value={step.key ?? ''}
                  onChange={(event) => onUpdate(step.id, { key: event.target.value })}
                  placeholder="如 Enter 或 Ctrl+C"
                  aria-label="按键名称"
                  autoFocus={autoFocusField}
                  spellCheck={false}
                />
                {showKeyPreview && <span className="key-preview">{keyPreview}</span>}
              </>
            )}

            {step.type === 'scroll' && (
              <>
                <select
                  className="mini-select"
                  aria-label="滚动方向"
                  value={step.direction ?? 'down'}
                  onChange={(event) =>
                    onUpdate(step.id, { direction: event.target.value as ScrollDirection })
                  }
                >
                  <option value="down">向下</option>
                  <option value="up">向上</option>
                </select>
                <NumInput
                  value={step.amount ?? 1}
                  min={1}
                  max={20}
                  step={1}
                  suffix="格"
                  ariaLabel="滚动格数"
                  onCommit={(value) => onUpdate(step.id, { amount: value })}
                />
              </>
            )}
          </div>
        </div>

        <div className="step-sub">
          <span className="step-wait-label">{isFirst ? '开始前等待' : '与上一步间隔'}</span>
          <NumInput
            value={step.waitMs}
            min={0}
            max={MAX_WAIT_MS}
            step={50}
            suffix="ms"
            ariaLabel="操作间隔（毫秒）"
            onCommit={(value) => onUpdate(step.id, { waitMs: value })}
          />
          <span className="step-cost">动作耗时约 {actionCostMs(step)} ms</span>
        </div>
      </div>

      <div className="step-actions">
        <button
          type="button"
          className="step-act"
          disabled={index === 0}
          onClick={() => onMove(step.id, -1)}
          title="上移步骤"
          aria-label="上移步骤"
        >
          <ChevronUp size={14} />
        </button>
        <button
          type="button"
          className="step-act"
          disabled={index === total - 1}
          onClick={() => onMove(step.id, 1)}
          title="下移步骤"
          aria-label="下移步骤"
        >
          <ChevronDown size={14} />
        </button>
        <button
          type="button"
          className="step-act step-act-danger"
          onClick={() => onRemove(step.id)}
          title="删除步骤"
          aria-label="删除步骤"
        >
          <Trash2 size={14} />
        </button>
      </div>
    </li>
  );
}
