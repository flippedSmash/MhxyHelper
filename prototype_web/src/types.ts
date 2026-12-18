export type StepType = 'click' | 'text' | 'key' | 'scroll';
export type ClickButton = 'left' | 'right' | 'double';
export type ScrollDirection = 'up' | 'down';

export interface ScriptStep {
  id: string;
  type: StepType;
  /** Pause before this action starts. For the first step this is a lead-in delay. */
  waitMs: number;
  x?: number;
  y?: number;
  button?: ClickButton;
  text?: string;
  key?: string;
  direction?: ScrollDirection;
  amount?: number;
}

export interface Script {
  id: string;
  name: string;
  description: string;
  fileName: string;
  steps: ScriptStep[];
  shortcut: string | null;
  createdAt: number;
  updatedAt: number;
  lastRunAt?: number;
  runCount: number;
  sample?: boolean;
}

export type View =
  | { page: 'home' }
  | { page: 'list' }
  | { page: 'record' }
  | { page: 'editor'; scriptId: string };

export type PlaybackTrigger = 'click' | 'shortcut';

export interface PlaybackInfo {
  id: number;
  scriptId: string;
  scriptName: string;
  steps: ScriptStep[];
  totalMs: number;
  trigger: PlaybackTrigger;
  shortcut: string | null;
  phase: 'playing' | 'done';
}

export type ToastTone = 'success' | 'info' | 'error';

export interface ToastItem {
  id: number;
  message: string;
  tone: ToastTone;
}
