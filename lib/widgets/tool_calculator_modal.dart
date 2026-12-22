import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/tool_calc.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'controller_scope.dart';
import 'modal_shell.dart';
import 'text_fields.dart';
import 'tool_modal_header.dart';

const double _levelW = 58;
const double _countW = 112;
const double _staminaW = 96;
const double _costW = 112;
const double _cnyW = 132;

class _CalcVisuals {
  final IconData icon;
  final Color fg;
  final Color bg;

  const _CalcVisuals(this.icon, this.fg, this.bg);
}

_CalcVisuals _visualsFor(CalcKind kind) => switch (kind) {
  CalcKind.wuse => const _CalcVisuals(Icons.auto_awesome_outlined, T.amber, T.amberSoft),
  CalcKind.xinghui => const _CalcVisuals(Icons.diamond_outlined, T.blue, T.blueSoft),
  CalcKind.gem => const _CalcVisuals(Icons.hexagon_outlined, T.green, T.greenSoft),
};

int _parseClamped(String raw, {required int fallback, required int min, required int max}) {
  final parsed = int.tryParse(raw.trim());
  if (parsed == null) return fallback;
  if (parsed < min) return min;
  if (parsed > max) return max;
  return parsed;
}

class CalculatorModal extends StatefulWidget {
  final CalcKind kind;

  const CalculatorModal({super.key, required this.kind});

  @override
  State<CalculatorModal> createState() => _CalculatorModalState();
}

class _CalculatorModalState extends State<CalculatorModal> {
  late final TextEditingController _unitCtrl;
  late final TextEditingController _cbgCtrl;
  late final TextEditingController _staminaCtrl;
  bool _showLevelOne = true;
  bool _includeStamina = true;
  bool _cbgInitialized = false;
  int? _selectedLevel;

  CalcKind get _kind => widget.kind;

