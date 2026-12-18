import 'package:flutter/material.dart';

import '../theme/tokens.dart';

enum BtnVariant { ink, accent, secondary, ghost, ghostDanger, danger, record, stageGhost, play, edit, playActive }

class AppButton extends StatefulWidget {
  final String? label;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onPressed;
  final BtnVariant variant;
  final bool large;
  final double? height;
  final double? width;
  final EdgeInsetsGeometry? padding;
  final double? radius;
  final double? fontSize;
  final FontWeight? fontWeight;
  final String? tooltip;
  final bool selected;

  const AppButton({
    super.key,
    this.label,
    this.leading,
    this.trailing,
    this.onPressed,
    this.variant = BtnVariant.ink,
    this.large = false,
    this.height,
    this.width,
    this.padding,
    this.radius,
    this.fontSize,
    this.fontWeight,
    this.tooltip,
    this.selected = false,
  });

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _VariantStyle {
  final Color bg;
  final Color hoverBg;
  final Color fg;
  final Color? border;
  final Color? hoverBorder;
  final List<BoxShadow> shadow;
  const _VariantStyle({
    required this.bg,
    required this.hoverBg,
    required this.fg,
    this.border,
    this.hoverBorder,
    this.shadow = const [],
  });
}

_VariantStyle _styleFor(BtnVariant v) {
  switch (v) {
    case BtnVariant.ink:
    case BtnVariant.record:
    case BtnVariant.play:
      return const _VariantStyle(
        bg: T.ink,
        hoverBg: Color(0xFF2C2D29),
        fg: T.bone,
        shadow: [BoxShadow(color: Color(0x301B1C19), blurRadius: 12, offset: Offset(0, 5), spreadRadius: -5)],
      );
    case BtnVariant.accent:
      return const _VariantStyle(
        bg: T.accent,
        hoverBg: Color(0xFFD04122),
        fg: T.bone,
        shadow: [BoxShadow(color: Color(0x4DE24B2A), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -8)],
      );
    case BtnVariant.secondary:
      return const _VariantStyle(
        bg: T.surface,
        hoverBg: T.surfaceSoft,
        fg: T.ink2,
        border: T.lineStrong,
        hoverBorder: T.lineEm,
        shadow: T.shadowSm,
      );
    case BtnVariant.ghost:
      return const _VariantStyle(bg: Colors.transparent, hoverBg: Color(0x0F1B1C19), fg: T.ink3);
    case BtnVariant.ghostDanger:
      return const _VariantStyle(bg: Colors.transparent, hoverBg: T.accentSoft, fg: T.accentDeep);
    case BtnVariant.danger:
      return const _VariantStyle(
        bg: Color(0xFFC53A1D),
        hoverBg: Color(0xFFB0321A),
        fg: T.bone,
        shadow: [BoxShadow(color: Color(0x40C53A1D), blurRadius: 16, offset: Offset(0, 7), spreadRadius: -8)],
      );
    case BtnVariant.stageGhost:
      return _VariantStyle(
        bg: T.bone.withValues(alpha: 0.08),
        hoverBg: T.bone.withValues(alpha: 0.14),
        fg: T.bone,
        border: T.bone.withValues(alpha: 0.16),
        hoverBorder: T.bone.withValues(alpha: 0.26),
      );
    case BtnVariant.edit:
      return const _VariantStyle(
        bg: T.surface,
        hoverBg: T.surface,
        fg: T.ink,
        border: T.lineStrong,
        hoverBorder: T.lineEm,
        shadow: T.shadowSm,
      );
    case BtnVariant.playActive:
      return const _VariantStyle(bg: T.accentSoft, hoverBg: T.accentSoft, fg: T.accentDeep);
  }
}

class _AppButtonState extends State<AppButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null;
    final style = _styleFor(widget.variant);
    final activeHover = _hovered && !disabled;

    final double height = widget.height ?? (widget.large ? 44 : 36);
    final double radius = widget.radius ?? (widget.large ? 12 : (height <= 32 ? 9 : 10));
    final double fontSize = widget.fontSize ?? (widget.large ? 14 : (height <= 32 ? 12.5 : 13));
    final EdgeInsetsGeometry padding = widget.padding ??
        EdgeInsets.symmetric(horizontal: widget.large ? 20 : 14);
    final Color bg = disabled ? style.bg : (activeHover ? style.hoverBg : style.bg);
    final Color fg = style.fg;
    final Color? borderColor = disabled
        ? style.border
        : (activeHover ? (style.hoverBorder ?? style.border) : style.border);

    final labelText = widget.label == null
        ? null
        : Text(
            widget.label!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: T.sans(
              size: fontSize,
              weight: widget.fontWeight ?? FontWeight.w600,
              color: fg,
              height: 1.2,
            ),
          );

    final children = <Widget>[
      if (widget.leading != null) widget.leading!,
      if (widget.leading != null && labelText != null) const SizedBox(width: 7),
      if (labelText != null) Flexible(child: labelText),
      if (widget.trailing != null && labelText != null) const SizedBox(width: 7),
      if (widget.trailing != null) widget.trailing!,
    ];

    Widget content = Row(
      mainAxisSize: widget.width != null ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: children,
    );

    Widget body = MouseRegion(
      cursor: disabled ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: disabled ? null : (_) => setState(() => _pressed = true),
        onTapUp: disabled ? null : (_) => setState(() => _pressed = false),
        onTapCancel: disabled ? null : () => setState(() => _pressed = false),
        onTap: disabled ? null : widget.onPressed,
        child: Opacity(
          opacity: disabled ? (widget.variant == BtnVariant.playActive ? 1.0 : 0.42) : (_pressed ? 0.86 : 1),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            height: height,
            width: widget.width,
            padding: padding,
            alignment: widget.width != null ? Alignment.center : null,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(radius),
              border: borderColor == null ? null : Border.all(color: borderColor),
              boxShadow: disabled || widget.variant == BtnVariant.playActive ? null : style.shadow,
            ),
            child: content,
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      body = Tooltip(message: widget.tooltip!, child: body);
    }
    return body;
  }
}

class IconBtn extends StatefulWidget {
  final IconData icon;
  final double iconSize;
  final double width;
  final double height;
  final double radius;
  final Color color;
  final Color hoverColor;
  final Color hoverBg;
  final Color? activeBg;
  final bool active;
  final VoidCallback? onPressed;
  final String? tooltip;

  const IconBtn({
    super.key,
    required this.icon,
    this.iconSize = 16,
    this.width = 32,
    this.height = 32,
    this.radius = 9,
    this.color = T.ink3,
    this.hoverColor = T.ink,
    this.hoverBg = const Color(0x0F1B1C19),
    this.activeBg,
    this.active = false,
    this.onPressed,
    this.tooltip,
  });

  @override
  State<IconBtn> createState() => _IconBtnState();
}

class _IconBtnState extends State<IconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null;
    final bg = widget.active
        ? (widget.activeBg ?? const Color(0x121B1C19))
        : (_hovered && !disabled ? widget.hoverBg : Colors.transparent);
    Widget body = MouseRegion(
      cursor: disabled ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: disabled ? null : widget.onPressed,
        child: Opacity(
          opacity: disabled ? 0.35 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(widget.radius)),
            alignment: Alignment.center,
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: widget.active ? T.ink : (_hovered && !disabled ? widget.hoverColor : widget.color),
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip != null) {
      body = Tooltip(message: widget.tooltip!, child: body);
    }
    return body;
  }
}
