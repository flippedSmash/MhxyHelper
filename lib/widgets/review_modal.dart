import 'package:flutter/material.dart';

import '../core/utils.dart';
import '../models/script.dart';
import '../theme/tokens.dart';
import 'buttons.dart';
import 'controller_scope.dart';
import 'modal_shell.dart';
import 'rename_modal.dart';
import 'text_fields.dart';

class ReviewModal extends StatefulWidget {
  final List<ScriptStep> steps;
  final String initialName;
  final String fileName;
  const ReviewModal({
    super.key,
    required this.steps,
    required this.initialName,
    required this.fileName,
  });

  @override
  State<ReviewModal> createState() => _ReviewModalState();
}

class _ReviewModalState extends State<ReviewModal> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入脚本名称，保存后仍可在列表中重命名。');
      return;
    }
    ControllerScope.read(context).saveReview(name);
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = ControllerScope.read(context);
    final steps = widget.steps;
    final duration = calcDuration(steps);
    final mouse = countMouseSteps(steps);
    final keyboard = countKeyboardSteps(steps);

    return ModalCard(
      width: 480,
      padding: const EdgeInsets.all(24),
      closeOnBackdrop: false,
      onClose: null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: T.greenSoft,
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.save_outlined, size: 20, color: T.green),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '录制完成，请输入脚本名称',
                      style: T.sans(size: 18, weight: FontWeight.w700, height: 1.32),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '已捕获 ${steps.length} 个步骤 · 时长 ${formatSeconds(duration)} 秒 · 鼠标 $mouse / 键盘 $keyboard。保存后会生成本地脚本文件。',
                      style: T.sans(size: 12.5, color: T.muted, height: 1.6),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const FieldLabel('脚本名称'),
          AppTextField(
            controller: _controller,
            height: 40,
            autofocus: true,
            maxLength: 28,
            hintText: '给这段录制起个名字',
            error: _error != null,
            style: T.sans(size: 13.5),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _save(),
          ),
          if (_error != null) FieldError(_error!),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: T.surfaceSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: T.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: T.lineStrong)),
                  ),
                  child: Row(
                    children: [
                      Text('将生成本地脚本文件', style: T.sans(size: 11.5, color: T.muted)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: T.accentSoft,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          '.mhxy.json',
                          style: T.mono(size: 10.5, weight: FontWeight.w600, color: T.accentDeep),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Row(
                    children: [
                      const Icon(Icons.folder_outlined, size: 14, color: T.ink3),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '$scriptFolder/${widget.fileName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.mono(
                            size: 11.5,
                            weight: FontWeight.w500,
                            color: T.ink3,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '保存后可在脚本列表中设置快捷键，或进入编辑页手动修改步骤、一键调整操作间隔。',
            style: T.sans(size: 12, color: T.muted, height: 1.6),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Row(
              children: [
                AppButton(
                  label: '放弃录制',
                  variant: BtnVariant.ghost,
                  onPressed: ctrl.cancelReview,
                ),
                const Spacer(),
                AppButton(
                  label: '保存并生成文件',
                  variant: BtnVariant.accent,
                  leading: const Icon(Icons.save_outlined, size: 15, color: T.bone),
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
