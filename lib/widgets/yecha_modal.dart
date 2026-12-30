import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/yecha.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'controller_scope.dart';
import 'modal_shell.dart';
import 'text_fields.dart';
import 'tool_modal_header.dart';

enum _YechaBannerKind { god, hidden, darkGold, doomed, ten }

class _YechaBannerData {
  final _YechaBannerKind kind;
  final String title;
  final String subtitle;
  final String? emoji;

  const _YechaBannerData({
    required this.kind,
    required this.title,
    required this.subtitle,
    this.emoji,
  });
}

class YechaModal extends StatefulWidget {
  final YechaStore store;

  const YechaModal({super.key, required this.store});

  @override
  State<YechaModal> createState() => _YechaModalState();
}

class _YechaModalState extends State<YechaModal> {
  static const int _miniExpandThreshold = 10;

  late String _selectedDateKey;
  YechaCategory _category = YechaCategory.wannian;
  String? _selectedOptionKey;
  _YechaBannerData? _banner;
  Timer? _bannerTimer;
  String? _notice;
  Timer? _noticeTimer;
  YechaEntry? _editingEntry;
  bool _priceOpen = false;
  bool _datePickerOpen = false;
  YechaReportPeriod? _reportPeriod;
  bool _retainOpen = false;
  bool _mini = false;
  bool _miniDateOpen = false;
  bool _miniRecordsExpanded = false;
  final ScrollController _recordsScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _selectedDateKey = yechaTodayKey();
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _noticeTimer?.cancel();
    _recordsScroll.dispose();
    super.dispose();
  }

  void _toggleMini() {
    final controller = ControllerScope.read(context);
    final next = !controller.toolMini;
    if (_notice != null) _noticeTimer?.cancel();
    controller.setToolMini(next);
    setState(() {
      _mini = next;
      _miniDateOpen = false;
      _miniRecordsExpanded = false;
      _notice = null;
    });
  }

  void _closeTool() {
    ControllerScope.read(context).closeTool();
  }

  void _showNotice(String message) {
    _noticeTimer?.cancel();
    setState(() => _notice = message);
    _noticeTimer = Timer(const Duration(milliseconds: 2800), () {
      if (!mounted) return;
      setState(() => _notice = null);
    });
  }

  void _showBanner(_YechaBannerData data) {
    _bannerTimer?.cancel();
    setState(() => _banner = data);
    _bannerTimer = Timer(const Duration(milliseconds: 3200), () {
      if (!mounted) return;
      setState(() => _banner = null);
    });
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (_retainOpen) {
      setState(() => _retainOpen = false);
      return KeyEventResult.handled;
    }
    if (_datePickerOpen) {
      setState(() => _datePickerOpen = false);
      return KeyEventResult.handled;
    }
    if (_priceOpen) {
      setState(() => _priceOpen = false);
      return KeyEventResult.handled;
    }
    if (_editingEntry != null) {
      setState(() => _editingEntry = null);
      return KeyEventResult.handled;
    }
    if (_reportPeriod != null) {
      setState(() => _reportPeriod = null);
      return KeyEventResult.handled;
    }
    if (_mini && _miniRecordsExpanded) {
      setState(() => _miniRecordsExpanded = false);
      return KeyEventResult.handled;
    }
    _closeTool();
    return KeyEventResult.handled;
  }

  _YechaBannerData _tierBanner(YechaRewardOption option) {
    if (option.goldTurtles >= 4) {
      return const _YechaBannerData(
        kind: _YechaBannerKind.darkGold,
        title: '四黄到手 · 差一步美满',
        subtitle: '再来一只就是五黄，先别哭！',
        emoji: '😭',
      );
    }
    return const _YechaBannerData(
      kind: _YechaBannerKind.darkGold,
      title: '三黄到手！',
      subtitle: '稳扎稳打，离五黄还差两步',
    );
  }

  void _addOption(YechaRewardOption option) {
    final entry = widget.store.addEntry(
      dateKey: _selectedDateKey,
      option: option,
    );
    setState(() => _selectedOptionKey = option.key);
    _scrollRecordsToTop(animate: true);
    if (option.isGod) {
      _showBanner(
        const _YechaBannerData(
          kind: _YechaBannerKind.god,
          title: '狗托五黄！',
          subtitle: '成群金龟齐出海，这波奖励直接拉满！',
        ),
      );
    } else if (option.isHidden) {
      _showBanner(
        _YechaBannerData(
          kind: _YechaBannerKind.hidden,
          title: '你小子真行，隐藏款！',
          subtitle: '${option.name} · ${option.rewardDesc} 到手',
        ),
      );
    } else if (option.goldTurtles == 4 || option.goldTurtles == 3) {
      _showBanner(_tierBanner(option));
    } else if (option.isHuahun) {
      final streak = yechaHuahunStreak(
        widget.store.entriesFor(_selectedDateKey),
      );
      if (streak >= 10) {
        final number = yechaChineseNumber(streak);
        _showBanner(
          _YechaBannerData(
            kind: _YechaBannerKind.ten,
            title: '$number连画魂！',
            subtitle: streak >= 20
                ? '你已经无敌了，大A都没你能绿！'
                : '$number连画魂，你是来给网易送温暖的吗？',
          ),
        );
      } else if (streak == 3) {
        _showBanner(
          const _YechaBannerData(
            kind: _YechaBannerKind.doomed,
            title: '你真是个倒霉鬼！',
            subtitle: '连续 3 次画魂，手气绿得发慌',
          ),
        );
      }
    } else if (entry.earnings > 0) {
      // Avoid spamming notices for every normal add; the list and total update directly.
    }
  }

  void _onRecordTap(YechaEntry entry, YechaRewardOption option) {
    if (option.isGod) {
      _showBanner(
        const _YechaBannerData(
          kind: _YechaBannerKind.god,
          title: '狗托五黄！',
          subtitle: '成群金龟齐出海，这波奖励直接拉满！',
        ),
      );
    } else if (option.isHidden) {
      _showBanner(
        _YechaBannerData(
          kind: _YechaBannerKind.hidden,
          title: '你小子真行，隐藏款！',
          subtitle: '${option.name} · ${option.rewardDesc} 到手',
        ),
      );
    } else if (option.goldTurtles == 4 || option.goldTurtles == 3) {
      _showBanner(_tierBanner(option));
    }
  }

  void _scrollRecordsToTop({bool animate = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_recordsScroll.hasClients) return;
      if (animate) {
        _recordsScroll.animateTo(
          0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
        );
      } else {
        _recordsScroll.jumpTo(0);
      }
    });
  }

  void _selectDate(String key) {
    final changed = _selectedDateKey != key;
    setState(() {
      if (changed) {
        _selectedDateKey = key;
        _selectedOptionKey = null;
        _miniRecordsExpanded = false;
      }
      if (_mini) _miniDateOpen = false;
    });
    if (changed) _scrollRecordsToTop();
  }

  void _pickDate(String key) {
    final changed = _selectedDateKey != key;
    setState(() {
      _datePickerOpen = false;
      _miniDateOpen = false;
      if (changed) {
        _selectedDateKey = key;
        _selectedOptionKey = null;
        _miniRecordsExpanded = false;
      }
    });
    if (changed) _scrollRecordsToTop();
  }

  void _saveCurrentDay() {
    final entries = widget.store.entriesFor(_selectedDateKey);
    if (entries.isEmpty) {
      _showNotice('还没有记录，先点左侧奖励添加到列表');
      return;
    }
    final comparison = yechaCompareDay(widget.store, _selectedDateKey);
    if (comparison.isDropHalf) {
      setState(() => _retainOpen = true);
      return;
    }
    _commitSave();
  }

  void _commitSave() {
    final entries = widget.store.entriesFor(_selectedDateKey);
    final saved = widget.store.saveDay(_selectedDateKey);
    setState(() => _retainOpen = false);
    if (saved) {
      _showNotice(
        '已保存 ${yechaShortDate(_selectedDateKey)} 的 ${entries.length} 条夜叉记录',
      );
    }
  }

  void _openEdit(YechaEntry entry) {
    setState(() => _editingEntry = entry);
  }

  void _applyEdit(double earnings) {
    final entry = _editingEntry;
    if (entry == null) return;
    widget.store.updateEarnings(_selectedDateKey, entry.id, earnings);
    setState(() => _editingEntry = null);
    _showNotice('已修改收益为 ${formatYechaAmount(earnings)}w');
  }

  void _deleteEntry(YechaEntry entry) {
    widget.store.removeEntry(_selectedDateKey, entry.id);
    setState(() => _editingEntry = null);
    _showNotice('已删除该条夜叉记录');
  }

  void _deleteFromRow(YechaEntry entry) {
    widget.store.removeEntry(_selectedDateKey, entry.id);
    setState(() {});
    _showNotice('已删除该条夜叉记录');
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.store.entriesFor(_selectedDateKey);
    final comparison = yechaCompareDay(widget.store, _selectedDateKey);
    final editing = _editingEntry;
    final editingOption = editing == null
        ? null
        : YechaCatalog.byKey(editing.optionKey);
    return Focus(
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Stack(
        children: [
          if (_mini)
            KeyedSubtree(
              key: const ValueKey('yecha-mini-shell'),
              child: _buildCard(entries, comparison, mini: true),
            )
          else
            _buildCard(entries, comparison, mini: false),
          if (editing != null && editingOption != null)
            Positioned.fill(
              child: _YechaEditDialog(
                key: ValueKey('yecha-edit-dialog-${editing.id}'),
                entry: editing,
                option: editingOption,
                onCancel: () => setState(() => _editingEntry = null),
                onDelete: () => _deleteEntry(editing),
                onSave: _applyEdit,
              ),
            ),
          if (_priceOpen)
            Positioned.fill(
              child: _YechaPriceDialog(
                initialPrices: widget.store.prices,
                onCancel: () => setState(() => _priceOpen = false),
                onSave: (prices) {
                  widget.store.updatePrices(prices);
                  setState(() => _priceOpen = false);
                  _showNotice('物价已更新，新添加的奖励会按新物价估算');
                },
              ),
            ),
          if (_datePickerOpen)
            Positioned.fill(
              child: _YechaDatePickerDialog(
                selectedDateKey: _selectedDateKey,
                todayKey: yechaTodayKey(),
                recordedKeys: widget.store.dateKeys.toSet(),
                onPick: _pickDate,
                onCancel: () => setState(() => _datePickerOpen = false),
              ),
            ),
          if (_reportPeriod != null)
            Positioned.fill(
              child: _YechaReportDialog(
                key: ValueKey('yecha-report-dialog-${_reportPeriod!.name}'),
                report: generateYechaReport(
                  widget.store,
                  _selectedDateKey,
                  period: _reportPeriod!,
                ),
                onClose: () => setState(() => _reportPeriod = null),
              ),
            ),
          if (_retainOpen)
            Positioned.fill(
              child: KeyedSubtree(
                key: const ValueKey('yecha-retain-dialog'),
                child: ConfirmDialog(
                  icon: Icons.sentiment_satisfied_alt_rounded,
                  danger: false,
                  title: '别急着收工，再刷一会？',
                  description: Text(
                    yechaRetainMessage(comparison),
                    key: const ValueKey('yecha-retain-text'),
                  ),
                  confirmLabel: '仍要保存',
                  cancelLabel: '再刷一会',
                  onConfirm: _commitSave,
                  onCancel: () => setState(() => _retainOpen = false),
                ),
              ),
            ),
          if (_notice != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 34,
              child: Center(
                child: Container(
                  key: const ValueKey('yecha-notice'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: T.ink.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: T.shadowMd,
                  ),
                  child: Text(
                    _notice!,
                    style: T.sans(
                      size: 12.5,
                      weight: FontWeight.w500,
                      color: T.bone,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ),
          if (_banner != null)
            Positioned(
              left: 0,
              right: 0,
              top: 70,
              child: Center(child: _buildBanner(_banner!)),
            ),
        ],
      ),
    );
  }

  Widget _buildBanner(_YechaBannerData data) {
    if (data.kind == _YechaBannerKind.god) {
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.88, end: 1),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Container(
          key: const ValueKey('yecha-god-banner'),
          width: 450,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFFF7D1), Color(0xFFFFD54F), Color(0xFFFFB300)],
              stops: [0, 0.55, 1],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFFFF3C4), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFFB300).withValues(alpha: 0.5),
                blurRadius: 26,
                spreadRadius: 2,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E1),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFFE082)),
                ),
                alignment: Alignment.center,
                child: const _YechaSprite(
                  key: ValueKey('yecha-god-sprite'),
                  asset: _YechaSprite.longgui,
                  height: 40,
                  glow: true,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          data.title,
                          style: T.sans(
                            size: 16,
                            weight: FontWeight.w800,
                            color: const Color(0xFF6D3F00),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 15,
                          color: Color(0xFFB26A00),
                        ),
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 11,
                          color: Color(0xFF9A5B00),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      data.subtitle,
                      style: T.sans(
                        size: 11,
                        weight: FontWeight.w600,
                        color: const Color(0xFF7B4A00),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (data.kind == _YechaBannerKind.hidden) {
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.9, end: 1),
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Container(
          key: const ValueKey('yecha-hidden-banner'),
          width: 410,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2B2622), Color(0xFF4B3B2F)],
            ),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: const Color(0xFFFFD54F).withValues(alpha: 0.55),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x661B1C19),
                blurRadius: 26,
                offset: Offset(0, 10),
                spreadRadius: -8,
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: T.accentSoft,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: T.accent.withValues(alpha: 0.32)),
                ),
                alignment: Alignment.center,
                child: const _YechaSprite(
                  key: ValueKey('yecha-hidden-sprite'),
                  asset: _YechaSprite.youling,
                  height: 44,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      data.title,
                      style: T.sans(
                        size: 15,
                        weight: FontWeight.w800,
                        color: T.bone,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      data.subtitle,
                      style: T.sans(
                        size: 11,
                        color: T.bone.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (data.kind == _YechaBannerKind.darkGold) {
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.9, end: 1),
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Container(
          key: const ValueKey('yecha-darkgold-banner'),
          width: 410,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2E2617), Color(0xFF6B5528)],
            ),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: const Color(0xFFD4AF37).withValues(alpha: 0.55),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66130F08),
                blurRadius: 24,
                offset: Offset(0, 9),
                spreadRadius: -6,
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0xFF3F321A),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: const Color(0xFFD4AF37).withValues(alpha: 0.4),
                  ),
                ),
                alignment: Alignment.center,
                child: const _YechaSprite(
                  key: ValueKey('yecha-darkgold-sprite'),
                  asset: _YechaSprite.longgui,
                  height: 40,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            data.title,
                            style: T.sans(
                              size: 15,
                              weight: FontWeight.w800,
                              color: const Color(0xFFF6E3A8),
                            ),
                          ),
                        ),
                        if (data.emoji != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            data.emoji!,
                            style: T.sans(size: 19, height: 1.1),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      data.subtitle,
                      style: T.sans(
                        size: 11,
                        weight: FontWeight.w500,
                        color: const Color(0xFFD9C28A),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (data.kind == _YechaBannerKind.doomed) {
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.86, end: 1),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Container(
          key: const ValueKey('yecha-doomed-banner'),
          width: 350,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFF0FBF4), Color(0xFFCDEFD9)],
            ),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: T.green.withValues(alpha: 0.35)),
            boxShadow: [
              BoxShadow(
                color: T.green.withValues(alpha: 0.2),
                blurRadius: 18,
                spreadRadius: -2,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              const _YechaSprite(
                key: ValueKey('yecha-doomed-sprite'),
                asset: _YechaSprite.huahun,
                height: 34,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      data.title,
                      style: T.sans(
                        size: 13.5,
                        weight: FontWeight.w800,
                        color: T.green,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      data.subtitle,
                      style: T.sans(
                        size: 10.5,
                        weight: FontWeight.w500,
                        color: T.green.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.82, end: 1),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: Container(
        key: const ValueKey('yecha-ten-banner'),
        width: 430,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF11633A), Color(0xFF1E9453), Color(0xFF45C277)],
            stops: [0, 0.55, 1],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFFB9F1CD).withValues(alpha: 0.6),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF1E9453).withValues(alpha: 0.45),
              blurRadius: 26,
              spreadRadius: 2,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: const Color(0xFFE9FBF0).withValues(alpha: 0.94),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFB9F1CD)),
              ),
              alignment: Alignment.center,
              child: const _YechaSprite(
                key: ValueKey('yecha-ten-sprite'),
                asset: _YechaSprite.huahun,
                height: 42,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    data.title,
                    style: T.sans(
                      size: 17,
                      weight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    data.subtitle,
                    style: T.sans(
                      size: 11.5,
                      weight: FontWeight.w600,
                      color: const Color(0xFFEAFBEF),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(
    List<YechaEntry> entries,
    YechaComparison comparison, {
    required bool mini,
  }) {
    final miniToggle = AppButton(
      key: const ValueKey('yecha-mini-toggle'),
      label: mini ? '还原' : '小窗模式',
      leading: Icon(
        mini
            ? Icons.open_in_full_rounded
            : Icons.picture_in_picture_alt_rounded,
        size: mini ? 12 : 13,
        color: T.ink2,
      ),
      variant: BtnVariant.secondary,
      height: mini ? 30 : 32,
      fontSize: 11.5,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      tooltip: mini ? '还原完整记录界面' : '切换到紧凑小窗记录',
      onPressed: _toggleMini,
    );
    return ModalCard(
      width: mini ? 494 : 1160,
      padding: mini
          ? const EdgeInsets.fromLTRB(14, 10, 14, 12)
          : const EdgeInsets.fromLTRB(24, 18, 24, 16),
      scrollable: false,
      compactWindow: mini,
      onClose: _closeTool,
      child: Column(
        mainAxisSize: mini ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ToolModalHeader(
            key: ValueKey(mini ? 'yecha-mini-header' : 'yecha-full-header'),
            compact: mini,
            icon: mini
                ? Icons.picture_in_picture_alt_rounded
                : Icons.nights_stay_rounded,
            iconBg: T.amberSoft,
            iconColor: T.amber,
            title: mini ? '五开夜叉小窗' : '五开夜叉记录册',
            sub: mini
                ? null
                : '五开记录梦魇夜叉奖励（奖励按 ×5 展示），支持保存、收益对比与日报周报。',
            onClose: _closeTool,
            actions: [miniToggle],
          ),
          if (mini)
            Expanded(child: _buildMiniBody(entries))
          else ...[
            _buildDateBar(),
            const SizedBox(height: 10),
            SizedBox(
              height: 500,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 392, child: _buildPicker()),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildSummary(entries, comparison),
                        const SizedBox(height: 10),
                        Expanded(child: _buildRecords(entries)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDateBar({bool compact = false}) {
    final todayKey = yechaTodayKey();
    final yesterdayKey = yechaPreviousDateKey(todayKey);
    final keys = <String>{
      todayKey,
      ...widget.store.dateKeys,
      _selectedDateKey,
    }.toList()..sort((a, b) => b.compareTo(a));
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(compact ? 13 : 14),
        border: Border.all(color: T.line),
      ),
      child: Row(
        children: [
          const Icon(Icons.calendar_today_rounded, size: 13, color: T.muted),
          const SizedBox(width: 6),
          if (!compact) ...[
            Text(
              '日期',
              style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.ink3),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < keys.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    _DateChip(
                      key: ValueKey('yecha-date-${keys[i]}'),
                      dateKey: keys[i],
                      label: keys[i] == todayKey
                          ? '今天 ${yechaShortDate(keys[i])}'
                          : keys[i] == yesterdayKey
                          ? '昨天 ${yechaShortDate(keys[i])}'
                          : yechaShortDate(keys[i]),
                      selected: keys[i] == _selectedDateKey,
                      onTap: () => _selectDate(keys[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (compact) ...[
            AppButton(
              key: const ValueKey('yecha-date-picker-button'),
              leading: const Icon(
                Icons.edit_calendar_rounded,
                size: 14,
                color: T.ink2,
              ),
              variant: BtnVariant.secondary,
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 9),
              tooltip: '选择近 1 个月内的日期',
              onPressed: () => setState(() => _datePickerOpen = true),
            ),
          ] else ...[
            AppButton(
              key: const ValueKey('yecha-date-picker-button'),
              label: '选择日期',
              leading: const Icon(
                Icons.edit_calendar_rounded,
                size: 13,
                color: T.ink2,
              ),
              variant: BtnVariant.secondary,
              height: 32,
              fontSize: 11.5,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              onPressed: () => setState(() => _datePickerOpen = true),
            ),
            const SizedBox(width: 6),
            AppButton(
              key: const ValueKey('yecha-price-button'),
              label: '物价设置',
              leading: const Icon(Icons.tune_rounded, size: 13, color: T.ink2),
              variant: BtnVariant.secondary,
              height: 32,
              fontSize: 11.5,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              onPressed: () => setState(() => _priceOpen = true),
            ),
            const SizedBox(width: 6),
            AppButton(
              key: const ValueKey('yecha-day-report-button'),
              label: '日报',
              variant: BtnVariant.secondary,
              height: 32,
              fontSize: 11.5,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              onPressed: () =>
                  setState(() => _reportPeriod = YechaReportPeriod.day),
            ),
            const SizedBox(width: 6),
            AppButton(
              key: const ValueKey('yecha-week-report-button'),
              label: '周报',
              variant: BtnVariant.secondary,
              height: 32,
              fontSize: 11.5,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              onPressed: () =>
                  setState(() => _reportPeriod = YechaReportPeriod.week),
            ),
            const SizedBox(width: 6),
            AppButton(
              key: const ValueKey('yecha-save-button'),
              label: '保存记录',
              variant: BtnVariant.accent,
              height: 32,
              fontSize: 11.5,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              onPressed: _saveCurrentDay,
            ),
          ],
        ],
      ),
    );
  }

  double _estimateFor(YechaRewardOption option, Map<String, double> prices) {
    if (option.isHuahun) {
      final dayPrice = widget.store.dayFor(_selectedDateKey)?.huahunPrice;
      if (dayPrice != null) return dayPrice;
    }
    return option.estimate(prices);
  }

  Widget _buildMiniBody(List<YechaEntry> entries) {
    final options = YechaCatalog.optionsFor(_category);
    final prices = widget.store.prices;
    final canExpand = entries.length > _miniExpandThreshold;
    if (_miniRecordsExpanded && canExpand) {
      return _buildMiniExpandedRecords(entries);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildMiniSummary(entries),
        if (_miniDateOpen) ...[
          const SizedBox(height: 7),
          _buildDateBar(compact: true),
        ],
        const SizedBox(height: 8),
        _CategoryTabs(
          selected: _category,
          onSelect: (category) => setState(() => _category = category),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 146,
          child: GridView.builder(
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: options.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 7,
              crossAxisSpacing: 8,
              mainAxisExtent: 44,
            ),
            itemBuilder: (context, index) {
              final option = options[index];
              return _MiniRewardOptionCard(
                key: ValueKey('yecha-option-${option.key}'),
                option: option,
                estimate: _estimateFor(option, prices),
                selected: _selectedOptionKey == option.key,
                onTap: () => _addOption(option),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _buildRecords(entries, compact: true, showExpand: canExpand),
        ),
      ],
    );
  }

  Widget _buildMiniExpandedRecords(List<YechaEntry> entries) {
    return Container(
      key: const ValueKey('yecha-mini-expanded-panel'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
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
              Text(
                '全部记录',
                style: T.sans(
                  size: 12.5,
                  weight: FontWeight.w700,
                  color: T.ink2,
                ),
              ),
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
                  '${entries.length} 条',
                  style: T.sans(
                    size: 10,
                    weight: FontWeight.w600,
                    color: T.muted,
                    height: 1.2,
                  ),
                ),
              ),
              const Spacer(),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Tooltip(
                  message: '收起列表',
                  child: GestureDetector(
                    key: const ValueKey('yecha-mini-collapse-button'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _miniRecordsExpanded = false),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '收起',
                            style: T.sans(
                              size: 10.5,
                              weight: FontWeight.w600,
                              color: T.ink3,
                            ),
                          ),
                          const SizedBox(width: 1),
                          const Icon(
                            Icons.expand_less_rounded,
                            size: 16,
                            color: T.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(child: _buildRecordList(entries, compact: true)),
        ],
      ),
    );
  }

  Widget _buildMiniExpandBar(int count) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Tooltip(
        message: '展开全部夜叉记录',
        child: GestureDetector(
          key: const ValueKey('yecha-mini-expand-toggle'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() {
            _miniRecordsExpanded = true;
            _miniDateOpen = false;
          }),
          child: Container(
            height: 26,
            decoration: BoxDecoration(
              color: T.surface,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: T.line),
            ),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.unfold_more_rounded, size: 14, color: T.muted),
                const SizedBox(width: 4),
                Text(
                  '展开全部 $count 条',
                  style: T.sans(
                    size: 10.5,
                    weight: FontWeight.w600,
                    color: T.ink3,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMiniSummary(List<YechaEntry> entries) {
    final day = widget.store.dayFor(_selectedDateKey);
    final saved = day?.isSaved ?? false;
    final total = day?.total ?? 0;
    final countStyle = T.sans(
      size: 10,
      weight: FontWeight.w700,
      color: T.ink2,
      height: 1.1,
      tabular: true,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: T.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 104),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatYechaAmount(total),
                        key: const ValueKey('yecha-day-total'),
                        style: T.sans(
                          size: 22,
                          weight: FontWeight.w700,
                          height: 1.05,
                          letterSpacing: -0.4,
                          tabular: true,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          'w',
                          style: T.sans(
                            size: 11,
                            weight: FontWeight.w600,
                            color: T.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${entries.length} 条',
                key: const ValueKey('yecha-day-count'),
                style: T.sans(
                  size: 11,
                  weight: FontWeight.w700,
                  color: T.ink2,
                  tabular: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '三黄 ${day?.turtle3Count ?? 0}次',
                        key: const ValueKey('yecha-turtle3-count'),
                        style: countStyle.copyWith(
                          color: const Color(0xFF8A6420),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '四黄 ${day?.turtle4Count ?? 0}次',
                        key: const ValueKey('yecha-turtle4-count'),
                        style: countStyle.copyWith(
                          color: const Color(0xFFB07D16),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '五黄 ${day?.turtle5Count ?? 0}次',
                        key: const ValueKey('yecha-turtle5-count'),
                        style: countStyle.copyWith(
                          color: const Color(0xFFD4A017),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '画魂 ${day?.huahunCount ?? 0}次',
                        key: const ValueKey('yecha-huahun-count'),
                        style: countStyle.copyWith(color: T.green),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AppButton(
                key: const ValueKey('yecha-save-button'),
                leading: Icon(
                  saved ? Icons.check_rounded : Icons.save_rounded,
                  size: 14,
                  color: saved ? T.green : T.bone,
                ),
                variant: saved ? BtnVariant.secondary : BtnVariant.accent,
                height: 24,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                tooltip: saved ? '已保存，点击可再次保存' : '保存记录',
                onPressed: _saveCurrentDay,
              ),
              const SizedBox(width: 4),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Tooltip(
                  message: '选择日期',
                  child: GestureDetector(
                    key: const ValueKey('yecha-mini-date-toggle'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _miniDateOpen = !_miniDateOpen),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            yechaShortDate(_selectedDateKey),
                            style: T.sans(
                              size: 10.5,
                              weight: FontWeight.w600,
                              color: T.ink3,
                              tabular: true,
                            ),
                          ),
                          const SizedBox(width: 1),
                          Icon(
                            _miniDateOpen
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 17,
                            color: T.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPicker() {
    final options = YechaCatalog.optionsFor(_category);
    final prices = widget.store.prices;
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
              Text(
                '选择奖励',
                style: T.sans(
                  size: 12.5,
                  weight: FontWeight.w700,
                  color: T.ink2,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                key: const ValueKey('yecha-five-open-badge'),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: T.amberSoft,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: T.amber.withValues(alpha: 0.3)),
                ),
                alignment: Alignment.center,
                child: Text(
                  '五开 ×5',
                  style: T.sans(
                    size: 9.5,
                    weight: FontWeight.w700,
                    color: T.amber,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '点击添加到右侧列表',
                  style: T.sans(size: 10.5, color: T.muted2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _CategoryTabs(
            selected: _category,
            onSelect: (category) => setState(() => _category = category),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              key: const ValueKey('yecha-option-list'),
              padding: EdgeInsets.zero,
              itemCount: options.length,
              separatorBuilder: (_, _) => const SizedBox(height: 7),
              itemBuilder: (context, index) {
                final option = options[index];
                return _RewardOptionCard(
                  key: ValueKey('yecha-option-${option.key}'),
                  option: option,
                  estimate: _estimateFor(option, prices),
                  selected: _selectedOptionKey == option.key,
                  onTap: () => _addOption(option),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: T.amberSoft.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: T.amber.withValues(alpha: 0.18)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 13,
                    color: T.amber,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '画魂只有现金收益（默认 129 级 5k × 5 = 2.5w）；修改任一条画魂收益后，当天所有画魂都按该价格计算。同回合多只变异全部击杀，奖励可拿多份；携宝龙龟按全场累计只数结算。五开收益均按 ×5 展示。',
                    style: T.sans(size: 10.5, color: T.ink3, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummary(List<YechaEntry> entries, YechaComparison comparison) {
    final day = widget.store.dayFor(_selectedDateKey);
    final saved = day?.isSaved ?? false;
    final total = day?.total ?? 0;
    final dateLabel = _summaryDateLabel(_selectedDateKey);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: T.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(
                width: 128,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            dateLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.sans(
                              size: 10.5,
                              weight: FontWeight.w600,
                              color: T.muted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Container(
                          height: 17,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          decoration: BoxDecoration(
                            color: saved
                                ? T.greenSoft
                                : const Color(0x0E1B1C19),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            saved ? '已保存' : '未保存',
                            key: const ValueKey('yecha-save-status'),
                            style: T.sans(
                              size: 9.5,
                              weight: FontWeight.w600,
                              color: saved ? T.green : T.muted,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            formatYechaAmount(total),
                            key: const ValueKey('yecha-day-total'),
                            style: T.sans(
                              size: 25,
                              weight: FontWeight.w700,
                              height: 1.05,
                              letterSpacing: -0.5,
                              tabular: true,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              'w',
                              style: T.sans(
                                size: 12,
                                weight: FontWeight.w600,
                                color: T.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: 38,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                color: T.line,
              ),
              _SummaryStat(
                label: '今日记录',
                value: '${entries.length} 条',
                valueKey: const ValueKey('yecha-day-count'),
              ),
              const SizedBox(width: 14),
              _SummaryStat(
                label: '三黄',
                value: '${day?.turtle3Count ?? 0} 次',
                valueKey: const ValueKey('yecha-turtle3-count'),
              ),
              const SizedBox(width: 14),
              _SummaryStat(
                label: '四黄',
                value: '${day?.turtle4Count ?? 0} 次',
                valueKey: const ValueKey('yecha-turtle4-count'),
              ),
              const SizedBox(width: 14),
              _SummaryStat(
                label: '五黄',
                value: '${day?.turtle5Count ?? 0} 次',
                valueKey: const ValueKey('yecha-turtle5-count'),
              ),
              const SizedBox(width: 14),
              _SummaryStat(
                label: '画魂',
                value: '${day?.huahunCount ?? 0} 次',
                valueKey: const ValueKey('yecha-huahun-count'),
                valueColor: T.green,
              ),
              const SizedBox(width: 14),
              _SummaryStat(
                label: '昨日收益',
                value: comparison.hasPrevious
                    ? '${formatYechaAmount(comparison.previousTotal)}w'
                    : '暂无',
                valueKey: const ValueKey('yecha-yesterday-total'),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: comparison.hasPrevious
                      ? (comparison.ratio! >= 0 ? T.greenSoft : T.accentSoft)
                      : const Color(0x0E1B1C19),
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: Text(
                  '较昨日 ${comparison.ratioLabel}',
                  key: const ValueKey('yecha-compare-label'),
                  style: T.sans(
                    size: 10.5,
                    weight: FontWeight.w700,
                    color: !comparison.hasPrevious
                        ? T.muted
                        : (comparison.ratio! >= 0 ? T.green : T.accentDeep),
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
          if (comparison.isPraise) ...[
            const SizedBox(height: 9),
            Container(
              key: const ValueKey('yecha-praise-banner'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFE8F5EE), Color(0xFFFFF8E1)],
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFBFE0CB)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.celebration_rounded,
                    size: 15,
                    color: T.green,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      yechaPraiseMessage(comparison),
                      key: const ValueKey('yecha-praise-text'),
                      style: T.sans(
                        size: 11.5,
                        weight: FontWeight.w600,
                        color: T.green,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecords(
    List<YechaEntry> entries, {
    bool compact = false,
    bool showExpand = false,
  }) {
    return Container(
      padding: EdgeInsets.fromLTRB(12, compact ? 8 : 11, 12, compact ? 8 : 10),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: T.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!compact) ...[
            Row(
              children: [
                Text(
                  '奖励记录',
                  style: T.sans(
                    size: 12.5,
                    weight: FontWeight.w700,
                    color: T.ink2,
                  ),
                ),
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
                    '${entries.length} 条',
                    style: T.sans(
                      size: 10,
                      weight: FontWeight.w600,
                      color: T.muted,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (compact && showExpand) ...[
            _buildMiniExpandBar(entries.length),
            const SizedBox(height: 7),
          ],
          Expanded(child: _buildRecordList(entries, compact: compact)),
        ],
      ),
    );
  }

  Widget _buildRecordList(List<YechaEntry> entries, {bool compact = false}) {
    final combos = yechaHuahunComboMarkers(entries);
    if (entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.nights_stay_outlined,
              size: 24,
              color: T.muted2,
            ),
            const SizedBox(height: 6),
            Text(
              '还没有夜叉记录',
              style: T.sans(
                size: 12,
                weight: FontWeight.w600,
                color: T.ink3,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '点左侧奖励添加到右侧列表，默认按当前物价估算收益',
              style: T.sans(size: 11, color: T.muted2),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      key: const ValueKey('yecha-record-list'),
      controller: _recordsScroll,
      padding: EdgeInsets.zero,
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 7),
      itemBuilder: (context, index) {
        final entry = entries[index];
        final option = entry.option;
        if (option == null) return const SizedBox.shrink();
        return _YechaRecordRow(
          key: ValueKey('yecha-record-${entry.id}'),
          entry: entry,
          option: option,
          combo: combos[entry.id] ?? 0,
          compact: compact,
          onTap: () => _onRecordTap(entry, option),
          onEdit: () => _openEdit(entry),
          onDelete: () => _deleteFromRow(entry),
        );
      },
    );
  }

  String _summaryDateLabel(String key) {
    final today = yechaTodayKey();
    if (key == today) return '今日收益 · ${yechaShortDate(key)}';
    if (key == yechaPreviousDateKey(today)) {
      return '昨日收益 · ${yechaShortDate(key)}';
    }
    final date = yechaParseDateKey(key);
    if (date == null) return '当日收益';
    return '${date.month}月${date.day}日收益';
  }
}

class _DateChip extends StatefulWidget {
  final String dateKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DateChip({
    super.key,
    required this.dateKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_DateChip> createState() => _DateChipState();
}

class _DateChipState extends State<_DateChip> {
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
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.selected
                ? T.ink
                : (_hovered ? T.surface : T.surface.withValues(alpha: 0.7)),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: widget.selected ? T.ink : T.line),
            boxShadow: widget.selected ? T.shadowSm : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.dateKey == yechaTodayKey()
                    ? Icons.today_rounded
                    : Icons.event_rounded,
                size: 12,
                color: widget.selected ? T.bone : T.muted,
              ),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: T.sans(
                  size: 11.5,
                  weight: FontWeight.w600,
                  color: widget.selected ? T.bone : T.ink3,
                  height: 1.1,
                  tabular: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryTabs extends StatelessWidget {
  final YechaCategory selected;
  final ValueChanged<YechaCategory> onSelect;

  const _CategoryTabs({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0x0E1B1C19),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: [
          for (final category in YechaCategory.values) ...[
            if (category != YechaCategory.values.first)
              const SizedBox(width: 3),
            Expanded(
              child: _CategoryTab(
                key: ValueKey('yecha-cat-${category.name}'),
                category: category,
                selected: selected == category,
                onTap: () => onSelect(category),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryTab extends StatefulWidget {
  final YechaCategory category;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryTab({
    super.key,
    required this.category,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_CategoryTab> createState() => _CategoryTabState();
}

class _CategoryTabState extends State<_CategoryTab> {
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
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.selected
                ? T.ink
                : (_hovered
                      ? T.surface.withValues(alpha: 0.72)
                      : Colors.transparent),
            borderRadius: BorderRadius.circular(8),
            boxShadow: widget.selected ? T.shadowSm : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.category == YechaCategory.wannian
                    ? Icons.auto_awesome_rounded
                    : Icons.waves_rounded,
                size: 12,
                color: widget.selected ? T.bone : T.muted,
              ),
              const SizedBox(width: 5),
              Text(
                widget.category.label,
                style: T.sans(
                  size: 12,
                  weight: FontWeight.w600,
                  color: widget.selected ? T.bone : T.ink3,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  final String label;
  final String value;
  final Key? valueKey;
  final Color? valueColor;

  const _SummaryStat({
    required this.label,
    required this.value,
    this.valueKey,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: T.sans(
            size: 10,
            weight: FontWeight.w500,
            color: T.muted,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          key: valueKey,
          textAlign: TextAlign.center,
          style: T.sans(
            size: 13.5,
            weight: FontWeight.w700,
            color: valueColor ?? T.ink,
            height: 1.15,
            tabular: true,
          ),
        ),
      ],
    );
  }
}

class _RewardOptionCard extends StatefulWidget {
  final YechaRewardOption option;
  final double estimate;
  final bool selected;
  final VoidCallback onTap;

  const _RewardOptionCard({
    super.key,
    required this.option,
    required this.estimate,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_RewardOptionCard> createState() => _RewardOptionCardState();
}

class _RewardOptionCardState extends State<_RewardOptionCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final option = widget.option;
    final huahun = option.isHuahun;
    final special =
        option.isGod || option.isHidden || option.goldTurtles == 4 || huahun;
    final borderColor = widget.selected
        ? T.accent
        : (huahun
              ? T.green.withValues(alpha: _hovered ? 0.7 : 0.4)
              : (_hovered
                    ? (option.isGod ? const Color(0xFFE0A800) : T.lineEm)
                    : (option.isGod
                          ? const Color(0xFFE8C66A)
                          : (option.isHidden
                                ? T.accent.withValues(alpha: 0.32)
                                : T.line))));
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? T.accentTint
                : (huahun
                      ? T.greenSoft.withValues(alpha: _hovered ? 0.95 : 0.7)
                      : (option.isGod
                            ? const Color(0xFFFFF9E6)
                            : (_hovered
                                  ? T.surface
                                  : Colors.white.withValues(alpha: 0.78)))),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: widget.selected ? 1.2 : 1,
            ),
            boxShadow: huahun
                ? [
                    BoxShadow(
                      color: T.green.withValues(alpha: 0.18),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                      spreadRadius: -2,
                    ),
                  ]
                : (_hovered || widget.selected ? T.shadowSm : null),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: huahun
                      ? const Color(0xFFD3EFDD)
                      : (option.category == YechaCategory.wannian
                            ? T.accentSoft
                            : T.amberSoft),
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: huahun
                      ? [
                          BoxShadow(
                            color: T.green.withValues(alpha: 0.35),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: _YechaSprite.assetFor(option) == null
                    ? Icon(Icons.blur_on_rounded, size: 16, color: T.accentDeep)
                    : _YechaSprite(
                        key: ValueKey('yecha-option-sprite-${option.key}'),
                        asset: _YechaSprite.assetFor(option)!,
                        height: option.isHidden ? 27 : (huahun ? 26 : 21),
                        glow: option.isGod,
                      ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            option.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.sans(
                              size: 12.5,
                              weight: FontWeight.w700,
                              color: T.ink,
                              height: 1.2,
                            ),
                          ),
                        ),
                        if (option.tierLabel != null) ...[
                          const SizedBox(width: 5),
                          _TierBadge(option: option, compact: true),
                        ],
                        if (option.tierHint != null) ...[
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              option.tierHint!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.sans(
                                size: 9.5,
                                weight: FontWeight.w600,
                                color: option.goldTurtles == 4
                                    ? const Color(0xFF9A7B4F)
                                    : T.amber,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ],
                        if (option.isHidden) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: T.accentSoft,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '隐藏款',
                              style: T.sans(
                                size: 9,
                                weight: FontWeight.w700,
                                color: T.accentDeep,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      option.rewardDesc,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.sans(size: 10.5, color: T.muted, height: 1.25),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '约 ${formatYechaAmount(widget.estimate)}w',
                    key: ValueKey('yecha-estimate-${option.key}'),
                    style: T.sans(
                      size: 11.5,
                      weight: FontWeight.w700,
                      color: huahun ? T.green : (special ? T.amber : T.ink2),
                      height: 1.15,
                      tabular: true,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '点选添加',
                        style: T.sans(size: 9, color: T.muted2, height: 1.1),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        Icons.add_circle_outline_rounded,
                        size: 13,
                        color: widget.selected
                            ? T.accent
                            : (huahun ? T.green : T.ink3),
                      ),
                    ],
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

class _MiniRewardOptionCard extends StatelessWidget {
  final YechaRewardOption option;
  final double estimate;
  final bool selected;
  final VoidCallback onTap;

  const _MiniRewardOptionCard({
    super.key,
    required this.option,
    required this.estimate,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pureGold = option.goldTurtles >= 5;
    final huahun = option.isHuahun;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? T.accentTint
                : (huahun
                      ? T.greenSoft.withValues(alpha: 0.75)
                      : (pureGold
                            ? const Color(0xFFFFF9E6)
                            : Colors.white.withValues(alpha: 0.78))),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected
                  ? T.accent
                  : (huahun
                        ? T.green.withValues(alpha: 0.4)
                        : (pureGold
                              ? const Color(0xFFE8C66A)
                              : (option.isHidden
                                    ? T.accent.withValues(alpha: 0.32)
                                    : T.line))),
              width: selected ? 1.2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: huahun
                      ? const Color(0xFFD3EFDD)
                      : (option.category == YechaCategory.wannian
                            ? T.accentSoft
                            : T.amberSoft),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: huahun
                      ? [
                          BoxShadow(
                            color: T.green.withValues(alpha: 0.32),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: _YechaSprite.assetFor(option) == null
                    ? Icon(Icons.blur_on_rounded, size: 14, color: T.accentDeep)
                    : _YechaSprite(
                        key: ValueKey('yecha-option-sprite-${option.key}'),
                        asset: _YechaSprite.assetFor(option)!,
                        height: option.isHidden ? 21 : (huahun ? 20 : 17),
                        glow: pureGold,
                      ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            option.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.sans(
                              size: 11.5,
                              weight: FontWeight.w700,
                              color: T.ink,
                              height: 1.15,
                            ),
                          ),
                        ),
                        if (option.tierLabel != null) ...[
                          const SizedBox(width: 4),
                          _TierBadge(option: option, compact: true),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '约 ${formatYechaAmount(estimate)}w',
                        key: ValueKey('yecha-estimate-${option.key}'),
                        style: T.sans(
                          size: 10.5,
                          weight: FontWeight.w700,
                          color: huahun
                              ? T.green
                              : (option.isGod ? T.amber : T.ink2),
                          height: 1.1,
                          tabular: true,
                        ),
                      ),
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

class _YechaRecordRow extends StatelessWidget {
  final YechaEntry entry;
  final YechaRewardOption option;
  final int combo;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _YechaRecordRow({
    super.key,
    required this.entry,
    required this.option,
    this.combo = 0,
    this.compact = false,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final tier = option.goldTurtles;
    final hidden = option.isHidden;
    final huahun = option.isHuahun;
    final highlighted = tier >= 3 || hidden;
    final BoxDecoration decoration;
    if (option.isGod) {
      decoration = BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFF8E1), Color(0xFFFFFDF6)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2B64D), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFFFC107).withValues(alpha: 0.22),
            blurRadius: 14,
            offset: const Offset(0, 4),
            spreadRadius: -2,
          ),
        ],
      );
    } else if (tier == 4) {
      decoration = BoxDecoration(
        color: const Color(0xFFFFFBF1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE3D5B6)),
        boxShadow: T.shadowSm,
      );
    } else if (tier == 3) {
      decoration = BoxDecoration(
        color: const Color(0xFFFFFCF2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE9D8A8)),
        boxShadow: T.shadowSm,
      );
    } else if (huahun) {
      decoration = BoxDecoration(
        color: T.greenSoft.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: T.green.withValues(alpha: 0.38)),
        boxShadow: [
          BoxShadow(
            color: T.green.withValues(alpha: 0.14),
            blurRadius: 10,
            offset: const Offset(0, 3),
            spreadRadius: -2,
          ),
        ],
      );
    } else if (hidden) {
      decoration = BoxDecoration(
        color: const Color(0xFFFFF6F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: T.accent.withValues(alpha: 0.35)),
        boxShadow: T.shadowSm,
      );
    } else {
      decoration = BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: T.line),
        boxShadow: T.shadowSm,
      );
    }

    return MouseRegion(
      cursor: highlighted ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: highlighted ? onTap : null,
        child: Container(
          decoration: decoration,
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
                child: Row(
                  children: [
                    if (option.category == YechaCategory.wannian)
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: huahun
                              ? const Color(0xFFD3EFDD)
                              : T.accentSoft,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: huahun
                              ? [
                                  BoxShadow(
                                    color: T.green.withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: hidden
                            ? _YechaSprite(
                                key: ValueKey(
                                  'yecha-record-sprite-${entry.id}',
                                ),
                                asset: _YechaSprite.youling,
                                height: 27,
                              )
                            : huahun
                            ? _YechaSprite(
                                key: ValueKey(
                                  'yecha-record-sprite-${entry.id}',
                                ),
                                asset: _YechaSprite.huahun,
                                height: 27,
                              )
                            : const Icon(
                                Icons.blur_on_rounded,
                                size: 15,
                                color: T.accentDeep,
                              ),
                      )
                    else if (tier >= 3)
                      _GoldTurtleOrbit(
                        key: ValueKey('yecha-turtle-orbit-${entry.id}'),
                        spriteKey: ValueKey('yecha-record-sprite-${entry.id}'),
                        boxSize: 34,
                        turtleHeight: tier >= 5 ? 20 : 19,
                        pureGold: tier >= 5,
                      )
                    else
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: T.amberSoft,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: _YechaSprite(
                          key: ValueKey('yecha-record-sprite-${entry.id}'),
                          asset: _YechaSprite.longgui,
                          height: 20,
                        ),
                      ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  option.listName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: T.sans(
                                    size: 12.5,
                                    weight: FontWeight.w700,
                                    color: T.ink,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                              if (option.tierLabel != null) ...[
                                const SizedBox(width: 6),
                                _TierBadge(
                                  key: ValueKey('yecha-tier-${entry.id}'),
                                  option: option,
                                ),
                              ],
                              if (option.tierHint != null) ...[
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    option.tierHint!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: T.sans(
                                      size: 10,
                                      weight: FontWeight.w600,
                                      color: const Color(0xFF9A7B4F),
                                    ),
                                  ),
                                ),
                              ],
                              if (hidden) ...[
                                const SizedBox(width: 6),
                                Container(
                                  key: ValueKey(
                                    'yecha-hidden-badge-${entry.id}',
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: T.accentSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '隐藏款',
                                    style: T.sans(
                                      size: 9,
                                      weight: FontWeight.w700,
                                      color: T.accentDeep,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            option.rewardDesc,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.sans(
                              size: 10.5,
                              color: T.muted,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: compact ? 82 : 104,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              '${formatYechaAmount(entry.earnings)}w',
                              key: ValueKey(
                                'yecha-record-earnings-${entry.id}',
                              ),
                              style: T.sans(
                                size: 14,
                                weight: FontWeight.w700,
                                color: option.isGod
                                    ? const Color(0xFF8A5A00)
                                    : (huahun ? T.green : T.ink),
                                height: 1.1,
                                tabular: true,
                              ),
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            yechaTimeLabel(entry.createdAt),
                            key: ValueKey('yecha-record-time-${entry.id}'),
                            style: T.sans(
                              size: 9.5,
                              color: T.muted2,
                              height: 1.15,
                              tabular: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconBtn(
                      key: ValueKey('yecha-record-edit-${entry.id}'),
                      icon: Icons.edit_outlined,
                      iconSize: 14,
                      width: 28,
                      height: 28,
                      tooltip: '修改收益',
                      onPressed: onEdit,
                    ),
                    IconBtn(
                      key: ValueKey('yecha-record-delete-${entry.id}'),
                      icon: Icons.delete_outline_rounded,
                      iconSize: 15,
                      width: 28,
                      height: 28,
                      tooltip: '删除记录',
                      hoverColor: T.accentDeep,
                      hoverBg: T.accentSoft,
                      onPressed: onDelete,
                    ),
                  ],
                ),
              ),
              if (combo > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Center(
                      child: _ComboLabel(
                        key: ValueKey('yecha-combo-${entry.id}'),
                        label: yechaHuahunComboLabel(combo),
                        severe: combo >= 10,
                      ),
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

class _ComboLabel extends StatelessWidget {
  final String label;
  final bool severe;

  const _ComboLabel({super.key, required this.label, this.severe = false});

  @override
  Widget build(BuildContext context) {
    final fill = severe
        ? const LinearGradient(
            colors: [Color(0xFF37E08A), Color(0xFF0E8A4A), Color(0xFFF5D06B)],
          )
        : const LinearGradient(colors: [Color(0xFF6BE3A0), Color(0xFF1E9C58)]);
    final base = T
        .sans(
          size: severe ? 13.5 : 11.5,
          weight: FontWeight.w900,
          height: 1.05,
          letterSpacing: 0.4,
        )
        .copyWith(fontStyle: FontStyle.italic);
    return Transform.rotate(
      angle: -0.08,
      child: Stack(
        children: [
          Text(
            label,
            style: base.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = severe ? 3 : 2.6
                ..strokeJoin = StrokeJoin.round
                ..color = const Color(0xFF0B3D24),
            ),
          ),
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => fill.createShader(bounds),
            child: Text(label, style: base.copyWith(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _TierBadge extends StatelessWidget {
  final YechaRewardOption option;
  final bool compact;

  const _TierBadge({super.key, required this.option, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final tier = option.goldTurtles;
    final Color bg;
    final Color fg;
    final Color border;
    if (tier >= 5) {
      bg = const Color(0xFFFFE082);
      fg = const Color(0xFF6D3F00);
      border = const Color(0xFFFFC107);
    } else if (tier == 4) {
      bg = const Color(0xFFEDE3CD);
      fg = const Color(0xFF7D6A4B);
      border = const Color(0xFFD8C7A4);
    } else {
      bg = const Color(0xFFFFF3CD);
      fg = const Color(0xFF946200);
      border = const Color(0xFFEACB7A);
    }
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 6,
        vertical: compact ? 1.5 : 2,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        option.tierLabel ?? '',
        style: T.sans(
          size: compact ? 9.5 : 10,
          weight: FontWeight.w700,
          color: fg,
          height: 1.1,
        ),
      ),
    );
  }
}

class _YechaEditDialog extends StatefulWidget {
  final YechaEntry entry;
  final YechaRewardOption option;
  final VoidCallback onCancel;
  final VoidCallback onDelete;
  final ValueChanged<double> onSave;

  const _YechaEditDialog({
    super.key,
    required this.entry,
    required this.option,
    required this.onCancel,
    required this.onDelete,
    required this.onSave,
  });

  @override
  State<_YechaEditDialog> createState() => _YechaEditDialogState();
}

class _YechaEditDialogState extends State<_YechaEditDialog> {
  late final TextEditingController _ctrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
      text: formatYechaAmount(widget.entry.earnings),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final raw = _ctrl.text.trim();
    final value = double.tryParse(raw);
    if (value == null || !value.isFinite || value < 0) {
      setState(() => _error = '请输入有效收益（万）');
      return;
    }
    widget.onSave(value);
  }

  @override
  Widget build(BuildContext context) {
    return ModalCard(
      width: 420,
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      scrollable: false,
      onClose: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: T.amberSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.edit_outlined,
                  size: 17,
                  color: T.amber,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '修改收益',
                      style: T.sans(size: 16, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.option.listName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.sans(size: 11.5, color: T.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: T.surfaceSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: T.line),
            ),
            child: Text(
              widget.option.isHuahun
                  ? '${widget.option.rewardDesc} · 提示价 ${formatYechaAmount(widget.entry.suggestedPrice)}w（修改后当天所有画魂都按这个价格计算）'
                  : '${widget.option.rewardDesc} · 提示价 ${formatYechaAmount(widget.entry.suggestedPrice)}w（按当前物价估算）',
              style: T.sans(size: 11, color: T.ink3, height: 1.4),
            ),
          ),
          const SizedBox(height: 10),
          AppTextField(
            key: const ValueKey('yecha-edit-earnings'),
            controller: _ctrl,
            autofocus: true,
            hintText: '实际收益',
            prefix: Text('收益', style: T.sans(size: 11.5, color: T.muted)),
            suffix: Text('w', style: T.sans(size: 11.5, color: T.muted)),
            error: _error != null,
            height: 38,
            style: T.mono(size: 13, weight: FontWeight.w600, color: T.ink),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              LengthLimitingTextInputFormatter(8),
            ],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(
                _error!,
                key: const ValueKey('yecha-edit-error'),
                style: T.sans(
                  size: 11.5,
                  weight: FontWeight.w500,
                  color: T.accentDeep,
                ),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              AppButton(
                key: const ValueKey('yecha-edit-delete'),
                label: '删除',
                variant: BtnVariant.ghostDanger,
                height: 34,
                onPressed: widget.onDelete,
              ),
              const Spacer(),
              AppButton(
                key: const ValueKey('yecha-edit-cancel'),
                label: '取消',
                variant: BtnVariant.secondary,
                height: 34,
                onPressed: widget.onCancel,
              ),
              const SizedBox(width: 8),
              AppButton(
                key: const ValueKey('yecha-edit-save'),
                label: '保存',
                variant: BtnVariant.accent,
                height: 34,
                onPressed: _submit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _YechaPriceDialog extends StatefulWidget {
  final Map<String, double> initialPrices;
  final VoidCallback onCancel;
  final ValueChanged<Map<String, double>> onSave;

  const _YechaPriceDialog({
    required this.initialPrices,
    required this.onCancel,
    required this.onSave,
  });

  @override
  State<_YechaPriceDialog> createState() => _YechaPriceDialogState();
}

class _YechaPriceDialogState extends State<_YechaPriceDialog> {
  late final Map<String, TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final def in yechaPriceDefs)
        def.key: TextEditingController(
          text: formatYechaAmount(
            widget.initialPrices[def.key] ?? def.defaultValue,
          ),
        ),
    };
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _reset() {
    for (final def in yechaPriceDefs) {
      _controllers[def.key]!.text = formatYechaAmount(def.defaultValue);
    }
    setState(() {});
  }

  void _submit() {
    final values = <String, double>{};
    for (final def in yechaPriceDefs) {
      final parsed = double.tryParse(_controllers[def.key]!.text.trim());
      final safe = parsed == null || !parsed.isFinite || parsed < 0
          ? 0.0
          : roundYechaMoney(parsed.clamp(0, 999999).toDouble());
      values[def.key] = safe;
    }
    widget.onSave(values);
  }

  @override
  Widget build(BuildContext context) {
    return ModalCard(
      key: const ValueKey('yecha-price-dialog'),
      width: 640,
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
      scrollable: false,
      onClose: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: T.amberSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.tune_rounded, size: 17, color: T.amber),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '物价设置',
                      style: T.sans(size: 16, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '奖励提示价按这些物价自动估算（五开 ×5），单位为 w（万）',
                      style: T.sans(size: 11.5, color: T.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: T.surfaceSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: T.line),
            ),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: yechaPriceDefs.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 58,
              ),
              itemBuilder: (context, index) {
                final def = yechaPriceDefs[index];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      def.label,
                      style: T.sans(
                        size: 10.5,
                        weight: FontWeight.w600,
                        color: T.ink3,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    AppTextField(
                      key: ValueKey('yecha-price-${def.key}'),
                      controller: _controllers[def.key]!,
                      height: 32,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      style: T.mono(
                        size: 12,
                        weight: FontWeight.w600,
                        color: T.ink,
                      ),
                      suffix: Text(
                        'w',
                        style: T.sans(size: 10, color: T.muted2),
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        LengthLimitingTextInputFormatter(8),
                      ],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              AppButton(
                key: const ValueKey('yecha-price-reset'),
                label: '恢复默认',
                variant: BtnVariant.ghost,
                height: 34,
                onPressed: _reset,
              ),
              const Spacer(),
              AppButton(
                key: const ValueKey('yecha-price-cancel'),
                label: '取消',
                variant: BtnVariant.secondary,
                height: 34,
                onPressed: widget.onCancel,
              ),
              const SizedBox(width: 8),
              AppButton(
                key: const ValueKey('yecha-price-save'),
                label: '保存物价',
                variant: BtnVariant.accent,
                height: 34,
                onPressed: _submit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _YechaReportDialog extends StatelessWidget {
  final YechaReport report;
  final VoidCallback onClose;

  const _YechaReportDialog({
    super.key,
    required this.report,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final isDay = report.period == YechaReportPeriod.day;
    final maxDay = report.days.fold<double>(
      0,
      (max, day) => math.max(max, day.earnings),
    );
    return ModalCard(
      width: 760,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
      onClose: onClose,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHero(isDay),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _ReportStatTile(
                  label: '总收益',
                  value: '${formatYechaAmount(report.totalEarnings)}w',
                  valueKey: const ValueKey('yecha-report-total'),
                  icon: Icons.savings_outlined,
                  iconBg: T.amberSoft,
                  iconColor: T.amber,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReportStatTile(
                  label: '记录条数',
                  value: '${report.entryCount} 条',
                  valueKey: const ValueKey('yecha-report-entries'),
                  icon: Icons.receipt_long_outlined,
                  iconBg: T.accentSoft,
                  iconColor: T.accentDeep,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReportStatTile(
                  label: '活跃天数',
                  value: '${report.activeDayCount} 天',
                  valueKey: const ValueKey('yecha-report-days'),
                  icon: Icons.event_available_rounded,
                  iconBg: T.blueSoft,
                  iconColor: T.blue,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReportStatTile(
                  label: '平均每条',
                  value: '${formatYechaAmount(report.averagePerEntry)}w',
                  icon: Icons.functions_rounded,
                  iconBg: T.greenSoft,
                  iconColor: T.green,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _ReportSpiritCard(
                  label: '万年变异',
                  value: '${report.wannianCount} 条',
                  valueKey: const ValueKey('yecha-report-wannian'),
                  background: T.accentSoft.withValues(alpha: 0.7),
                  border: T.accent.withValues(alpha: 0.18),
                  accent: T.accentDeep,
                  visual: const Icon(
                    Icons.auto_awesome_rounded,
                    size: 21,
                    color: T.accentDeep,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReportSpiritCard(
                  label: '携宝龙龟',
                  value: '${report.longguiCount} 条',
                  valueKey: const ValueKey('yecha-report-longgui'),
                  background: T.amberSoft.withValues(alpha: 0.85),
                  border: const Color(0xFFE6CF96),
                  accent: T.amber,
                  visual: const _YechaSprite(
                    asset: _YechaSprite.longgui,
                    height: 40,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReportSpiritCard(
                  label: '变异幽灵',
                  value: '${report.hiddenCount} 次',
                  valueKey: const ValueKey('yecha-report-hidden'),
                  background: const Color(0xFFFFF5F1),
                  border: T.accent.withValues(alpha: 0.22),
                  accent: T.accentDeep,
                  visual: const _YechaSprite(
                    asset: _YechaSprite.youling,
                    height: 40,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReportSpiritCard(
                  label: '画魂',
                  value: '${report.huahunCount} 次',
                  valueKey: const ValueKey('yecha-report-huahun'),
                  background: T.greenSoft.withValues(alpha: 0.78),
                  border: T.green.withValues(alpha: 0.24),
                  accent: T.green,
                  visual: const _YechaSprite(
                    asset: _YechaSprite.huahun,
                    height: 40,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _reportSectionTitle('高光时刻', Icons.emoji_events_outlined, T.amber),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: _ReportTierCard(
                  label: '三黄',
                  value: '${report.turtle3Count} 次',
                  valueKey: const ValueKey('yecha-report-turtle3'),
                  colors: const [Color(0xFFFBF1D6), Color(0xFFF4E2B0)],
                  border: const Color(0xFFE4C875),
                  foreground: const Color(0xFF7A5515),
                  icon: Icons.workspace_premium_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReportTierCard(
                  label: '四黄',
                  value: '${report.turtle4Count} 次',
                  valueKey: const ValueKey('yecha-report-turtle4'),
                  colors: const [Color(0xFFF4DE9E), Color(0xFFE0B95A)],
                  border: const Color(0xFFD4A73C),
                  foreground: const Color(0xFF5F3E07),
                  icon: Icons.military_tech_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReportTierCard(
                  label: '五黄',
                  value: '${report.turtle5Count} 次',
                  valueKey: const ValueKey('yecha-report-turtle5'),
                  colors: const [Color(0xFFE7C15A), Color(0xFFC68F1C)],
                  border: const Color(0xFFFFE29A),
                  foreground: const Color(0xFF442B04),
                  icon: Icons.emoji_events_rounded,
                  glow: const Color(0xFFC9921E),
                ),
              ),
            ],
          ),
          if (report.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 2),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: T.surfaceSoft,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: T.line),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const _YechaSprite(asset: _YechaSprite.huahun, height: 32),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '该周期还没有夜叉记录，先去左侧添加奖励吧。',
                        key: const ValueKey('yecha-report-empty'),
                        style: T.sans(size: 12, color: T.muted),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            const SizedBox(height: 14),
            _reportSectionTitle(
              isDay ? '今日战利品' : '战利品明细',
              Icons.card_giftcard_rounded,
              T.accent,
            ),
            const SizedBox(height: 7),
            if (report.options.isEmpty)
              Text('暂无奖励明细', style: T.sans(size: 11.5, color: T.muted))
            else
              for (var i = 0; i < report.options.length; i += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(child: _ReportLootRow(stat: report.options[i])),
                      const SizedBox(width: 8),
                      Expanded(
                        child: i + 1 < report.options.length
                            ? _ReportLootRow(stat: report.options[i + 1])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
            if (!isDay && report.days.isNotEmpty) ...[
              const SizedBox(height: 8),
              _reportSectionTitle('每日收益', Icons.show_chart_rounded, T.blue),
              const SizedBox(height: 5),
              for (final stat in report.days)
                _ReportDayRow(stat: stat, maxEarnings: maxDay),
            ],
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(Icons.lock_outline_rounded, size: 12, color: T.muted2),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '奖励按五开 ×5 展示 · 记录仅保存在本机',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(size: 10.5, color: T.muted2),
                ),
              ),
              const SizedBox(width: 12),
              AppButton(
                key: const ValueKey('yecha-report-close'),
                label: '关闭',
                variant: BtnVariant.ink,
                height: 34,
                onPressed: onClose,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHero(bool isDay) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 176,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF121826), Color(0xFF1E2D44), Color(0xFF3A3021)],
              stops: [0, 0.58, 1],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const CustomPaint(painter: _YechaReportHeroPainter()),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
                child: Row(
                  children: [
                    Expanded(
                      flex: 6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: const Color(0x22FFD76A),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0x44FFD76A),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.nights_stay_rounded,
                                  size: 15,
                                  color: Color(0xFFFFD76A),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                report.title,
                                style: T.sans(
                                  size: 19,
                                  weight: FontWeight.w800,
                                  color: T.bone,
                                  height: 1.2,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0x1AFFFFFF),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  isDay ? '今日战报' : '本周战报',
                                  style: T.sans(
                                    size: 9.5,
                                    weight: FontWeight.w700,
                                    color: const Color(0xCCFFE6AE),
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            report.rangeLabel,
                            key: const ValueKey('yecha-report-range'),
                            style: T.sans(
                              size: 11.5,
                              color: T.bone.withValues(alpha: 0.68),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            isDay ? '今日夜叉总收益' : '本周夜叉总收益',
                            style: T.sans(
                              size: 10.5,
                              color: T.bone.withValues(alpha: 0.58),
                              height: 1.1,
                            ),
                          ),
                          const SizedBox(height: 3),
                          ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color(0xFFFFF8DC),
                                Color(0xFFFFD15C),
                                Color(0xFFE8A82B),
                              ],
                            ).createShader(bounds),
                            child: Text(
                              '${formatYechaAmount(report.totalEarnings)}w',
                              style: T.sans(
                                size: 34,
                                weight: FontWeight.w800,
                                color: Colors.white,
                                height: 1.02,
                                letterSpacing: -0.8,
                                tabular: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(flex: 4, child: _ReportHeroSprites()),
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

Widget _reportSectionTitle(String title, IconData icon, Color color) {
  return Row(
    children: [
      Icon(icon, size: 13, color: color),
      const SizedBox(width: 5),
      Text(
        title,
        style: T.sans(size: 12, weight: FontWeight.w700, color: T.ink2),
      ),
      const SizedBox(width: 8),
      Expanded(child: Container(height: 1, color: T.line)),
    ],
  );
}

class _ReportHeroSprites extends StatelessWidget {
  const _ReportHeroSprites();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 150,
          height: 150,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                const Color(0xFFFFD76A).withValues(alpha: 0.26),
                const Color(0xFFFFD76A).withValues(alpha: 0),
              ],
            ),
          ),
        ),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _YechaSprite(
              key: ValueKey('yecha-report-sprite-longgui'),
              asset: _YechaSprite.longgui,
              height: 58,
              glow: true,
            ),
            SizedBox(width: 3),
            _YechaSprite(
              key: ValueKey('yecha-report-sprite-huahun'),
              asset: _YechaSprite.huahun,
              height: 62,
            ),
            SizedBox(width: 3),
            _YechaSprite(
              key: ValueKey('yecha-report-sprite-youling'),
              asset: _YechaSprite.youling,
              height: 76,
            ),
          ],
        ),
      ],
    );
  }
}

class _YechaReportHeroPainter extends CustomPainter {
  const _YechaReportHeroPainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final moon = Offset(w * 0.8, h * 0.27);
    final moonRadius = h * 0.27;
    final glowRect = Rect.fromCircle(center: moon, radius: moonRadius * 2.4);
    canvas.drawCircle(
      moon,
      moonRadius * 2.4,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFFD76A).withValues(alpha: 0.22),
            const Color(0xFFFFD76A).withValues(alpha: 0),
          ],
        ).createShader(glowRect),
    );
    canvas.drawCircle(
      moon,
      moonRadius,
      Paint()..color = const Color(0x26FFE7A8),
    );
    canvas.drawCircle(
      Offset(moon.dx - moonRadius * 0.12, moon.dy - moonRadius * 0.08),
      moonRadius * 0.78,
      Paint()..color = const Color(0x40FFF1C2),
    );

    const stars = <List<double>>[
      [0.06, 0.22, 1.3],
      [0.14, 0.52, 0.9],
      [0.22, 0.16, 1.1],
      [0.31, 0.42, 0.8],
      [0.4, 0.12, 1.2],
      [0.51, 0.34, 0.9],
      [0.58, 0.08, 1.0],
      [0.67, 0.46, 0.8],
      [0.74, 0.14, 1.1],
      [0.9, 0.58, 0.9],
      [0.95, 0.2, 1.2],
    ];
    for (var i = 0; i < stars.length; i++) {
      final star = stars[i];
      canvas.drawCircle(
        Offset(w * star[0], h * star[1]),
        star[2],
        Paint()
          ..color = const Color(
            0xFFFFE6A8,
          ).withValues(alpha: i.isEven ? 0.56 : 0.34),
      );
    }

    final hill = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.86)
      ..quadraticBezierTo(w * 0.16, h * 0.72, w * 0.32, h * 0.86)
      ..quadraticBezierTo(w * 0.48, h * 0.68, w * 0.64, h * 0.86)
      ..quadraticBezierTo(w * 0.8, h * 0.76, w, h * 0.88)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(hill, Paint()..color = const Color(0x3310131D));

    final cloudPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x26FFE7B0);
    _drawAuspiciousCloud(canvas, Offset(w * 0.04, h * 0.16), 1.2, cloudPaint);
    _drawAuspiciousCloud(canvas, Offset(w * 0.34, h * 0.76), 0.9, cloudPaint);
    _drawAuspiciousCloud(canvas, Offset(w * 0.6, h * 0.1), 0.7, cloudPaint);
  }

  void _drawAuspiciousCloud(
    Canvas canvas,
    Offset origin,
    double scale,
    Paint paint,
  ) {
    final path = Path()
      ..moveTo(origin.dx, origin.dy + 12 * scale)
      ..cubicTo(
        origin.dx + 5 * scale,
        origin.dy + 2 * scale,
        origin.dx + 19 * scale,
        origin.dy + 2 * scale,
        origin.dx + 20 * scale,
        origin.dy + 10 * scale,
      )
      ..cubicTo(
        origin.dx + 28 * scale,
        origin.dy + 4 * scale,
        origin.dx + 42 * scale,
        origin.dy + 7 * scale,
        origin.dx + 40 * scale,
        origin.dy + 15 * scale,
      )
      ..cubicTo(
        origin.dx + 48 * scale,
        origin.dy + 15 * scale,
        origin.dx + 50 * scale,
        origin.dy + 22 * scale,
        origin.dx + 42 * scale,
        origin.dy + 22 * scale,
      );
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _YechaReportHeroPainter oldDelegate) => false;
}

class _ReportStatTile extends StatelessWidget {
  final String label;
  final String value;
  final Key? valueKey;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;

  const _ReportStatTile({
    required this.label,
    required this.value,
    this.valueKey,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 9, 9, 9),
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: T.line),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 14, color: iconColor),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(size: 10.5, color: T.muted, height: 1.15),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    key: valueKey,
                    style: T.sans(
                      size: 16.5,
                      weight: FontWeight.w700,
                      color: T.ink,
                      height: 1.1,
                      tabular: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportSpiritCard extends StatelessWidget {
  final String label;
  final String value;
  final Key? valueKey;
  final Color background;
  final Color border;
  final Color accent;
  final Widget visual;

  const _ReportSpiritCard({
    required this.label,
    required this.value,
    this.valueKey,
    required this.background,
    required this.border,
    required this.accent,
    required this.visual,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 9, 9, 9),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          SizedBox(width: 50, height: 42, child: Center(child: visual)),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(
                    size: 11.5,
                    weight: FontWeight.w700,
                    color: T.ink2,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    key: valueKey,
                    style: T.sans(
                      size: 15.5,
                      weight: FontWeight.w800,
                      color: accent,
                      height: 1.1,
                      tabular: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportTierCard extends StatelessWidget {
  final String label;
  final String value;
  final Key? valueKey;
  final List<Color> colors;
  final Color border;
  final Color foreground;
  final IconData icon;
  final Color? glow;

  const _ReportTierCard({
    required this.label,
    required this.value,
    this.valueKey,
    required this.colors,
    required this.border,
    required this.foreground,
    required this.icon,
    this.glow,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
        boxShadow: glow == null
            ? null
            : [
                BoxShadow(
                  color: glow!.withValues(alpha: 0.28),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                  spreadRadius: -3,
                ),
              ],
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.sans(
                size: 11.5,
                weight: FontWeight.w700,
                color: foreground,
                height: 1.2,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            value,
            key: valueKey,
            style: T.sans(
              size: 15,
              weight: FontWeight.w800,
              color: foreground,
              height: 1.1,
              tabular: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportLootRow extends StatelessWidget {
  final YechaReportOptionStat stat;

  const _ReportLootRow({required this.stat});

  @override
  Widget build(BuildContext context) {
    final option = stat.option;
    final sprite = _YechaSprite.assetFor(option);
    final Color badgeBg;
    final Color badgeFg;
    if (option.isHuahun) {
      badgeBg = const Color(0xFFD3EFDD);
      badgeFg = T.green;
    } else if (option.category == YechaCategory.wannian) {
      badgeBg = T.accentSoft;
      badgeFg = T.accentDeep;
    } else {
      badgeBg = T.amberSoft;
      badgeFg = T.amber;
    }
    final god = option.isGod;
    return Container(
      key: ValueKey('yecha-report-option-${option.key}'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: god ? const Color(0xFFFFFBF0) : T.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: god ? const Color(0xFFE8CF8B) : T.line),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: sprite == null
                ? Icon(Icons.auto_awesome_rounded, size: 13, color: badgeFg)
                : _YechaSprite(
                    asset: sprite,
                    height: option.isHidden ? 21 : 19,
                  ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              '${option.listName} ×${stat.count}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.sans(
                size: 11.5,
                weight: FontWeight.w600,
                color: T.ink3,
                height: 1.25,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '${formatYechaAmount(stat.earnings)}w',
            style: T.mono(
              size: 11.5,
              weight: FontWeight.w700,
              color: god ? T.amber : T.ink2,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportDayRow extends StatelessWidget {
  final YechaReportDayStat stat;
  final double maxEarnings;

  const _ReportDayRow({required this.stat, required this.maxEarnings});

  @override
  Widget build(BuildContext context) {
    final ratio = maxEarnings <= 0 || stat.earnings <= 0
        ? 0.0
        : (stat.earnings / maxEarnings).clamp(0.05, 1.0).toDouble();
    return Container(
      key: ValueKey('yecha-report-day-${stat.dateKey}'),
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFFD4A017),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${yechaShortDate(stat.dateKey)} · ${stat.count} 条',
                  style: T.sans(size: 11.5, color: T.ink3),
                ),
              ),
              Text(
                '${formatYechaAmount(stat.earnings)}w',
                style: T.mono(
                  size: 11.5,
                  weight: FontWeight.w700,
                  color: T.ink2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Stack(
                  children: [
                    Container(height: 5, color: T.surfaceSink),
                    Container(
                      height: 5,
                      width: constraints.maxWidth * ratio,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFFE7B84A), Color(0xFFC9921E)],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _YechaSprite extends StatelessWidget {
  static const String longgui = 'assets/yecha/longgui.gif';
  static const String youling = 'assets/yecha/youling.gif';
  static const String huahun = 'assets/yecha/huahun.gif';

  final String asset;
  final double height;
  final bool glow;

  const _YechaSprite({
    super.key,
    required this.asset,
    required this.height,
    this.glow = false,
  });

  static String? assetFor(YechaRewardOption option) {
    if (option.isHuahun) return huahun;
    if (option.isHidden) return youling;
    if (option.category == YechaCategory.longgui) return longgui;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // 长龙龟 176x140，变异幽灵 145x192，画魂 160x160。
    final ratio = asset == longgui
        ? 176 / 140
        : (asset == youling ? 145 / 192 : 1.0);
    final width = height * ratio;
    final Widget image = Image.asset(
      asset,
      width: width,
      height: height,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    if (!glow) return image;
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        Container(
          width: height * 0.62,
          height: height * 0.52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFFFFE066),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFFFC107).withValues(alpha: 0.55),
                blurRadius: height * 0.34,
                spreadRadius: height * 0.04,
              ),
            ],
          ),
        ),
        image,
      ],
    );
  }
}

class _GoldTurtleOrbit extends StatefulWidget {
  final double boxSize;
  final double turtleHeight;
  final bool pureGold;
  final Key? spriteKey;

  const _GoldTurtleOrbit({
    super.key,
    required this.boxSize,
    required this.turtleHeight,
    required this.pureGold,
    this.spriteKey,
  });

  @override
  State<_GoldTurtleOrbit> createState() => _GoldTurtleOrbitState();
}

class _GoldTurtleOrbitState extends State<_GoldTurtleOrbit>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbit;

  @override
  void initState() {
    super.initState();
    _orbit = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.pureGold ? 3400 : 5200),
    )..repeat();
  }

  @override
  void dispose() {
    _orbit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.boxSize;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _GoldOrbitPainter(
                progress: _orbit,
                pureGold: widget.pureGold,
              ),
            ),
          ),
          _YechaSprite(
            key: widget.spriteKey,
            asset: _YechaSprite.longgui,
            height: widget.turtleHeight,
            glow: widget.pureGold,
          ),
        ],
      ),
    );
  }
}

class _GoldOrbitPainter extends CustomPainter {
  final Animation<double> progress;
  final bool pureGold;

  const _GoldOrbitPainter({required this.progress, required this.pureGold})
    : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    final t = progress.value;
    final center = Offset(w / 2, h / 2);
    final rx = w * 0.4;
    final ry = h * 0.37;

    if (pureGold) {
      canvas.drawCircle(
        center,
        w * 0.42,
        Paint()
          ..color = const Color(0xFFFFC107).withValues(alpha: 0.22)
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, w * 0.1),
      );
    }

    final count = pureGold ? 8 : 5;
    final speed = pureGold ? 1.0 : 0.75;
    for (var i = 0; i < count; i++) {
      final angle = t * 2 * math.pi * speed + i * 2 * math.pi / count;
      final depth = math.sin(angle);
      final x = center.dx + math.cos(angle) * rx;
      final y = center.dy + math.sin(angle) * ry;
      final twinkle = 0.6 + 0.4 * math.sin(t * 4 * math.pi + i * 1.7);
      final radius =
          (pureGold ? 2.0 : 1.4) * (0.62 + 0.38 * (depth + 1) / 2) * twinkle;
      final alpha = ((0.32 + 0.58 * (depth + 1) / 2) * twinkle)
          .clamp(0.0, 1.0)
          .toDouble();
      final dotColor = pureGold
          ? const Color(0xFFFFE066)
          : const Color(0xFFC9A45C);
      final paint = Paint()
        ..color = dotColor.withValues(alpha: alpha)
        ..isAntiAlias = true;
      if (pureGold && i.isEven) {
        _drawStar(
          canvas,
          Offset(x, y),
          radius * 1.9,
          Paint()
            ..color = const Color(0xFFFFF7CC).withValues(alpha: alpha)
            ..isAntiAlias = true,
        );
      } else {
        canvas.drawCircle(Offset(x, y), math.max(0.6, radius), paint);
      }
    }
  }

  void _drawStar(Canvas canvas, Offset center, double radius, Paint paint) {
    final path = Path();
    for (var k = 0; k < 8; k++) {
      final angle = -math.pi / 2 + k * math.pi / 4;
      final r = k.isEven ? radius : radius * 0.36;
      final point = Offset(
        center.dx + math.cos(angle) * r,
        center.dy + math.sin(angle) * r,
      );
      if (k == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _GoldOrbitPainter oldDelegate) {
    return oldDelegate.pureGold != pureGold;
  }
}

class _YechaDatePickerDialog extends StatefulWidget {
  final String selectedDateKey;
  final String todayKey;
  final Set<String> recordedKeys;
  final ValueChanged<String> onPick;
  final VoidCallback onCancel;

  const _YechaDatePickerDialog({
    required this.selectedDateKey,
    required this.todayKey,
    required this.recordedKeys,
    required this.onPick,
    required this.onCancel,
  });

  @override
  State<_YechaDatePickerDialog> createState() => _YechaDatePickerDialogState();
}

class _YechaDatePickerDialogState extends State<_YechaDatePickerDialog> {
  late final DateTime _maxDate;
  late final DateTime _minDate;
  late DateTime _visibleMonth;

  @override
  void initState() {
    super.initState();
    _maxDate = yechaParseDateKey(widget.todayKey) ?? DateTime.now();
    _minDate = yechaMonthBefore(_maxDate);
    final selected = yechaParseDateKey(widget.selectedDateKey) ?? _maxDate;
    final clamped = selected.isBefore(_minDate)
        ? _minDate
        : (selected.isAfter(_maxDate) ? _maxDate : selected);
    _visibleMonth = DateTime(clamped.year, clamped.month);
  }

  bool get _canPrevMonth =>
      !DateTime(_visibleMonth.year, _visibleMonth.month, 0).isBefore(_minDate);

  bool get _canNextMonth => !DateTime(
    _visibleMonth.year,
    _visibleMonth.month + 1,
    1,
  ).isAfter(_maxDate);

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    });
  }

  List<Widget> _buildDayRows() {
    final first = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    final leading = first.weekday - 1;
    final daysInMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + 1,
      0,
    ).day;
    final totalCells = ((leading + daysInMonth + 6) ~/ 7) * 7;
    final rows = <Widget>[];
    for (var rowStart = 0; rowStart < totalCells; rowStart += 7) {
      final cells = <Widget>[];
      for (var col = 0; col < 7; col++) {
        final dayNum = rowStart + col - leading + 1;
        if (dayNum < 1 || dayNum > daysInMonth) {
          cells.add(
            const Expanded(
              child: Padding(
                padding: EdgeInsets.all(2),
                child: SizedBox(height: 30),
              ),
            ),
          );
          continue;
        }
        final date = DateTime(_visibleMonth.year, _visibleMonth.month, dayNum);
        final dateKey = yechaDateKey(date);
        final enabled = !date.isBefore(_minDate) && !date.isAfter(_maxDate);
        cells.add(
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: _DatePickerCell(
                key: ValueKey('yecha-date-pick-$dateKey'),
                day: dayNum,
                selected: dateKey == widget.selectedDateKey,
                today: dateKey == widget.todayKey,
                recorded: widget.recordedKeys.contains(dateKey),
                enabled: enabled,
                onTap: () => widget.onPick(dateKey),
              ),
            ),
          ),
        );
      }
      rows.add(Row(children: cells));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final minKey = yechaDateKey(_minDate);
    return ModalCard(
      key: const ValueKey('yecha-date-picker-dialog'),
      width: 392,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
      scrollable: false,
      onClose: widget.onCancel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: T.amberSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.calendar_month_rounded,
                  size: 17,
                  color: T.amber,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '选择日期',
                      style: T.sans(size: 16, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '近 1 个月：${yechaShortDate(minKey)} ~ ${yechaShortDate(widget.todayKey)}',
                      style: T.sans(size: 11.5, color: T.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
            decoration: BoxDecoration(
              color: T.surfaceSoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: T.line),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    IconBtn(
                      key: const ValueKey('yecha-date-prev-month'),
                      icon: Icons.chevron_left_rounded,
                      iconSize: 18,
                      width: 28,
                      height: 28,
                      tooltip: '上个月',
                      onPressed: _canPrevMonth ? () => _shiftMonth(-1) : null,
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          '${_visibleMonth.year}年${_visibleMonth.month.toString().padLeft(2, '0')}月',
                          key: const ValueKey('yecha-date-month-label'),
                          style: T.sans(
                            size: 12.5,
                            weight: FontWeight.w700,
                            color: T.ink,
                            height: 1.2,
                            tabular: true,
                          ),
                        ),
                      ),
                    ),
                    IconBtn(
                      key: const ValueKey('yecha-date-next-month'),
                      icon: Icons.chevron_right_rounded,
                      iconSize: 18,
                      width: 28,
                      height: 28,
                      tooltip: '下个月',
                      onPressed: _canNextMonth ? () => _shiftMonth(1) : null,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (final label in const [
                      '一',
                      '二',
                      '三',
                      '四',
                      '五',
                      '六',
                      '日',
                    ])
                      Expanded(
                        child: Center(
                          child: Text(
                            label,
                            style: T.sans(
                              size: 10.5,
                              weight: FontWeight.w600,
                              color: T.muted2,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                ..._buildDayRows(),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  key: const ValueKey('yecha-date-pick-today'),
                  label: '回到今天',
                  variant: BtnVariant.secondary,
                  height: 34,
                  fontSize: 12,
                  onPressed: () => widget.onPick(widget.todayKey),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  key: const ValueKey('yecha-date-picker-cancel'),
                  label: '取消',
                  variant: BtnVariant.ghost,
                  height: 34,
                  fontSize: 12,
                  onPressed: widget.onCancel,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '仅可修改近 1 个月内的记录，日期上的圆点表示已有记录',
            textAlign: TextAlign.center,
            style: T.sans(size: 10.5, color: T.muted2),
          ),
        ],
      ),
    );
  }
}

class _DatePickerCell extends StatelessWidget {
  final int day;
  final bool selected;
  final bool today;
  final bool recorded;
  final bool enabled;
  final VoidCallback onTap;

  const _DatePickerCell({
    super.key,
    required this.day,
    required this.selected,
    required this.today,
    required this.recorded,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color fg;
    final Color? bg;
    final Color? border;
    if (selected) {
      fg = T.bone;
      bg = T.ink;
      border = T.ink;
    } else if (!enabled) {
      fg = T.muted2.withValues(alpha: 0.45);
      bg = null;
      border = null;
    } else if (today) {
      fg = T.accentDeep;
      bg = T.accentSoft;
      border = T.accent.withValues(alpha: 0.45);
    } else {
      fg = T.ink2;
      bg = null;
      border = null;
    }
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Container(
          height: 30,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: border == null ? null : Border.all(color: border),
          ),
          alignment: Alignment.center,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Text(
                '$day',
                style: T.sans(
                  size: 11.5,
                  weight: selected || today ? FontWeight.w700 : FontWeight.w500,
                  color: fg,
                  height: 1.1,
                  tabular: true,
                ),
              ),
              if (recorded)
                Positioned(
                  bottom: -5,
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? T.bone
                          : T.accent.withValues(alpha: 0.85),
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
