import type {
  ClickButton,
  Script,
  ScriptStep,
  StepType,
} from './types';

export const MAX_RECORDING_MS = 10_000;
export const MAX_WAIT_MS = 5_000;
export const SCRIPT_FOLDER = '~/MhxyHelper/scripts';

export const IS_MAC =
  typeof navigator !== 'undefined' &&
  /Mac|iPhone|iPad|iPod/i.test(
    (navigator as Navigator & { userAgentData?: { platform?: string } }).userAgentData?.platform ||
      navigator.platform ||
      navigator.userAgent,
  );

export function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

export function uid(prefix = 'id'): string {
  return `${prefix}-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 7)}`;
}

/* ------------------------------------------------------------------ */
/* Timing                                                              */
/* ------------------------------------------------------------------ */

export function actionCostMs(step: ScriptStep): number {
  switch (step.type) {
    case 'click':
      return step.button === 'double' ? 160 : 110;
    case 'key':
      return 90;
    case 'scroll':
      return 180;
    case 'text':
      return Math.min(1_200, 180 + Array.from(step.text ?? '').length * 45);
    default:
      return 0;
  }
}

export function calcDuration(steps: ScriptStep[]): number {
  return steps.reduce((total, step) => total + step.waitMs + actionCostMs(step), 0);
}

/** Start offset of each step inside a playback timeline (ms). */
export function stepStartOffsets(steps: ScriptStep[]): number[] {
  let cursor = 0;
  return steps.map((step) => {
    cursor += step.waitMs;
    const start = cursor;
    cursor += actionCostMs(step);
    return start;
  });
}

export function formatSeconds(ms: number): string {
  return (ms / 1000).toFixed(1);
}

export function formatDuration(ms: number): string {
  return `${formatSeconds(ms)} 秒`;
}

export function formatTimer(ms: number): string {
  const totalTenths = Math.floor(clamp(ms, 0, 59_999) / 100);
  const minutes = Math.floor(totalTenths / 600);
  const seconds = Math.floor((totalTenths % 600) / 10);
  const tenths = totalTenths % 10;
  return `${String(minutes).padStart(2, '0')}:${String(seconds).padStart(2, '0')}.${tenths}`;
}

export function relativeTime(ts: number | undefined, now = Date.now()): string {
  if (!ts) return '尚未执行';
  const diff = Math.max(0, now - ts);
  const minute = 60_000;
  const hour = 60 * minute;
  const day = 24 * hour;
  if (diff < minute) return '刚刚';
  if (diff < hour) return `${Math.floor(diff / minute)} 分钟前`;
  if (diff < day) return `${Math.floor(diff / hour)} 小时前`;
  if (diff < 2 * day) return '昨天';
  return `${Math.floor(diff / day)} 天前`;
}

export function formatDateTime(ts: number): string {
  const d = new Date(ts);
  const hh = String(d.getHours()).padStart(2, '0');
  const mm = String(d.getMinutes()).padStart(2, '0');
  return `${d.getMonth() + 1}月${d.getDate()}日 ${hh}:${mm}`;
}

export function formatClock(ts: number): string {
  const d = new Date(ts);
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
}

/** Reduce pauses from the end so a recorded script fits inside the capture budget. */
export function shrinkStepsToBudget(steps: ScriptStep[], budgetMs: number): ScriptStep[] {
  const copy = steps.map((step) => ({ ...step }));
  let overflow = calcDuration(copy) - budgetMs;
  for (let i = copy.length - 1; i >= 1 && overflow > 0; i -= 1) {
    const cut = Math.min(copy[i].waitMs, overflow);
    copy[i].waitMs -= cut;
    overflow -= cut;
  }
  return copy;
}

/* ------------------------------------------------------------------ */
/* Shortcuts                                                           */
/* ------------------------------------------------------------------ */

const MODIFIER_TOKENS = ['Ctrl', 'Alt', 'Shift', 'Meta'] as const;

const KEY_LABELS: Record<string, string> = {
  Space: 'Space',
  Enter: 'Enter',
  Backspace: 'Backspace',
  Delete: 'Delete',
  ArrowUp: '↑',
  ArrowDown: '↓',
  ArrowLeft: '←',
  ArrowRight: '→',
  Home: 'Home',
  End: 'End',
  PageUp: 'PageUp',
  PageDown: 'PageDown',
  Insert: 'Insert',
  Comma: ',',
  Period: '.',
  Slash: '/',
  Semicolon: ';',
  Quote: "'",
  BracketLeft: '[',
  BracketRight: ']',
  Backslash: '\\',
  Minus: '-',
  Equal: '=',
  Backquote: '`',
};

