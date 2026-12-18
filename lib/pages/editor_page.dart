import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/step_meta.dart';
import '../core/utils.dart';
import '../models/script.dart';
import '../models/state.dart';
import '../state/app_controller.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/buttons.dart';
import '../widgets/keycaps.dart';
import '../widgets/modal_shell.dart';
import '../widgets/rename_modal.dart' show FieldLabel;
import '../widgets/text_fields.dart';

int _clampInt(int value, int lo, int hi) => value.clamp(lo, hi).toInt();

enum _IntervalMode { scale, uniform }

class EditorPage extends StatefulWidget {
  final AppController controller;
  final Script script;

  const EditorPage({super.key, required this.controller, required this.script});

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  static const List<({double value, String label})> _scalePresets = [
    (value: 0.5, label: '0.5× 紧凑'),
    (value: 0.75, label: '0.75× 稍快'),
    (value: 1.5, label: '1.5× 舒缓'),
    (value: 2.0, label: '2× 慢速'),
  ];
  static const List<int> _uniformPresets = [100, 300, 500, 800];

  late final TextEditingController _nameCtrl;
  late final FocusNode _nameFocus;
  final ScrollController _stepsScroll = ScrollController();
  final Map<String, GlobalKey> _stepKeys = {};

  late String _draftName;
  late List<ScriptStep> _steps;
  _IntervalMode _intervalMode = _IntervalMode.scale;
  double _scale = 1.0;
  int _uniformMs = 300;
  String? _focusId;
  bool _discardOpen = false;

