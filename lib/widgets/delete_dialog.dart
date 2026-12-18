import 'package:flutter/material.dart';

import '../core/utils.dart';
import '../models/script.dart';
import '../theme/tokens.dart';
import 'controller_scope.dart';
import 'modal_shell.dart';

class DeleteScriptDialog extends StatelessWidget {
  final Script script;
  const DeleteScriptDialog({super.key, required this.script});

  WidgetSpan _strongSpan(String text) {
    return WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: const Color(0x0F1B1C19),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(text, style: T.mono(size: 12, weight: FontWeight.w600, color: T.ink, height: 1.4)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = ControllerScope.read(context);
    return ConfirmDialog(
      title: '删除「${script.name}」？',
      description: Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: '将同时移除本地脚本文件 '),
            _strongSpan(script.fileName),
            if (script.shortcut != null) ...[
              const TextSpan(text: ' 与快捷键 '),
              _strongSpan(formatShortcut(script.shortcut)),
              const TextSpan(text: ' 的绑定'),
            ],
            const TextSpan(text: '，此操作无法撤销。'),
          ],
        ),
      ),
      confirmLabel: '删除脚本',
      cancelLabel: '保留脚本',
      onConfirm: () => ctrl.deleteScript(script.id),
      onCancel: ctrl.closeModal,
    );
  }
}