const CODE_TO_KEY: Record<string, string> = {
  Space: 'Space',
  Enter: 'Enter',
  NumpadEnter: 'Enter',
  Backspace: 'Backspace',
  Delete: 'Delete',
  ArrowUp: 'ArrowUp',
  ArrowDown: 'ArrowDown',
  ArrowLeft: 'ArrowLeft',
  ArrowRight: 'ArrowRight',
  Home: 'Home',
  End: 'End',
  PageUp: 'PageUp',
  PageDown: 'PageDown',
  Insert: 'Insert',
  Comma: 'Comma',
  Period: 'Period',
  Slash: 'Slash',
  Semicolon: 'Semicolon',
  Quote: 'Quote',
  BracketLeft: 'BracketLeft',
  BracketRight: 'BracketRight',
  Backslash: 'Backslash',
  Minus: 'Minus',
  Equal: 'Equal',
  Backquote: 'Backquote',
};

/** Platform-neutral primary key id for a keyboard event (based on physical key). */
export function primaryKeyFromEvent(e: Pick<KeyboardEvent, 'code' | 'key'>): string | null {
  const code = e.code || '';
  if (/^Key[A-Z]$/.test(code)) return code.slice(3);
  if (/^Digit[0-9]$/.test(code)) return code.slice(5);
  if (/^Numpad[0-9]$/.test(code)) return code.slice(6);
  if (/^F([1-9]|1[0-2])$/.test(code)) return code;
  if (code === 'Tab') return null;
  if (CODE_TO_KEY[code]) return CODE_TO_KEY[code];
  if (!code && /^[a-zA-Z0-9]$/.test(e.key)) return e.key.toUpperCase();
  return null;
}

export function canonicalComboFromEvent(e: KeyboardEvent): string | null {
  const primary = primaryKeyFromEvent(e);
  if (!primary) return null;
  const tokens: string[] = [];
  if (e.ctrlKey) tokens.push('Ctrl');
  if (e.altKey) tokens.push('Alt');
  if (e.shiftKey) tokens.push('Shift');
  if (e.metaKey) tokens.push('Meta');
  tokens.push(primary);
  return tokens.join('+');
}

export function isShortcutComboAllowed(combo: string): boolean {
  const tokens = combo.split('+');
  const primary = tokens[tokens.length - 1];
  if (/^F([1-9]|1[0-2])$/.test(primary)) return true;
  return tokens.some((token) => token === 'Ctrl' || token === 'Alt' || token === 'Meta');
}

export function shortcutTokens(combo: string): string[] {
  return combo.split('+').filter(Boolean);
}

function keyTokenLabel(token: string): string {
  return KEY_LABELS[token] ?? token;
}

export function shortcutTokenLabel(token: string): string {
  if (token === 'Meta') return IS_MAC ? '⌘' : 'Win';
  if ((MODIFIER_TOKENS as readonly string[]).includes(token)) return token;
  return keyTokenLabel(token);
}

export function formatShortcut(combo: string | null | undefined): string {
  if (!combo) return '未设置';
  return shortcutTokens(combo).map(shortcutTokenLabel).join(' + ');
}

/** Readable label for a recorded key step, e.g. "Ctrl+C" -> "Ctrl + C". */
export function formatKeyLabel(key: string | undefined): string {
  if (!key) return '—';
  if (key.includes('+')) {
    return shortcutTokens(key).map(shortcutTokenLabel).join(' + ');
  }
  return keyTokenLabel(key);
}

/** Canonical key-combo string for a keydown event that is recorded as a key step. */
export function recordedKeyFromEvent(e: KeyboardEvent): string | null {
  const primary = primaryKeyFromEvent(e);
  if (!primary) return null;
  const tokens: string[] = [];
  if (e.ctrlKey) tokens.push('Ctrl');
  if (e.altKey) tokens.push('Alt');
  if (e.shiftKey) tokens.push('Shift');
  if (e.metaKey) tokens.push('Meta');
  tokens.push(primary);
  return tokens.join('+');
}

/* ------------------------------------------------------------------ */
/* Step text                                                           */
/* ------------------------------------------------------------------ */

