import {
  useEffect,
  useMemo,
  useRef,
  useState,
  type FormEvent,
  type KeyboardEvent as ReactKeyboardEvent,
  type PointerEvent as ReactPointerEvent,
} from 'react';
import {
  AlertTriangle,
  ArrowLeft,
  CheckCircle2,
  FolderClosed,
  Info,
  MousePointer2,
  RotateCcw,
  Save,
  Sparkles,
  Square,
  Timer,
} from 'lucide-react';
import type { Script, ScriptStep, ToastTone } from '../types';
import {
  MAX_RECORDING_MS,
  STEP_TYPE_LABEL,
  actionCostMs,
  calcDuration,
  clamp,
  countKeyboardSteps,
  countMouseSteps,
  countStepKinds,
  formatDateTime,
  formatSeconds,
  formatTimer,
  makeRecordingFileName,
  nextRecordingName,
  recordedKeyFromEvent,
  shrinkStepsToBudget,
  SCRIPT_FOLDER,
  stepStartOffsets,
  stepSummary,
  uid,
} from '../utils';
import { STEP_ICON, STEP_TONE } from '../stepMeta';
import { ConfirmDialog, Modal, useAutoFocus } from '../components/ui';

interface RecordingPageProps {
  scripts: Script[];
  onBack: () => void;
  onSaved: (script: Script) => void;
  pushToast: (message: string, tone?: ToastTone) => void;
}

type Phase = 'idle' | 'recording';
type FinishReason = 'auto' | 'manual';

interface Ripple {
  id: number;
  x: number;
  y: number;
}

interface ReviewData {
  steps: ScriptStep[];
  initialName: string;
  fileName: string;
}

interface DemoPoint {
  px: number;
  py: number;
  vx: number;
  vy: number;
}