  AppController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _draftName = widget.script.name;
    _nameCtrl = TextEditingController(text: widget.script.name);
    _nameFocus = FocusNode();
    _steps = [for (final s in widget.script.steps) s.copyWith()];
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _nameFocus.dispose();
    _stepsScroll.dispose();
    super.dispose();
  }

  /* ---------------------------------------------------------------- */
  /* Draft state helpers                                               */
  /* ---------------------------------------------------------------- */

  String _encode({required String name, required List<ScriptStep> steps}) {
    return jsonEncode({
      'name': name,
      'steps': [for (final s in steps) s.toJson()],
    });
  }

  bool get _dirty =>
      _encode(name: _draftName, steps: _steps) !=
      _encode(name: widget.script.name, steps: widget.script.steps);

  GlobalKey _stepKeyFor(String id) => _stepKeys.putIfAbsent(id, () => GlobalKey());

  void _updateStep(String id, ScriptStep next) {
    final index = _steps.indexWhere((s) => s.id == id);
    if (index == -1) return;
    setState(() {
      final copy = [..._steps];
      copy[index] = next;
      _steps = copy;
    });
  }

  void _removeStep(String id) {
    setState(() => _steps = [for (final s in _steps) if (s.id != id) s]);
  }

  void _moveStep(String id, int direction) {
    final index = _steps.indexWhere((s) => s.id == id);
    final target = index + direction;
    if (index == -1 || target < 0 || target >= _steps.length) return;
    setState(() {
      final next = [..._steps];
      final moved = next.removeAt(index);
      next.insert(target, moved);
      _steps = next;
    });
  }

  void _addStep(StepType type) {
    final id = uid('step');
    final waitMs = _steps.isEmpty ? 0 : 300;
    final step = switch (type) {
      StepType.click => ScriptStep(id: id, type: StepType.click, waitMs: waitMs, x: 960, y: 540),
      StepType.text => ScriptStep(id: id, type: StepType.text, waitMs: waitMs, text: ''),
      StepType.key => ScriptStep(id: id, type: StepType.key, waitMs: waitMs, key: 'Enter'),
      StepType.scroll => ScriptStep(
          id: id,
          type: StepType.scroll,
          waitMs: waitMs,
          direction: ScrollDirection.down,
          amount: 3,
        ),
    };
    setState(() {
      _steps = [..._steps, step];
      _focusId = id;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _stepKeys[id]?.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  void _applyAdjustment() {
    final adjusted = _intervalMode == _IntervalMode.scale
        ? scaleStepWaits(_steps, _scale)
        : uniformStepWaits(_steps, _uniformMs);
    final changes = countWaitChanges(_steps, adjusted);
    if (changes == 0) return;
    final oldDuration = calcDuration(_steps);
    final nextDuration = calcDuration(adjusted);
    setState(() {
      _steps = adjusted;
      if (_intervalMode == _IntervalMode.scale) _scale = 1.0;
    });
    _c.pushToast(
      '已调整 $changes 处间隔，总时长 ${formatSeconds(oldDuration)} 秒 → ${formatSeconds(nextDuration)} 秒',
      ToastTone.success,
    );
  }

  /* ---------------------------------------------------------------- */
  /* Navigation / persistence                                          */
  /* ---------------------------------------------------------------- */

  void _requestBack() {
    if (_dirty) {
      setState(() => _discardOpen = true);
    } else {
      _c.openList();
    }
  }

  void _handleSave() {
    final trimmedName = _draftName.trim();
    if (trimmedName.isEmpty) {
      _c.pushToast('请填写脚本名称', ToastTone.error);
      _nameFocus.requestFocus();
      return;
    }
    if (_steps.isEmpty) {
      _c.pushToast('脚本至少需要一个步骤，点击「添加步骤」开始编辑', ToastTone.error);
      return;
    }
    int? invalidIndex;
    for (var i = 0; i < _steps.length; i++) {
      final step = _steps[i];
      final invalid = switch (step.type) {
        StepType.text => step.text.trim().isEmpty,
        StepType.key => step.key.trim().isEmpty,
        StepType.click => false,
        StepType.scroll => step.amount < 1,
      };
      if (invalid) {
        invalidIndex = i;
        break;
      }
    }
    if (invalidIndex != null) {
      final bad = _steps[invalidIndex];
      final message = switch (bad.type) {
        StepType.text => '第 ${invalidIndex + 1} 步还没有填写输入文本',
        StepType.key => '第 ${invalidIndex + 1} 步还没有填写按键',
        _ => '第 ${invalidIndex + 1} 步的配置不完整',
      };
      _c.pushToast(message, ToastTone.error);
      final ctx = _stepKeys[bad.id]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: 0.5,
        );
      }
      return;
    }
    final cleaned = <ScriptStep>[
      for (final step in _steps)
        switch (step.type) {
          StepType.click => step.copyWith(
              waitMs: _clampInt(step.waitMs, 0, maxWaitMs),
              x: _clampInt(step.x, 0, 9999),
              y: _clampInt(step.y, 0, 9999),
            ),
          StepType.text => step.copyWith(waitMs: _clampInt(step.waitMs, 0, maxWaitMs)),
          StepType.key => step.copyWith(
              waitMs: _clampInt(step.waitMs, 0, maxWaitMs),
              key: step.key.trim(),
            ),
          StepType.scroll => step.copyWith(
              waitMs: _clampInt(step.waitMs, 0, maxWaitMs),
              amount: _clampInt(step.amount, 1, 20),
            ),
        },
    ];
    _c.saveEditor(widget.script.id, trimmedName, cleaned);
  }

  /* ---------------------------------------------------------------- */
  /* Build                                                             */
  /* ---------------------------------------------------------------- */

  @override
  Widget build(BuildContext context) {
    final duration = calcDuration(_steps);
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 16, 28, 22),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1160),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildBreadcrumb(),
                  _buildHead(duration),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _buildStepsPanel(duration)),
                        const SizedBox(width: 16),
                        SizedBox(width: 322, child: _buildIntervalPanel(duration)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_discardOpen)
          Positioned.fill(
            child: ConfirmDialog(
              title: '放弃未保存的修改？',
              description: const Text('返回脚本列表后，本次对名称、步骤、间隔和手动输入的修改都不会保存。'),
              confirmLabel: '放弃修改',
              cancelLabel: '继续编辑',
              onConfirm: () {
                setState(() => _discardOpen = false);
                _c.openList();
              },
              onCancel: () => setState(() => _discardOpen = false),
            ),
          ),
      ],
    );
  }

  BoxDecoration _panelDecoration() {
    return BoxDecoration(
      color: T.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: T.line),
      boxShadow: const [
        BoxShadow(color: Color(0x4D1B1C19), blurRadius: 44, offset: Offset(0, 20), spreadRadius: -32),
        ...T.shadowSm,
      ],
    );
  }

  Widget _buildBreadcrumb() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          _BreadcrumbBack(onTap: _requestBack),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded, size: 14, color: T.muted2),
          const SizedBox(width: 4),
          Text('编辑脚本', style: T.sans(size: 12.5, weight: FontWeight.w500, color: T.ink3)),
        ],
      ),
    );
  }

  Widget _buildHead(int duration) {
    final dirty = _dirty;
    final shortcut = widget.script.shortcut;
    final metaStyle = T.sans(size: 11.5, color: T.muted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Eyebrow('EDIT SCRIPT'),
                    const SizedBox(width: 6),
                    _DirtyBadge(dirty: dirty),
                  ],
                ),
                const SizedBox(height: 3),
                _NameInput(
                  controller: _nameCtrl,
                  focusNode: _nameFocus,
                  onChanged: (value) => setState(() => _draftName = value),
                ),
                const SizedBox(height: 1),
                Wrap(
                  spacing: 8,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Tooltip(
                      message: scriptFilePath(widget.script.fileName),
                      child: FileChip(widget.script.fileName),
                    ),
                    if (shortcut != null && shortcut.isNotEmpty) Keycaps(shortcut, size: KeycapSize.sm),
                    const MetaSep(),
                    Text('${_steps.length} 步', style: metaStyle),
                    const MetaSep(),
                    Text('总时长 ${formatSeconds(duration)} 秒', style: metaStyle),
                    const MetaSep(),
                    Text('上次保存 ${formatDateTime(widget.script.updatedAt)}', style: metaStyle),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppButton(label: '取消', variant: BtnVariant.secondary, onPressed: _requestBack),
                const SizedBox(width: 8),
                AppButton(
                  label: '保存脚本',
                  variant: BtnVariant.ink,
                  leading: const Icon(Icons.check_rounded, size: 15, color: T.bone),
                  onPressed: _handleSave,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /* ---------------------------------------------------------------- */
  /* Steps panel                                                       */
  /* ---------------------------------------------------------------- */

  Widget _buildStepsPanel(int duration) {
    return Container(
      decoration: _panelDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: T.line)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '操作步骤',
                        style: T.sans(size: 14, weight: FontWeight.w700, letterSpacing: -0.14, height: 1.25),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '直接修改每一步的内容与等待时间，或手动添加新的键鼠步骤。',
                        style: T.sans(size: 11.5, color: T.muted, height: 1.3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '共 ${_steps.length} 步 · ${formatSeconds(duration)} 秒',
                      style: T.mono(size: 11, weight: FontWeight.w400, color: T.muted),
                    ),
                    const SizedBox(width: 10),
                    _AddStepMenu(onPick: _addStep),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: T.surfaceSoft,
              child: _steps.isEmpty ? _buildStepsEmpty() : _buildStepList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepsEmpty() {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 44),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: math.max(0, constraints.maxHeight - 88)),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: T.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: T.line),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.add_rounded, size: 22, color: T.muted),
                ),
                const SizedBox(height: 12),
                Text('还没有步骤', style: T.sans(size: 15, weight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  '手动添加一个鼠标点击、键盘输入或按键步骤，开始编排脚本。',
                  textAlign: TextAlign.center,
                  style: T.sans(size: 12.5, color: T.muted, height: 1.5),
                ),
                const SizedBox(height: 16),
                AppButton(
                  label: '添加第一个步骤',
                  variant: BtnVariant.ink,
                  leading: const Icon(Icons.add_rounded, size: 14, color: T.bone),
                  onPressed: () => _addStep(StepType.click),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepList() {
    final cards = <Widget>[];
    for (var i = 0; i < _steps.length; i++) {
      final step = _steps[i];
      final id = step.id;
      cards.add(
        Padding(
          padding: EdgeInsets.only(bottom: i == _steps.length - 1 ? 0 : 8),
          child: _StepCard(
            key: _stepKeyFor(id),
            step: step,
            index: i,
            total: _steps.length,
            autoFocusField: _focusId == id,
            onChanged: (next) => _updateStep(id, next),
            onRemove: () => _removeStep(id),
            onMoveUp: () => _moveStep(id, -1),
            onMoveDown: () => _moveStep(id, 1),
          ),
        ),
      );
    }
    return SingleChildScrollView(
      controller: _stepsScroll,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: cards,
      ),
    );
  }

  /* ---------------------------------------------------------------- */
  /* Interval panel                                                    */
  /* ---------------------------------------------------------------- */

  Widget _buildIntervalPanel(int duration) {
    final waitTotal = _steps.fold<int>(0, (sum, s) => sum + s.waitMs);
    final actionTotal = math.max(0, duration - waitTotal);
    final scaleAdjusted = scaleStepWaits(_steps, _scale);
    final uniformAdjusted = uniformStepWaits(_steps, _uniformMs);
    final scaleChanges = countWaitChanges(_steps, scaleAdjusted);
    final uniformChanges = countWaitChanges(_steps, uniformAdjusted);
    final scaleTotal = calcDuration(scaleAdjusted);
    final uniformTotal = calcDuration(uniformAdjusted);

    return Container(
      decoration: _panelDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: T.line)),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: T.ink, borderRadius: BorderRadius.circular(10)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.auto_fix_high_rounded, size: 16, color: T.bone),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '一键调整间隔',
                        style: T.sans(size: 14, weight: FontWeight.w700, letterSpacing: -0.14, height: 1.25),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '批量修改每一步「与上一步间隔」的等待时间。',
                        style: T.sans(size: 11.5, color: T.muted, height: 1.45),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildModeTabs(),
                  const SizedBox(height: 14),
                  if (_intervalMode == _IntervalMode.scale)
                    _buildScaleSection(duration: duration, nextTotal: scaleTotal, changes: scaleChanges)
                  else
                    _buildUniformSection(duration: duration, nextTotal: uniformTotal, changes: uniformChanges),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.only(top: 12),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: T.line)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _summaryCell('步骤总数', '${_steps.length} 步'),
                        _summaryCell('等待合计', '${formatSeconds(waitTotal)} 秒', bordered: true),
                        _summaryCell('动作合计', '${formatSeconds(actionTotal)} 秒', bordered: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCell(String label, String value, {bool bordered = false}) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: T.sans(size: 10.5, color: T.muted, height: 1.2),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink, tabular: true, height: 1.2),
        ),
      ],
    );
    if (!bordered) return Expanded(child: content);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.only(left: 10),
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: T.line)),
        ),
        child: content,
      ),
    );
  }

  Widget _buildModeTabs() {
    Widget tab(String label, _IntervalMode? mode) {
      final active = _intervalMode == mode;
      return Expanded(
        child: HoverBuilder(
          onTap: () => setState(() => _intervalMode = mode!),
          builder: (context, hovered) => AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? T.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              boxShadow: active
                  ? const [BoxShadow(color: Color(0x0D1B1C19), spreadRadius: 1), ...T.shadowSm]
                  : null,
            ),
            child: Text(
              label,
              style: T.sans(
                size: 12.5,
                weight: FontWeight.w600,
                color: active || hovered ? T.ink : T.ink3,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0x0F1B1C19),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          tab('按比例缩放', _IntervalMode.scale),
          const SizedBox(width: 3),
          tab('统一设为', _IntervalMode.uniform),
        ],
      ),
    );
  }

  Widget _presetGrid(List<Widget> children) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: children[0]),
            const SizedBox(width: 6),
            Expanded(child: children[1]),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: children[2]),
            const SizedBox(width: 6),
            Expanded(child: children[3]),
          ],
        ),
      ],
    );
  }

  Widget _buildScaleSection({required int duration, required int nextTotal, required int changes}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text('调速倍率', style: T.sans(size: 12, weight: FontWeight.w500, color: T.ink3)),
            const Spacer(),
            Text(
              '×${_scale.toStringAsFixed(2)}',
              style: T.mono(size: 20, weight: FontWeight.w700, color: T.accentDeep, letterSpacing: -0.4),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: _ScaleSlider(
            value: _scale,
            onChanged: (value) => setState(() => _scale = value),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text('0.25× 更快', style: T.sans(size: 10.5, color: T.muted2)),
            const Spacer(),
            Text('1× 原速', style: T.sans(size: 10.5, color: T.muted2)),
            const Spacer(),
            Text('2× 更慢', style: T.sans(size: 10.5, color: T.muted2)),
          ],
        ),
        const SizedBox(height: 12),
        _presetGrid([
          for (final preset in _scalePresets)
            _PresetButton(
              label: preset.label,
              active: (_scale - preset.value).abs() < 0.001,
              onTap: () => setState(() => _scale = preset.value),
            ),
        ]),
        const SizedBox(height: 12),
        _IntervalPreview(current: duration, next: nextTotal),
        const SizedBox(height: 14),
        AppButton(
          label: changes > 0 ? '一键应用 · $changes 处间隔' : '当前倍率无变化',
          variant: BtnVariant.ink,
          height: 38,
          width: double.infinity,
          leading: const Icon(Icons.auto_fix_high_rounded, size: 15, color: T.bone),
          onPressed: changes > 0 ? _applyAdjustment : null,
        ),
        const SizedBox(height: 12),
        Text(
          '按比例缩放每一步的等待时间，动作本身的耗时保持不变。应用后再点击右上角「保存脚本」生效。',
          style: T.sans(size: 11, color: T.muted, height: 1.6),
        ),
      ],
    );
  }

  Widget _buildUniformSection({required int duration, required int nextTotal, required int changes}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const FieldLabel('每步之间等待'),
        const SizedBox(height: 12),
        NumInput(
          value: _uniformMs,
          min: 0,
          max: maxWaitMs,
          step: 50,
          suffix: 'ms',
          width: double.infinity,
          height: 38,
          align: TextAlign.left,
          fontSize: 14,
          radius: 10,
          suffixSize: 11.5,
          hPadding: 10,
          semanticsLabel: '统一间隔毫秒',
          onCommit: (value) => setState(() => _uniformMs = value),
        ),
        const SizedBox(height: 12),
        _presetGrid([
          for (final preset in _uniformPresets)
            _PresetButton(
              label: '$preset ms',
              active: _uniformMs == preset,
              onTap: () => setState(() => _uniformMs = preset),
            ),
        ]),
        const SizedBox(height: 12),
        _IntervalPreview(current: duration, next: nextTotal),
        const SizedBox(height: 14),
        AppButton(
          label: changes > 0 ? '统一设为 $_uniformMs ms · $changes 处' : '当前间隔已一致',
          variant: BtnVariant.ink,
          height: 38,
          width: double.infinity,
          leading: const Icon(Icons.auto_fix_high_rounded, size: 15, color: T.bone),
          onPressed: changes > 0 ? _applyAdjustment : null,
        ),
        const SizedBox(height: 12),
        Text(
          '会把第 2 步起的所有间隔统一为同一个值，第 1 步的「开始前等待」保持原样。',
          style: T.sans(size: 11, color: T.muted, height: 1.6),
        ),
      ],
    );
  }
}

