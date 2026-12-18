import { useEffect, useMemo, useRef, useState } from 'react';
import { Check, Square } from 'lucide-react';
import type { PlaybackInfo } from '../types';
import {
  actionCostMs,
  clamp,
  formatSeconds,
  stepStartOffsets,
  stepSummary,
} from '../utils';
import { Keycaps } from './ui';

interface PlaybackDockProps {
  playback: PlaybackInfo;
  onDone: (id: number) => void;
  onStop: (id: number) => void;
  onDismiss: (id: number) => void;
}

export function PlaybackDock({ playback, onDone, onStop, onDismiss }: PlaybackDockProps) {
  const { id, phase, steps, totalMs, scriptName, trigger, shortcut } = playback;
  const [elapsed, setElapsed] = useState(0);
  const doneSentRef = useRef(false);

  const offsets = useMemo(() => stepStartOffsets(steps), [steps]);

  useEffect(() => {
    setElapsed(0);
    doneSentRef.current = false;
    if (phase !== 'playing') return;

    const startedAt = performance.now();
    let raf = 0;
    const tick = (now: number) => {
      const next = Math.min(totalMs, now - startedAt);
      setElapsed(next);
      if (next >= totalMs) {
        if (!doneSentRef.current) {
          doneSentRef.current = true;
          onDone(id);
        }
        return;
      }
      raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
    // Phase change to "done" is intentionally excluded so the elapsed clock does not restart.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id, totalMs]);

  useEffect(() => {
    if (phase !== 'done') return;
    setElapsed(totalMs);
    const timer = window.setTimeout(() => onDismiss(id), 2800);
    return () => window.clearTimeout(timer);
  }, [id, onDismiss, phase, totalMs]);

  const safeTotal = Math.max(1, totalMs);
  const progress = clamp(elapsed / safeTotal, 0, 1);

  let currentIndex = 0;
  for (let i = 0; i < offsets.length; i += 1) {
    if (offsets[i] <= elapsed) currentIndex = i;
  }
  currentIndex = clamp(currentIndex, 0, Math.max(0, steps.length - 1));
  const currentStep = steps[currentIndex];
  const stepProgress = currentStep
    ? clamp((elapsed - offsets[currentIndex]) / Math.max(1, currentStep.waitMs + actionCostMs(currentStep)), 0, 1)
    : 0;

  return (
    <div className={`playback-dock ${phase === 'done' ? 'is-done' : ''}`} role="status" aria-live="polite">
      <div className="playback-progress">
        <span style={{ width: `${progress * 100}%` }} />
      </div>

      <div className="playback-icon" aria-hidden="true">
        {phase === 'done' ? (
          <Check size={18} strokeWidth={2.6} />
        ) : (
          <span className="equalizer">
            <i />
            <i />
            <i />
          </span>
        )}
      </div>

      <div className="playback-main">
        <div className="playback-title-row">
          <span className="playback-kicker">{phase === 'done' ? '执行完成' : '正在执行'}</span>
          <strong className="playback-name">{scriptName}</strong>
          {trigger === 'shortcut' && shortcut ? (
            <span className="playback-trigger">
              <Keycaps combo={shortcut} className="keycaps-dark" />
            </span>
          ) : (
            <span className="playback-trigger playback-trigger-plain">手动触发</span>
          )}
        </div>
        <div className="playback-step">
          {phase === 'done' || !currentStep ? (
            <span>
              共 {steps.length} 步，全部操作已执行完毕
            </span>
          ) : (
            <>
              <span className="playback-step-index">
                步骤 {currentIndex + 1}/{steps.length}
              </span>
              <span className="playback-step-text">{stepSummary(currentStep)}</span>
              <span className="playback-step-dots" aria-hidden="true">
                {[0, 1, 2].map((dot) => (
                  <i key={dot} className={stepProgress > dot / 3 ? 'on' : ''} />
                ))}
              </span>
            </>
          )}
        </div>
      </div>

      <div className="playback-right">
        <span className="playback-time">
          {formatSeconds(elapsed)}
          <i>/</i>
          {formatSeconds(totalMs)} 秒
        </span>
        {phase === 'playing' ? (
          <button type="button" className="dock-btn" onClick={() => onStop(id)}>
            <Square size={10} fill="currentColor" />
            停止
          </button>
        ) : (
          <button type="button" className="dock-btn" onClick={() => onDismiss(id)}>
            关闭
          </button>
        )}
      </div>
    </div>
  );
}
