import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/tokens.dart';

/// Styled single-line text input matching the Paper + Signal form fields.
class AppTextField extends StatefulWidget {
  final TextEditingController controller;
  final String? hintText;
  final bool autofocus;
  final FocusNode? focusNode;
  final int? maxLength;
  final Widget? prefix;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool error;
  final double height;
  final TextStyle? style;
  final EdgeInsetsGeometry contentPadding;
  final Color fillColor;
  final bool readOnly;
  final String? semanticsLabel;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputType? keyboardType;

  const AppTextField({
    super.key,
    required this.controller,
    this.hintText,
    this.autofocus = false,
    this.focusNode,
    this.maxLength,
    this.prefix,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
    this.error = false,
    this.height = 38,
    this.style,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 12),
    this.fillColor = T.surface,
    this.readOnly = false,
    this.semanticsLabel,
    this.inputFormatters,
    this.keyboardType,
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  FocusNode? _ownNode;
  FocusNode get _node => widget.focusNode ?? (_ownNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant AppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownNode)?.removeListener(_onFocusChange);
      _node.addListener(_onFocusChange);
    }
  }

  @override
  void dispose() {
    _node.removeListener(_onFocusChange);
    _ownNode?.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final focused = _node.hasFocus;
    final borderColor = widget.error ? T.accent : (focused ? T.ink3 : T.lineStrong);
    final textStyle = widget.style ?? T.sans(size: 13, color: T.ink);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _node.requestFocus(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        height: widget.height,
        padding: widget.contentPadding,
        decoration: BoxDecoration(
          color: widget.fillColor,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: borderColor),
          boxShadow: focused
              ? const [BoxShadow(color: Color(0x121B1C19), spreadRadius: 3)]
              : T.shadowSm,
        ),
        child: Row(
          children: [
            if (widget.prefix != null) ...[widget.prefix!, const SizedBox(width: 8)],
            Expanded(
              child: TextField(
                controller: widget.controller,
                focusNode: _node,
                autofocus: widget.autofocus,
                readOnly: widget.readOnly,
                maxLines: 1,
                maxLength: widget.maxLength,
                inputFormatters: widget.inputFormatters,
                keyboardType: widget.keyboardType,
                textAlignVertical: TextAlignVertical.center,
                style: textStyle,
                cursorWidth: 1.5,
                cursorColor: T.ink,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  counterText: '',
                  hintText: widget.hintText,
                  hintStyle: textStyle.copyWith(color: T.muted2, fontWeight: FontWeight.w400),
                ),
              ),
            ),
            if (widget.suffix != null) ...[const SizedBox(width: 6), widget.suffix!],
          ],
        ),
      ),
    );
  }
}

/// Numeric input with draft editing, commit on blur, arrow-key stepping.
class NumInput extends StatefulWidget {
  final int value;
  final ValueChanged<int> onCommit;
  final int min;
  final int max;
  final int step;
  final String semanticsLabel;
  final String? suffix;
  final double? width;
  final double height;
  final TextAlign align;
  final double fontSize;
  final double radius;
  final double suffixSize;
  final double hPadding;

  const NumInput({
    super.key,
    required this.value,
    required this.onCommit,
    this.min = 0,
    this.max = 9999,
    this.step = 10,
    required this.semanticsLabel,
    this.suffix,
    this.width,
    this.height = 32,
    this.align = TextAlign.right,
    this.fontSize = 12,
    this.radius = 8,
    this.suffixSize = 10.5,
    this.hPadding = 8,
  });

  @override
  State<NumInput> createState() => _NumInputState();
}

class _NumInputState extends State<NumInput> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _focused = false;
  bool _suppressBlurCommit = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.value}');
    _focusNode = FocusNode();
    _focusNode.addListener(_handleFocus);
  }

  @override
  void didUpdateWidget(covariant NumInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focused && widget.value != oldWidget.value) {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocus() {
    final nowFocused = _focusNode.hasFocus;
    if (nowFocused) {
      setState(() => _focused = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_focusNode.hasFocus) return;
        _controller.selection = TextSelection(baseOffset: 0, extentOffset: _controller.text.length);
      });
    } else {
      if (_focused) {
        setState(() => _focused = false);
        if (!_suppressBlurCommit) _commit();
        _suppressBlurCommit = false;
      }
    }
  }

  int _clamp(int raw) => raw.clamp(widget.min, widget.max).toInt();

  int _parseDraft() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return widget.value;
    return int.tryParse(trimmed) ?? widget.value;
  }

  void _commit() {
    final next = _clamp(_parseDraft());
    _controller.text = '$next';
    if (next != widget.value) {
      widget.onCommit(next);
    }
  }

  void _stepBy(int direction) {
    final current = int.tryParse(_controller.text.trim()) ?? widget.value;
    final next = _clamp(current + direction * widget.step);
    widget.onCommit(next);
    _controller.text = '$next';
    _controller.selection = TextSelection(baseOffset: 0, extentOffset: next.toString().length);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      _stepBy(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _stepBy(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      _controller.text = '${widget.value}';
      _suppressBlurCommit = true;
      _focusNode.unfocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = _focused ? T.ink3 : T.lineStrong;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _handleKey,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: widget.width,
        height: widget.height,
        padding: EdgeInsets.symmetric(horizontal: widget.hPadding),
        decoration: BoxDecoration(
          color: T.surface,
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.all(color: borderColor),
          boxShadow: _focused
              ? const [BoxShadow(color: Color(0x121B1C19), spreadRadius: 3)]
              : T.shadowSm,
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                maxLines: 1,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                keyboardType: TextInputType.number,
                textAlignVertical: TextAlignVertical.center,
                textAlign: widget.align,
                style: T.mono(size: widget.fontSize, weight: FontWeight.w600, color: T.ink)
                    .copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                cursorWidth: 1.5,
                cursorColor: T.ink,
                onSubmitted: (_) => _focusNode.unfocus(),
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
            if (widget.suffix != null) ...[
              const SizedBox(width: 4),
              Text(
                widget.suffix!,
                style: T.mono(size: widget.suffixSize, weight: FontWeight.w500, color: T.muted2),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