/* ------------------------------------------------------------------ */
/* Header pieces                                                       */
/* ------------------------------------------------------------------ */

class _BreadcrumbBack extends StatelessWidget {
  final VoidCallback onTap;
  const _BreadcrumbBack({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: const Offset(-7, 0),
      child: HoverBuilder(
        onTap: onTap,
        builder: (context, hovered) => AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: hovered ? const Color(0x0F1B1C19) : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back_rounded, size: 14, color: hovered ? T.ink : T.ink3),
              const SizedBox(width: 5),
              Text(
                '脚本列表',
                style: T.sans(size: 12.5, weight: FontWeight.w600, color: hovered ? T.ink : T.ink3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DirtyBadge extends StatelessWidget {
  final bool dirty;
  const _DirtyBadge({required this.dirty});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: dirty ? T.accentSoft : const Color(0x0F1B1C19),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: dirty ? T.accent : T.muted2,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            dirty ? '有未保存修改' : '已保存',
            style: T.sans(
              size: 10.5,
              weight: FontWeight.w600,
              color: dirty ? T.accentDeep : T.muted,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _NameInput extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  const _NameInput({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
  });

  @override
  State<_NameInput> createState() => _NameInputState();
}

class _NameInputState extends State<_NameInput> {
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(covariant _NameInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocus);
      widget.focusNode.addListener(_onFocus);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() => _focused = widget.focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final textStyle = T.sans(
      size: 23,
      weight: FontWeight.w700,
      color: T.ink,
      letterSpacing: -0.46,
      height: 1.2,
    );
    return Transform.translate(
      offset: const Offset(-8, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: MouseRegion(
            cursor: SystemMouseCursors.text,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.focusNode.requestFocus(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: _focused
                      ? T.surface
                      : (_hovered ? const Color(0x0B1B1C19) : Colors.transparent),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: _focused ? T.lineStrong : Colors.transparent),
                  boxShadow: _focused
                      ? const [BoxShadow(color: Color(0x121B1C19), spreadRadius: 3)]
                      : null,
                ),
                child: TextField(
                  controller: widget.controller,
                  focusNode: widget.focusNode,
                  maxLines: 1,
                  maxLength: 32,
                  onChanged: widget.onChanged,
                  textAlignVertical: TextAlignVertical.center,
                  style: textStyle,
                  cursorWidth: 1.5,
                  cursorColor: T.ink,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    counterText: '',
                    hintText: '脚本名称',
                    hintStyle: textStyle.copyWith(color: T.muted2),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Add-step menu                                                       */
/* ------------------------------------------------------------------ */

const List<({StepType type, String desc})> _addOptions = [
  (type: StepType.click, desc: '在指定屏幕坐标点击鼠标'),
  (type: StepType.text, desc: '键入一段文字内容'),
  (type: StepType.key, desc: '按下单个按键或组合键'),
  (type: StepType.scroll, desc: '向上或向下滚动滚轮'),
];

class _AddStepMenu extends StatefulWidget {
  final ValueChanged<StepType> onPick;
  const _AddStepMenu({required this.onPick});

  @override
  State<_AddStepMenu> createState() => _AddStepMenuState();
}

class _AddStepMenuState extends State<_AddStepMenu> {
  final OverlayPortalController _portal = OverlayPortalController(debugLabel: 'add-step-menu');
  final LayerLink _link = LayerLink();
  final Object _group = Object();
  bool _open = false;

  @override
  void dispose() {
    if (_portal.isShowing) _portal.hide();
    super.dispose();
  }

  void _setOpen(bool next) {
    if (_open == next) return;
    setState(() => _open = next);
    if (next) {
      _portal.show();
    } else {
      _portal.hide();
    }
  }

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      groupId: _group,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: _buildOverlay,
        child: CompositedTransformTarget(
          link: _link,
          child: AppButton(
            label: '添加步骤',
            variant: BtnVariant.secondary,
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            fontSize: 12.5,
            leading: const Icon(Icons.add_rounded, size: 14, color: T.ink2),
            trailing: AnimatedRotation(
              turns: _open ? 0.5 : 0,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              child: const Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: T.ink3),
            ),
            onPressed: () => _setOpen(!_open),
          ),
        ),
      ),
    );
  }

  Widget _item(({StepType type, String desc}) option) {
    return _AddMenuItem(
      type: option.type,
      desc: option.desc,
      onTap: () {
        _setOpen(false);
        widget.onPick(option.type);
      },
    );
  }

  Widget _buildOverlay(BuildContext context) {
    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 6),
      child: Align(
        alignment: Alignment.topRight,
        child: TapRegion(
          groupId: _group,
          onTapOutside: (_) => _setOpen(false),
          child: Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
                _setOpen(false);
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, -4 * (1 - t)),
                  child: Transform.scale(
                    scale: 0.97 + 0.03 * t,
                    alignment: Alignment.topRight,
                    child: child,
                  ),
                ),
              ),
              child: Container(
                width: 256,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: T.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: T.lineStrong),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x611B1C19),
                      blurRadius: 46,
                      offset: Offset(0, 22),
                      spreadRadius: -18,
                    ),
                    ...T.shadowSm,
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < _addOptions.length; i++)
                      Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 0 : 1),
                        child: _item(_addOptions[i]),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddMenuItem extends StatefulWidget {
  final StepType type;
  final String desc;
  final VoidCallback onTap;

  const _AddMenuItem({required this.type, required this.desc, required this.onTap});

  @override
  State<_AddMenuItem> createState() => _AddMenuItemState();
}

class _AddMenuItemState extends State<_AddMenuItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tone = stepTone(widget.type);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered ? const Color(0x0E1B1C19) : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(8)),
                alignment: Alignment.center,
                child: Icon(stepIcon(widget.type), size: 15, color: tone.fg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      stepTypeLabel(widget.type),
                      style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink, height: 1.3),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      widget.desc,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.sans(size: 11, color: T.muted, height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Step card                                                           */
/* ------------------------------------------------------------------ */

class _StepCard extends StatefulWidget {
  final ScriptStep step;
  final int index;
  final int total;
  final bool autoFocusField;
  final ValueChanged<ScriptStep> onChanged;
  final VoidCallback onRemove;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;

  const _StepCard({
    super.key,
    required this.step,
    required this.index,
    required this.total,
    required this.autoFocusField,
    required this.onChanged,
    required this.onRemove,
    required this.onMoveUp,
    required this.onMoveDown,
  });

  @override
  State<_StepCard> createState() => _StepCardState();
}

class _StepCardState extends State<_StepCard> {
  late final TextEditingController _textCtrl;
  late final TextEditingController _keyCtrl;
  bool _hovered = false;
  bool _focusWithin = false;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.step.text);
    _keyCtrl = TextEditingController(text: widget.step.key);
  }

