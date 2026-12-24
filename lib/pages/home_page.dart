import 'package:flutter/material.dart';

import '../core/step_meta.dart';
import '../core/utils.dart';
import '../models/script.dart';
import '../models/tools.dart';
import '../state/app_controller.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/keycaps.dart';

class _HomeTool {
  final MiniToolKind kind;
  final String name;
  final String short;
  final String desc;
  final IconData icon;
  final Tone tone;
  const _HomeTool(
    this.kind,
    this.name,
    this.short,
    this.desc,
    this.icon,
    this.tone,
  );
}

// 鼠标键盘录制仍在其他分支开发，本分支先隐藏首页入口。
const bool _showRecorderFeature = false;
// 答题器在其他分支继续开发，本分支先隐藏首页入口。
const bool _showQuizFeature = false;

const List<_HomeTool> _homeTools = [
  _HomeTool(
    MiniToolKind.yecha,
    '五开夜叉记录册',
    '五开收益与日报周报',
    '五开记录梦魇夜叉奖励（收益 ×5），三黄至五黄特效、收益对比与日报周报，支持小窗模式。',
    Icons.nights_stay_rounded,
    Tone.amber,
  ),
  _HomeTool(
    MiniToolKind.quiz,
    '梦幻答题器',
    '查题 · 自动答题',
    '科举会试、教师节、元宵节题库，支持手动查题与窗口自动截屏答题。',
    Icons.quiz_outlined,
    Tone.accent,
  ),
  _HomeTool(
    MiniToolKind.wuse,
    '五色灵尘',
    '合成成本估算',
    '输入单价、藏宝阁比例和体力价格，估算各级合成成本。',
    Icons.auto_awesome_outlined,
    Tone.amber,
  ),
  _HomeTool(
    MiniToolKind.xinghui,
    '星辉石',
    '3 合 1 合成路线',
    '3 合 1 合成路线，自动汇总 1 级数量与体力成本。',
    Icons.diamond_outlined,
    Tone.blue,
  ),
  _HomeTool(
    MiniToolKind.gem,
    '宝石',
    '2 合 1 合成成本',
    '2 合 1 合成，12 级以上额外材料一并计入成本。',
    Icons.hexagon_outlined,
    Tone.green,
  ),
  _HomeTool(
    MiniToolKind.jingmai,
    '奇经八脉',
    '经脉模拟与乾元丹',
    '复刻官方经脉模拟器，搭配经脉并实时查看乾元丹消耗。',
    Icons.hub_outlined,
    Tone.accent,
  ),
  _HomeTool(
    MiniToolKind.dungeon,
    '副本日常攻略',
    '分类攻略 · 搜索',
    '按日常活动、副本、看戏、神器等分类整理，支持标题与首字母搜索。',
    Icons.menu_book_outlined,
    Tone.blue,
  ),
  _HomeTool(
    MiniToolKind.paohuan,
    '跑环',
    '任务链与宠环记账',
    '任务链、宠环、铸魂记账，支持小窗模式。',
    Icons.repeat_rounded,
    Tone.green,
  ),
];

_HomeTool _homeToolByKind(MiniToolKind kind) {
  return _homeTools.firstWhere((tool) => tool.kind == kind);
}

const List<double> _waveBars = [
  22,
  38,
  52,
  30,
  66,
  44,
  74,
  58,
  34,
  48,
  80,
  62,
  40,
  54,
  28,
  70,
  46,
  36,
];

