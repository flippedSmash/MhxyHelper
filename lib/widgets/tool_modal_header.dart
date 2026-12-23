import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'buttons.dart';

class ToolModalHeader extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String sub;
  final VoidCallback onClose;
  final List<Widget> actions;

  const ToolModalHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.sub,
    required this.onClose,
    this.actions = const [],
    this.iconBg = T.accentSoft,
    this.iconColor = T.accentDeep,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(13)),
            alignment: Alignment.center,
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: T.sans(size: 18, weight: FontWeight.w700, height: 1.32)),
                const SizedBox(height: 4),
                Text(sub, style: T.sans(size: 12.5, color: T.muted, height: 1.55)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          for (final action in actions) ...[action, const SizedBox(width: 8)],
          IconBtn(
            key: const ValueKey('tool-modal-close'),
            icon: Icons.close_rounded,
            tooltip: '关闭',
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
