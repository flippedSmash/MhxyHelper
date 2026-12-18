import type { Script, ScriptStep } from './types';

function step(
  id: string,
  waitMs: number,
  rest: Omit<ScriptStep, 'id' | 'waitMs'>,
): ScriptStep {
  return { id, waitMs, ...rest };
}

export function createSeedScripts(now = Date.now()): Script[] {
  const minute = 60_000;
  const hour = 60 * minute;

  return [
    {
      id: 'seed-form-fill',
      name: '表单批量录入',
      description: '批量填写客户信息并提交保存',
      fileName: 'form-fill-8f2a.mhxy.json',
      shortcut: 'Alt+Shift+1',
      createdAt: now - 26 * hour,
      updatedAt: now - 18 * minute,
      lastRunAt: now - 42 * minute,
      runCount: 12,
      sample: true,
      steps: [
        step('s1-01', 0, { type: 'click', x: 412, y: 286, button: 'left' }),
        step('s1-02', 460, { type: 'text', text: '林晓' }),
        step('s1-03', 420, { type: 'click', x: 412, y: 348, button: 'left' }),
        step('s1-04', 380, { type: 'text', text: 'A-1024' }),
        step('s1-05', 360, { type: 'key', key: 'Tab' }),
        step('s1-06', 300, { type: 'text', text: '加急处理' }),
        step('s1-07', 520, { type: 'click', x: 1024, y: 612, button: 'left' }),
        step('s1-08', 640, { type: 'key', key: 'Enter' }),
        step('s1-09', 760, { type: 'click', x: 1088, y: 652, button: 'left' }),
        step('s1-10', 880, { type: 'scroll', direction: 'down', amount: 2 }),
        step('s1-11', 920, { type: 'click', x: 986, y: 420, button: 'left' }),
      ],
    },
    {
      id: 'seed-weekly-report',
      name: '周一报表导出',
      description: '按周导出报表文件并复制下载链接',
      fileName: 'weekly-report-3c91.mhxy.json',
      shortcut: 'Alt+Shift+2',
      createdAt: now - 3 * 24 * hour,
      updatedAt: now - 2 * hour,
      lastRunAt: now - 185 * minute,
      runCount: 5,
      sample: true,
      steps: [
        step('s2-01', 0, { type: 'click', x: 248, y: 176, button: 'left' }),
        step('s2-02', 620, { type: 'click', x: 1432, y: 264, button: 'left' }),
        step('s2-03', 540, { type: 'click', x: 954, y: 392, button: 'left' }),
        step('s2-04', 460, { type: 'click', x: 1206, y: 548, button: 'left' }),
        step('s2-05', 860, { type: 'scroll', direction: 'down', amount: 3 }),
        step('s2-06', 720, { type: 'key', key: 'Tab' }),
        step('s2-07', 340, { type: 'text', text: '2026-W51' }),
        step('s2-08', 580, { type: 'click', x: 1318, y: 704, button: 'left' }),
        step('s2-09', 960, { type: 'key', key: 'Enter' }),
        step('s2-10', 1120, { type: 'click', x: 1392, y: 448, button: 'left' }),
        step('s2-11', 780, { type: 'key', key: 'Ctrl+C' }),
      ],
    },
    {
      id: 'seed-assets-archive',
      name: '素材归档整理',
      description: '把本月素材移动到归档目录并重命名',
      fileName: 'assets-archive-7d20.mhxy.json',
      shortcut: null,
      createdAt: now - 4 * 24 * hour,
      updatedAt: now - 26 * hour,
      lastRunAt: now - 26 * hour,
      runCount: 3,
      sample: true,
      steps: [
        step('s3-01', 0, { type: 'click', x: 342, y: 288, button: 'left' }),
        step('s3-02', 420, { type: 'key', key: 'Ctrl+A' }),
        step('s3-03', 560, { type: 'key', key: 'Ctrl+X' }),
        step('s3-04', 520, { type: 'click', x: 218, y: 412, button: 'left' }),
        step('s3-05', 640, { type: 'key', key: 'Ctrl+V' }),
        step('s3-06', 680, { type: 'click', x: 1186, y: 322, button: 'left' }),
        step('s3-07', 360, { type: 'text', text: '2026-12 归档' }),
        step('s3-08', 520, { type: 'key', key: 'Enter' }),
        step('s3-09', 760, { type: 'click', x: 1104, y: 602, button: 'left' }),
      ],
    },
    {
      id: 'seed-test-login',
      name: '测试账号登录',
      description: '打开测试环境并登录测试账号',
      fileName: 'test-login-1b6e.mhxy.json',
      shortcut: null,
      createdAt: now - 5 * 24 * hour,
      updatedAt: now - 58 * hour,
      runCount: 0,
      sample: true,
      steps: [
        step('s4-01', 0, { type: 'click', x: 486, y: 302, button: 'left' }),
        step('s4-02', 400, { type: 'text', text: 'qa_tester@demo' }),
        step('s4-03', 320, { type: 'key', key: 'Tab' }),
        step('s4-04', 280, { type: 'text', text: 'Demo@2026' }),
        step('s4-05', 460, { type: 'key', key: 'Enter' }),
        step('s4-06', 720, { type: 'click', x: 492, y: 398, button: 'left' }),
        step('s4-07', 300, { type: 'text', text: '836214' }),
        step('s4-08', 620, { type: 'click', x: 704, y: 512, button: 'left' }),
      ],
    },
  ];
}
