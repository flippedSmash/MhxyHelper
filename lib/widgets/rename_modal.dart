import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/script.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'controller_scope.dart';
import 'modal_shell.dart';
import 'text_fields.dart';

class ModalIcon extends StatelessWidget {
  final IconData icon;
  final bool accent;
  const ModalIcon(this.icon, {super.key, this.accent = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: accent ? T.accentSoft : T.surfaceSink,
        borderRadius: BorderRadius.circular(13),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 20, color: accent ? T.accentDeep : T.ink),
    );
  }
}

class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: T.sans(size: 12, weight: FontWeight.w600, color: T.ink2)),
    );
  }
}

class RenameModal extends StatefulWidget {
  final Script script;
  const RenameModal({super.key, required this.script});

  @override
  State<RenameModal> createState() => _RenameModalState();
}

class _RenameModalState extends State<RenameModal> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.script.name);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入脚本名称');
      return;
    }
    final ctrl = ControllerScope.read(context);
    if (name == widget.script.name) {
      ctrl.closeModal();
      return;
    }
    ctrl.renameScript(widget.script.id, name);
  }

  @override
  Widget build(BuildContext context) {
    return ModalCard(
      width: 440,
      padding: const EdgeInsets.all(24),
      onClose: () => ControllerScope.read(context).closeModal(),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
            ControllerScope.read(context).closeModal();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ModalHead(
              icon: const ModalIcon(Icons.drive_file_rename_outline_rounded),
              title: '重命名脚本',
              sub: '脚本文件名 ${widget.script.fileName} 保持不变',
            ),
            const FieldLabel('脚本名称'),
            AppTextField(
              controller: _controller,
              height: 40,
              autofocus: true,
              maxLength: 32,
              error: _error != null,
              style: T.sans(size: 13.5),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) FieldError(_error!),
            ModalActions(
              children: [
                AppButton(
                  label: '取消',
                  variant: BtnVariant.secondary,
                  onPressed: () => ControllerScope.read(context).closeModal(),
                ),
                AppButton(label: '保存名称', variant: BtnVariant.ink, onPressed: _submit),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
