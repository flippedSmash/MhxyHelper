import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/jingmai_sim.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'controller_scope.dart';
import 'modal_shell.dart';
import 'text_fields.dart';
import 'tool_modal_header.dart';

const double _stageW = 660;
const double _stageH = 500;
const List<double> _colCenters = [206, 330, 454];
const double _rowTopCenter = 48;
const double _rowStep = 68;
const Color _gold = Color(0xFFF9CFA4);
const Color _goldBright = Color(0xFFFFE4C2);
const Color _goldDeep = Color(0xFFD89B5B);

const List<double> _grayscaleMatrix = <double>[
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
];

double _clampUnit(double value) => value < 0 ? 0.0 : (value > 1 ? 1.0 : value);
double _frac(double value) => value - value.floorToDouble();

int _clampInt(int value, int min, int max) {
  if (value < min) return min;
  if (value > max) return max;
  return value;
}

double _colCenterX(int col) {
  if (col <= 1) return _colCenters[0];
  if (col >= 3) return _colCenters[2];
  return _colCenters[1];
}

double _rowCenterY(int row) => _rowTopCenter + (row - 1) * _rowStep;
Offset _cellCenter(JingmaiNode node) => Offset(_colCenterX(node.col), _rowCenterY(node.row));

class _MenuOption {
  final String value;
  final String label;

  const _MenuOption(this.value, this.label);
}

class _BonusLink {
  final Offset from;
  final Offset to;
  final bool active;

  const _BonusLink(this.from, this.to, this.active);
}

class JingmaiModal extends StatefulWidget {
  final JingmaiData? data;

  const JingmaiModal({super.key, this.data});

  @override
  State<JingmaiModal> createState() => _JingmaiModalState();
}

class _JingmaiModalState extends State<JingmaiModal> with TickerProviderStateMixin {
  late final AnimationController _loop;
  late final AnimationController _ripple;
  late final Listenable _fxListenable;
  late final TextEditingController _levelCtrl;

  JingmaiData? _data;
  JingmaiSect? _sect;
  JingmaiSchool? _school;
  JingmaiSimulator? _sim;
  String? _error;
  JingmaiNode? _focused;
  JingmaiNode? _hovered;
  JingmaiNode? _rippleNode;

  @override
  void initState() {
    super.initState();
    _loop = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();
    _ripple = AnimationController(vsync: this, duration: const Duration(milliseconds: 720));
    _fxListenable = Listenable.merge([_loop, _ripple]);
    _levelCtrl = TextEditingController(text: '175');
    final injected = widget.data;
    if (injected != null) {
      _applyData(injected);
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    _ripple.dispose();
    _levelCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await JingmaiData.ensureLoaded();
      if (!mounted) return;
      setState(() => _applyData(data));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '经脉数据加载失败，请重试');
    }
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  void _applyData(JingmaiData data) {
    _data = data;
    final sect = data.sectById('1') ?? (data.sects.isNotEmpty ? data.sects.first : null);
    if (sect == null || sect.schools.isEmpty) {
      _sect = null;
      _school = null;
      _sim = null;
      _error = '经脉数据为空';
      return;
    }
    final school = sect.schools.first;
    _sect = sect;
    _school = school;
    _sim = JingmaiSimulator(school: school, level: _parseLevel(_levelCtrl.text, fallback: 175));
    _focused = null;
    _hovered = null;
    _rippleNode = null;
  }

