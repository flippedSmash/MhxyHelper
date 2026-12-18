import 'package:flutter/material.dart';

import '../core/step_meta.dart';
import '../theme/tokens.dart';

class Eyebrow extends StatelessWidget {
  final String text;
  final Color color;
  const Eyebrow(this.text, {super.key, this.color = T.muted});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 2,
          decoration: BoxDecoration(color: T.accent, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: T.mono(
            size: 10.5,
            weight: FontWeight.w600,
            color: color,
            letterSpacing: 1.47,
          ),
        ),
      ],
    );
  }
}

class BadgeLive extends StatelessWidget {
  final String label;
  const BadgeLive(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(color: T.greenSoft, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(color: Color(0xFF2F8A66), shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(label, style: T.sans(size: 11.5, weight: FontWeight.w600, color: T.green)),
        ],
      ),
    );
  }
}

class BadgeSoft extends StatelessWidget {
  final String label;
  final bool dim;
  const BadgeSoft(this.label, {super.key, this.dim = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(color: const Color(0x0E1B1C19), borderRadius: BorderRadius.circular(999)),
      alignment: Alignment.center,
      child: Text(
        label,
        style: T.sans(size: 11.5, weight: FontWeight.w600, color: dim ? T.muted : T.ink3),
      ),
    );
  }
}

class ChipTag extends StatelessWidget {
  final String label;
  final bool accent;
  final bool running;
  const ChipTag(this.label, {super.key, this.accent = false, this.running = false});

  @override
  Widget build(BuildContext context) {
    final bg = accent ? T.accentSoft : (running ? T.accent : const Color(0x0E1B1C19));
    final fg = accent ? T.accentDeep : (running ? T.bone : T.ink3);
    return Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (running) ...[
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(color: T.bone, shape: BoxShape.circle),
            ),
            const SizedBox(width: 4),
          ],
          Text(label, style: T.sans(size: 10.5, weight: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }
}

class ChipNew extends StatelessWidget {
  final String label;
  const ChipNew(this.label, {super.key});

  @override
  Widget build(BuildContext context) => ChipTag(label, accent: true);
}

class FileChip extends StatelessWidget {
  final String fileName;
  const FileChip(this.fileName, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(color: const Color(0x0D1B1C19), borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.description_outlined, size: 11, color: T.muted),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.mono(size: 11, weight: FontWeight.w500, color: T.ink3, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}

class IconBadge extends StatelessWidget {
  final IconData icon;
  final Tone tone;
  final double size;
  final double iconSize;
  final double radius;
  final bool dark;
  final Color? overrideBg;
  const IconBadge({
    super.key,
    required this.icon,
    this.tone = Tone.accent,
    this.size = 36,
    this.iconSize = 18,
    this.radius = 10,
    this.dark = false,
    this.overrideBg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: overrideBg ?? (dark ? T.bone.withValues(alpha: 0.07) : tone.bg),
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize, color: tone.fg),
    );
  }
}

class RecDot extends StatelessWidget {
  final double size;
  final bool light;
  const RecDot({super.key, this.size = 8, this.light = false});

  @override
  Widget build(BuildContext context) {
    final color = light ? T.accent : T.accent;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: light ? T.bone.withValues(alpha: 0.25) : T.accent.withValues(alpha: 0.22), spreadRadius: 3),
        ],
      ),
    );
  }
}

class MetaSep extends StatelessWidget {
  const MetaSep({super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 3,
      height: 3,
      margin: const EdgeInsets.symmetric(horizontal: 1),
      decoration: const BoxDecoration(color: T.muted2, shape: BoxShape.circle),
    );
  }
}

class HoverBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, bool hovered) builder;
  final VoidCallback? onTap;
  final bool clickable;
  final MouseCursor cursor;
  const HoverBuilder({
    super.key,
    required this.builder,
    this.onTap,
    this.clickable = true,
    this.cursor = SystemMouseCursors.click,
  });

  @override
  State<HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<HoverBuilder> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final content = MouseRegion(
      cursor: widget.onTap != null && widget.clickable ? widget.cursor : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: widget.builder(context, _hovered),
    );
    if (widget.onTap == null) return content;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: content,
    );
  }
}