class HomePage extends StatelessWidget {
  final AppController controller;
  const HomePage({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final scripts = controller.scripts;
    final shortcutCount = scripts.where((s) => s.shortcut != null).length;
    final recent = [...scripts]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final recentTwo = recent.take(2).toList();
    final orderedTools = [
      for (final kind in controller.homeToolOrder)
        if (_showQuizFeature || kind != MiniToolKind.quiz)
          _homeToolByKind(kind),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 30, 40, 34),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Eyebrow('本地工具箱 · LOCAL TOOLKIT'),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '工具箱',
                          style: T.sans(
                            size: 34,
                            weight: FontWeight.w700,
                            height: 1.15,
                            letterSpacing: -0.85,
                          ),
                        ),
                        const SizedBox(height: 7),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 540),
                          child: Text(
                            '选择一个工具开始。所有脚本与配置都保存在这台设备上，安静、离线、随取随用。',
                            style: T.sans(
                              size: 13.5,
                              color: T.muted,
                              height: 1.6,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: T.lineStrong),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'LOCAL FIRST',
                          style: T.mono(
                            size: 10,
                            weight: FontWeight.w700,
                            color: T.accentDeep,
                            letterSpacing: 1.6,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '脚本与设置只保存在本机',
                          style: T.sans(size: 11.5, color: T.ink3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 24, bottom: 12),
                child: Row(
                  children: [
                    Text(
                      '全部工具',
                      style: T.sans(
                        size: 13,
                        weight: FontWeight.w600,
                        color: T.ink2,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('拖动卡片调整顺序', style: T.sans(size: 11, color: T.muted2)),
                    const SizedBox(width: 12),
                    Expanded(child: Container(height: 1, color: T.lineStrong)),
                    const SizedBox(width: 12),
                    Text(
                      pad2(orderedTools.length),
                      style: T.mono(
                        size: 12,
                        weight: FontWeight.w600,
                        color: T.muted2,
                      ),
                    ),
                  ],
                ),
              ),
              if (_showRecorderFeature) ...[
                KeyedSubtree(
                  key: const ValueKey('home-recorder-card'),
                  child: _FeaturedCard(
                    scripts: scripts,
                    shortcutCount: shortcutCount,
                    recent: recentTwo,
                    onTap: controller.openRecorder,
                  ),
                ),
                const SizedBox(height: 14),
              ],
              _ToolOrderGrid(
                tools: orderedTools,
                onOpen: controller.openTool,
                onReorder: controller.reorderHomeTool,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolOrderGrid extends StatelessWidget {
  static const double _gap = 10;
  static const double _cardHeight = 124;
  static const int _perRow = 8;
  final List<_HomeTool> tools;
  final ValueChanged<MiniToolKind> onOpen;
  final void Function(MiniToolKind from, MiniToolKind to) onReorder;

  const _ToolOrderGrid({
    required this.tools,
    required this.onOpen,
    required this.onReorder,
  });

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var start = 0; start < tools.length; start += _perRow) {
      final cells = <Widget>[];
      for (var col = 0; col < _perRow; col++) {
        if (col > 0) cells.add(const SizedBox(width: _gap));
        final index = start + col;
        if (index < tools.length) {
          final tool = tools[index];
          cells.add(
            Expanded(
              child: _ToolDragSlot(
                key: ValueKey('home-tool-slot-${tool.kind.name}'),
                tool: tool,
                height: _cardHeight,
                onTap: () => onOpen(tool.kind),
                onReorder: onReorder,
              ),
            ),
          );
        } else {
          cells.add(const Expanded(child: SizedBox.shrink()));
        }
      }
      if (rows.isNotEmpty) rows.add(const SizedBox(height: _gap));
      rows.add(
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: cells),
      );
    }
    return Column(children: rows);
  }
}

class _ToolDragSlot extends StatelessWidget {
  final _HomeTool tool;
  final double height;
  final VoidCallback onTap;
  final void Function(MiniToolKind from, MiniToolKind to) onReorder;

  const _ToolDragSlot({
    super.key,
    required this.tool,
    required this.height,
    required this.onTap,
    required this.onReorder,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return DragTarget<MiniToolKind>(
          onWillAcceptWithDetails: (details) => details.data != tool.kind,
          onAcceptWithDetails: (details) {
            if (details.data != tool.kind) onReorder(details.data, tool.kind);
          },
          builder: (context, candidates, rejected) {
            final hovering = candidates.isNotEmpty;
            return Draggable<MiniToolKind>(
              data: tool.kind,
              feedback: Material(
                color: Colors.transparent,
                child: SizedBox(
                  width: width,
                  height: height,
                  child: IgnorePointer(
                    child: _HomeToolCard(
                      tool: tool,
                      highlighted: true,
                      elevated: true,
                      onTap: null,
                    ),
                  ),
                ),
              ),
              childWhenDragging: Opacity(
                opacity: 0.32,
                child: SizedBox(
                  height: height,
                  child: _HomeToolCard(tool: tool, onTap: onTap),
                ),
              ),
              child: SizedBox(
                height: height,
                child: _HomeToolCard(
                  key: ValueKey('mini-tool-card-${tool.kind.name}'),
                  tool: tool,
                  highlighted: hovering,
                  onTap: onTap,
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _HomeToolCard extends StatefulWidget {
  final _HomeTool tool;
  final VoidCallback? onTap;
  final bool highlighted;
  final bool elevated;

  const _HomeToolCard({
    super.key,
    required this.tool,
    this.onTap,
    this.highlighted = false,
    this.elevated = false,
  });

  @override
  State<_HomeToolCard> createState() => _HomeToolCardState();
}

class _HomeToolCardState extends State<_HomeToolCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tool = widget.tool;
    final highlighted = widget.highlighted;
    final lifted = _hovered || highlighted;
    return Tooltip(
      message: tool.desc,
      waitDuration: const Duration(milliseconds: 450),
      child: MouseRegion(
        cursor: widget.onTap == null
            ? SystemMouseCursors.grabbing
            : SystemMouseCursors.click,
        onEnter: widget.onTap == null
            ? null
            : (_) => setState(() => _hovered = true),
        onExit: widget.onTap == null
            ? null
            : (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(
              0,
              lifted && widget.onTap != null ? -2 : 0,
              0,
            ),
            padding: const EdgeInsets.fromLTRB(13, 13, 13, 12),
            decoration: BoxDecoration(
              color: highlighted
                  ? T.surface
                  : (_hovered
                        ? T.surface
                        : Colors.white.withValues(alpha: 0.78)),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: highlighted
                    ? T.accent
                    : (_hovered ? T.lineStrong : T.line),
                width: highlighted ? 1.4 : 1,
              ),
              boxShadow: widget.elevated || lifted ? T.shadowMd : T.shadowSm,
            ),
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconBadge(
                          icon: tool.icon,
                          tone: tool.tone,
                          size: 32,
                          iconSize: 16,
                          radius: 9,
                        ),
                        const Spacer(),
                        Tooltip(
                          message: '拖动调整顺序',
                          child: Icon(
                            Icons.drag_indicator_rounded,
                            key: ValueKey('home-tool-drag-${tool.kind.name}'),
                            size: 15,
                            color: highlighted ? T.accent : T.muted2,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 11),
                    Text(
                      tool.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.sans(
                        size: 13.2,
                        weight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        tool.short,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.sans(size: 10.5, color: T.muted, height: 1.25),
                      ),
                    ),
                  ],
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Icon(
                    Icons.north_east_rounded,
                    size: 13,
                    color: lifted ? T.accent : T.muted2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeaturedCard extends StatefulWidget {
  final List<Script> scripts;
  final int shortcutCount;
  final List<Script> recent;
  final VoidCallback onTap;
  const _FeaturedCard({
    required this.scripts,
    required this.shortcutCount,
    required this.recent,
    required this.onTap,
  });

  @override
  State<_FeaturedCard> createState() => _FeaturedCardState();
}

class _FeaturedCardState extends State<_FeaturedCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _hovered ? -2 : 0, 0),
          decoration: BoxDecoration(
            color: T.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _hovered ? T.lineStrong : T.line),
            boxShadow: [
              BoxShadow(
                color: T.ink.withValues(alpha: _hovered ? 0.28 : 0.2),
                blurRadius: _hovered ? 56 : 44,
                offset: Offset(0, _hovered ? 30 : 22),
                spreadRadius: -28,
              ),
              ...T.shadowSm,
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _buildMain()),
                SizedBox(width: 392, child: _buildVisual()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMain() {
    final scripts = widget.scripts;
    final shortcutCount = widget.shortcutCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(30, 24, 28, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: T.ink,
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: [
                    BoxShadow(
                      color: T.ink.withValues(alpha: 0.55),
                      blurRadius: 18,
                      offset: const Offset(0, 10),
                      spreadRadius: -10,
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.ads_click_rounded,
                  size: 22,
                  color: T.bone,
                ),
              ),
              const SizedBox(width: 8),
              const BadgeLive('可用'),
              const SizedBox(width: 8),
              const BadgeSoft('单次最长 10 秒'),
              const Spacer(),
              Text(
                '01',
                style: T.mono(
                  size: 12,
                  weight: FontWeight.w600,
                  color: T.muted2,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            '鼠标键盘录制',
            style: T.sans(
              size: 27,
              weight: FontWeight.w700,
              height: 1.2,
              letterSpacing: -0.54,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Text(
              '录下点击、滚动与键盘输入，自动生成本地脚本。为脚本绑定快捷键后，按一下组合键就能回放整套操作。',
              style: T.sans(size: 13.5, color: T.ink3, height: 1.65),
            ),
          ),
          const SizedBox(height: 20),
          Container(height: 1, color: T.line),
          const SizedBox(height: 18),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _stat(pad2(scripts.length), null, '个录制脚本')),
                Container(
                  width: 1,
                  color: T.line,
                  margin: const EdgeInsets.only(left: 18),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 18),
                    child: _stat(pad2(shortcutCount), null, '个已设快捷键'),
                  ),
                ),
                Container(
                  width: 1,
                  color: T.line,
                  margin: const EdgeInsets.only(left: 18),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 18),
                    child: _stat('10', '秒', '单次录制上限'),
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Row(
              children: [
                Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(
                    color: T.ink,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '打开工具',
                        style: T.sans(
                          size: 13.5,
                          weight: FontWeight.w600,
                          color: T.bone,
                        ),
                      ),
                      const SizedBox(width: 7),
                      const Icon(
                        Icons.north_east_rounded,
                        size: 16,
                        color: T.bone,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Text(
                  '录制列表 · 快捷键触发 · 脚本编辑',
                  style: T.sans(size: 12, color: T.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String value, String? unit, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: value,
                style: T.sans(
                  size: 24,
                  weight: FontWeight.w700,
                  height: 1.1,
                  letterSpacing: -0.48,
                  tabular: true,
                ),
              ),
              if (unit != null)
                TextSpan(
                  text: ' $unit',
                  style: T.sans(
                    size: 12,
                    weight: FontWeight.w600,
                    color: T.muted,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        Text(label, style: T.sans(size: 11.5, color: T.muted)),
      ],
    );
  }

  Widget _buildVisual() {
    final recent = widget.recent;
    final total = widget.scripts.length;
    return Container(
      constraints: const BoxConstraints(minHeight: 342),
      decoration: const BoxDecoration(color: T.stage),
      child: ClipRect(
        child: Stack(
          children: [
            Positioned(
              right: -90,
              bottom: -120,
              width: 320,
              height: 320,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      T.accent.withValues(alpha: 0.42),
                      T.accent.withValues(alpha: 0),
                    ],
                    stops: const [0, 0.68],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: T.accent,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: T.accent.withValues(alpha: 0.22),
                                  spreadRadius: 3,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            '脚本队列',
                            style: T.mono(
                              size: 10.5,
                              weight: FontWeight.w600,
                              color: T.bone.withValues(alpha: 0.62),
                              letterSpacing: 1.47,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        '$total 个本地脚本',
                        style: T.sans(
                          size: 11.5,
                          color: T.bone.withValues(alpha: 0.52),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: recent.isEmpty
                        ? Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 26,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: T.bone.withValues(alpha: 0.18),
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '还没有录制脚本',
                                  style: T.sans(
                                    size: 13,
                                    color: T.bone.withValues(alpha: 0.82),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '点击卡片，开始第一次录制',
                                  style: T.sans(
                                    size: 11.5,
                                    color: T.bone.withValues(alpha: 0.5),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Column(
                            children: [
                              for (var i = 0; i < recent.length; i++) ...[
                                if (i > 0) const SizedBox(height: 8),
                                _visualRow(recent[i], i),
                              ],
                            ],
                          ),
                  ),
                  const SizedBox(height: 16),
                  Container(height: 1, color: T.bone.withValues(alpha: 0.1)),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 34,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < _waveBars.length; i++) ...[
                          if (i > 0) const SizedBox(width: 3),
                          Expanded(
                            child: FractionallySizedBox(
                              heightFactor: _waveBars[i] / 80,
                              alignment: Alignment.bottomCenter,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: i % 5 == 2
                                      ? T.accent.withValues(alpha: 0.92)
                                      : T.bone.withValues(alpha: 0.17),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        '录制上限 10 秒 · 自动停止',
                        style: T.sans(
                          size: 10.5,
                          color: T.bone.withValues(alpha: 0.5),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '.mhxy.json',
                        style: T.mono(
                          size: 10.5,
                          weight: FontWeight.w500,
                          color: T.bone.withValues(alpha: 0.5),
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _visualRow(Script script, int index) {
    final glyphType = scriptPrimaryType(script.steps);
    final tone = toneForScript(script, index);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: T.bone.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: T.bone.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          IconBadge(
            icon: stepIcon(glyphType),
            tone: tone,
            size: 30,
            iconSize: 15,
            radius: 9,
            overrideBg: tone.bg,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  script.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: T.bone,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '${formatSeconds(calcDuration(script.steps))} 秒 · ${script.steps.length} 步',
                  style: T.sans(
                    size: 11,
                    color: T.bone.withValues(alpha: 0.52),
                    tabular: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (script.shortcut != null)
            Keycaps(script.shortcut!, size: KeycapSize.sm, dark: true)
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: T.bone.withValues(alpha: 0.22)),
              ),
              child: Text(
                '未设快捷键',
                style: T.sans(size: 10.5, color: T.bone.withValues(alpha: 0.5)),
              ),
            ),
        ],
      ),
    );
  }
}
