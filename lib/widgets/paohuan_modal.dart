import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/paohuan.dart';
import '../core/utils.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'controller_scope.dart';
import 'modal_shell.dart';
import 'text_fields.dart';
import 'tool_modal_header.dart';

(Color bg, Color fg) _directionColors(PaohuanDirection direction) {
  return direction == PaohuanDirection.cost
      ? (T.amberSoft, T.amber)
      : (T.greenSoft, T.green);
}

(Color bg, Color fg) _modeColors(PaohuanMode mode) {
  return switch (mode) {
    PaohuanMode.renwu => (T.accentSoft, T.accentDeep),
    PaohuanMode.chong => (T.blueSoft, T.blue),
    PaohuanMode.yu => (T.greenSoft, T.green),
  };
}

class _PaohuanItemIcon extends StatelessWidget {
  final PaohuanItemDef def;
  final Color bg;
  final Color fg;
  final double size;
  final double radius;
  final double glyphSize;

  const _PaohuanItemIcon({
    super.key,
    required this.def,
    required this.bg,
    required this.fg,
    required this.size,
    required this.radius,
    required this.glyphSize,
  });

  Widget _fallback() {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius)),
      alignment: Alignment.center,
      child: Text(
        def.glyph,
        style: T.sans(
          size: def.glyph.length >= 3 ? glyphSize * 0.82 : glyphSize,
          weight: FontWeight.w700,
          color: fg,
          height: 1.05,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!def.hasIcon) return _fallback();
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        def.iconAsset,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stackTrace) => _fallback(),
      ),
    );
  }
}

class _EditRequest {
  final PaohuanDirection direction;
  final PaohuanItemDef def;
  final PaohuanEntry? existing;
  final double? initialPrice;

  const _EditRequest({
    required this.direction,
    required this.def,
    this.existing,
    this.initialPrice,
  });
}

class PaohuanModal extends StatefulWidget {
  final PaohuanStore store;

  const PaohuanModal({super.key, required this.store});

  @override
  State<PaohuanModal> createState() => _PaohuanModalState();
}

class _PaohuanModalState extends State<PaohuanModal> {
  final TextEditingController _huanCtrl = TextEditingController();
  final TextEditingController _settleRemarkCtrl = TextEditingController();
  bool _mini = false;
  _EditRequest? _editing;
  bool _settleOpen = false;
  PaohuanMode? _pendingMode;
  String? _notice;
  Timer? _noticeTimer;

  @override
  void initState() {
    super.initState();
    final huan = widget.store.session.huanNum;
    _huanCtrl.text = huan == null ? '' : '$huan';
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _huanCtrl.dispose();
    _settleRemarkCtrl.dispose();
    super.dispose();
  }

  void _showNotice(String message) {
    _noticeTimer?.cancel();
    setState(() => _notice = message);
    _noticeTimer = Timer(const Duration(milliseconds: 2800), () {
      if (!mounted) return;
      setState(() => _notice = null);
    });
  }

  void _closeTool() {
    ControllerScope.read(context).closeTool();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (_pendingMode != null) {
      setState(() => _pendingMode = null);
      return KeyEventResult.handled;
    }
    if (_editing != null) {
      setState(() => _editing = null);
      return KeyEventResult.handled;
    }
    if (_settleOpen) {
      setState(() => _settleOpen = false);
      return KeyEventResult.handled;
    }
    _closeTool();
    return KeyEventResult.handled;
  }

  void _toggleMini() {
    final controller = ControllerScope.read(context);
    final next = !controller.toolMini;
    if (_notice != null) _noticeTimer?.cancel();
    controller.setToolMini(next);
    setState(() {
      _mini = next;
      _notice = null;
    });
  }

  void _onHuanChanged(String raw) {
    final parsed = int.tryParse(raw.trim());
    final normalized = parsed == null || parsed < 1 ? null : parsed.clamp(1, 9999);
    widget.store.setHuanNum(normalized);
    setState(() {});
  }

  void _selectMode(PaohuanMode mode) {
    final session = widget.store.session;
    if (session.mode == mode) return;
    final dirty = session.entries.isNotEmpty || session.huanNum != null;
    if (!dirty) {
      widget.store.setMode(mode);
      _huanCtrl.clear();
      setState(() {});
      return;
    }
    setState(() => _pendingMode = mode);
  }

  void _confirmModeSwitch() {
    final target = _pendingMode;
    if (target == null) return;
    widget.store.setMode(target);
    _huanCtrl.clear();
    setState(() => _pendingMode = null);
  }

  void _onCellTap(PaohuanDirection direction, PaohuanItemDef def) {
    final store = widget.store;
    if (store.entryFor(direction, def.itemKey) != null) {
      store.incrementEntry(direction, def);
      setState(() {});
      return;
    }
    if (def.allowNonePrice) {
      store.incrementOrAdd(direction, def, unitPrice: 0);
      setState(() {});
      return;
    }
    final price = store.effectivePriceFor(def);
    if (price != null && price > 0) {
      store.incrementOrAdd(direction, def, unitPrice: price);
      setState(() {});
      return;
    }
    _openEdit(direction, def);
  }

