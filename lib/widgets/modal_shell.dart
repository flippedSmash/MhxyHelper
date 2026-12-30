import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';
import 'buttons.dart';

/// Full-window modal layer: blurred backdrop + centered animated card.
/// Use inside a `Positioned.fill` child of the overlay stack.
class ModalCard extends StatelessWidget {
  final Widget child;
  final double width;
  final VoidCallback? onClose;
  final bool closeOnBackdrop;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool scrollable;
  final bool compactWindow;

  const ModalCard({
    super.key,
    required this.child,
    this.width = 460,
    this.onClose,
    this.closeOnBackdrop = true,
    this.padding = const EdgeInsets.all(24),
    this.radius = 20,
    this.scrollable = true,
    this.compactWindow = false,
  });

  @override
  Widget build(BuildContext context) {
    if (compactWindow) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: ColoredBox(color: T.surface, child: Padding(padding: padding, child: child)),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) {
        final cardScale = 0.96 + 0.04 * Curves.easeOutBack.transform(v.clamp(0.0, 1.0));
        return Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: v.clamp(0.0, 1.0),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: closeOnBackdrop ? onClose : null,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: Container(color: const Color(0x85131411)),
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Opacity(
                  opacity: v.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(0, 8 * (1 - v)),
                    child: Transform.scale(
                      scale: cardScale,
                      child: GestureDetector(
                        onTap: () {},
                        child: Container(
                          width: width,
                          constraints: const BoxConstraints(maxHeight: 720),
                          decoration: BoxDecoration(
                            color: T.surface,
                            borderRadius: BorderRadius.circular(radius),
                            border: Border.all(color: const Color(0x0F1B1C19)),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x7A0E0E0B),
                                blurRadius: 70,
                                offset: Offset(0, 36),
                                spreadRadius: -28,
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: scrollable
                              ? SingleChildScrollView(
                                  padding: padding,
                                  child: child,
                                )
                              : Padding(
                                  padding: padding,
                                  child: child,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class ModalHead extends StatelessWidget {
  final Widget? icon;
  final String title;
  final String? sub;
  const ModalHead({super.key, this.icon, required this.title, this.sub});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[icon!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: T.sans(size: 18, weight: FontWeight.w700, height: 1.32)),
                if (sub != null) ...[
                  const SizedBox(height: 4),
                  Text(sub!, style: T.sans(size: 12.5, color: T.muted, height: 1.6)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ModalActions extends StatelessWidget {
  final List<Widget> children;
  final bool spaceBetween;
  const ModalActions({super.key, required this.children, this.spaceBetween = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Row(
        mainAxisAlignment: spaceBetween ? MainAxisAlignment.spaceBetween : MainAxisAlignment.end,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}

class FieldError extends StatelessWidget {
  final String message;
  final bool centered;
  const FieldError(this.message, {super.key, this.centered = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        mainAxisAlignment: centered ? MainAxisAlignment.center : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.error_outline_rounded, size: 13, color: T.accentDeep),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              message,
              style: T.sans(size: 12, weight: FontWeight.w500, color: T.accentDeep, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// Confirm dialog used for destructive actions (delete script, discard edits, leave recording).
class ConfirmDialog extends StatelessWidget {
  final IconData icon;
  final bool danger;
  final String title;
  final Widget? description;
  final String confirmLabel;
  final String cancelLabel;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final Widget? extra;

  const ConfirmDialog({
    super.key,
    this.icon = Icons.warning_amber_rounded,
    this.danger = true,
    required this.title,
    this.description,
    required this.confirmLabel,
    this.cancelLabel = '取消',
    required this.onConfirm,
    required this.onCancel,
    this.extra,
  });

  @override
  Widget build(BuildContext context) {
    return ModalCard(
      width: 416,
      padding: const EdgeInsets.fromLTRB(26, 26, 26, 22),
      onClose: onCancel,
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
            onCancel();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: danger ? T.accentSoft : T.blueSoft,
                borderRadius: BorderRadius.circular(13),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 20, color: danger ? T.accentDeep : T.blue),
            ),
            const SizedBox(height: 14),
            Text(title, style: T.sans(size: 17.5, weight: FontWeight.w700, height: 1.35)),
            if (description != null) ...[
              const SizedBox(height: 8),
              DefaultTextStyle.merge(
                style: T.sans(size: 13, color: T.ink3, height: 1.65),
                child: description!,
              ),
            ],
            ?extra,
            ModalActions(
              children: [
                AppButton(label: cancelLabel, variant: BtnVariant.secondary, onPressed: onCancel),
                AppButton(
                  label: confirmLabel,
                  variant: danger ? BtnVariant.danger : BtnVariant.ink,
                  onPressed: onConfirm,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
