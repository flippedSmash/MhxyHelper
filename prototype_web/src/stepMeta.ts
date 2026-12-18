import {
  KeyRound,
  MousePointerClick,
  ScrollText,
  Type,
  type LucideIcon,
} from 'lucide-react';
import type { Script, ScriptStep, StepType } from './types';

export type Tone = 'accent' | 'blue' | 'amber' | 'green';

export const TONES_BY_INDEX: Tone[] = ['accent', 'blue', 'amber', 'green'];

export const STEP_ICON: Record<StepType, LucideIcon> = {
  click: MousePointerClick,
  text: Type,
  key: KeyRound,
  scroll: ScrollText,
};

export const STEP_TONE: Record<StepType, Tone> = {
  click: 'accent',
  text: 'blue',
  key: 'amber',
  scroll: 'green',
};

export function scriptPrimaryType(steps: ScriptStep[]): StepType {
  const counts: Record<StepType, number> = { click: 0, text: 0, key: 0, scroll: 0 };
  steps.forEach((step) => {
    counts[step.type] += 1;
  });
  const order: StepType[] = ['click', 'text', 'key', 'scroll'];
  let winner: StepType = 'click';
  order.forEach((type) => {
    if (counts[type] > counts[winner]) winner = type;
  });
  return winner;
}

export function toneForScript(_script: Script, index: number): Tone {
  return TONES_BY_INDEX[index % TONES_BY_INDEX.length];
}