  @override
  void didUpdateWidget(covariant _StepCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.step.text != oldWidget.step.text && _textCtrl.text != widget.step.text) {
      _textCtrl.value = TextEditingValue(
        text: widget.step.text,
        selection: TextSelection.collapsed(offset: widget.step.text.length),
      );
    }
    if (widget.step.key != oldWidget.step.key && _keyCtrl.text != widget.step.key) {
      _keyCtrl.value = TextEditingValue(
        text: widget.step.key,
        selection: TextSelection.collapsed(offset: widget.step.key.length),
      );
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.step;
    final tone = stepTone(step.type);
    final isFirst = widget.index == 0;
    final borderColor = _focusWithin
        ? const Color(0x3D1B1C19)
        : (_hovered ? T.lineStrong : T.line);
    final keyPreview = step.type == StepType.key ? formatKeyLabel(step.key) : '';
    final showKeyPreview = step.type == StepType.key && step.key.isNotEmpty && keyPreview != step.key;

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (hasFocus) {
        if (_focusWithin != hasFocus) setState(() => _focusWithin = hasFocus);
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: T.surface,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: borderColor),
            boxShadow: _focusWithin
                ? const [
                    BoxShadow(
                      color: Color(0x731B1C19),
                      blurRadius: 26,
                      offset: Offset(0, 12),
                      spreadRadius: -20,
                    ),
                  ]
                : const [BoxShadow(color: Color(0x0A1B1C19), blurRadius: 2, offset: Offset(0, 1))],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 20,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    pad2(widget.index + 1),
                    textAlign: TextAlign.right,
                    style: T.mono(size: 11, weight: FontWeight.w600, color: T.muted2),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(8)),
                alignment: Alignment.center,
                child: Icon(stepIcon(step.type), size: 15, color: tone.fg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 52,
                          child: Text(
                            stepTypeLabel(step.type),
                            style: T.sans(size: 12, weight: FontWeight.w600, color: T.ink2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: _buildInputs(step, showKeyPreview, keyPreview)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(left: 60),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            isFirst ? '开始前等待' : '与上一步间隔',
                            style: T.sans(size: 11, color: T.muted),
                          ),
                          NumInput(
                            value: step.waitMs,
                            min: 0,
                            max: maxWaitMs,
                            step: 50,
                            suffix: 'ms',
                            width: 86,
                            semanticsLabel: '操作间隔（毫秒）',
                            onCommit: (value) => widget.onChanged(step.copyWith(waitMs: value)),
                          ),
                          Text(
                            '动作耗时约 ${actionCostMs(step)} ms',
                            style: T.sans(size: 11, color: T.muted2, tabular: true),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _StepActButton(
                    icon: Icons.keyboard_arrow_up_rounded,
                    tooltip: '上移步骤',
                    onTap: isFirst ? null : widget.onMoveUp,
                  ),
                  const SizedBox(height: 2),
                  _StepActButton(
                    icon: Icons.keyboard_arrow_down_rounded,
                    tooltip: '下移步骤',
                    onTap: widget.index == widget.total - 1 ? null : widget.onMoveDown,
                  ),
                  const SizedBox(height: 2),
                  _StepActButton(
                    icon: Icons.delete_outline_rounded,
                    tooltip: '删除步骤',
                    danger: true,
                    onTap: widget.onRemove,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInputs(ScriptStep step, bool showKeyPreview, String keyPreview) {
    switch (step.type) {
      case StepType.click:
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _MiniSelect<ClickButton>(
              value: step.button,
              width: 84,
              semanticsLabel: '鼠标按键',
              options: const [
                (value: ClickButton.left, label: '左键'),
                (value: ClickButton.right, label: '右键'),
                (value: ClickButton.double_, label: '双击'),
              ],
              onChanged: (value) => widget.onChanged(step.copyWith(button: value)),
            ),
            _CoordField(
              label: 'X',
              value: step.x,
              semanticsLabel: '点击 X 坐标',
              onCommit: (value) => widget.onChanged(step.copyWith(x: value)),
            ),
            _CoordField(
              label: 'Y',
              value: step.y,
              semanticsLabel: '点击 Y 坐标',
              onCommit: (value) => widget.onChanged(step.copyWith(y: value)),
            ),
          ],
        );
      case StepType.text:
        return AppTextField(
          controller: _textCtrl,
          hintText: '输入要键入的文本内容',
          autofocus: widget.autoFocusField,
          height: 32,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          style: T.sans(size: 12.5, color: T.ink),
          onChanged: (value) => widget.onChanged(step.copyWith(text: value)),
        );
      case StepType.key:
        return Row(
          children: [
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: AppTextField(
                  controller: _keyCtrl,
                  hintText: '如 Enter 或 Ctrl+C',
                  autofocus: widget.autoFocusField,
                  height: 32,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  style: T.mono(size: 12, weight: FontWeight.w500, color: T.ink),
                  onChanged: (value) => widget.onChanged(step.copyWith(key: value)),
                ),
              ),
            ),
            if (showKeyPreview) ...[
              const SizedBox(width: 6),
              Container(
                height: 24,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(
                  color: T.surfaceSink,
                  borderRadius: BorderRadius.circular(6),
                ),
                alignment: Alignment.center,
                child: Text(
                  keyPreview,
                  style: T.mono(size: 10.5, weight: FontWeight.w600, color: T.ink3),
                ),
              ),
            ],
          ],
        );
      case StepType.scroll:
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _MiniSelect<ScrollDirection>(
              value: step.direction,
              width: 84,
              semanticsLabel: '滚动方向',
              options: const [
                (value: ScrollDirection.down, label: '向下'),
                (value: ScrollDirection.up, label: '向上'),
              ],
              onChanged: (value) => widget.onChanged(step.copyWith(direction: value)),
            ),
            NumInput(
              value: step.amount,
              min: 1,
              max: 20,
              step: 1,
              suffix: '格',
              width: 84,
              semanticsLabel: '滚动格数',
              onCommit: (value) => widget.onChanged(step.copyWith(amount: value)),
            ),
          ],
        );
    }
  }
}

