import 'package:flutter/material.dart';

import '../core/utils.dart';
import '../theme/tokens.dart';

enum KeycapSize { sm, md, xl }

class Keycaps extends StatelessWidget {
  final String combo;
  final KeycapSize size;
  final bool dark;
  const Keycaps(this.combo, {super.key, this.size = KeycapSize.md, this.dark = false});

  @override
  Widget build(BuildContext context) {
    final tokens = shortcutTokens(combo);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < tokens.length; i++) ...[
          if (i > 0) _plus(),
          _Keycap(label: shortcutTokenLabel(tokens[i]), size: size, dark: dark),
        ],
      ],
    );
  }

  Widget _plus() {
    final fontSize = size == KeycapSize.xl ? 13.0 : (size == KeycapSize.sm ? 9.0 : 10.0);
    final color = dark ? T.bone.withValues(alpha: 0.55) : T.muted2;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: size == KeycapSize.xl ? 1 : 2),
      child: Text('+', style: T.mono(size: fontSize, weight: FontWeight.w600, color: color)),
    );
  }
}

class _Keycap extends StatelessWidget {
  final String label;
  final KeycapSize size;
  final bool dark;
  const _Keycap({required this.label, required this.size, required this.dark});

  @override
  Widget build(BuildContext context) {
    late final double minWidth;
    late final EdgeInsets padding;
    late final double radius;
    late final double fontSize;
    late final double bottomWidth;

    switch (size) {
      case KeycapSize.sm:
        minWidth = 18;
        padding = const EdgeInsets.symmetric(horizontal: 5, vertical: 3);
        radius = 5;
        fontSize = 10;
        bottomWidth = 1.5;
      case KeycapSize.md:
        minWidth = 21;
        padding = const EdgeInsets.symmetric(horizontal: 6, vertical: 5);
        radius = 6;
        fontSize = 11;
        bottomWidth = 2;
      case KeycapSize.xl:
        minWidth = 36;
        padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 10);
        radius = 9;
        fontSize = 15;
        bottomWidth = 3;
    }

    final borderColor = dark ? T.bone.withValues(alpha: 0.2) : T.lineStrong;
    final bg = dark ? T.bone.withValues(alpha: 0.1) : Colors.white;
    final fg = dark ? T.bone : T.ink2;

    return Container(
      constraints: BoxConstraints(minWidth: minWidth),
      padding: padding,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
        border: Border(
          top: BorderSide(color: borderColor, width: 1),
          left: BorderSide(color: borderColor, width: 1),
          right: BorderSide(color: borderColor, width: 1),
          bottom: BorderSide(color: borderColor, width: bottomWidth),
        ),
      ),
      child: Text(
        label,
        style: T.mono(size: fontSize, weight: FontWeight.w600, color: fg, height: 1.25),
      ),
    );
  }
}