  @override
  void initState() {
    super.initState();
    _unitCtrl = TextEditingController(text: '${_kind.defaultUnitPrice}');
    _cbgCtrl = TextEditingController(text: '200');
    _staminaCtrl = TextEditingController(text: '1000');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_cbgInitialized) {
      _cbgCtrl.text = '${ControllerScope.read(context).cbgRatio}';
      _cbgInitialized = true;
    }
  }

  @override
  void dispose() {
    _unitCtrl.dispose();
    _cbgCtrl.dispose();
    _staminaCtrl.dispose();
    super.dispose();
  }

  int get _unitPrice {
    final raw = _unitCtrl.text.trim();
    if (raw.isEmpty) return 0;
    return _parseClamped(raw, fallback: 0, min: 0, max: 9999999);
  }

  int get _cbgRatio {
    final raw = _cbgCtrl.text.trim();
    if (raw.isEmpty) return 1;
    return _parseClamped(raw, fallback: 1, min: 1, max: 9999);
  }

  int get _staminaPrice {
    if (!_includeStamina) return 0;
    final raw = _staminaCtrl.text.trim();
    if (raw.isEmpty) return 0;
    return _parseClamped(raw, fallback: 0, min: 0, max: 99999);
  }

  void _onCbgChanged(String value) {
    final parsed = int.tryParse(value.trim());
    if (parsed != null) {
      ControllerScope.read(context).cbgRatio = _parseClamped('$parsed', fallback: 1, min: 1, max: 9999);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final controller = ControllerScope.read(context);
    final itemName = _kind.itemName;
    final visuals = _visualsFor(_kind);
    final rows = computeCalcRows(
      _kind,
      unitPrice: _unitPrice,
      cbgRatio: _cbgRatio,
      includeStamina: _includeStamina,
      staminaPrice: _staminaPrice,
    );

    return ModalCard(
      width: 880,
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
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
              icon: visuals.icon,
              iconBg: visuals.bg,
              iconColor: visuals.fg,
              title: _kind.title,
              sub: '输入 1 级$itemName单价、藏宝阁比例与体力价格，自动估算每一级的合成成本。',
              onClose: controller.closeTool,
            ),
            _buildInputs(itemName),
            const SizedBox(height: 12),
            _buildTable(rows, itemName),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.info_outline_rounded, size: 14, color: T.muted2),
                const SizedBox(width: 6),
                Expanded(child: Text(_kind.note, style: T.sans(size: 11.5, color: T.muted))),
                const SizedBox(width: 12),
                AppButton(
                  key: const ValueKey('calc-close-button'),
                  label: '关闭',
                  variant: BtnVariant.secondary,
                  height: 32,
                  fontSize: 12.5,
                  onPressed: controller.closeTool,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputs(String itemName) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: T.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 220,
                child: _CalcField(
                  label: '1 级$itemName单价',
                  child: AppTextField(
                    key: const ValueKey('calc-unit-price'),
                    controller: _unitCtrl,
                    height: 36,
                    maxLength: 7,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    keyboardType: TextInputType.number,
                    style: T.mono(size: 12.5, weight: FontWeight.w600, color: T.ink),
                    suffix: Text('两', style: T.mono(size: 11, weight: FontWeight.w500, color: T.muted2)),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                width: 252,
                child: _CalcField(
                  label: '藏宝阁比例',
                  child: AppTextField(
                    key: const ValueKey('calc-cbg-ratio'),
                    controller: _cbgCtrl,
                    height: 36,
                    maxLength: 4,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    keyboardType: TextInputType.number,
                    style: T.mono(size: 12.5, weight: FontWeight.w600, color: T.ink),
                    suffix: Text(
                      '元 / 3000万两',
                      style: T.mono(size: 11, weight: FontWeight.w500, color: T.muted2),
                    ),
                    onChanged: _onCbgChanged,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _ToolToggle(
                key: const ValueKey('calc-show-level1'),
                label: '显示 1 级$itemName',
                value: _showLevelOne,
                onChanged: (value) => setState(() => _showLevelOne = value),
              ),
              const SizedBox(width: 22),
              _ToolToggle(
                key: const ValueKey('calc-include-stamina'),
                label: '计算体力成本',
                value: _includeStamina,
                onChanged: (value) => setState(() => _includeStamina = value),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 84,
                child: AppTextField(
                  key: const ValueKey('calc-stamina-price'),
                  controller: _staminaCtrl,
                  height: 34,
                  maxLength: 5,
                  readOnly: !_includeStamina,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  keyboardType: TextInputType.number,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  fillColor: _includeStamina ? T.surface : T.surfaceSink,
                  style: T.mono(
                    size: 12,
                    weight: FontWeight.w600,
                    color: _includeStamina ? T.ink : T.muted2,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '两 / 10 点体力',
                style: T.sans(size: 11.5, color: _includeStamina ? T.muted : T.muted2),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerCell(String text, {double? width, TextAlign align = TextAlign.left}) {
    final child = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: align,
      style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.ink3),
    );
    if (width == null) return child;
    return SizedBox(width: width, child: child);
  }

  Widget _buildTable(List<CalcRow> rows, String itemName) {
    return Container(
      height: 356,
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: T.lineStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            color: T.surfaceSink,
            child: Row(
              children: [
                _headerCell('等级', width: _levelW, align: TextAlign.center),
                Expanded(child: _headerCell('材料')),
                if (_showLevelOne)
                  SizedBox(
                    width: _countW,
                    child: Tooltip(
                      message: '合成到目标等级所需的 1 级$itemName总数',
                      child: _headerCell('1 级$itemName', align: TextAlign.right),
                    ),
                  ),
                SizedBox(
                  width: _staminaW,
                  child: Tooltip(
                    message: '合成到目标等级累计消耗的体力',
                    child: _headerCell('总体力', align: TextAlign.right),
                  ),
                ),
                SizedBox(width: _costW, child: _headerCell('成本（两）', align: TextAlign.right)),
                SizedBox(width: _cnyW, child: _headerCell('折合人民币（元）', align: TextAlign.right)),
              ],
            ),
          ),
          Container(height: 1, color: T.line),
          Expanded(
            child: ListView.builder(
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final row = rows[index];
                return _CalcRowTile(
                  key: ValueKey('calc-row-${row.level}'),
                  row: row,
                  showLevelOne: _showLevelOne,
                  selected: _selectedLevel == row.level,
                  onTap: () => setState(
                    () => _selectedLevel = _selectedLevel == row.level ? null : row.level,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CalcField extends StatelessWidget {
  final String label;
  final Widget child;

  const _CalcField({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.ink3)),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

class _ToolToggle extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToolToggle({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 130),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: value ? T.ink : T.surface,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: value ? T.ink : T.lineEm, width: 1.2),
              ),
              alignment: Alignment.center,
              child: value ? const Icon(Icons.check_rounded, size: 11, color: T.bone) : null,
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: T.sans(
                size: 12.5,
                weight: FontWeight.w500,
                color: value ? T.ink2 : T.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalcRowTile extends StatefulWidget {
  final CalcRow row;
  final bool showLevelOne;
  final bool selected;
  final VoidCallback onTap;

  const _CalcRowTile({
    super.key,
    required this.row,
    required this.showLevelOne,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_CalcRowTile> createState() => _CalcRowTileState();
}

class _CalcRowTileState extends State<_CalcRowTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final selected = widget.selected;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? T.accentTint : (_hovered ? T.surfaceSoft : Colors.transparent),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: _levelW,
                child: Text(
                  '${row.level} 级',
                  textAlign: TextAlign.center,
                  style: T.mono(
                    size: 12,
                    weight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? T.accentDeep : T.ink2,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < row.materials.length; i++)
                      Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 0 : 1),
                        child: Text(
                          row.materials[i],
                          style: T.sans(
                            size: 11.5,
                            color: i == 0 ? T.ink3 : T.muted,
                            height: 1.4,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.showLevelOne)
                SizedBox(
                  width: _countW,
                  child: Text(
                    '${row.count}',
                    key: ValueKey('calc-row-${row.level}-count'),
                    textAlign: TextAlign.right,
                    style: T.mono(size: 12, weight: FontWeight.w600, color: T.ink3),
                  ),
                ),
              SizedBox(
                width: _staminaW,
                child: Text(
                  '${row.stamina}',
                  key: ValueKey('calc-row-${row.level}-stamina'),
                  textAlign: TextAlign.right,
                  style: T.mono(size: 12, weight: FontWeight.w500, color: T.ink3),
                ),
              ),
              SizedBox(
                width: _costW,
                child: Text(
                  row.costLabel,
                  key: ValueKey('calc-row-${row.level}-cost'),
                  textAlign: TextAlign.right,
                  style: T.mono(size: 12, weight: FontWeight.w600, color: T.ink2),
                ),
              ),
              SizedBox(
                width: _cnyW,
                child: Text(
                  row.cnyLabel,
                  key: ValueKey('calc-row-${row.level}-cny'),
                  textAlign: TextAlign.right,
                  style: T.mono(
                    size: 12,
                    weight: FontWeight.w700,
                    color: selected ? T.accentDeep : T.accentDeep.withValues(alpha: 0.9),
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