class _CoordField extends StatelessWidget {
  final String label;
  final int value;
  final String semanticsLabel;
  final ValueChanged<int> onCommit;

  const _CoordField({
    required this.label,
    required this.value,
    required this.semanticsLabel,
    required this.onCommit,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: T.mono(size: 10.5, weight: FontWeight.w600, color: T.muted2)),
        const SizedBox(width: 4),
        NumInput(
          value: value,
          min: 0,
          max: 9999,
          step: 10,
          width: 74,
          semanticsLabel: semanticsLabel,
          onCommit: onCommit,
        ),
      ],
    );
  }
}

class _StepActButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final bool danger;
  final VoidCallback? onTap;

  const _StepActButton({
    required this.icon,
    required this.tooltip,
    this.danger = false,
    this.onTap,
  });

  @override
  State<_StepActButton> createState() => _StepActButtonState();
}

class _StepActButtonState extends State<_StepActButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onTap == null;
    final Color bg;
    final Color fg;
    if (!disabled && _hovered) {
      bg = widget.danger ? T.accentSoft : const Color(0x121B1C19);
      fg = widget.danger ? T.accentDeep : T.ink;
    } else {
      bg = Colors.transparent;
      fg = T.muted;
    }
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: disabled ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Opacity(
            opacity: disabled ? 0.28 : 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOut,
              width: 26,
              height: 24,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
              alignment: Alignment.center,
              child: Icon(widget.icon, size: 14, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Mini select                                                         */
/* ------------------------------------------------------------------ */

class _MiniSelect<V> extends StatefulWidget {
  final V value;
  final double width;
  final String semanticsLabel;
  final List<({V value, String label})> options;
  final ValueChanged<V> onChanged;

  const _MiniSelect({
    required this.value,
    required this.width,
    required this.semanticsLabel,
    required this.options,
    required this.onChanged,
  });

  @override
  State<_MiniSelect<V>> createState() => _MiniSelectState<V>();
}

class _MiniSelectState<V> extends State<_MiniSelect<V>> {
  final OverlayPortalController _portal = OverlayPortalController(debugLabel: 'mini-select');
  final LayerLink _link = LayerLink();
  final Object _group = Object();
  bool _open = false;
  bool _hovered = false;

  @override
  void dispose() {
    if (_portal.isShowing) _portal.hide();
    super.dispose();
  }

  void _setOpen(bool next) {
    if (_open == next) return;
    setState(() => _open = next);
    if (next) {
      _portal.show();
    } else {
      _portal.hide();
    }
  }

  void _pick(V value) {
    _setOpen(false);
    if (value != widget.value) widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.options.firstWhere(
      (o) => o.value == widget.value,
      orElse: () => widget.options.first,
    );
    return TapRegion(
      groupId: _group,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: _buildOverlay,
        child: CompositedTransformTarget(
          link: _link,
          child: Semantics(
            label: widget.semanticsLabel,
            button: true,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _setOpen(!_open),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  width: widget.width,
                  height: 32,
                  padding: const EdgeInsets.only(left: 9, right: 8),
                  decoration: BoxDecoration(
                    color: T.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _open ? T.ink3 : (_hovered ? T.lineEm : T.lineStrong),
                    ),
                    boxShadow: _open
                        ? const [BoxShadow(color: Color(0x121B1C19), spreadRadius: 3)]
                        : null,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          current.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.sans(size: 12, weight: FontWeight.w500, color: T.ink),
                        ),
                      ),
                      const Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: T.muted),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverlay(BuildContext context) {
    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.bottomLeft,
      followerAnchor: Alignment.topLeft,
      offset: const Offset(0, 4),
      child: Align(
        alignment: Alignment.topLeft,
        child: TapRegion(
          groupId: _group,
          onTapOutside: (_) => _setOpen(false),
          child: Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
                _setOpen(false);
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, -4 * (1 - t)),
                  child: Transform.scale(
                    scale: 0.97 + 0.03 * t,
                    alignment: Alignment.topLeft,
                    child: child,
                  ),
                ),
              ),
              child: Container(
                constraints: BoxConstraints(minWidth: widget.width),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: T.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: T.lineStrong),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x611B1C19),
                      blurRadius: 40,
                      offset: Offset(0, 18),
                      spreadRadius: -18,
                    ),
                    ...T.shadowSm,
                  ],
                ),
                child: IntrinsicWidth(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final option in widget.options)
                        _MiniSelectOption(
                          label: option.label,
                          selected: option.value == widget.value,
                          onTap: () => _pick(option.value),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniSelectOption extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _MiniSelectOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_MiniSelectOption> createState() => _MiniSelectOptionState();
}

