import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'buttons.dart';

class ToolModalHeader extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String? sub;
  final VoidCallback onClose;
  final List<Widget> actions;
  final bool compact;

  const ToolModalHeader({
    super.key,
    required this.icon,
    required this.title,
    this.sub,
    required this.onClose,
    this.actions = const [],
    this.iconBg = T.accentSoft,
    this.iconColor = T.accentDeep,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final iconSize = compact ? 32.0 : 42.0;
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 8 : 14),
      child: Row(
        crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Container(
            width: iconSize,
            height: iconSize,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(compact ? 10 : 13)),
            alignment: Alignment.center,
            child: Icon(icon, size: compact ? 17 : 20, color: iconColor),
          ),
          SizedBox(width: compact ? 10 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(
                    size: compact ? 15.5 : 18,
                    weight: FontWeight.w700,
                    height: compact ? 1.2 : 1.32,
                  ),
                ),
                if (!compact && sub != null && sub!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(sub!, style: T.sans(size: 12.5, color: T.muted, height: 1.55)),
                ],
              ],
            ),
          ),
          SizedBox(width: compact ? 8 : 10),
          for (final action in actions) ...[
            action,
            SizedBox(width: compact ? 6 : 8),
          ],
          IconBtn(
            key: const ValueKey('tool-modal-close'),
            icon: Icons.close_rounded,
            width: compact ? 30 : 32,
            height: compact ? 30 : 32,
            tooltip: '关闭',
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