export const STEP_TYPE_LABEL: Record<StepType, string> = {
  click: '鼠标点击',
  text: '键盘输入',
  key: '按键',
  scroll: '滚轮滚动',
};

export const CLICK_BUTTON_LABEL: Record<ClickButton, string> = {
  left: '左键',
  right: '右键',
  double: '双击',
};

export function stepSummary(step: ScriptStep): string {
  switch (step.type) {
    case 'click': {
      const button = step.button ?? 'left';
      const coords = `(${step.x ?? 0}, ${step.y ?? 0})`;
      if (button === 'double') return `双击 ${coords}`;
      return `${CLICK_BUTTON_LABEL[button]}点击 ${coords}`;
    }
    case 'text':
      return `输入文本「${step.text ?? ''}」`;
    case 'key':
      return `按下 ${formatKeyLabel(step.key)}`;
    case 'scroll':
      return `${step.direction === 'up' ? '向上' : '向下'}滚动 ${step.amount ?? 1} 格`;
    default:
      return '';
  }
}

export interface StepCounts {
  click: number;
  text: number;
  key: number;
  scroll: number;
}

export function countStepKinds(steps: ScriptStep[]): StepCounts {
  const counts: StepCounts = { click: 0, text: 0, key: 0, scroll: 0 };
  steps.forEach((step) => {
    counts[step.type] += 1;
  });
  return counts;
}

export function countMouseSteps(steps: ScriptStep[]): number {
  return steps.filter((step) => step.type === 'click' || step.type === 'scroll').length;
}

export function countKeyboardSteps(steps: ScriptStep[]): number {
  return steps.filter((step) => step.type === 'text' || step.type === 'key').length;
}

/* ------------------------------------------------------------------ */
/* Files                                                               */
/* ------------------------------------------------------------------ */

export function scriptFilePath(fileName: string): string {
  return `${SCRIPT_FOLDER}/${fileName}`;
}

export function buildExportPayload(script: Script) {
  return {
    format: 'mhxyhelper.script',
    version: 1,
    name: script.name,
    createdAt: new Date(script.createdAt).toISOString(),
    updatedAt: new Date(script.updatedAt).toISOString(),
    durationMs: calcDuration(script.steps),
    shortcut: script.shortcut,
    steps: script.steps.map((step) => {
      const { id: _id, ...rest } = step;
      return rest;
    }),
  };
}

export function downloadScriptFile(script: Script): void {
  try {
    const content = JSON.stringify(buildExportPayload(script), null, 2);
    const blob = new Blob([content], { type: 'application/json;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const anchor = document.createElement('a');
    anchor.href = url;
    anchor.download = script.fileName;
    anchor.rel = 'noopener';
    document.body.appendChild(anchor);
    anchor.click();
    anchor.remove();
    window.setTimeout(() => URL.revokeObjectURL(url), 1_500);
  } catch {
    // Download is a best-effort convenience in the prototype; local storage still holds the script.
  }
}

export function nextRecordingName(scripts: Script[]): string {
  const used = new Set(scripts.map((script) => script.name));
  for (let i = 1; i < 1000; i += 1) {
    const candidate = `新建录制 ${String(i).padStart(2, '0')}`;
    if (!used.has(candidate)) return candidate;
  }
  return `新建录制 ${Date.now().toString().slice(-4)}`;
}

export function makeRecordingFileName(existing: string[], now = new Date()): string {
  const mmdd = `${String(now.getMonth() + 1).padStart(2, '0')}${String(now.getDate()).padStart(2, '0')}`;
  const hhmm = `${String(now.getHours()).padStart(2, '0')}${String(now.getMinutes()).padStart(2, '0')}`;
  const base = `record-${mmdd}-${hhmm}`;
  let candidate = `${base}.mhxy.json`;
  let index = 2;
  while (existing.includes(candidate)) {
    candidate = `${base}-${index}.mhxy.json`;
    index += 1;
  }
  return candidate;
}

export function waitKeyOptions(): string[] {
  return [
    'Enter',
    'Tab',
    'Space',
    'Backspace',
    'Delete',
    'Escape',
    'ArrowUp',
    'ArrowDown',
    'ArrowLeft',
    'ArrowRight',
    'Home',
    'End',
    'PageUp',
    'PageDown',
    'Ctrl+A',
    'Ctrl+C',
    'Ctrl+V',
    'Ctrl+X',
    'Ctrl+Z',
    'Ctrl+S',
    'Ctrl+Enter',
  ];
}