class _MiniSelectOptionState extends State<_MiniSelectOption> {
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
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: _hovered ? const Color(0x0E1B1C19) : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(
                    size: 12,
                    weight: widget.selected ? FontWeight.w600 : FontWeight.w500,
                    color: widget.selected ? T.ink : T.ink2,
                  ),
                ),
              ),
              if (widget.selected)
                const Icon(Icons.check_rounded, size: 13, color: T.accent)
              else
                const SizedBox(width: 21),
            ],
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Interval panel pieces                                               */
/* ------------------------------------------------------------------ */

class _ScaleSlider extends StatefulWidget {
  final double value;
  final ValueChanged<double> onChanged;

  const _ScaleSlider({required this.value, required this.onChanged});

  @override
  State<_ScaleSlider> createState() => _ScaleSliderState();
}

class _ScaleSliderState extends State<_ScaleSlider> {
  static const double _min = 0.25;
  static const double _max = 2.0;
  bool _hovered = false;
  bool _dragging = false;
  double _trackWidth = 0;

  double _valueForDx(double dx) {
    final usable = math.max(1.0, _trackWidth - 20);
    final ratio = ((dx - 10) / usable).clamp(0.0, 1.0);
    final raw = _min + (_max - _min) * ratio;
    final snapped = (raw * 20).round() / 20;
    return snapped.clamp(_min, _max).toDouble();
  }

