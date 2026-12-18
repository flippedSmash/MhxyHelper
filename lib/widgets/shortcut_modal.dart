import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/utils.dart';
import '../models/script.dart';
import '../theme/tokens.dart';
import 'bits.dart';
import 'buttons.dart';
import 'controller_scope.dart';
import 'keycaps.dart';
import 'modal_shell.dart';
import 'rename_modal.dart';

const List<String> shortcutPool = [
  'Alt+Shift+1',
  'Alt+Shift+2',
  'Alt+Shift+3',
  'Alt+Shift+4',
  'Ctrl+Alt+R',
  'Ctrl+Alt+E',
  'F8',
  'F9',
];

const String _notAllowedMsg = '快捷键需要包含 Ctrl、Alt 或 Meta 中的至少一个（F1–F12 除外）。';

class ShortcutModal extends StatefulWidget {
  final Script script;
  const ShortcutModal({super.key, required this.script});

  @override
  State<ShortcutModal> createState() => _ShortcutModalState();
}

class _ShortcutModalState extends State<ShortcutModal> {
  final FocusNode _captureNode = FocusNode(debugLabel: 'shortcut-capture');
  String? _candidate;
  String? _error;

  @override
  void initState() {
    super.initState();
    _candidate = widget.script.shortcut;
  }

  @override
  void dispose() {
    _captureNode.dispose();
    super.dispose();
  }

  Script? _conflictFor(String combo) {
    final ctrl = ControllerScope.read(context);
    for (final s in ctrl.scripts) {
      if (s.id != widget.script.id && s.shortcut == combo) return s;
    }
    return null;
  }

  bool get _canSave => _candidate != null && _error == null;

  List<String> _suggestions() {
    final ctrl = ControllerScope.read(context);
    final used = ctrl.scripts
        .where((s) => s.id != widget.script.id && s.shortcut != null)
        .map((s) => s.shortcut!)
        .toSet();
    return shortcutPool
        .where((c) => !used.contains(c) && c != _candidate)
        .take(4)
        .toList();
  }

  void _applyCandidate(String combo) {
    if (!isShortcutComboAllowed(combo)) {
      setState(() {
        _candidate = null;
        _error = _notAllowedMsg;
      });
      return;
    }
    final conflict = _conflictFor(combo);
    setState(() {
      _candidate = combo;
      _error = conflict == null ? null : '该快捷键已被「${conflict.name}」占用，请换一个组合。';
    });
  }

  void _save() {
    if (!_canSave) return;
    ControllerScope.read(context).saveShortcut(widget.script.id, _candidate);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      ControllerScope.read(context).closeModal();
      return KeyEventResult.handled;
    }

    final combo = comboFromKeyEvent(event);
    if (combo == null) {
      // Modifier-only presses are ignored (but still swallowed while listening).
      return isModifierLogicalKey(key) ? KeyEventResult.handled : KeyEventResult.ignored;
    }

    if (combo == 'Enter') {
      if (_canSave) _save();
      return KeyEventResult.handled;
    }

    _applyCandidate(combo);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = ControllerScope.read(context);
    final hasValue = _candidate != null;
    final suggestions = _suggestions();
    final showClear = widget.script.shortcut != null || _candidate != null;

    final padBorder = _error != null
        ? T.accent.withValues(alpha: 0.55)
        : (hasValue ? const Color(0x331B1C19) : T.lineEm);

    return ModalCard(
      width: 480,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      onClose: ctrl.closeModal,
      closeOnBackdrop: true,
      child: Focus(
        focusNode: _captureNode,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ModalHead(
              icon: const ModalIcon(Icons.keyboard_outlined, accent: true),
              title: '设置快捷键',
              sub: '为「${widget.script.name}」绑定一个触发组合，在工具箱或脚本列表按下即可执行。',
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              decoration: BoxDecoration(
                color: _error != null ? T.accentTint : (hasValue ? Colors.white : T.surfaceSoft),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: padBorder),
                boxShadow: hasValue && _error == null
                    ? const [
                        BoxShadow(
                          color: Color(0x8C1B1C19),
                          blurRadius: 30,
                          offset: Offset(0, 14),
                          spreadRadius: -24,
                        ),
                      ]
                    : null,
              ),
              child: Column(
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
                            BoxShadow(color: T.accent.withValues(alpha: 0.18), spreadRadius: 3),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '正在监听键盘输入',
                        style: T.sans(
                          size: 11,
                          weight: FontWeight.w600,
                          color: T.muted,
                          letterSpacing: 0.44,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  SizedBox(
                    height: 52,
                    child: Center(
                      child: hasValue
                          ? Keycaps(_candidate!, size: KeycapSize.xl)
                          : Text('请按下快捷键组合…', style: T.sans(size: 13, color: T.muted2)),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    hasValue ? '按下新的组合键即可替换；直接按 Enter 保存' : '例如 Ctrl + Alt + 1 或 F8，Esc 取消',
                    textAlign: TextAlign.center,
                    style: T.sans(size: 11.5, color: T.muted),
                  ),
                ],
              ),
            ),
            if (_error != null) FieldError(_error!, centered: true),
            if (suggestions.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('可用推荐', style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.muted)),
              const SizedBox(height: 7),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final combo in suggestions)
                    HoverBuilder(
                      onTap: () => _applyCandidate(combo),
                      builder: (context, hovered) => AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        decoration: BoxDecoration(
                          color: hovered ? Colors.white : T.surfaceSoft,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: hovered ? T.lineEm : T.lineStrong),
                          boxShadow: hovered
                              ? const [BoxShadow(color: Color(0x0F1B1C19), blurRadius: 8, offset: Offset(0, 2))]
                              : null,
                        ),
                        child: Keycaps(combo, size: KeycapSize.sm),
                      ),
                    ),
                ],
              ),
            ],
            Padding(
              padding: const EdgeInsets.only(top: 22),
              child: Row(
                children: [
                  if (showClear)
                    AppButton(
                      label: '清除快捷键',
                      variant: BtnVariant.ghostDanger,
                      onPressed: () => ctrl.saveShortcut(widget.script.id, null),
                    ),
                  const Spacer(),
                  AppButton(
                    label: '取消',
                    variant: BtnVariant.secondary,
                    onPressed: ctrl.closeModal,
                  ),
                  const SizedBox(width: 8),
                  AppButton(
                    label: '保存快捷键',
                    variant: BtnVariant.ink,
                    onPressed: _canSave ? _save : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