  int _parseLevel(String raw, {required int fallback}) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) return _clampInt(fallback, 1, 175);
    return _clampInt(parsed, 1, 175);
  }

  void _selectSect(String mpid) {
    final data = _data;
    if (data == null || mpid == _sect?.mpid) return;
    final sect = data.sectById(mpid);
    if (sect == null || sect.schools.isEmpty) return;
    final school = sect.schools.first;
    setState(() {
      _sect = sect;
      _school = school;
      _sim = JingmaiSimulator(school: school, level: _parseLevel(_levelCtrl.text, fallback: 175));
      _focused = null;
      _hovered = null;
      _rippleNode = null;
    });
  }

  void _selectSchool(String lpid) {
    final sect = _sect;
    if (sect == null || lpid == _school?.lpid) return;
    final school = sect.schoolById(lpid);
    if (school == null) return;
    setState(() {
      _school = school;
      _sim = JingmaiSimulator(school: school, level: _parseLevel(_levelCtrl.text, fallback: 175));
      _focused = null;
      _hovered = null;
      _rippleNode = null;
    });
  }

  void _onLevelChanged(String raw) {
    final sim = _sim;
    if (sim == null) return;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final parsed = int.tryParse(trimmed);
    if (parsed == null) return;
    final clamped = _clampInt(parsed, 1, 175);
    if (clamped != parsed) {
      final text = '$clamped';
      _levelCtrl.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    setState(() => sim.setLevel(clamped));
  }

  void _normalizeLevelInput() {
    final sim = _sim;
    if (sim == null) return;
    final parsed = int.tryParse(_levelCtrl.text.trim()) ?? sim.level;
    final clamped = _clampInt(parsed, 1, 175);
    if (clamped != sim.level) {
      setState(() => sim.setLevel(clamped));
    }
    final text = '$clamped';
    if (_levelCtrl.text != text) {
      _levelCtrl.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  void _reset() {
    final sim = _sim;
    if (sim == null) return;
    setState(() {
      sim.reset();
      _focused = null;
      _rippleNode = null;
    });
    _ripple.stop();
    _ripple.value = 0;
  }

  void _tapNode(JingmaiNode node) {
    final sim = _sim;
    if (sim == null) return;
    var chosen = false;
    setState(() {
      _focused = node;
      if (node.selectable) {
        chosen = sim.select(node);
        if (chosen) _rippleNode = node;
      }
    });
    if (chosen) _ripple.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final controller = ControllerScope.read(context);
    return ModalCard(
      width: 1120,
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
      onClose: controller.closeTool,
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
            controller.closeTool();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ToolModalHeader(
              icon: Icons.hub_outlined,
              title: '奇经八脉模拟器',
              sub: '复刻官方经脉模拟器 · 选择门派与流派，点击节点搭配经脉并实时查看乾元丹消耗。',
              onClose: controller.closeTool,
            ),
            if (_error != null)
              _buildError()
            else if (_data == null || _sect == null || _school == null || _sim == null)
              _buildLoading()
            else
              _buildLoaded(_sect!, _school!, _sim!),
          ],
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return SizedBox(
      height: _stageH,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: T.accent),
            ),
            const SizedBox(height: 14),
            Text('正在载入经脉数据…', style: T.sans(size: 13, color: T.muted)),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return SizedBox(
      height: _stageH,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: T.accentSoft, borderRadius: BorderRadius.circular(13)),
              alignment: Alignment.center,
              child: const Icon(Icons.error_outline_rounded, size: 22, color: T.accentDeep),
            ),
            const SizedBox(height: 12),
            Text(
              _error ?? '经脉数据加载失败',
              style: T.sans(size: 13.5, weight: FontWeight.w500, color: T.ink2),
            ),
            const SizedBox(height: 14),
            AppButton(
              label: '重新载入',
              variant: BtnVariant.secondary,
              height: 34,
              onPressed: _retry,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoaded(JingmaiSect sect, JingmaiSchool school, JingmaiSimulator sim) {
    final candidates = sim.nextCandidates;
    final candidateIds = {for (final node in candidates) node.id};
    final selectedCenters = [for (final node in sim.selectedNodes) _cellCenter(node)];
    final candidateCenters = [for (final node in candidates) _cellCenter(node)];
    final bonusLinks = <_BonusLink>[];
    if (school.bonusNodes.isNotEmpty) {
      const anchor = Offset(330, _rowTopCenter + 6 * _rowStep);
      for (final node in school.bonusNodes) {
        bonusLinks.add(_BonusLink(_cellCenter(node), anchor, sim.isBonusActive(node)));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildControls(sect, school, sim),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStage(
              sect,
              school,
              sim,
              selectedCenters,
              candidateCenters,
              bonusLinks,
              candidateIds,
            ),
            const SizedBox(width: 12),
            Expanded(child: _buildDetail(sect, school, sim)),
          ],
        ),
        const SizedBox(height: 10),
        _buildFooter(),
      ],
    );
  }

  Widget _buildControls(JingmaiSect sect, JingmaiSchool school, JingmaiSimulator sim) {
    final data = _data!;
    final sectOptions = [for (final item in data.sects) _MenuOption(item.mpid, item.mpname)];
    final schoolOptions = [for (final item in sect.schools) _MenuOption(item.lpid, item.lpname)];
    return Row(
      children: [
        const _ControlLabel('门派'),
        const SizedBox(width: 7),
        _MenuPicker(
          key: const ValueKey('jingmai-sect-picker'),
          value: sect.mpname,
          width: 140,
          options: sectOptions,
          onSelected: _selectSect,
        ),
        const SizedBox(width: 14),
        const _ControlLabel('流派'),
        const SizedBox(width: 7),
        _MenuPicker(
          key: const ValueKey('jingmai-school-picker'),
          value: school.lpname,
          width: 138,
          options: schoolOptions,
          onSelected: _selectSchool,
        ),
        const SizedBox(width: 14),
        const _ControlLabel('等级'),
        const SizedBox(width: 7),
        SizedBox(
          width: 86,
          child: AppTextField(
            key: const ValueKey('jingmai-level-input'),
            controller: _levelCtrl,
            height: 36,
            maxLength: 3,
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            keyboardType: TextInputType.number,
            style: T.mono(size: 12.5, weight: FontWeight.w600, color: T.ink),
            suffix: Text('级', style: T.sans(size: 11, color: T.muted2)),
            onChanged: _onLevelChanged,
            onSubmitted: (_) => _normalizeLevelInput(),
          ),
        ),
        const SizedBox(width: 10),
        AppButton(
          key: const ValueKey('jingmai-reset-button'),
          label: '重置',
          variant: BtnVariant.secondary,
          height: 36,
          fontSize: 12.5,
          leading: const Icon(Icons.refresh_rounded, size: 15, color: T.ink3),
          onPressed: _reset,
        ),
        const Spacer(),
        _QydStat(
          label: '已用乾元丹',
          value: '${sim.usedQyd}',
          valueKey: const ValueKey('jingmai-qyd-used'),
          valueColor: T.accentDeep,
        ),
        const SizedBox(width: 12),
        Container(width: 1, height: 14, color: T.lineStrong),
        const SizedBox(width: 12),
        _QydStat(
          label: '可用乾元丹',
          value: '${sim.remainingQyd}',
          valueKey: const ValueKey('jingmai-qyd-remaining'),
          valueColor: T.ink,
        ),
        const SizedBox(width: 12),
        Container(width: 1, height: 14, color: T.lineStrong),
        const SizedBox(width: 12),
        _QydStat(
          label: '可换乾元丹',
          value: '${sim.qydTotal}',
          valueKey: const ValueKey('jingmai-qyd-total'),
          valueColor: T.ink2,
        ),
      ],
    );
  }

  Widget _buildStage(
    JingmaiSect sect,
    JingmaiSchool school,
    JingmaiSimulator sim,
    List<Offset> selectedCenters,
    List<Offset> candidateCenters,
    List<_BonusLink> bonusLinks,
    Set<String> candidateIds,
  ) {
    final rippleCenter = _rippleNode == null ? null : _cellCenter(_rippleNode!);
    return SizedBox(
      width: _stageW,
      height: _stageH,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1D1F1B), Color(0xFF161713), Color(0xFF11120F)],
              stops: [0, 0.55, 1],
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _fxListenable,
                  builder: (context, _) => CustomPaint(
                    painter: _StageFxPainter(
                      t: _loop.value,
                      ripple: _ripple.value,
                      rippleCenter: rippleCenter,
                      selectedPath: selectedCenters,
                      candidateCenters: candidateCenters,
                      bonusLinks: bonusLinks,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 13,
                left: 16,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: _gold,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: _gold.withValues(alpha: 0.5), spreadRadius: 2),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    _StageHud('${sect.mpname} · ${school.lpname}'),
                  ],
                ),
              ),
              Positioned(
                top: 13,
                right: 16,
                child: _StageHud('Lv.${sim.level} · 乾元丹 ${sim.qydTotal}'),
              ),
              for (final node in school.nodes) _positionedNode(node, sim, candidateIds),
            ],
          ),
        ),
      ),
    );
  }

  Widget _positionedNode(JingmaiNode node, JingmaiSimulator sim, Set<String> candidateIds) {
    final center = _cellCenter(node);
    final selected = sim.isSelected(node);
    final bonusActive = !node.selectable && sim.isBonusActive(node);
    final next = candidateIds.contains(node.id);
    final hovered = _hovered?.id == node.id;
    final clickable = node.selectable && (selected || sim.canSelect(node));
    return Positioned(
      left: center.dx - 59,
      top: center.dy - 33,
      width: 118,
      height: 66,
      child: _JingmaiNodeTile(
        key: ValueKey('jingmai-node-${node.id}'),
        node: node,
        selected: selected,
        bonusActive: bonusActive,
        nextCandidate: next,
        hovered: hovered,
        clickable: clickable,
        onEnter: () => setState(() => _hovered = node),
        onExit: () => setState(() {
          if (_hovered?.id == node.id) _hovered = null;
        }),
        onTap: () => _tapNode(node),
      ),
    );
  }

  Widget _buildDetail(JingmaiSect sect, JingmaiSchool school, JingmaiSimulator sim) {
    final node = _hovered ?? _focused;
    return Container(
      height: _stageH,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
      ),
      child: node == null ? _buildDetailEmpty(sect, school, sim) : _buildNodeDetail(node, sect, school, sim),
    );
  }

  Widget _buildDetailEmpty(JingmaiSect sect, JingmaiSchool school, JingmaiSimulator sim) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: T.accentSoft, borderRadius: BorderRadius.circular(10)),
              alignment: Alignment.center,
              child: const Icon(Icons.touch_app_outlined, size: 18, color: T.accentDeep),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('经脉详情', style: T.sans(size: 15, weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('悬停或点击左侧节点查看', style: T.sans(size: 11.5, color: T.muted)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          '点击经脉节点即可按排布规则搭配。已选路径会以流光连接，下一排可延伸的节点会显示脉冲光环。',
          style: T.sans(size: 12.5, color: T.ink3, height: 1.75),
        ),
        const SizedBox(height: 16),
        Container(height: 1, color: T.line),
        const SizedBox(height: 14),
        _InfoLine(label: '当前门派', value: sect.mpname),
        const SizedBox(height: 10),
        _InfoLine(label: '当前流派', value: school.lpname),
        const SizedBox(height: 10),
        _InfoLine(label: '等级 / 乾元丹', value: 'Lv.${sim.level} · ${sim.qydTotal} 枚'),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: T.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: T.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.tips_and_updates_outlined, size: 15, color: T.amber),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '每排只能选择一个经脉，且必须与上一排相邻（同行或相邻列）。',
                  style: T.sans(size: 11.5, color: T.muted, height: 1.55),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNodeDetail(
    JingmaiNode node,
    JingmaiSect sect,
    JingmaiSchool school,
    JingmaiSimulator sim,
  ) {
    final selected = sim.isSelected(node);
    final bonus = !node.selectable;
    final bonusActive = bonus && sim.isBonusActive(node);
    final String? statusText = selected
        ? '已选'
        : (bonus ? (bonusActive ? '已激活' : '未激活') : null);
    final statusAccent = selected || bonusActive;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Image.asset(
                node.iconAsset,
                width: 46,
                height: 46,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (context, error, stackTrace) => Container(
                  width: 46,
                  height: 46,
                  color: T.surfaceSink,
                  alignment: Alignment.center,
                  child: const Icon(Icons.auto_awesome, size: 18, color: T.muted2),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          node.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.sans(size: 16, weight: FontWeight.w700, height: 1.3),
                        ),
                      ),
                      if (statusText != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: statusAccent ? T.accentSoft : T.surfaceSink,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: statusAccent ? T.accent.withValues(alpha: 0.25) : T.line,
                            ),
                          ),
                          child: Text(
                            statusText,
                            style: T.sans(
                              size: 10.5,
                              weight: FontWeight.w600,
                              color: statusAccent ? T.accentDeep : T.muted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${sect.mpname} · ${school.lpname}',
                    style: T.sans(size: 11.5, color: T.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(height: 1, color: T.line),
        const SizedBox(height: 12),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (node.retfName.isNotEmpty) ...[
                  _TraitRow(label: '替换天赋', value: node.retfName),
                  const SizedBox(height: 8),
                ],
                if (node.rejnName.isNotEmpty) ...[
                  _TraitRow(label: '替换技能', value: node.rejnName),
                  const SizedBox(height: 8),
                ],
                Text(
                  '经脉介绍',
                  style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.muted),
                ),
                const SizedBox(height: 7),
                _buildDesc(node.desc),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _nodeHint(node, sim, selected),
          style: T.sans(size: 11.5, color: T.muted, height: 1.4),
        ),
      ],
    );
  }

  String _nodeHint(JingmaiNode node, JingmaiSimulator sim, bool selected) {
    if (!node.selectable) {
      if (sim.isBonusActive(node)) {
        return node.isExtraRow ? '乾元丹充盈，额外能力已激活' : '乾元丹充盈，已获得流派称谓';
      }
      return '乾元丹不足，继续选择经脉或提升等级后激活';
    }
    if (selected) return '已选择 · 点击同排可更换，点击上排可重新规划';
    if (sim.canSelect(node)) return '点击选择该经脉';
    return '暂不可选：需与上一排相邻且乾元丹充足';
  }

  Widget _buildDesc(String desc) {
    final lines = parseJingmaiDesc(desc);
    if (lines.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < lines.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == lines.length - 1 ? 0 : 4),
            child: Text.rich(
              TextSpan(
                children: [
                  for (final segment in lines[i])
                    TextSpan(text: segment.text, style: _descSegmentStyle(segment)),
                ],
              ),
              style: T.sans(size: 12.5, color: T.ink3, height: 1.72),
            ),
          ),
      ],
    );
  }

  TextStyle _descSegmentStyle(JingmaiDescSegment segment) {
    switch (segment.tone) {
      case JingmaiDescTone.normal:
        return T.sans(size: 12.5, color: T.ink3, height: 1.72);
      case JingmaiDescTone.yellow:
        return T.sans(size: 12.5, color: T.amber, weight: FontWeight.w600, height: 1.72);
      case JingmaiDescTone.strong:
        return T.sans(size: 12.5, color: T.ink, weight: FontWeight.w500, height: 1.72);
      case JingmaiDescTone.custom:
        final raw = Color(segment.colorValue ?? 0xFF7A7B74);
        final color = raw.computeLuminance() > 0.35 ? T.muted : raw;
        return T.sans(size: 12.5, color: color, height: 1.72);
    }
  }

  Widget _buildFooter() {
    return Row(
      children: [
        const Icon(Icons.auto_awesome_outlined, size: 13, color: T.muted2),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '每排需与上一排相邻；69 / 89 / 109 / 129 / 155 / 159 / 164 / 168 / 171 级各获得 1 枚乾元丹。',
            style: T.sans(size: 11.5, color: T.muted),
          ),
        ),
        const SizedBox(width: 12),
        Text('点击节点选择 · 悬停查看详情', style: T.sans(size: 11.5, color: T.muted2)),
      ],
    );
  }
}