  void _update(Offset local) {
    widget.onChanged(_valueForDx(local.dx));
  }

  @override
  Widget build(BuildContext context) {
    final ratio = ((widget.value - _min) / (_max - _min)).clamp(0.0, 1.0);
    return MouseRegion(
      cursor: _dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: LayoutBuilder(
        builder: (context, constraints) {
          _trackWidth = constraints.maxWidth;
          final usable = math.max(0.0, _trackWidth - 20);
          final thumbLeft = ratio * usable;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => _update(details.localPosition),
            onHorizontalDragStart: (details) {
              setState(() => _dragging = true);
              _update(details.localPosition);
            },
            onHorizontalDragUpdate: (details) => _update(details.localPosition),
            onHorizontalDragEnd: (_) => setState(() => _dragging = false),
            onHorizontalDragCancel: () => setState(() => _dragging = false),
            child: SizedBox(
              height: 20,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 7,
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: const Color(0x1A1B1C19),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 7,
                    width: math.max(0.0, thumbLeft + 10),
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: T.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  Positioned(
                    left: thumbLeft,
                    top: 0,
                    child: AnimatedScale(
                      scale: _dragging ? 1.0 : (_hovered ? 1.08 : 1.0),
                      duration: const Duration(milliseconds: 140),
                      curve: Curves.easeOut,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: T.ink, width: 2),
                          boxShadow: _dragging
                              ? const [
                                  BoxShadow(color: Color(0x2EE24B2A), spreadRadius: 5),
                                  BoxShadow(
                                    color: Color(0x3D1B1C19),
                                    blurRadius: 8,
                                    offset: Offset(0, 3),
                                  ),
                                ]
                              : const [
                                  BoxShadow(
                                    color: Color(0x3D1B1C19),
                                    blurRadius: 8,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PresetButton extends StatefulWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _PresetButton({required this.label, required this.active, required this.onTap});

  @override
  State<_PresetButton> createState() => _PresetButtonState();
}

class _PresetButtonState extends State<_PresetButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final Color bg = widget.active ? T.ink : T.surface;
    final Color fg = widget.active ? T.bone : (_hovered ? T.ink : T.ink3);
    final Color border = widget.active ? T.ink : (_hovered ? T.lineEm : T.lineStrong);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: border),
          ),
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.sans(size: 12, weight: FontWeight.w600, color: fg),
          ),
        ),
      ),
    );
  }
}