  void _openEdit(PaohuanDirection direction, PaohuanItemDef def) {
    final existing = widget.store.entryFor(direction, def.itemKey);
    final effective = existing == null ? widget.store.effectivePriceFor(def) : null;
    setState(() {
      _editing = _EditRequest(
        direction: direction,
        def: def,
        existing: existing,
        initialPrice: effective != null && effective > 0 ? effective : null,
      );
    });
  }

  void _openEditEntry(PaohuanEntry entry) {
    final def = PaohuanCatalog.find(widget.store.session.mode, entry.direction, entry.itemKey);
    if (def == null) return;
    setState(() {
      _editing = _EditRequest(
        direction: entry.direction,
        def: def,
        existing: entry,
      );
    });
  }

  void _openSettle() {
    final session = widget.store.session;
    if (session.entries.isEmpty) {
      _showNotice('还没有记一笔，先点格子记录物品');
      return;
    }
    if (session.mode != PaohuanMode.yu) {
      final raw = _huanCtrl.text.trim();
      if (raw.isNotEmpty) {
        final huan = int.tryParse(raw);
        if (huan == null || huan < 1 || huan > 9999) {
          _showNotice('环数需为 1~9999 的整数，或留空');
          return;
        }
        widget.store.setHuanNum(huan);
      }
    }
    _settleRemarkCtrl.clear();
    setState(() => _settleOpen = true);
  }

  void _confirmSettle(String remark) {
    final record = widget.store.settle(remark: remark);
    _huanCtrl.clear();
    setState(() => _settleOpen = false);
    _showNotice('已结算本次跑环，净收益 ${formatPaohuanAmount(record.netIncome)} 万');
  }