class _StageHud extends StatelessWidget {
  final String text;

  const _StageHud(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: T.mono(
        size: 10,
        weight: FontWeight.w500,
        color: T.bone.withValues(alpha: 0.45),
        letterSpacing: 0.6,
      ),
    );
  }
}

class _ControlLabel extends StatelessWidget {
  final String text;

  const _ControlLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text, style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.muted));
  }
}

class _QydStat extends StatelessWidget {
  final String label;
  final String value;
  final Key? valueKey;
  final Color valueColor;

  const _QydStat({
    required this.label,
    required this.value,
    this.valueKey,
    this.valueColor = T.ink,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(label, style: T.sans(size: 11.5, color: T.muted)),
        const SizedBox(width: 5),
        Text(value, key: valueKey, style: T.mono(size: 14, weight: FontWeight.w700, color: valueColor)),
      ],
    );
  }
}

class _MenuPicker extends StatelessWidget {
  final String value;
  final double width;
  final List<_MenuOption> options;
  final ValueChanged<String> onSelected;

  const _MenuPicker({
    super.key,
    required this.value,
    required this.width,
    required this.options,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      initialValue: value,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      offset: const Offset(0, 4),
      padding: EdgeInsets.zero,
      color: T.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      constraints: BoxConstraints(minWidth: width, maxWidth: 280, maxHeight: 420),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: T.line),
      ),
      itemBuilder: (context) => [
        for (final option in options)
          PopupMenuItem<String>(
            value: option.value,
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    option.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.sans(
                      size: 12.5,
                      weight: option.value == value ? FontWeight.w700 : FontWeight.w500,
                      color: option.value == value ? T.accentDeep : T.ink2,
                    ),
                  ),
                ),
                if (option.value == value) ...[
                  const SizedBox(width: 8),
                  const Icon(Icons.check_rounded, size: 14, color: T.accent),
                ],
              ],
            ),
          ),
      ],
      child: Container(
        width: width,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: T.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: T.lineStrong),
          boxShadow: T.shadowSm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink),
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: T.muted),
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final String label;
  final String value;

  const _InfoLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 88,
          child: Text(label, style: T.sans(size: 11.5, color: T.muted)),
        ),
        Expanded(
          child: Text(
            value,
            style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink2),
          ),
        ),
      ],
    );
  }
}