class _IntervalPreview extends StatelessWidget {
  final int current;
  final int next;

  const _IntervalPreview({required this.current, required this.next});

  @override
  Widget build(BuildContext context) {
    final diff = next - current;
    final flat = diff.abs() < 1;
    final deltaBg = flat ? const Color(0x0F1B1C19) : (diff > 0 ? T.amberSoft : T.greenSoft);
    final deltaFg = flat ? T.muted : (diff > 0 ? T.amber : T.green);
    final deltaText = flat
        ? '保持不变'
        : diff > 0
            ? '+${formatSeconds(diff.abs())} 秒'
            : '−${formatSeconds(diff.abs())} 秒';
    final maxValue = math.max(1, math.max(current, next));
    final nowFactor = (current / maxValue).clamp(0.0, 1.0).toDouble();
    final nextFactor = (next / maxValue).clamp(0.0, 1.0).toDouble();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: T.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text('总时长预览', style: T.sans(size: 11.5, color: T.muted)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: deltaBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  deltaText,
                  style: T.mono(size: 10.5, weight: FontWeight.w600, color: deltaFg),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: formatSeconds(current),
                    style: T.mono(size: 16, weight: FontWeight.w600, color: T.muted),
                  ),
                  TextSpan(
                    text: ' s',
                    style: T.mono(size: 11, weight: FontWeight.w600, color: T.muted),
                  ),
                ]),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, size: 15, color: T.muted2),
              const SizedBox(width: 8),
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: formatSeconds(next),
                    style: T.mono(size: 22, weight: FontWeight.w700, color: T.ink, letterSpacing: -0.44),
                  ),
                  TextSpan(
                    text: ' s',
                    style: T.mono(size: 11, weight: FontWeight.w600, color: T.muted),
                  ),
                ]),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _bar(nowFactor, const Color(0x331B1C19)),
          const SizedBox(height: 4),
          _bar(nextFactor, T.accent),
          const SizedBox(height: 8),
          Row(
            children: [
              _legendItem(const Color(0x331B1C19), '当前'),
              const SizedBox(width: 12),
              _legendItem(T.accent, '调整后'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bar(double factor, Color color) {
    return SizedBox(
      height: 6,
      child: Align(
        alignment: Alignment.centerLeft,
        child: AnimatedFractionallySizedBox(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.centerLeft,
          widthFactor: factor,
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
      ),
    );
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 5),
        Text(label, style: T.sans(size: 10.5, color: T.muted)),
      ],
    );
  }
}
