import '../models/script.dart';

ScriptStep _click(String id, int waitMs, int x, int y, {ClickButton button = ClickButton.left}) =>
    ScriptStep(id: id, type: StepType.click, waitMs: waitMs, x: x, y: y, button: button);

ScriptStep _text(String id, int waitMs, String text) =>
    ScriptStep(id: id, type: StepType.text, waitMs: waitMs, text: text);

ScriptStep _key(String id, int waitMs, String key) =>
    ScriptStep(id: id, type: StepType.key, waitMs: waitMs, key: key);

ScriptStep _scroll(String id, int waitMs, int amount, {ScrollDirection direction = ScrollDirection.down}) =>
    ScriptStep(id: id, type: StepType.scroll, waitMs: waitMs, direction: direction, amount: amount);

List<Script> createSeedScripts([int? nowMs]) {
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  const minute = 60000;
  const hour = 60 * minute;

  return [
    Script(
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
        _click('s1-01', 0, 412, 286),
        _text('s1-02', 460, '林晓'),
        _click('s1-03', 420, 412, 348),
        _text('s1-04', 380, 'A-1024'),
        _key('s1-05', 360, 'Tab'),
        _text('s1-06', 300, '加急处理'),
        _click('s1-07', 520, 1024, 612),
        _key('s1-08', 640, 'Enter'),
        _click('s1-09', 760, 1088, 652),
        _scroll('s1-10', 880, 2),
        _click('s1-11', 920, 986, 420),
      ],
    ),
    Script(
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
        _click('s2-01', 0, 248, 176),
        _click('s2-02', 620, 1432, 264),
        _click('s2-03', 540, 954, 392),
        _click('s2-04', 460, 1206, 548),
        _scroll('s2-05', 860, 3),
        _key('s2-06', 720, 'Tab'),
        _text('s2-07', 340, '2026-W51'),
        _click('s2-08', 580, 1318, 704),
        _key('s2-09', 960, 'Enter'),
        _click('s2-10', 1120, 1392, 448),
        _key('s2-11', 780, 'Ctrl+C'),
      ],
    ),
    Script(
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
        _click('s3-01', 0, 342, 288),
        _key('s3-02', 420, 'Ctrl+A'),
        _key('s3-03', 560, 'Ctrl+X'),
        _click('s3-04', 520, 218, 412),
        _key('s3-05', 640, 'Ctrl+V'),
        _click('s3-06', 680, 1186, 322),
        _text('s3-07', 360, '2026-12 归档'),
        _key('s3-08', 520, 'Enter'),
        _click('s3-09', 760, 1104, 602),
      ],
    ),
    Script(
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
        _click('s4-01', 0, 486, 302),
        _text('s4-02', 400, 'qa_tester@demo'),
        _key('s4-03', 320, 'Tab'),
        _text('s4-04', 280, 'Demo@2026'),
        _key('s4-05', 460, 'Enter'),
        _click('s4-06', 720, 492, 398),
        _text('s4-07', 300, '836214'),
        _click('s4-08', 620, 704, 512),
      ],
    ),
  ];
}