class _TraitRow extends StatelessWidget {
  final String label;
  final String value;

  const _TraitRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: T.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: T.amberSoft,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              label,
              style: T.sans(size: 10.5, weight: FontWeight.w600, color: T.amber),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink2, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _JingmaiNodeTile extends StatelessWidget {
  final JingmaiNode node;
  final bool selected;
  final bool bonusActive;
  final bool nextCandidate;
  final bool hovered;
  final bool clickable;
  final VoidCallback onEnter;
  final VoidCallback onExit;
  final VoidCallback onTap;

  const _JingmaiNodeTile({
    super.key,
    required this.node,
    required this.selected,
    required this.bonusActive,
    required this.nextCandidate,
    required this.hovered,
    required this.clickable,
    required this.onEnter,
    required this.onExit,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final highlighted = selected || bonusActive;
    final showColor = highlighted || nextCandidate || hovered;
    final radius = node.selectable ? 11.0 : 23.0;
    final borderColor = highlighted
        ? _gold
        : (nextCandidate
            ? _gold.withValues(alpha: 0.85)
            : (hovered ? T.bone.withValues(alpha: 0.55) : T.bone.withValues(alpha: 0.16)));
    final borderWidth = highlighted ? 1.9 : (nextCandidate || hovered ? 1.3 : 1.0);
    final glow = highlighted
        ? [
            BoxShadow(color: _gold.withValues(alpha: 0.55), blurRadius: 18, spreadRadius: -1),
            BoxShadow(color: _gold.withValues(alpha: 0.22), blurRadius: 30, spreadRadius: 2),
          ]
        : (nextCandidate
            ? [BoxShadow(color: T.accent.withValues(alpha: 0.45), blurRadius: 16, spreadRadius: -2)]
            : null);

    Widget icon = Image.asset(
      node.iconAsset,
      width: 42,
      height: 42,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) => Container(
        width: 42,
        height: 42,
        color: T.stage3,
        alignment: Alignment.center,
        child: Icon(Icons.auto_awesome, size: 18, color: T.bone.withValues(alpha: 0.5)),
      ),
    );
    if (!showColor) {
      icon = Opacity(
        opacity: 0.5,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix(_grayscaleMatrix),
          child: icon,
        ),
      );
    }

    return MouseRegion(
      cursor: clickable ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => onEnter(),
      onExit: (_) => onExit(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 118,
          height: 66,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: highlighted ? 1.04 : (hovered ? 1.03 : 1.0),
                duration: const Duration(milliseconds: 170),
                curve: Curves.easeOut,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 170),
                  width: 46,
                  height: 46,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    gradient: highlighted
                        ? const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [_gold, _goldDeep],
                          )
                        : null,
                    border: Border.all(color: borderColor, width: borderWidth),
                    boxShadow: glow,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius - 2),
                    child: icon,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: 118,
                child: Text(
                  node.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: T.sans(
                    size: 10.5,
                    weight: highlighted || hovered ? FontWeight.w700 : FontWeight.w500,
                    color: highlighted
                        ? _goldBright
                        : (nextCandidate || hovered
                            ? T.bone.withValues(alpha: 0.88)
                            : T.bone.withValues(alpha: 0.42)),
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StageFxPainter extends CustomPainter {
  final double t;
  final double ripple;
  final Offset? rippleCenter;
  final List<Offset> selectedPath;
  final List<Offset> candidateCenters;
  final List<_BonusLink> bonusLinks;

  const _StageFxPainter({
    required this.t,
    required this.ripple,
    required this.rippleCenter,
    required this.selectedPath,
    required this.candidateCenters,
    required this.bonusLinks,
  });

  @override
  void paint(Canvas canvas, Size size) {
    _paintAtmosphere(canvas, size);
    _paintParticles(canvas, size);
    _paintBonusLinks(canvas);
    _paintSelectedPath(canvas);
    _paintCandidates(canvas);
    _paintRipple(canvas);
  }

  void _paintAtmosphere(Canvas canvas, Size size) {
    final pulse = 0.5 + 0.5 * math.sin(t * math.pi * 2);
    final pulse2 = 0.5 + 0.5 * math.cos(t * math.pi * 2);

    void glow(Offset center, double radius, Color color, double alpha) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: alpha), color.withValues(alpha: 0)],
          ).createShader(rect),
      );
    }

    glow(Offset(size.width * 0.28, size.height * 0.22), 250, const Color(0xFFE5A45C), 0.10 + 0.035 * pulse);
    glow(Offset(size.width * 0.82, size.height * 0.8), 240, T.accent, 0.12 + 0.04 * pulse2);
    glow(Offset(size.width * 0.55, size.height * 0.45), 320, const Color(0xFF4E7B6A), 0.05);

    final dotPaint = Paint();
    for (double y = 14; y < size.height; y += 22) {
      for (double x = 14; x < size.width; x += 22) {
        final dx = (x / size.width) - 0.5;
        final dy = (y / size.height) - 0.5;
        final fade = _clampUnit(1 - math.sqrt(dx * dx + dy * dy) / 0.78);
        if (fade <= 0.02) continue;
        dotPaint.color = T.bone.withValues(alpha: 0.05 * fade);
        canvas.drawCircle(Offset(x, y), 0.9, dotPaint);
      }
    }

    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = T.bone.withValues(alpha: 0.045);
    final arcs = [
      Path()
        ..moveTo(size.width * 0.06, size.height * 0.18)
        ..quadraticBezierTo(size.width * 0.3, size.height * 0.04, size.width * 0.52, size.height * 0.16),
      Path()
        ..moveTo(size.width * 0.95, size.height * 0.28)
        ..quadraticBezierTo(size.width * 0.82, size.height * 0.1, size.width * 0.66, size.height * 0.1),
      Path()
        ..moveTo(size.width * 0.1, size.height * 0.86)
        ..quadraticBezierTo(size.width * 0.3, size.height * 0.98, size.width * 0.56, size.height * 0.9),
    ];
    for (final path in arcs) {
      canvas.drawPath(path, arcPaint);
    }
  }

  void _paintParticles(Canvas canvas, Size size) {
    for (var i = 0; i < 30; i++) {
      final r1 = _frac(i * 0.6180339887 + 0.13);
      final r2 = _frac(i * 0.7548776662 + 0.37);
      final r3 = _frac(i * 0.3819660113 + 0.71);
      final speed = 0.22 + r3 * 0.35;
      final y = _frac(r2 - t * speed) * (size.height + 36) - 18;
      final x = r1 * size.width + math.sin((t + r1) * math.pi * 2) * 16;
      final twinkle = 0.55 + 0.45 * math.sin((t * 2 + r2) * math.pi * 2);
      final alpha = _clampUnit((0.10 + r3 * 0.24) * twinkle);
      final radius = 0.7 + r3 * 1.5;
      final color = i % 3 == 0 ? _gold : T.bone;
      canvas.drawCircle(Offset(x, y), radius, Paint()..color = color.withValues(alpha: alpha));
    }
  }

  void _paintBonusLinks(Canvas canvas) {
    for (var i = 0; i < bonusLinks.length; i++) {
      final link = bonusLinks[i];
      if (link.active) {
        canvas.drawLine(
          link.from,
          link.to,
          Paint()
            ..color = _gold.withValues(alpha: 0.22)
            ..strokeWidth = 4
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4),
        );
        canvas.drawLine(
          link.from,
          link.to,
          Paint()
            ..color = _gold.withValues(alpha: 0.7)
            ..strokeWidth = 1.4,
        );
        final progress = _frac(t * 1.6 + i * 0.27);
        final pos = Offset.lerp(link.from, link.to, progress)!;
        canvas.drawCircle(
          pos,
          4.5,
          Paint()
            ..color = _gold.withValues(alpha: 0.35)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4),
        );
        canvas.drawCircle(pos, 1.6, Paint()..color = _goldBright.withValues(alpha: 0.9));
      } else {
        canvas.drawLine(
          link.from,
          link.to,
          Paint()
            ..color = T.bone.withValues(alpha: 0.1)
            ..strokeWidth = 1,
        );
      }
    }
  }

  void _paintSelectedPath(Canvas canvas) {
    if (selectedPath.isEmpty) return;
    for (var i = 0; i < selectedPath.length; i++) {
      final point = selectedPath[i];
      final phase = _frac(t + i * 0.13);
      final wave = math.sin(phase * math.pi * 2);
      canvas.drawCircle(
        point,
        27 + 2.5 * wave,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = _gold.withValues(alpha: 0.16 + 0.07 * wave),
      );
    }
    if (selectedPath.length < 2) {
      final point = selectedPath.first;
      final rect = Rect.fromCircle(center: point, radius: 42);
      canvas.drawCircle(
        point,
        42,
        Paint()
          ..shader = RadialGradient(
            colors: [_gold.withValues(alpha: 0.2), _gold.withValues(alpha: 0)],
          ).createShader(rect),
      );
      return;
    }

    final path = Path()..moveTo(selectedPath.first.dx, selectedPath.first.dy);
    for (var i = 1; i < selectedPath.length; i++) {
      path.lineTo(selectedPath[i].dx, selectedPath[i].dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 7
        ..color = _gold.withValues(alpha: 0.18)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2
        ..color = _gold.withValues(alpha: 0.72),
    );

    for (final metric in path.computeMetrics()) {
      final total = metric.length;
      if (total <= 0) continue;
      final segLen = math.max(18.0, math.min(56.0, total * 0.22));
      for (var k = 0; k < 3; k++) {
        final head = _frac(t * 1.4 + k / 3) * total;
        final start = math.max(0.0, head - segLen);
        if (head > start) {
          final segment = metric.extractPath(start, head);
          canvas.drawPath(
            segment,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 3
              ..color = _goldBright.withValues(alpha: 0.75)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.5),
          );
        }
        final tangent = metric.getTangentForOffset(head);
        if (tangent != null) {
          final pos = tangent.position;
          canvas.drawCircle(
            pos,
            6,
            Paint()
              ..color = _gold.withValues(alpha: 0.4)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5),
          );
          canvas.drawCircle(pos, 1.8, Paint()..color = T.bone.withValues(alpha: 0.95));
        }
      }
    }
  }

  void _paintCandidates(Canvas canvas) {
    for (var i = 0; i < candidateCenters.length; i++) {
      final center = candidateCenters[i];
      final aura = 0.12 + 0.06 * math.sin((t + i * 0.2) * math.pi * 2);
      final orb = Rect.fromCircle(center: center, radius: 34);
      canvas.drawCircle(
        center,
        34,
        Paint()
          ..shader = RadialGradient(
            colors: [_gold.withValues(alpha: aura), _gold.withValues(alpha: 0)],
          ).createShader(orb),
      );
      for (var j = 0; j < 2; j++) {
        final p = _frac(t * 2 + i * 0.23 + j * 0.5);
        final radius = 23 + 16 * p;
        final alpha = (1 - p) * 0.5;
        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = _gold.withValues(alpha: alpha),
        );
      }
    }
  }

  void _paintRipple(Canvas canvas) {
    final center = rippleCenter;
    if (center == null || ripple <= 0 || ripple >= 1) return;
    for (var j = 0; j < 2; j++) {
      final offset = j * 0.16;
      final p = _clampUnit((ripple - offset) / (1 - offset));
      if (p <= 0) continue;
      final eased = Curves.easeOutCubic.transform(p);
      final radius = 22 + 46 * eased;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 - j * 0.7
          ..color = _goldBright.withValues(alpha: (1 - p) * 0.75),
      );
    }
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4 + 0.4;
      final eased = Curves.easeOutCubic.transform(ripple);
      final dist = 16 + 42 * eased;
      final pos = center + Offset(math.cos(angle), math.sin(angle)) * dist;
      final alpha = _clampUnit((1 - ripple) * 0.9);
      canvas.drawCircle(
        pos,
        2.0 * (1 - ripple * 0.5),
        Paint()..color = _goldBright.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StageFxPainter oldDelegate) {
    return oldDelegate.t != t ||
        oldDelegate.ripple != ripple ||
        oldDelegate.rippleCenter != rippleCenter ||
        oldDelegate.selectedPath != selectedPath ||
        oldDelegate.candidateCenters != candidateCenters ||
        oldDelegate.bonusLinks != bonusLinks;
  }
}