  String _entryPriceLabel(PaohuanSession session, PaohuanEntry entry) {
    if (entry.unitPrice > 0) return '${formatPaohuanAmount(entry.unitPrice)}万';
    final def = PaohuanCatalog.find(session.mode, entry.direction, entry.itemKey);
    if (def?.allowNonePrice ?? false) return '免费';
    return '未定价';
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.store.session;
    return Focus(
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Stack(
        children: [
          if (_mini)
            KeyedSubtree(
              key: const ValueKey('ring-mini-shell'),
              child: _buildCard(context, session, mini: true),
            )
          else
            _buildCard(context, session, mini: false),
          if (_editing != null)
            Positioned.fill(child: _buildEditDialog(_editing!)),
          if (_settleOpen)
            Positioned.fill(child: _buildSettleDialog(session)),
          if (_pendingMode != null)
            Positioned.fill(
              child: KeyedSubtree(
                key: const ValueKey('ring-mode-confirm'),
                child: ConfirmDialog(
                  title: '切换模式会清空当前记录',
                  description: Text('当前${session.mode.label}记录尚未结算，切换后将无法恢复。'),
                  confirmLabel: '清空并切换',
                  cancelLabel: '取消',
                  onConfirm: _confirmModeSwitch,
                  onCancel: () => setState(() => _pendingMode = null),
                ),
              ),
            ),
          if (_notice != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 40,
              child: Center(
                child: Container(
                  key: const ValueKey('ring-notice'),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: T.ink.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: T.shadowMd,
                  ),
                  child: Text(
                    _notice!,
                    style: T.sans(size: 12.5, weight: FontWeight.w500, color: T.bone, height: 1.35),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCard(BuildContext context, PaohuanSession session, {required bool mini}) {
    final huanField = _buildHuanField(session, compact: mini);
    final topBar = mini
        ? _buildMiniTopBar(session, huanField)
        : _buildFullTopBar(session, huanField);
    return ModalCard(
      width: mini ? 470 : 1120,
      padding: mini
          ? const EdgeInsets.fromLTRB(18, 16, 18, 14)
          : const EdgeInsets.fromLTRB(24, 18, 24, 16),
      scrollable: false,
      compactWindow: mini,
      onClose: _closeTool,
      child: Column(
        mainAxisSize: mini ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ToolModalHeader(
            icon: mini ? Icons.picture_in_picture_alt_rounded : Icons.repeat_rounded,
            iconBg: mini ? T.greenSoft : T.accentSoft,
            iconColor: mini ? T.green : T.accentDeep,
            title: mini ? '跑环小窗' : '跑环记录',
            sub: mini
                ? '任务链 / 宠环 / 铸魂 · 自动保存在本机'
                : '点格 +1 记录成本与奖励，右键或「改」编辑单价、数量与备注。记录自动保存在本机。',
            onClose: _closeTool,
            actions: mini
                ? [
                    AppButton(
                      key: const ValueKey('ring-mini-toggle'),
                      label: '还原',
                      leading: const Icon(Icons.open_in_full_rounded, size: 12, color: T.ink2),
                      variant: BtnVariant.secondary,
                      height: 30,
                      fontSize: 11.5,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tooltip: '还原完整记账界面',
                      onPressed: _toggleMini,
                    ),
                  ]
                : const [],
          ),
          topBar,
          const SizedBox(height: 10),
          if (mini)
            Expanded(child: _buildMiniBody(session))
          else
            SizedBox(height: 540, child: _buildFullBody(session)),
        ],
      ),
    );
  }

  Widget _buildHuanField(PaohuanSession session, {required bool compact}) {
    if (session.mode == PaohuanMode.yu) {
      return SizedBox(
        width: compact ? 112 : 184,
        child: Container(
          height: compact ? 30 : 34,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
          decoration: BoxDecoration(
            color: T.surface,
            borderRadius: BorderRadius.circular(compact ? 8 : 10),
            border: Border.all(color: T.lineStrong),
          ),
          alignment: Alignment.center,
          child: Text(
            '已记 ${session.recordedTaskCount} 个任务',
            key: const ValueKey('ring-task-count'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.sans(
              size: compact ? 10.5 : 11.5,
              weight: FontWeight.w500,
              color: T.ink3,
              height: 1.2,
            ),
          ),
        ),
      );
    }
    return SizedBox(
      width: compact ? 104 : 184,
      child: AppTextField(
        key: const ValueKey('ring-huan-num'),
        controller: _huanCtrl,
        hintText: compact
            ? (session.mode == PaohuanMode.chong ? '环数 ×10万' : '环数')
            : null,
        prefix: compact
            ? null
            : Text('环数', style: T.sans(size: 11.5, color: T.muted)),
        suffix: !compact && session.mode == PaohuanMode.chong
            ? Text('×10万/环', style: T.sans(size: 10, color: T.muted2))
            : null,
        height: compact ? 30 : 34,
        contentPadding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
        style: T.mono(size: 12.5, weight: FontWeight.w600, color: T.ink),
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        keyboardType: TextInputType.number,
        onChanged: _onHuanChanged,
      ),
    );
  }

  Widget _buildFullTopBar(PaohuanSession session, Widget huanField) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: T.line),
      ),
      child: Row(
        children: [
          _ModeTabs(selected: session.mode, onSelect: _selectMode),
          const SizedBox(width: 12),
          huanField,
          const SizedBox(width: 18),
          _TotalStat(
            label: '奖励合计(万)',
            value: formatPaohuanAmount(session.rewardTotal),
            valueKey: const ValueKey('ring-total-reward'),
          ),
          const SizedBox(width: 20),
          _TotalStat(
            label: '成本合计(万)',
            value: formatPaohuanAmount(session.costBase),
            valueKey: const ValueKey('ring-total-cost'),
            note: session.mode == PaohuanMode.chong ? '未含固定' : null,
          ),
          const Spacer(),
          AppButton(
            key: const ValueKey('ring-mini-toggle'),
            label: '小窗模式',
            leading: const Icon(Icons.picture_in_picture_alt_rounded, size: 15, color: T.ink2),
            variant: BtnVariant.secondary,
            height: 34,
            fontSize: 12.5,
            tooltip: '切换到紧凑小窗记账',
            onPressed: _toggleMini,
          ),
          const SizedBox(width: 8),
          AppButton(
            key: const ValueKey('ring-end-button'),
            label: '结束跑环',
            variant: BtnVariant.accent,
            height: 34,
            fontSize: 12.5,
            onPressed: _openSettle,
          ),
        ],
      ),
    );
  }

  Widget _buildMiniTopBar(PaohuanSession session, Widget huanField) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: T.line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _ModeTabs(selected: session.mode, compact: true, onSelect: _selectMode),
              const Spacer(),
              huanField,
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _TotalStat(
                  label: '奖励合计(万)',
                  value: formatPaohuanAmount(session.rewardTotal),
                  valueKey: const ValueKey('ring-total-reward'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TotalStat(
                  label: '成本合计(万)',
                  value: formatPaohuanAmount(session.costBase),
                  valueKey: const ValueKey('ring-total-cost'),
                  note: session.mode == PaohuanMode.chong ? '未含固定' : null,
                ),
              ),
              const SizedBox(width: 8),
              AppButton(
                key: const ValueKey('ring-end-button'),
                label: '结束跑环',
                variant: BtnVariant.accent,
                height: 36,
                fontSize: 12.5,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                onPressed: _openSettle,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFullBody(PaohuanSession session) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _sectionHeader('成本物品', '点格 +1 · 右键或「改」编辑'),
                const SizedBox(height: 8),
                _buildGrid(session, PaohuanDirection.cost, crossAxisCount: 5),
                const SizedBox(height: 14),
                _sectionHeader('奖励物品', '点格 +1 · 右键或「改」编辑'),
                const SizedBox(height: 8),
                _buildGrid(session, PaohuanDirection.reward, crossAxisCount: 5),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
        const SizedBox(width: 16),
        SizedBox(
          width: 332,
          child: Column(
            children: [
              Expanded(flex: 5, child: _buildDetailsPanel(session)),
              const SizedBox(height: 12),
              Expanded(flex: 5, child: _buildHistoryPanel()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMiniBody(PaohuanSession session) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader('成本物品', '点格 +1'),
          const SizedBox(height: 8),
          _buildGrid(session, PaohuanDirection.cost, crossAxisCount: 3),
          const SizedBox(height: 14),
          _sectionHeader('奖励物品', '点格 +1'),
          const SizedBox(height: 8),
          _buildGrid(session, PaohuanDirection.reward, crossAxisCount: 3),
          const SizedBox(height: 14),
          _buildMiniDetailsPanel(session),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, String hint) {
    return Row(
      children: [
        Text(title, style: T.sans(size: 12.5, weight: FontWeight.w700, color: T.ink2)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.sans(size: 10.5, color: T.muted2),
          ),
        ),
      ],
    );
  }

  Widget _buildGrid(
    PaohuanSession session,
    PaohuanDirection direction, {
    required int crossAxisCount,
  }) {
    final defs = direction == PaohuanDirection.cost
        ? PaohuanCatalog.costFor(session.mode)
        : PaohuanCatalog.rewardFor(session.mode);
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: defs.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        mainAxisExtent: 52,
      ),
      itemBuilder: (context, index) {
        final def = defs[index];
        final entry = session.entryFor(direction, def.itemKey);
        return _RingCell(
          key: ValueKey('ring-${direction.name}-cell-${def.itemKey}'),
          direction: direction,
          def: def,
          entry: entry,
          effectivePrice: widget.store.effectivePriceFor(def),
          onTap: () => _onCellTap(direction, def),
          onEdit: () => _openEdit(direction, def),
        );
      },
    );
  }

  Widget _detailsHeader(PaohuanSession session, {required bool showHint}) {
    return Row(
      children: [
        Text('已记明细', style: T.sans(size: 12.5, weight: FontWeight.w700, color: T.ink2)),
        const SizedBox(width: 6),
        Container(
          height: 16,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: const Color(0x0E1B1C19),
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: Text(
            '${session.entries.length} 项',
            style: T.sans(size: 10, weight: FontWeight.w600, color: T.muted, height: 1.2),
          ),
        ),
        const Spacer(),
        if (showHint)
          Text('点击修改', style: T.sans(size: 10.5, color: T.muted2)),
      ],
    );
  }

  Widget _buildDetailsPanel(PaohuanSession session) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: T.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _detailsHeader(session, showHint: true),
          const SizedBox(height: 8),
          Expanded(
            child: session.entries.isEmpty
                ? Center(
                    child: Text(
                      '还没有记录，点上方格子 +1',
                      textAlign: TextAlign.center,
                      style: T.sans(size: 11.5, color: T.muted2, height: 1.5),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: session.entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final entry = session.entries[index];
                      return _DetailRow(
                        key: ValueKey('ring-detail-${entry.direction.name}-${entry.itemKey}'),
                        entry: entry,
                        priceLabel: _entryPriceLabel(session, entry),
                        onTap: () => _openEditEntry(entry),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniDetailsPanel(PaohuanSession session) {
    final entries = session.entries;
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
          _detailsHeader(session, showHint: true),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text(
                  '还没有记录，点上方格子 +1',
                  textAlign: TextAlign.center,
                  style: T.sans(size: 11.5, color: T.muted2, height: 1.5),
                ),
              ),
            )
          else
            for (var i = 0; i < entries.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              _DetailRow(
                key: ValueKey('ring-detail-${entries[i].direction.name}-${entries[i].itemKey}'),
                entry: entries[i],
                priceLabel: _entryPriceLabel(session, entries[i]),
                onTap: () => _openEditEntry(entries[i]),
              ),
            ],
        ],
      ),
    );
  }

  Widget _buildHistoryPanel() {
    final records = widget.store.records;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: T.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('历史记录', style: T.sans(size: 12.5, weight: FontWeight.w700, color: T.ink2)),
              const SizedBox(width: 6),
              Container(
                height: 16,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: const Color(0x0E1B1C19),
                  borderRadius: BorderRadius.circular(999),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${records.length} 条',
                  style: T.sans(size: 10, weight: FontWeight.w600, color: T.muted, height: 1.2),
                ),
              ),
              const Spacer(),
              Text('仅保存在本机', style: T.sans(size: 10.5, color: T.muted2)),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: records.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.history_rounded, size: 22, color: T.muted2),
                        const SizedBox(height: 6),
                        Text(
                          '还没有结算记录',
                          style: T.sans(size: 11.5, color: T.muted2),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: records.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) => _HistoryRow(
                      key: ValueKey('ring-history-${records[index].id}'),
                      record: records[index],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditDialog(_EditRequest request) {
    return _PaohuanEditDialog(
      key: ValueKey('ring-edit-dialog-${request.direction.name}-${request.def.itemKey}'),
      direction: request.direction,
      def: request.def,
      existing: request.existing,
      initialPrice: request.initialPrice,
      onCancel: () => setState(() => _editing = null),
      onDelete: () {
        widget.store.removeEntry(request.direction, request.def.itemKey);
        setState(() => _editing = null);
      },
      onSave: (qty, price, remark) {
        widget.store.upsertEntry(
          direction: request.direction,
          def: request.def,
          qty: qty,
          unitPrice: price,
          remark: remark,
        );
        setState(() => _editing = null);
      },
    );
  }

  Widget _buildSettleDialog(PaohuanSession session) {
    return _PaohuanSettleDialog(
      key: const ValueKey('ring-settle-dialog'),
      session: session,
      remarkController: _settleRemarkCtrl,
      onCancel: () => setState(() => _settleOpen = false),
      onConfirm: _confirmSettle,
    );
  }
}

class _ModeTabs extends StatelessWidget {
  final PaohuanMode selected;
  final bool compact;
  final ValueChanged<PaohuanMode> onSelect;

  const _ModeTabs({
    required this.selected,
    required this.onSelect,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(compact ? 2.5 : 3),
      decoration: BoxDecoration(
        color: const Color(0x0E1B1C19),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < PaohuanMode.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            _ModeTab(
              key: ValueKey('ring-mode-${PaohuanMode.values[i].name}'),
              mode: PaohuanMode.values[i],
              selected: selected == PaohuanMode.values[i],
              compact: compact,
              onTap: () => onSelect(PaohuanMode.values[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModeTab extends StatefulWidget {
  final PaohuanMode mode;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _ModeTab({
    super.key,
    required this.mode,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  @override
  State<_ModeTab> createState() => _ModeTabState();
}

class _ModeTabState extends State<_ModeTab> {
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
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          height: widget.compact ? 27 : 30,
          padding: EdgeInsets.symmetric(horizontal: widget.compact ? 10 : 13),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.selected
                ? T.ink
                : (_hovered ? T.surface.withValues(alpha: 0.72) : Colors.transparent),
            borderRadius: BorderRadius.circular(9),
            boxShadow: widget.selected ? T.shadowSm : null,
          ),
          child: Text(
            widget.mode.label,
            style: T.sans(
              size: widget.compact ? 11.5 : 12.5,
              weight: FontWeight.w600,
              color: widget.selected ? T.bone : (_hovered ? T.ink : T.ink3),
              height: 1.2,
            ),
          ),
        ),
      ),
    );
  }
}

class _TotalStat extends StatelessWidget {
  final String label;
  final String value;
  final String? note;
  final Key? valueKey;

  const _TotalStat({
    required this.label,
    required this.value,
    this.note,
    this.valueKey,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: T.sans(size: 10.5, weight: FontWeight.w500, color: T.muted, height: 1.15),
        ),
        const SizedBox(height: 3),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              value,
              key: valueKey,
              style: T.sans(
                size: 17,
                weight: FontWeight.w700,
                color: T.ink,
                height: 1.1,
                tabular: true,
              ),
            ),
            if (note != null) ...[
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  note!,
                  style: T.sans(size: 10, color: T.muted2, height: 1.1),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _RingCell extends StatefulWidget {
  final PaohuanDirection direction;
  final PaohuanItemDef def;
  final PaohuanEntry? entry;
  final double? effectivePrice;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  const _RingCell({
    super.key,
    required this.direction,
    required this.def,
    required this.entry,
    required this.effectivePrice,
    required this.onTap,
    required this.onEdit,
  });

  @override
  State<_RingCell> createState() => _RingCellState();
}

class _RingCellState extends State<_RingCell> {
  bool _hovered = false;

  String get _priceLabel {
    final entry = widget.entry;
    if (entry != null) {
      if (entry.unitPrice > 0) return '${formatPaohuanAmount(entry.unitPrice)}万';
      if (widget.def.allowNonePrice) return '免费';
      return '未定价';
    }
    if (widget.def.allowNonePrice) return '免费';
    final effective = widget.effectivePrice;
    if (effective != null && effective > 0) return '${formatPaohuanAmount(effective)}万';
    return '点格 +1';
  }

  Color get _priceColor {
    final entry = widget.entry;
    if (entry != null) {
      if (entry.unitPrice > 0) return T.ink3;
      if (widget.def.allowNonePrice) return T.green;
      return T.amber;
    }
    if (widget.def.allowNonePrice) return T.green;
    final effective = widget.effectivePrice;
    if (effective != null && effective > 0) return T.ink3;
    return T.muted2;
  }

  @override
  Widget build(BuildContext context) {
    final (toneBg, toneFg) = _directionColors(widget.direction);
    final entry = widget.entry;
    final hasEntry = entry != null;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onSecondaryTap: widget.onEdit,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 5),
          decoration: BoxDecoration(
            color: _hovered ? T.surface : (hasEntry ? T.surface : T.surfaceSoft),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: _hovered
                  ? T.lineEm
                  : (hasEntry ? toneFg.withValues(alpha: 0.34) : T.line),
            ),
            boxShadow: _hovered ? T.shadowSm : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _PaohuanItemIcon(
                    key: ValueKey('ring-icon-${widget.direction.name}-${widget.def.itemKey}'),
                    def: widget.def,
                    bg: toneBg,
                    fg: toneFg,
                    size: 22,
                    radius: 6,
                    glyphSize: 8.5,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.def.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.ink, height: 1.2),
                    ),
                  ),
                  if (entry != null) ...[
                    const SizedBox(width: 4),
                    Container(
                      height: 16,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(color: T.ink, borderRadius: BorderRadius.circular(5)),
                      alignment: Alignment.center,
                      child: Text(
                        '×${entry.qty}',
                        style: T.mono(size: 9.5, weight: FontWeight.w700, color: T.bone, height: 1.1),
                      ),
                    ),
                  ],
                ],
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _priceLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.mono(size: 10, weight: FontWeight.w600, color: _priceColor, height: 1.15),
                    ),
                  ),
                  GestureDetector(
                    key: ValueKey('ring-edit-${widget.direction.name}-${widget.def.itemKey}'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onEdit,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 4, top: 1, bottom: 1),
                        child: Text(
                          '改',
                          style: T.sans(
                            size: 10,
                            weight: FontWeight.w600,
                            color: _hovered ? T.accentDeep : T.muted,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final PaohuanEntry entry;
  final String priceLabel;
  final VoidCallback onTap;

  const _DetailRow({
    super.key,
    required this.entry,
    required this.priceLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (toneBg, toneFg) = _directionColors(entry.direction);
    final priceColor = priceLabel == '未定价'
        ? T.amber
        : (priceLabel == '免费' ? T.green : T.ink);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: T.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: T.line),
        ),
        child: Row(
          children: [
            Container(
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(color: toneBg, borderRadius: BorderRadius.circular(5)),
              alignment: Alignment.center,
              child: Text(
                entry.direction.label,
                style: T.sans(size: 9.5, weight: FontWeight.w700, color: toneFg, height: 1.1),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.sans(size: 12, weight: FontWeight.w600, color: T.ink, height: 1.25),
                  ),
                  if (entry.remark.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '备注：${entry.remark}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.sans(size: 10, color: T.muted, height: 1.25),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '×${entry.qty}',
              style: T.mono(size: 11, weight: FontWeight.w600, color: T.ink3, height: 1.2),
            ),
            const SizedBox(width: 8),
            Text(
              priceLabel,
              style: T.mono(size: 11, weight: FontWeight.w700, color: priceColor, height: 1.2),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  final PaohuanRecord record;

  const _HistoryRow({super.key, required this.record});

  @override
  Widget build(BuildContext context) {
    final (modeBg, modeFg) = _modeColors(record.mode);
    final netColor = record.netIncome >= 0 ? T.green : T.accentDeep;
    final parts = <String>[
      '奖 ${formatPaohuanAmount(record.rewardTotal)}',
      '成 ${formatPaohuanAmount(record.costTotal)}',
      if (record.fixedCost > 0) '含固定 ${formatPaohuanAmount(record.fixedCost)}',
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: T.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                height: 17,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(color: modeBg, borderRadius: BorderRadius.circular(5)),
                alignment: Alignment.center,
                child: Text(
                  record.mode.label,
                  style: T.sans(size: 9.5, weight: FontWeight.w700, color: modeFg, height: 1.1),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  formatDateTime(record.createdAt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(size: 10.5, color: T.muted),
                ),
              ),
              Text(
                '${formatPaohuanAmount(record.netIncome)}万',
                style: T.mono(size: 12, weight: FontWeight.w700, color: netColor, height: 1.2),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: Text(
                  parts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(size: 10.5, color: T.ink3, height: 1.25),
                ),
              ),
              if (record.huanNum != null) ...[
                const SizedBox(width: 6),
                Text(
                  '${record.huanNum} 环',
                  style: T.mono(size: 10, weight: FontWeight.w600, color: T.muted, height: 1.2),
                ),
              ],
            ],
          ),
          if (record.remark.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '备注：${record.remark}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.sans(size: 10.5, color: T.muted, height: 1.25),
              ),
            ),
        ],
      ),
    );
  }
}

class _PaohuanEditDialog extends StatefulWidget {
  final PaohuanDirection direction;
  final PaohuanItemDef def;
  final PaohuanEntry? existing;
  final double? initialPrice;
  final VoidCallback onCancel;
  final VoidCallback onDelete;
  final void Function(int qty, double unitPrice, String remark) onSave;

  const _PaohuanEditDialog({
    super.key,
    required this.direction,
    required this.def,
    required this.existing,
    required this.initialPrice,
    required this.onCancel,
    required this.onDelete,
    required this.onSave,
  });

  @override
  State<_PaohuanEditDialog> createState() => _PaohuanEditDialogState();
}

class _PaohuanEditDialogState extends State<_PaohuanEditDialog> {
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _remarkCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _qtyCtrl = TextEditingController(text: '${existing?.qty ?? 1}');
    final initialPrice = existing != null ? existing.unitPrice : (widget.initialPrice ?? 0);
    _priceCtrl = TextEditingController(
      text: initialPrice > 0 ? formatPaohuanAmount(initialPrice) : '',
    );
    _remarkCtrl = TextEditingController(text: existing?.remark ?? '');
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _remarkCtrl.dispose();
    super.dispose();
  }

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  void _stepQty(int delta) {
    final current = int.tryParse(_qtyCtrl.text.trim()) ?? 1;
    final next = (current + delta).clamp(1, 999999);
    final text = '$next';
    _qtyCtrl.text = text;
    _qtyCtrl.selection = TextSelection(baseOffset: 0, extentOffset: text.length);
    if (_error != null) setState(() => _error = null);
  }

  void _submit() {
    final qty = int.tryParse(_qtyCtrl.text.trim());
    if (qty == null || qty < 1 || qty > 999999) {
      setState(() => _error = '数量需为 1~999999 的整数');
      return;
    }
    final priceRaw = _priceCtrl.text.trim();
    var price = 0.0;
    if (priceRaw.isNotEmpty) {
      if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(priceRaw)) {
        setState(() => _error = '单价格式不正确，最多保留两位小数');
        return;
      }
      price = double.tryParse(priceRaw) ?? 0;
      if (price <= 0) {
        setState(() => _error = '单价需大于 0，或留空按 0 计入');
        return;
      }
      price = roundPaohuanMoney(price);
    }
    final remark = _remarkCtrl.text.trim();
    if (remark.length > 15) {
      setState(() => _error = '备注最多 15 字');
      return;
    }
    widget.onSave(qty, price, remark);
  }

  @override
  Widget build(BuildContext context) {
    final (dirBg, dirFg) = _directionColors(widget.direction);
    final isEdit = widget.existing != null;
    final title = isEdit ? '编辑 — ${widget.def.name}' : '记录 — ${widget.def.name}';
    final priceHint = widget.def.allowNonePrice
        ? '该类目允许不填单价，留空按 0 计入。'
        : '填写的正数单价会保存在本机，下次点格自动带价。';
    return ModalCard(
      width: 430,
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      onClose: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PaohuanItemIcon(
                key: const ValueKey('ring-edit-icon'),
                def: widget.def,
                bg: dirBg,
                fg: dirFg,
                size: 38,
                radius: 11,
                glyphSize: 11,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: T.sans(size: 16.5, weight: FontWeight.w700, height: 1.3)),
                    const SizedBox(height: 3),
                    Text(
                      '${widget.direction.label}物品 · 数量、单价与备注',
                      style: T.sans(size: 12, color: T.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
              IconBtn(icon: Icons.close_rounded, tooltip: '取消', onPressed: widget.onCancel),
            ],
          ),
          const SizedBox(height: 16),
          _editLabel('数量'),
          const SizedBox(height: 6),
          Row(
            children: [
              IconBtn(
                key: const ValueKey('ring-edit-qty-minus'),
                icon: Icons.remove_rounded,
                width: 32,
                height: 32,
                onPressed: () => _stepQty(-1),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 90,
                child: AppTextField(
                  key: const ValueKey('ring-edit-qty'),
                  controller: _qtyCtrl,
                  height: 32,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  style: T.mono(size: 13, weight: FontWeight.w600, color: T.ink),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  keyboardType: TextInputType.number,
                  onChanged: _clearError,
                ),
              ),
              const SizedBox(width: 8),
              IconBtn(
                key: const ValueKey('ring-edit-qty-plus'),
                icon: Icons.add_rounded,
                width: 32,
                height: 32,
                onPressed: () => _stepQty(1),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '也可直接输入 1~999999',
                  style: T.sans(size: 11, color: T.muted2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _editLabel('单价(万)'),
          const SizedBox(height: 6),
          AppTextField(
            key: const ValueKey('ring-edit-price'),
            controller: _priceCtrl,
            hintText: widget.def.allowNonePrice ? '可留空' : '例如 12.5',
            suffix: Text('万', style: T.sans(size: 11.5, color: T.muted)),
            height: 36,
            style: T.mono(size: 13, weight: FontWeight.w600, color: T.ink),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              LengthLimitingTextInputFormatter(9),
            ],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: _clearError,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              priceHint,
              style: T.sans(size: 10.5, color: T.muted2, height: 1.45),
            ),
          ),
          const SizedBox(height: 12),
          _editLabel('备注(可选)'),
          const SizedBox(height: 6),
          AppTextField(
            key: const ValueKey('ring-edit-remark'),
            controller: _remarkCtrl,
            hintText: '最多 15 字',
            maxLength: 15,
            height: 36,
            style: T.sans(size: 12.5, color: T.ink),
            onChanged: _clearError,
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) FieldError(_error!),
          const SizedBox(height: 18),
          Row(
            children: [
              if (isEdit)
                AppButton(
                  key: const ValueKey('ring-edit-delete'),
                  label: '删除',
                  variant: BtnVariant.ghostDanger,
                  height: 34,
                  fontSize: 12.5,
                  onPressed: widget.onDelete,
                ),
              const Spacer(),
              AppButton(
                key: const ValueKey('ring-edit-cancel'),
                label: '取消',
                variant: BtnVariant.secondary,
                height: 34,
                fontSize: 12.5,
                onPressed: widget.onCancel,
              ),
              const SizedBox(width: 8),
              AppButton(
                key: const ValueKey('ring-edit-save'),
                label: '保存',
                variant: BtnVariant.ink,
                height: 34,
                fontSize: 12.5,
                onPressed: _submit,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _editLabel(String text) {
    return Text(
      text,
      style: T.sans(size: 12, weight: FontWeight.w600, color: T.ink2, height: 1.3),
    );
  }
}

class _PaohuanSettleDialog extends StatelessWidget {
  final PaohuanSession session;
  final TextEditingController remarkController;
  final VoidCallback onCancel;
  final ValueChanged<String> onConfirm;

  const _PaohuanSettleDialog({
    super.key,
    required this.session,
    required this.remarkController,
    required this.onCancel,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    return ModalCard(
      width: 440,
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      onClose: onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: T.accentSoft, borderRadius: BorderRadius.circular(11)),
                alignment: Alignment.center,
                child: const Icon(Icons.flag_rounded, size: 19, color: T.accentDeep),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '结束跑环',
                      style: T.sans(size: 16.5, weight: FontWeight.w700, height: 1.3),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${session.mode.label} · 共 ${session.entries.length} 项明细',
                      style: T.sans(size: 12, color: T.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
              IconBtn(icon: Icons.close_rounded, tooltip: '继续记账', onPressed: onCancel),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _SettleStat(
                  label: '奖励(万)',
                  value: formatPaohuanAmount(session.rewardTotal),
                  valueKey: const ValueKey('ring-settle-reward'),
                  color: T.ink,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SettleStat(
                  label: '成本(万)',
                  value: formatPaohuanAmount(session.costTotal),
                  valueKey: const ValueKey('ring-settle-cost'),
                  color: T.ink,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SettleStat(
                  label: '净收益(万)',
                  value: formatPaohuanAmount(session.netIncome),
                  valueKey: const ValueKey('ring-settle-net'),
                  color: session.netIncome >= 0 ? T.green : T.accentDeep,
                ),
              ),
            ],
          ),
          if (session.mode == PaohuanMode.chong) ...[
            const SizedBox(height: 10),
            _NoteLine(
              key: const ValueKey('ring-settle-fixed'),
              tone: T.blue,
              text: session.huanNum == null
                  ? '未填环数，固定成本按 0 计；宠环每环固定 10 万。'
                  : '已计入固定成本 ${formatPaohuanAmount(session.fixedCost)} 万（${session.huanNum} 环 × 10 万/环）。',
            ),
          ],
          if (session.unpricedCount > 0) ...[
            const SizedBox(height: 8),
            _NoteLine(
              key: const ValueKey('ring-settle-unpriced'),
              tone: T.amber,
              text: '有 ${session.unpricedCount} 项未填单价，结算时按 0 计入。可取消后到明细里补价。',
            ),
          ],
          const SizedBox(height: 14),
          Text(
            '备注(可选)',
            style: T.sans(size: 12, weight: FontWeight.w600, color: T.ink2, height: 1.3),
          ),
          const SizedBox(height: 6),
          AppTextField(
            key: const ValueKey('ring-settle-remark'),
            controller: remarkController,
            hintText: '最多 15 字，例如 自用 / 代跑 / 收购',
            maxLength: 15,
            height: 36,
            style: T.sans(size: 12.5, color: T.ink),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  '确认后写入本地历史，并开始新一轮${session.mode.label}记录。',
                  style: T.sans(size: 11, color: T.muted, height: 1.45),
                ),
              ),
              const SizedBox(width: 10),
              AppButton(
                key: const ValueKey('ring-settle-cancel'),
                label: '继续记账',
                variant: BtnVariant.secondary,
                height: 34,
                fontSize: 12.5,
                onPressed: onCancel,
              ),
              const SizedBox(width: 8),
              AppButton(
                key: const ValueKey('ring-settle-confirm'),
                label: '确认结算',
                variant: BtnVariant.accent,
                height: 34,
                fontSize: 12.5,
                onPressed: () => onConfirm(remarkController.text.trim()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SettleStat extends StatelessWidget {
  final String label;
  final String value;
  final Key valueKey;
  final Color color;

  const _SettleStat({
    required this.label,
    required this.value,
    required this.valueKey,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: T.line),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: T.sans(size: 10.5, color: T.muted, height: 1.2)),
          const SizedBox(height: 5),
          Text(
            value,
            key: valueKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.sans(
              size: 18,
              weight: FontWeight.w700,
              color: color,
              height: 1.1,
              tabular: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoteLine extends StatelessWidget {
  final Color tone;
  final String text;

  const _NoteLine({super.key, required this.tone, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.info_outline_rounded, size: 14, color: tone),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: T.sans(size: 11, color: T.ink3, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}