export function RecordingPage({ scripts, onBack, onSaved, pushToast }: RecordingPageProps) {
  const [phase, setPhase] = useState<Phase>('idle');
  const [demoMode, setDemoMode] = useState(false);
  const [elapsed, setElapsed] = useState(0);
  const [steps, setSteps] = useState<ScriptStep[]>([]);
  const [ripples, setRipples] = useState<Ripple[]>([]);
  const [fakeCursor, setFakeCursor] = useState<{ x: number; y: number } | null>(null);
  const [formValues, setFormValues] = useState({ name: '', code: '', note: '' });
  const [formSaved, setFormSaved] = useState(false);
  const [review, setReview] = useState<ReviewData | null>(null);
  const [leaveConfirm, setLeaveConfirm] = useState(false);

  const phaseRef = useRef<Phase>('idle');
  const demoModeRef = useRef(false);
  const stepsRef = useRef<ScriptStep[]>([]);
  const startedAtRef = useRef(0);
  const busyUntilRef = useRef(0);
  const activeTextRef = useRef<{ id: string; lastAt: number } | null>(null);
  const lastScrollRef = useRef<{ id: string; lastAt: number } | null>(null);
  const demoTimersRef = useRef<number[]>([]);
  const rippleTimersRef = useRef<number[]>([]);
  const rippleSeqRef = useRef(0);
  const liveBodyRef = useRef<HTMLDivElement>(null);

  const stageRef = useRef<HTMLDivElement>(null);
  const nameInputRef = useRef<HTMLInputElement>(null);
  const codeInputRef = useRef<HTMLInputElement>(null);
  const noteInputRef = useRef<HTMLInputElement>(null);
  const saveBtnRef = useRef<HTMLButtonElement>(null);

  const duration = useMemo(() => calcDuration(steps), [steps]);
  const offsets = useMemo(() => stepStartOffsets(steps), [steps]);
  const counts = useMemo(() => countStepKinds(steps), [steps]);

  const setPhaseBoth = (next: Phase) => {
    phaseRef.current = next;
    setPhase(next);
  };

  const syncSteps = (next: ScriptStep[]) => {
    stepsRef.current = next;
    setSteps(next);
  };

  const elapsedNow = () => Math.max(0, performance.now() - startedAtRef.current);

  const clearDemoTimers = () => {
    demoTimersRef.current.forEach((id) => window.clearTimeout(id));
    demoTimersRef.current = [];
  };

  const clearRippleTimers = () => {
    rippleTimersRef.current.forEach((id) => window.clearTimeout(id));
    rippleTimersRef.current = [];
  };

  const addRipple = (px: number, py: number) => {
    const id = rippleSeqRef.current + 1;
    rippleSeqRef.current = id;
    setRipples((prev) => [...prev.slice(-4), { id, x: px, y: py }]);
    const timer = window.setTimeout(() => {
      setRipples((prev) => prev.filter((item) => item.id !== id));
      rippleTimersRef.current = rippleTimersRef.current.filter((item) => item !== timer);
    }, 650);
    rippleTimersRef.current.push(timer);
  };

  /* -------------------------- recording core -------------------------- */

  const pushStep = (partial: Omit<ScriptStep, 'id' | 'waitMs'>, elapsedAt: number): ScriptStep => {
    const previous = stepsRef.current;
    let waitMs = 0;
    let startAt = elapsedAt;
    if (previous.length > 0) {
      const gap = elapsedAt - busyUntilRef.current;
      if (gap >= 40) {
        waitMs = clamp(Math.round(gap / 10) * 10, 0, 5000);
        startAt = elapsedAt;
      } else {
        waitMs = 40;
        startAt = busyUntilRef.current + 40;
      }
    }
    const step = { id: uid('step'), waitMs, ...partial } as ScriptStep;
    syncSteps([...previous, step]);
    busyUntilRef.current = startAt + actionCostMs(step);
    return step;
  };

  const recordClick = (
    x: number,
    y: number,
    button: 'left' | 'right',
    elapsedAt: number,
  ) => {
    activeTextRef.current = null;
    lastScrollRef.current = null;
    pushStep({ type: 'click', x, y, button }, elapsedAt);
  };

  const recordText = (chunk: string, elapsedAt: number) => {
    lastScrollRef.current = null;
    const active = activeTextRef.current;
    const previous = stepsRef.current;
    const last = previous[previous.length - 1];

    if (active && last && last.id === active.id && elapsedAt - active.lastAt <= 1500) {
      const oldCost = actionCostMs(last);
      const updated: ScriptStep = { ...last, text: `${last.text ?? ''}${chunk}` };
      const newCost = actionCostMs(updated);
      syncSteps(previous.map((item) => (item.id === last.id ? updated : item)));
      busyUntilRef.current += newCost - oldCost;
      activeTextRef.current = { id: active.id, lastAt: elapsedAt };
      return;
    }

    const step = pushStep({ type: 'text', text: chunk }, elapsedAt);
    activeTextRef.current = { id: step.id, lastAt: elapsedAt };
  };

  const eraseText = (elapsedAt: number) => {
    const active = activeTextRef.current;
    const previous = stepsRef.current;
    const last = previous[previous.length - 1];

    if (active && last && last.id === active.id && last.type === 'text') {
      const oldCost = actionCostMs(last);
      const chars = Array.from(last.text ?? '');
      chars.pop();
      const nextText = chars.join('');
      if (nextText.length === 0) {
        syncSteps(previous.slice(0, -1));
        activeTextRef.current = null;
        busyUntilRef.current = Math.min(busyUntilRef.current, elapsedAt);
      } else {
        const updated: ScriptStep = { ...last, text: nextText };
        const newCost = actionCostMs(updated);
        syncSteps(previous.map((item) => (item.id === last.id ? updated : item)));
        busyUntilRef.current = Math.max(elapsedAt, busyUntilRef.current - (oldCost - newCost));
        activeTextRef.current = { id: active.id, lastAt: elapsedAt };
      }
      return;
    }

    activeTextRef.current = null;
    lastScrollRef.current = null;
    pushStep({ type: 'key', key: 'Backspace' }, elapsedAt);
  };

  const recordKey = (key: string, elapsedAt: number) => {
    activeTextRef.current = null;
    lastScrollRef.current = null;
    pushStep({ type: 'key', key }, elapsedAt);
  };

  const recordScroll = (
    direction: 'up' | 'down',
    amount: number,
    elapsedAt: number,
  ) => {
    activeTextRef.current = null;
    const previous = stepsRef.current;
    const last = previous[previous.length - 1];
    const scrollRef = lastScrollRef.current;

    if (
      last &&
      last.type === 'scroll' &&
      last.direction === direction &&
      scrollRef &&
      scrollRef.id === last.id &&
      elapsedAt - scrollRef.lastAt <= 450
    ) {
      const updated: ScriptStep = {
        ...last,
        amount: clamp((last.amount ?? 1) + amount, 1, 30),
      };
      syncSteps(previous.map((item) => (item.id === last.id ? updated : item)));
      lastScrollRef.current = { id: last.id, lastAt: elapsedAt };
      return;
    }

    const step = pushStep(
      { type: 'scroll', direction, amount: clamp(amount, 1, 30) },
      elapsedAt,
    );
    lastScrollRef.current = { id: step.id, lastAt: elapsedAt };
  };

  const finishRecording = (reason: FinishReason) => {
    if (phaseRef.current !== 'recording') return;
    setPhaseBoth('idle');
    setLeaveConfirm(false);
    clearDemoTimers();
    setFakeCursor(null);
    activeTextRef.current = null;
    lastScrollRef.current = null;

    const captured = stepsRef.current.map((step) => ({ ...step }));
    if (captured.length === 0) {
      setElapsed(0);
      pushToast(
        reason === 'auto'
          ? '10 秒内没有捕获到操作，可以再试一次'
          : '还没有录制到操作，点击或输入后再结束',
        'info',
      );
      return;
    }

    const finalSteps = shrinkStepsToBudget(captured, MAX_RECORDING_MS);
    const now = new Date();
    const initialName = nextRecordingName(scripts);
    const fileName = makeRecordingFileName(
      scripts.map((script) => script.fileName),
      now,
    );
    setElapsed(calcDuration(finalSteps));
    setReview({ steps: finalSteps, initialName, fileName });
  };

  const finishRecordingRef = useRef<(reason: FinishReason) => void>(() => {});
  finishRecordingRef.current = finishRecording;

  /* ------------------------------ timers ------------------------------ */

  useEffect(() => {
    if (phase !== 'recording') return;
    const tick = () => {
      if (phaseRef.current !== 'recording') return;
      const current = elapsedNow();
      if (current >= MAX_RECORDING_MS) {
        setElapsed(MAX_RECORDING_MS);
        finishRecordingRef.current('auto');
        return;
      }
      setElapsed(current);
    };
    tick();
    const interval = window.setInterval(tick, 50);
    return () => window.clearInterval(interval);
  }, [phase]);

  useEffect(
    () => () => {
      clearDemoTimers();
      clearRippleTimers();
    },
    [],
  );

  useEffect(() => {
    const body = liveBodyRef.current;
    if (body) body.scrollTop = body.scrollHeight;
  }, [steps]);

  /* ------------------------------ start ------------------------------- */

  const startRecording = (demo: boolean) => {
    clearDemoTimers();
    clearRippleTimers();
    activeTextRef.current = null;
    lastScrollRef.current = null;
    busyUntilRef.current = 0;
    stepsRef.current = [];
    setSteps([]);
    setRipples([]);
    setFakeCursor(null);
    setFormValues({ name: '', code: '', note: '' });
    setFormSaved(false);
    setReview(null);
    setElapsed(0);

    startedAtRef.current = performance.now();
    demoModeRef.current = demo;
    setDemoMode(demo);
    setPhaseBoth('recording');

    window.setTimeout(() => {
      if (phaseRef.current === 'recording') {
        stageRef.current?.focus({ preventScroll: true });
      }
    }, 30);

    if (demo) scheduleDemo();
  };

  const demoPointFor = (el: HTMLElement | null): DemoPoint => {
    const stage = stageRef.current;
    if (!stage) return { px: 0.5, py: 0.5, vx: 960, vy: 540 };
    const stageRect = stage.getBoundingClientRect();
    const rect = el?.getBoundingClientRect();
    const clientX = rect ? rect.left + rect.width / 2 : stageRect.left + stageRect.width * 0.5;
    const clientY = rect ? rect.top + rect.height / 2 : stageRect.top + stageRect.height * 0.62;
    const px = clamp((clientX - stageRect.left) / stageRect.width, 0.02, 0.98);
    const py = clamp((clientY - stageRect.top) / stageRect.height, 0.02, 0.98);
    return {
      px,
      py,
      vx: clamp(Math.round(px * 1920), 0, 1920),
      vy: clamp(Math.round(py * 1080), 0, 1080),
    };
  };

  const scheduleDemo = () => {
    const addDemoTimer = (fn: () => void, delay: number) => {
      const id = window.setTimeout(() => {
        if (phaseRef.current !== 'recording' || !demoModeRef.current) return;
        fn();
      }, delay);
      demoTimersRef.current.push(id);
    };

    const clickTarget = (el: HTMLElement | null, after?: () => void) => {
      const point = demoPointFor(el);
      setFakeCursor({ x: point.px * 100, y: point.py * 100 });
      addRipple(point.px, point.py);
      recordClick(point.vx, point.vy, 'left', elapsedNow());
      after?.();
    };

    const typeInto = (
      field: 'name' | 'code' | 'note',
      text: string,
    ) => {
      const refMap = { name: nameInputRef, code: codeInputRef, note: noteInputRef };
      refMap[field].current?.focus({ preventScroll: true });
      recordText(text, elapsedNow());
      setFormValues((prev) => ({ ...prev, [field]: `${prev[field]}${text}` }));
    };

    // Clicks
    addDemoTimer(() => clickTarget(nameInputRef.current, () => nameInputRef.current?.focus({ preventScroll: true })), 380);
    addDemoTimer(() => typeInto('name', '林晓'), 860);
    addDemoTimer(() => clickTarget(codeInputRef.current, () => codeInputRef.current?.focus({ preventScroll: true })), 1760);
    addDemoTimer(() => typeInto('code', 'A-1024'), 2180);
    addDemoTimer(() => clickTarget(noteInputRef.current, () => noteInputRef.current?.focus({ preventScroll: true })), 3080);
    addDemoTimer(() => typeInto('note', '加急处理'), 3480);
    addDemoTimer(() => clickTarget(saveBtnRef.current, () => setFormSaved(true)), 4480);

    // Scroll
    addDemoTimer(() => {
      setFakeCursor({ x: 56, y: 64 });
      addRipple(0.56, 0.64);
      recordScroll('down', 2, elapsedNow());
    }, 5400);

    // Keyboard sequence
    addDemoTimer(() => clickTarget(noteInputRef.current, () => noteInputRef.current?.focus({ preventScroll: true })), 6220);
    addDemoTimer(() => recordKey('Tab', elapsedNow()), 6920);
    addDemoTimer(() => recordKey('Enter', elapsedNow()), 7520);

    addDemoTimer(() => finishRecordingRef.current('auto'), 8020);
  };

  /* --------------------------- real listeners -------------------------- */

  const handleStagePointerDown = (event: ReactPointerEvent<HTMLDivElement>) => {
    if (phaseRef.current !== 'recording' || demoModeRef.current) return;
    const target = event.target as Element;
    if (target.closest('[data-rec-ignore]')) return;
    if (event.button !== 0 && event.button !== 2) return;

    const stage = stageRef.current;
    if (!stage) return;
    const rect = stage.getBoundingClientRect();
    const px = clamp((event.clientX - rect.left) / rect.width, 0, 1);
    const py = clamp((event.clientY - rect.top) / rect.height, 0, 1);
    const vx = clamp(Math.round(px * 1920), 0, 1920);
    const vy = clamp(Math.round(py * 1080), 0, 1080);

    addRipple(px, py);
    recordClick(vx, vy, event.button === 2 ? 'right' : 'left', elapsedNow());

    if (!target.closest('input, textarea, select, button')) {
      stage.focus({ preventScroll: true });
    }
  };

  const handleStageKeyDown = (event: ReactKeyboardEvent<HTMLDivElement>) => {
    if (phaseRef.current !== 'recording') return;
    const target = event.target as Element;
    if (target.closest('[data-rec-ignore]')) return;
    if (event.nativeEvent.isComposing || event.key === 'Process') return;

    if (event.key === 'Escape') {
      event.preventDefault();
      finishRecording('manual');
      return;
    }
    if (demoModeRef.current) return;

    if (['Control', 'Alt', 'Shift', 'Meta', 'CapsLock', 'AltGraph'].includes(event.key)) {
      return;
    }

    const elapsedAt = elapsedNow();
    const tag = target.tagName;
    const modded = event.ctrlKey || event.metaKey || event.altKey;

    if (modded) {
      event.preventDefault();
      if (event.repeat) return;
      const combo = recordedKeyFromEvent(event.nativeEvent);
      if (combo) recordKey(combo, elapsedAt);
      return;
    }

    if (event.key === 'Backspace') {
      eraseText(elapsedAt);
      return;
    }

    if (event.key === 'Tab') {
      event.preventDefault();
      recordKey('Tab', elapsedAt);
      return;
    }

    if (event.key === 'Enter') {
      event.preventDefault();
      recordKey('Enter', elapsedAt);
      return;
    }

    if (event.key.length === 1) {
      if (event.key === ' ' && tag !== 'INPUT' && tag !== 'TEXTAREA') {
        event.preventDefault();
      }
      recordText(event.key, elapsedAt);
      return;
    }

    const keyName = recordedKeyFromEvent(event.nativeEvent);
    if (keyName) {
      event.preventDefault();
      recordKey(keyName, elapsedAt);
    }
  };

  useEffect(() => {
    const stage = stageRef.current;
    if (!stage || phase !== 'recording') return;

    const onWheel = (event: WheelEvent) => {
      if (phaseRef.current !== 'recording') return;
      const target = event.target as Element | null;
      if (target?.closest('[data-rec-ignore]')) return;
      event.preventDefault();
      if (demoModeRef.current) return;
      if (Math.abs(event.deltaY) < 1) return;
      const direction: 'up' | 'down' = event.deltaY < 0 ? 'up' : 'down';
      const amount = clamp(Math.round(Math.abs(event.deltaY) / 100) || 1, 1, 5);
      recordScroll(direction, amount, elapsedNow());
    };

    stage.addEventListener('wheel', onWheel, { passive: false });
    return () => stage.removeEventListener('wheel', onWheel);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [phase]);

  /* ------------------------------ actions ----------------------------- */

  const handleBack = () => {
    if (phaseRef.current === 'recording') {
      setLeaveConfirm(true);
      return;
    }
    onBack();
  };

  const discardAndLeave = () => {
    clearDemoTimers();
    setLeaveConfirm(false);
    setPhaseBoth('idle');
    onBack();
  };

  const cancelReview = () => {
    setReview(null);
    stepsRef.current = [];
    setSteps([]);
    setRipples([]);
    setFakeCursor(null);
    setElapsed(0);
    setFormValues({ name: '', code: '', note: '' });
    setFormSaved(false);
    pushToast('已放弃本次录制', 'info');
  };

  const saveReview = (name: string) => {
    if (!review) return;
    const now = Date.now();
    const script: Script = {
      id: uid('script'),
      name,
      description: `录制的键鼠操作 · ${formatDateTime(now)}`,
      fileName: review.fileName,
      steps: review.steps,
      shortcut: null,
      createdAt: now,
      updatedAt: now,
      runCount: 0,
      sample: false,
    };
    onSaved(script);
  };

  const remaining = Math.max(0, MAX_RECORDING_MS - elapsed);
  const progress = clamp(elapsed / MAX_RECORDING_MS, 0, 1);
  const isRecording = phase === 'recording';
  const isUrgent = isRecording && remaining <= 3000;

  return (
    <main className="page page-record">
      <div className="record-inner">
        <div className="record-head">
          <div className="record-head-left">
            <button type="button" className="back-link" onClick={handleBack}>
              <ArrowLeft size={14} />
              脚本列表
            </button>
            <span className="record-head-sep" />
            <div>
              <div className="eyebrow">
                <span className="eyebrow-mark" />
                NEW RECORDING
              </div>
              <h1 className="record-title">新建录制</h1>
            </div>
          </div>
          <div className="record-head-right">
            <span className="head-pill">
              <Timer size={14} />
              单次最长 10 秒
            </span>
            <span className="head-pill head-pill-soft">到时自动停止</span>
          </div>
        </div>

        <div className="studio">
          <section
            ref={stageRef}
            className={`stage ${isRecording ? 'is-recording' : ''} ${
              isRecording && demoMode ? 'is-demo' : ''
            }`}
            tabIndex={isRecording ? 0 : -1}
            onPointerDown={handleStagePointerDown}
            onKeyDown={handleStageKeyDown}
            onContextMenu={(event) => {
              if (phaseRef.current === 'recording') event.preventDefault();
            }}
            aria-label="录制捕获区"
          >
            <div className="stage-grid" aria-hidden="true" />
            <div className="stage-glow" aria-hidden="true" />

            <div className={`stage-idle ${isRecording ? 'is-hidden' : ''}`}>
              <span className="stage-eyebrow">CAPTURE STAGE · 捕获区</span>
              <div className="orb-wrap">
                <span className="orb-ring orb-ring-1" />
                <span className="orb-ring orb-ring-2" />
                <button
                  type="button"
                  className="rec-orb"
                  onClick={() => startRecording(false)}
                  aria-label="开始录制"
                  title="开始录制"
                >
                  <span className="rec-orb-core" />
                </button>
              </div>
              <h2 className="stage-title">准备好了就开始录制</h2>
              <p className="stage-copy">
                捕获区里的点击、滚动与键盘输入都会被按顺序记下来。单次最长 10 秒，倒计时结束自动停止。
              </p>
              <div className="stage-actions">
                <button
                  type="button"
                  className="btn btn-accent btn-lg"
                  onClick={() => startRecording(false)}
                >
                  <span className="rec-dot rec-dot-light" />
                  开始录制
                </button>
                <button
                  type="button"
                  className="btn btn-stage-ghost btn-lg"
                  onClick={() => startRecording(true)}
                >
                  <Sparkles size={15} />
                  自动演示一次
                </button>
              </div>
              <span className="stage-footnote">演示模式会用模拟操作展示完整录制流程</span>
            </div>

            <div className="mock-window" aria-hidden={!isRecording || undefined}>
              <div className="mock-titlebar">
                <div className="mock-dots" aria-hidden="true">
                  <i />
                  <i />
                  <i />
                </div>
                <span className="mock-title">客户信息录入</span>
                <span className={`mock-saved ${formSaved ? 'is-visible' : ''}`}>
                  <CheckCircle2 size={12} />
                  已提交
                </span>
              </div>
              <div className="mock-body">
                <div className="mock-field">
                  <label htmlFor="mock-name">客户姓名</label>
                  <input
                    id="mock-name"
                    ref={nameInputRef}
                    value={formValues.name}
                    onChange={(event) =>
                      setFormValues((prev) => ({ ...prev, name: event.target.value }))
                    }
                    placeholder="请输入姓名"
                    autoComplete="off"
                    tabIndex={isRecording ? 0 : -1}
                  />
                </div>
                <div className="mock-field">
                  <label htmlFor="mock-code">客户编号</label>
                  <input
                    id="mock-code"
                    ref={codeInputRef}
                    value={formValues.code}
                    onChange={(event) =>
                      setFormValues((prev) => ({ ...prev, code: event.target.value }))
                    }
                    placeholder="如 A-1024"
                    autoComplete="off"
                    tabIndex={isRecording ? 0 : -1}
                  />
                </div>
                <div className="mock-field">
                  <label htmlFor="mock-note">备注</label>
                  <input
                    id="mock-note"
                    ref={noteInputRef}
                    value={formValues.note}
                    onChange={(event) =>
                      setFormValues((prev) => ({ ...prev, note: event.target.value }))
                    }
                    placeholder="选填"
                    autoComplete="off"
                    tabIndex={isRecording ? 0 : -1}
                  />
                </div>
                <div className="mock-actions">
                  <button
                    id="mock-save"
                    ref={saveBtnRef}
                    type="button"
                    className="btn btn-ink mock-btn"
                    onClick={() => setFormSaved(true)}
                    tabIndex={isRecording ? 0 : -1}
                  >
                    保存
                  </button>
                  <button
                    type="button"
                    className="btn btn-secondary mock-btn"
                    onClick={() => {
                      setFormValues({ name: '', code: '', note: '' });
                      setFormSaved(false);
                    }}
                    tabIndex={isRecording ? 0 : -1}
                  >
                    <RotateCcw size={13} />
                    重置
                  </button>
                </div>
              </div>
            </div>

            {ripples.map((ripple) => (
              <span
                key={ripple.id}
                className="stage-ripple"
                style={{ left: `${ripple.x * 100}%`, top: `${ripple.y * 100}%` }}
                aria-hidden="true"
              />
            ))}

            {fakeCursor && isRecording && (
              <span
                className="demo-cursor"
                style={{ left: `${fakeCursor.x}%`, top: `${fakeCursor.y}%` }}
                aria-hidden="true"
              >
                <MousePointer2 size={22} fill="#FFFDF8" stroke="#1B1C19" strokeWidth={1.7} />
              </span>
            )}

            <div className="stage-hud" aria-hidden={!isRecording}>
              <div className="hud-left">
                <span className="rec-pill">
                  <i />
                  {demoMode && isRecording ? 'DEMO' : 'REC'}
                </span>
                <span className={`hud-timer ${isUrgent ? 'is-urgent' : ''}`}>
                  {formatTimer(elapsed)}
                </span>
                <span className="hud-limit">/ 00:10.0</span>
              </div>
              <div className="hud-right">
                {isUrgent && <span className="hud-urgent">即将自动停止</span>}
                <span className="hud-remaining">剩余 {formatSeconds(remaining)} 秒</span>
                <button
                  type="button"
                  className="btn btn-stop"
                  data-rec-ignore
                  tabIndex={isRecording ? 0 : -1}
                  onPointerDown={(event) => event.stopPropagation()}
                  onClick={() => finishRecording('manual')}
                >
                  <Square size={11} fill="currentColor" />
                  结束录制
                </button>
              </div>
            </div>

            <div className="stage-progress" aria-hidden="true">
              <span style={{ width: `${progress * 100}%` }} />
            </div>

            <div className={`stage-tip ${isRecording ? '' : 'is-hidden'}`}>
              <span>点击 · 输入 · 滚动都会被记录</span>
              <i />
              <span>Esc 提前结束</span>
            </div>
          </section>

          <aside className="live-panel" aria-label="实时步骤">
            <div className="live-head">
              <div className="live-title">
                <span className="live-title-icon">
                  <Timer size={15} />
                </span>
                <h2>实时步骤</h2>
                <span className="live-count">{steps.length} 步</span>
              </div>
              <span className={`live-status ${isRecording ? 'is-live' : ''}`}>
                <i />
                {isRecording ? (demoMode ? '演示录制中' : '录制中') : '待机'}
              </span>
            </div>

            <div className="live-body" ref={liveBodyRef}>
              {steps.length === 0 ? (
                isRecording ? (
                  <div className="live-waiting">
                    <span className="waiting-rings" aria-hidden="true">
                      <i />
                      <i />
                      <i />
                    </span>
                    <strong>等待第一个操作…</strong>
                    <span>在左侧捕获区点击或输入</span>
                  </div>
                ) : (
                  <div className="live-rules">
                    <div className="rules-eyebrow">如何录制</div>
                    <ul>
                      <li>
                        <span className="rule-icon tone-accent">
                          <MousePointer2 size={14} />
                        </span>
                        <div>
                          <strong>鼠标点击</strong>
                          <span>在捕获区点击任意位置，记录为桌面坐标</span>
                        </div>
                      </li>
                      <li>
                        <span className="rule-icon tone-blue">
                          <STEP_ICON.text size={14} />
                        </span>
                        <div>
                          <strong>键盘输入</strong>
                          <span>连续文字自动合并，Enter、Tab 与组合键单独成步</span>
                        </div>
                      </li>
                      <li>
                        <span className="rule-icon tone-green">
                          <STEP_ICON.scroll size={14} />
                        </span>
                        <div>
                          <strong>滚轮滚动</strong>
                          <span>连续滚动会合并为一条滚轮步骤</span>
                        </div>
                      </li>
                    </ul>
                    <p className="rules-note">
                      <Info size={13} />
                      只记录点击坐标、滚轮与键盘操作，不记录鼠标移动轨迹。最长 10 秒，到时自动停止。
                    </p>
                  </div>
                )
              ) : (
                <ol className="live-steps">
                  {steps.map((step, index) => {
                    const Icon = STEP_ICON[step.type];
                    const tone = STEP_TONE[step.type];
                    return (
                      <li key={step.id} className="live-step">
                        <span className="live-step-index">
                          {String(index + 1).padStart(2, '0')}
                        </span>
                        <span className={`live-step-icon tone-${tone}`}>
                          <Icon size={14} />
                        </span>
                        <div className="live-step-main">
                          <span className="live-step-title">{stepSummary(step)}</span>
                          <span className="live-step-sub">
                            {STEP_TYPE_LABEL[step.type]}
                            <i />
                            间隔 {formatSeconds(step.waitMs)} 秒
                            <i />
                            动作 {formatSeconds(actionCostMs(step))} 秒
                          </span>
                        </div>
                        <span className="live-step-time">{formatSeconds(offsets[index])}s</span>
                      </li>
                    );
                  })}
                </ol>
              )}
            </div>

            <div className="live-foot">
              <span>
                已录制 <b>{formatSeconds(duration)}</b> / 10.0 秒
              </span>
              <span className="live-foot-counts">
                鼠标 {counts.click + counts.scroll} · 键盘 {counts.text + counts.key}
              </span>
            </div>
          </aside>
        </div>
      </div>

      {review && (
        <SaveReviewModal
          review={review}
          onCancel={cancelReview}
          onSave={(name) => saveReview(name)}
        />
      )}

      {leaveConfirm && (
        <ConfirmDialog
          title="正在录制中，确定返回吗？"
          description="返回脚本列表会丢弃当前已经捕获的步骤，且不会生成脚本文件。"
          confirmLabel="丢弃并返回"
          cancelLabel="继续录制"
          tone="danger"
          onConfirm={discardAndLeave}
          onCancel={() => setLeaveConfirm(false)}
        />
      )}
    </main>
  );
}

/* ------------------------------------------------------------------ */
/* Save review dialog                                                  */
/* ------------------------------------------------------------------ */

interface SaveReviewModalProps {
  review: ReviewData;
  onCancel: () => void;
  onSave: (name: string) => void;
}

function SaveReviewModal({ review, onCancel, onSave }: SaveReviewModalProps) {
  const [name, setName] = useState(review.initialName);
  const [error, setError] = useState<string | null>(null);
  const inputRef = useAutoFocus<HTMLInputElement>(true);

  const duration = calcDuration(review.steps);
  const mouseCount = countMouseSteps(review.steps);
  const keyboardCount = countKeyboardSteps(review.steps);
  const kinds = countStepKinds(review.steps);

  const submit = (event: FormEvent) => {
    event.preventDefault();
    const trimmed = name.trim();
    if (!trimmed) {
      setError('请填写脚本名称，保存后仍可在列表中重命名。');
      inputRef.current?.focus();
      return;
    }
    onSave(trimmed);
  };

  return (
    <Modal width={516} closeOnBackdrop={false} closeOnEscape={false} labelledBy="review-title">
      <div className="review-head">
        <div className="review-icon">
          <CheckCircle2 size={22} />
        </div>
        <div>
          <h3 id="review-title" className="modal-title">
            录制完成，保存为本地脚本
          </h3>
          <p className="modal-sub">
            倒计时结束或手动停止后，已捕获的 {review.steps.length} 个步骤会整理为一份可回放的脚本。
          </p>
        </div>
      </div>

      <div className="review-stats">
        <div className="review-stat">
          <span>录制时长</span>
          <strong>
            {formatSeconds(duration)}
            <em>秒</em>
          </strong>
        </div>
        <div className="review-stat">
          <span>操作步骤</span>
          <strong>
            {review.steps.length}
            <em>步</em>
          </strong>
        </div>
        <div className="review-stat">
          <span>操作构成</span>
          <strong className="review-stat-mix">
            鼠标 {mouseCount}
            <em>·</em>
            键盘 {keyboardCount}
          </strong>
          <small>
            点击 {kinds.click} · 文本 {kinds.text} · 按键 {kinds.key} · 滚轮 {kinds.scroll}
          </small>
        </div>
      </div>

      <form onSubmit={submit}>
        <label className="field-label" htmlFor="review-name">
          脚本名称
        </label>
        <input
          id="review-name"
          ref={inputRef}
          className={`text-input ${error ? 'has-error' : ''}`}
          value={name}
          maxLength={28}
          onChange={(event) => {
            setName(event.target.value);
            if (error) setError(null);
          }}
          placeholder="给脚本起一个容易识别的名字"
          autoComplete="off"
        />
        {error && (
          <div className="field-error" role="alert">
            <AlertTriangle size={14} />
            <span>{error}</span>
          </div>
        )}

        <div className="file-preview">
          <div className="file-preview-head">
            <span>将生成本地脚本文件</span>
            <span className="file-ext">.mhxy.json</span>
          </div>
          <div className="file-preview-path">
            <FolderClosed size={14} />
            <span className="file-dir">{SCRIPT_FOLDER}/</span>
            <strong>{review.fileName}</strong>
          </div>
        </div>

        <p className="review-note">
          <Info size={14} />
          保存后可在脚本列表中设置快捷键，或进入编辑页手动修改步骤、一键调整操作间隔。
        </p>

        <div className="modal-actions modal-actions-split">
          <button type="button" className="btn btn-ghost" onClick={onCancel}>
            放弃录制
          </button>
          <button type="submit" className="btn btn-accent">
            <Save size={15} />
            保存并生成文件
          </button>
        </div>
      </form>
    </Modal>
  );
}
