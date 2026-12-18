import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/step_meta.dart';
import '../core/utils.dart';
import '../models/script.dart';
import '../models/state.dart';
import '../state/app_controller.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/buttons.dart';
import '../widgets/keycaps.dart';

enum _ListFilter { all, bound, unbound }

class ScriptListPage extends StatefulWidget {
  final AppController controller;
  const ScriptListPage({super.key, required this.controller});

  @override
  State<ScriptListPage> createState() => _ScriptListPageState();
}

class _ScriptListPageState extends State<ScriptListPage> {
  _ListFilter _filter = _ListFilter.all;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String? _openMenuId;
  String? _lastHighlight;
  Timer? _revealTimer;
  final Map<String, GlobalKey> _rowKeys = {};

  AppController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _lastHighlight = _c.highlightId;
    _c.addListener(_onControllerChanged);
    if (_lastHighlight != null) {
      _scheduleReveal(_lastHighlight!);
    }
  }

  @override
  void dispose() {
    _c.removeListener(_onControllerChanged);
    _revealTimer?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final next = _c.highlightId;
    if (next != _lastHighlight) {
      _lastHighlight = next;
      if (next != null) {
        if (_filter != _ListFilter.all || _query.isNotEmpty) {
          setState(() {
            _filter = _ListFilter.all;
            _query = '';
            _searchCtrl.clear();
          });
        }
        _scheduleReveal(next);
      }
    }
    final menuId = _openMenuId;
    if (menuId != null && _c.scriptById(menuId) == null) {
      setState(() => _openMenuId = null);
    }
  }

  void _scheduleReveal(String id) {
    _revealTimer?.cancel();
    _revealTimer = Timer(const Duration(milliseconds: 80), () {
      if (!mounted) return;
      _revealRow(id);
    });
  }

  void _revealRow(String id) {
    final ctx = _rowKeys[id]?.currentContext;
    if (ctx == null) return;
    final rowBox = ctx.findRenderObject();
    if (rowBox is! RenderBox || !rowBox.hasSize) return;
    final scrollable = Scrollable.maybeOf(ctx);
    if (scrollable == null) return;
    final viewport = scrollable.context.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    final top = rowBox.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final bottom = top + rowBox.size.height;
    final vpHeight = viewport.size.height;
    double delta = 0;
    if (top < 0) {
      delta = top - 16;
    } else if (bottom > vpHeight) {
      delta = bottom - vpHeight + 16;
    }
    if (delta == 0) return;
    final pos = scrollable.position;
    final target = (pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    pos.animateTo(target, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  GlobalKey _rowKey(String id) => _rowKeys.putIfAbsent(id, () => GlobalKey());

  void _clearFilters() {
    setState(() {
      _query = '';
      _filter = _ListFilter.all;
      _searchCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final scripts = c.scripts;
    final hasScripts = scripts.isNotEmpty;
    final playback = c.playback;
    final playingId = playback != null && playback.phase == PlaybackPhase.playing ? playback.scriptId : null;
    final highlightId = c.highlightId;

    final ordered = c.sortedScripts;
    final fullIndexById = <String, int>{};
    for (var i = 0; i < ordered.length; i++) {
      fullIndexById[ordered[i].id] = i;
    }
    final boundCount = scripts.where((s) => s.shortcut != null && s.shortcut!.isNotEmpty).length;
    final unboundCount = scripts.length - boundCount;
    final keyword = _query.trim().toLowerCase();
    final filtered = ordered.where((script) {
      if (_filter == _ListFilter.bound && (script.shortcut == null || script.shortcut!.isEmpty)) return false;
      if (_filter == _ListFilter.unbound && script.shortcut != null && script.shortcut!.isNotEmpty) return false;
      if (keyword.isEmpty) return true;
      final haystack = [
        script.name,
        script.description,
        script.fileName,
        ...script.steps.map(stepSummary),
      ].join(' ').toLowerCase();
      return haystack.contains(keyword);
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(34, 20, 34, 34),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildBreadcrumb(c),
              _buildTitleRow(c),
              if (!hasScripts)
                _EmptyCard(onStart: c.openRecorder)
              else ...[
                _buildToolbar(
                  total: scripts.length,
                  bound: boundCount,
                  unbound: unboundCount,
                ),
                _buildListCard(
                  scripts: filtered,
                  fullIndexById: fullIndexById,
                  playingId: playingId,
                  highlightId: highlightId,
                  c: c,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBreadcrumb(AppController c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Transform.translate(
            offset: const Offset(-7, 0),
            child: HoverBuilder(
              onTap: c.backToHome,
              builder: (context, hovered) => AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: hovered ? const Color(0x0F1B1C19) : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.arrow_back_rounded, size: 14, color: hovered ? T.ink : T.ink3),
                    const SizedBox(width: 5),
                    Text(
                      '工具箱',
                      style: T.sans(
                        size: 12.5,
                        weight: FontWeight.w600,
                        color: hovered ? T.ink : T.ink3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.chevron_right_rounded, size: 14, color: T.muted2),
          const SizedBox(width: 4),
          Text('鼠标键盘录制', style: T.sans(size: 12.5, weight: FontWeight.w500, color: T.ink3)),
        ],
      ),
    );
  }

  Widget _buildTitleRow(AppController c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Eyebrow('TOOL 01 · RECORDER'),
                ),
                Text(
                  '鼠标键盘录制',
                  style: T.sans(
                    size: 28,
                    weight: FontWeight.w700,
                    color: T.ink,
                    height: 1.2,
                    letterSpacing: -0.62,
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Text(
                    '录制 10 秒内的键鼠操作并保存为本地脚本；绑定快捷键后，按一下就能执行。',
                    style: T.sans(size: 13, color: T.muted, height: 1.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          AppButton(
            label: '新建录制',
            variant: BtnVariant.record,
            large: true,
            leading: const RecDot(),
            onPressed: c.openRecorder,
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar({required int total, required int bound, required int unbound}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          SizedBox(
            width: 380,
            child: _SearchBox(
              controller: _searchCtrl,
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          const SizedBox(width: 12),
          _Segmented(
            value: _filter,
            total: total,
            bound: bound,
            unbound: unbound,
            onChanged: (value) => setState(() => _filter = value),
          ),
          const Spacer(),
          Tooltip(
            message: '在工具箱或脚本列表按下已绑定的组合键即可执行，正在输入文字时不会触发',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.keyboard_outlined, size: 14, color: T.muted),
                const SizedBox(width: 6),
                Text(
                  '快捷键在窗口聚焦时可直接执行',
                  style: T.sans(size: 12, color: T.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListCard({
    required List<Script> scripts,
    required Map<String, int> fullIndexById,
    required String? playingId,
    required String? highlightId,
    required AppController c,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        boxShadow: const [
          BoxShadow(color: Color(0x4D1B1C19), blurRadius: 44, offset: Offset(0, 20), spreadRadius: -32),
          ...T.shadowSm,
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17.5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: const BoxDecoration(
                color: T.surfaceSoft,
                border: Border(bottom: BorderSide(color: T.line)),
              ),
              child: Row(
                children: [
                  Expanded(child: _colLabel('录制脚本')),
                  const SizedBox(width: 16),
                  SizedBox(width: 192, child: _colLabel('快捷键')),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 212,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 40),
                        child: _colLabel('操作'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (scripts.isEmpty)
              _ListEmpty(onClear: _clearFilters)
            else
              for (var i = 0; i < scripts.length; i++)
                _buildRow(
                  script: scripts[i],
                  index: fullIndexById[scripts[i].id] ?? 0,
                  isLast: i == scripts.length - 1,
                  isPlaying: playingId == scripts[i].id,
                  isNew: highlightId == scripts[i].id,
                  menuOpen: _openMenuId == scripts[i].id,
                  c: c,
                ),
          ],
        ),
      ),
    );
  }

  Widget _colLabel(String text) => Text(
        text,
        style: T.sans(
          size: 11.5,
          weight: FontWeight.w600,
          color: T.muted,
          letterSpacing: 0.46,
        ),
      );

  Widget _buildRow({
    required Script script,
    required int index,
    required bool isLast,
    required bool isPlaying,
    required bool isNew,
    required bool menuOpen,
    required AppController c,
  }) {
    return _ScriptRow(
      key: _rowKey(script.id),
      script: script,
      index: index,
      isLast: isLast,
      isPlaying: isPlaying,
      isNew: isNew,
      menuOpen: menuOpen,
      onOpenShortcut: () => c.openShortcutModal(script.id),
      onPlay: () => c.startPlayback(script, PlaybackTrigger.click),
      onEdit: () => c.openEditor(script.id),
      onToggleMenu: () => setState(() => _openMenuId = menuOpen ? null : script.id),
      onCloseMenu: () {
        if (_openMenuId == script.id) setState(() => _openMenuId = null);
      },
      onDownload: () => c.downloadScript(script),
      onRename: () => c.openRenameModal(script.id),
      onDelete: () => c.openDeleteDialog(script.id),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Row                                                                 */
/* ------------------------------------------------------------------ */

class _ScriptRow extends StatelessWidget {
  final Script script;
  final int index;
  final bool isLast;
  final bool isPlaying;
  final bool isNew;
  final bool menuOpen;
  final VoidCallback onOpenShortcut;
  final VoidCallback onPlay;
  final VoidCallback onEdit;
  final VoidCallback onToggleMenu;
  final VoidCallback onCloseMenu;
  final VoidCallback onDownload;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _ScriptRow({
    super.key,
    required this.script,
    required this.index,
    required this.isLast,
    required this.isPlaying,
    required this.isNew,
    required this.menuOpen,
    required this.onOpenShortcut,
    required this.onPlay,
    required this.onEdit,
    required this.onToggleMenu,
    required this.onCloseMenu,
    required this.onDownload,
    required this.onRename,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      builder: (context, hovered) {
        final Color bg;
        if (isPlaying) {
          bg = Colors.transparent;
        } else if (isNew) {
          bg = Colors.transparent;
        } else {
          bg = hovered ? const Color(0xBFFAF9F6) : Colors.transparent;
        }

        Widget content = Container(
          decoration: BoxDecoration(
            border: isLast ? null : const Border(bottom: BorderSide(color: T.line)),
          ),
          child: Stack(
            children: [
              if (isPlaying)
                Positioned(
                  left: 0,
                  top: 12,
                  bottom: 12,
                  width: 3,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: T.accent,
                      borderRadius: BorderRadius.horizontal(right: Radius.circular(3)),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: _InfoCell(
                        script: script,
                        index: index,
                        isPlaying: isPlaying,
                        isNew: isNew,
                      ),
                    ),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: 192,
                      child: Row(
                        children: [
                          if (script.shortcut != null && script.shortcut!.isNotEmpty)
                            Flexible(
                              child: _ShortcutButton(
                                combo: script.shortcut!,
                                onTap: onOpenShortcut,
                              ),
                            )
                          else
                            _ShortcutEmpty(isNew: isNew, onTap: onOpenShortcut),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: 212,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          AppButton(
                            label: isPlaying ? '执行中' : '执行',
                            variant: isPlaying ? BtnVariant.playActive : BtnVariant.play,
                            height: 32,
                            width: 70,
                            padding: const EdgeInsets.symmetric(horizontal: 11),
                            leading: isPlaying
                                ? const Icon(Icons.monitor_heart_outlined, size: 14, color: T.accentDeep)
                                : const Icon(Icons.play_arrow_rounded, size: 15, color: T.bone),
                            onPressed: isPlaying ? null : onPlay,
                          ),
                          const SizedBox(width: 6),
                          AppButton(
                            label: '编辑',
                            variant: BtnVariant.edit,
                            height: 32,
                            padding: const EdgeInsets.symmetric(horizontal: 11),
                            leading: const Icon(Icons.edit_outlined, size: 13, color: T.ink),
                            onPressed: onEdit,
                          ),
                          const SizedBox(width: 6),
                          _RowMenu(
                            open: menuOpen,
                            scriptName: script.name,
                            onToggle: onToggleMenu,
                            onClose: onCloseMenu,
                            onDownload: onDownload,
                            onRename: onRename,
                            onDelete: onDelete,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

        final Widget flavored;
        if (isNew) {
          flavored = TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 2600),
            curve: const Interval(0.6, 1.0, curve: Curves.easeOut),
            builder: (context, t, child) {
              final target = hovered ? const Color(0xBFFAF9F6) : T.accentTint.withValues(alpha: 0);
              final color = Color.lerp(T.accentTint, target, t)!;
              return DecoratedBox(
                decoration: BoxDecoration(color: color),
                child: child,
              );
            },
            child: content,
          );
        } else if (isPlaying) {
          flavored = DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [T.accentTint, Color(0x00FDF4F0)],
              ),
            ),
            child: content,
          );
        } else {
          flavored = DecoratedBox(
            decoration: BoxDecoration(color: bg),
            child: content,
          );
        }
        return flavored;
      },
    );
  }
}

class _InfoCell extends StatelessWidget {
  final Script script;
  final int index;
  final bool isPlaying;
  final bool isNew;
  const _InfoCell({
    required this.script,
    required this.index,
    required this.isPlaying,
    required this.isNew,
  });

  @override
  Widget build(BuildContext context) {
    final tone = toneForScript(script, index);
    final glyphType = scriptPrimaryType(script.steps);
    final duration = calcDuration(script.steps);
    final metaStyle = T.sans(size: 11.5, color: T.muted, height: 1.2);
    return Row(
      children: [
        IconBadge(
          icon: stepIcon(glyphType),
          tone: tone,
          size: 42,
          iconSize: 20,
          radius: 12,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    script.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.sans(
                      size: 14.5,
                      weight: FontWeight.w600,
                      color: T.ink,
                      letterSpacing: -0.07,
                      height: 1.25,
                    ),
                  ),
                  if (isNew) const ChipNew('刚刚保存'),
                  if (isPlaying) const ChipTag('执行中', running: true),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                script.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.sans(size: 12.5, color: T.muted, height: 1.35),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 7,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.schedule_rounded, size: 12, color: T.muted),
                      const SizedBox(width: 4),
                      Text('${formatSeconds(duration)} 秒', style: metaStyle),
                    ],
                  ),
                  const MetaSep(),
                  Text('${script.steps.length} 步', style: metaStyle),
                  const MetaSep(),
                  Tooltip(
                    message: scriptFilePath(script.fileName),
                    child: FileChip(script.fileName),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ShortcutButton extends StatelessWidget {
  final String combo;
  final VoidCallback onTap;
  const _ShortcutButton({required this.combo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '点击修改快捷键（$combo）',
      child: HoverBuilder(
        onTap: onTap,
        builder: (context, hovered) => AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(7, 5, 9, 5),
          decoration: BoxDecoration(
            color: hovered ? T.surface : T.surfaceSoft,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: hovered ? T.lineEm : T.lineStrong),
            boxShadow: hovered ? T.shadowSm : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Keycaps(combo),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.edit_outlined, size: 12, color: T.muted2),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShortcutEmpty extends StatefulWidget {
  final bool isNew;
  final VoidCallback onTap;
  const _ShortcutEmpty({required this.isNew, required this.onTap});

  @override
  State<_ShortcutEmpty> createState() => _ShortcutEmptyState();
}

class _ShortcutEmptyState extends State<_ShortcutEmpty> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    if (widget.isNew) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _ShortcutEmpty oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isNew != oldWidget.isNew) {
      if (widget.isNew) {
        _pulse.repeat(reverse: true);
      } else {
        _pulse.stop();
        _pulse.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      onTap: widget.onTap,
      builder: (context, hovered) {
        final hot = widget.isNew || hovered;
        final borderColor = hot ? T.accent : T.lineEm;
        final fg = hot ? T.accentDeep : T.ink3;
        final bg = hot ? T.accentTint : Colors.transparent;
        return AnimatedBuilder(
          animation: _pulse,
          builder: (context, child) {
            final t = widget.isNew ? _pulse.value : 0.0;
            return Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(10),
                boxShadow: widget.isNew
                    ? [
                        BoxShadow(
                          color: T.accent.withValues(alpha: 0.22 * (1 - t)),
                          spreadRadius: 5 * t,
                        ),
                      ]
                    : null,
              ),
              foregroundDecoration: ShapeDecoration(
                shape: _DashedRRectBorder(radius: 10, color: borderColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 14, color: fg),
                  const SizedBox(width: 5),
                  Text(
                    '设置快捷键',
                    style: T.sans(size: 12.5, weight: FontWeight.w600, color: fg),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _DashedRRectBorder extends ShapeBorder {
  final double radius;
  final Color color;
  final double dash;
  final double gap;
  const _DashedRRectBorder({
    required this.radius,
    required this.color,
    this.dash = 4,
    this.gap = 3,
  });

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(1);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    return Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = getOuterPath(rect.deflate(0.5));
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        final end = (d + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
        d += dash + gap;
      }
    }
  }

  @override
  ShapeBorder scale(double t) => _DashedRRectBorder(radius: radius, color: color, dash: dash, gap: gap);
}

/* ------------------------------------------------------------------ */
/* Row more-menu                                                       */
/* ------------------------------------------------------------------ */

class _RowMenu extends StatefulWidget {
  final bool open;
  final String scriptName;
  final VoidCallback onToggle;
  final VoidCallback onClose;
  final VoidCallback onDownload;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  const _RowMenu({
    required this.open,
    required this.scriptName,
    required this.onToggle,
    required this.onClose,
    required this.onDownload,
    required this.onRename,
    required this.onDelete,
  });

  @override
  State<_RowMenu> createState() => _RowMenuState();
}

class _RowMenuState extends State<_RowMenu> {
  final OverlayPortalController _portal = OverlayPortalController(debugLabel: 'row-menu');
  final LayerLink _link = LayerLink();
  final Object _group = Object();

  @override
  void initState() {
    super.initState();
    if (widget.open) _portal.show();
  }

  @override
  void didUpdateWidget(covariant _RowMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open != oldWidget.open) {
      if (widget.open) {
        _portal.show();
      } else {
        _portal.hide();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      groupId: _group,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: _buildOverlay,
        child: CompositedTransformTarget(
          link: _link,
          child: Semantics(
            label: '更多操作：${widget.scriptName}',
            button: true,
            child: IconBtn(
              icon: Icons.more_horiz_rounded,
              iconSize: 18,
              width: 32,
              height: 32,
              radius: 9,
              color: T.ink3,
              hoverColor: T.ink,
              hoverBg: const Color(0x121B1C19),
              activeBg: const Color(0x121B1C19),
              active: widget.open,
              onPressed: widget.onToggle,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverlay(BuildContext context) {
    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      offset: const Offset(0, 6),
      child: Align(
        alignment: Alignment.topRight,
        child: TapRegion(
          groupId: _group,
          onTapOutside: (_) => widget.onClose(),
          child: Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
                widget.onClose();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: Offset(0, -4 * (1 - t)),
                  child: Transform.scale(
                    scale: 0.97 + 0.03 * t,
                    alignment: Alignment.topRight,
                    child: child,
                  ),
                ),
              ),
              child: _MenuCard(
                onDownload: () {
                  widget.onClose();
                  widget.onDownload();
                },
                onRename: () {
                  widget.onClose();
                  widget.onRename();
                },
                onDelete: () {
                  widget.onClose();
                  widget.onDelete();
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  final VoidCallback onDownload;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  const _MenuCard({required this.onDownload, required this.onRename, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 176,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: T.lineStrong),
        boxShadow: const [
          BoxShadow(color: Color(0x611B1C19), blurRadius: 44, offset: Offset(0, 20), spreadRadius: -18),
          ...T.shadowSm,
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MenuTile(icon: Icons.file_download_outlined, label: '下载脚本文件', onTap: onDownload),
          const SizedBox(height: 1),
          _MenuTile(icon: Icons.edit_outlined, label: '重命名', onTap: onRename),
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            color: T.line,
          ),
          _MenuTile(icon: Icons.delete_outline_rounded, label: '删除脚本', danger: true, onTap: onDelete),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool danger;
  final VoidCallback onTap;
  const _MenuTile({required this.icon, required this.label, this.danger = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fg = danger ? T.accentDeep : T.ink2;
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: hovered ? (danger ? T.accentSoft : const Color(0x0E1B1C19)) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 8),
            Text(label, style: T.sans(size: 12.5, weight: FontWeight.w500, color: fg)),
          ],
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Toolbar pieces                                                      */
/* ------------------------------------------------------------------ */

class _SearchBox extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  const _SearchBox({required this.controller, required this.onChanged});

  @override
  State<_SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<_SearchBox> {
  final FocusNode _node = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _node.removeListener(_onFocusChanged);
    _node.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!mounted) return;
    setState(() => _focused = _node.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final hasText = widget.controller.text.isNotEmpty;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _node.requestFocus(),
      child: MouseRegion(
        cursor: SystemMouseCursors.text,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 38,
          decoration: BoxDecoration(
            color: T.surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: _focused ? T.ink3 : T.lineStrong),
            boxShadow: [
              if (_focused) const BoxShadow(color: Color(0x121B1C19), spreadRadius: 3),
              ...T.shadowSm,
            ],
          ),
          child: Row(
            children: [
              const SizedBox(width: 12),
              const Icon(Icons.search_rounded, size: 15, color: T.muted2),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _node,
                  onChanged: widget.onChanged,
                  cursorColor: T.accent,
                  cursorWidth: 1.5,
                  style: T.sans(size: 13, color: T.ink),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: '搜索脚本名称、步骤或文件名',
                    hintStyle: T.sans(size: 13, color: T.muted2),
                  ),
                ),
              ),
              if (hasText)
                Semantics(
                  label: '清空搜索',
                  button: true,
                  child: HoverBuilder(
                    onTap: () {
                      widget.controller.clear();
                      widget.onChanged('');
                      _node.requestFocus();
                    },
                    builder: (context, hovered) => Container(
                      width: 22,
                      height: 22,
                      margin: const EdgeInsets.only(left: 4, right: 7),
                      decoration: BoxDecoration(
                        color: hovered ? const Color(0x1F1B1C19) : const Color(0x0F1B1C19),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(Icons.close_rounded, size: 13, color: T.ink3),
                    ),
                  ),
                )
              else
                const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  final _ListFilter value;
  final int total;
  final int bound;
  final int unbound;
  final ValueChanged<_ListFilter> onChanged;

  const _Segmented({
    required this.value,
    required this.total,
    required this.bound,
    required this.unbound,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0x0F1B1C19),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SegButton(
            label: '全部',
            count: total,
            active: value == _ListFilter.all,
            onTap: () => onChanged(_ListFilter.all),
          ),
          _SegButton(
            label: '已设快捷键',
            count: bound,
            active: value == _ListFilter.bound,
            onTap: () => onChanged(_ListFilter.bound),
          ),
          _SegButton(
            label: '未设置',
            count: unbound,
            active: value == _ListFilter.unbound,
            onTap: () => onChanged(_ListFilter.unbound),
          ),
        ],
      ),
    );
  }
}

class _SegButton extends StatelessWidget {
  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;
  const _SegButton({
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(
      onTap: onTap,
      builder: (context, hovered) => AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        decoration: BoxDecoration(
          color: active ? T.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: active
              ? const [
                  BoxShadow(color: Color(0x0D1B1C19), blurRadius: 2, offset: Offset(0, 1)),
                  BoxShadow(color: Color(0x0A1B1C19), blurRadius: 6, offset: Offset(0, 2)),
                  BoxShadow(color: Color(0x0D1B1C19), spreadRadius: 1),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: T.sans(
                size: 12.5,
                weight: FontWeight.w600,
                color: active ? T.ink : (hovered ? T.ink : T.ink3),
              ),
            ),
            const SizedBox(width: 6),
            Container(
              constraints: const BoxConstraints(minWidth: 18),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? T.accentSoft : const Color(0x141B1C19),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$count',
                style: T.mono(
                  size: 10.5,
                  weight: FontWeight.w600,
                  color: active ? T.accentDeep : T.muted,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ */
/* Empty states                                                        */
/* ------------------------------------------------------------------ */

class _ListEmpty extends StatelessWidget {
  final VoidCallback onClear;
  const _ListEmpty({required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 46, 20, 50),
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: T.surfaceSink,
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.search_rounded, size: 20, color: T.muted),
          ),
          const SizedBox(height: 12),
          Text('没有找到匹配的脚本', style: T.sans(size: 15, weight: FontWeight.w700, color: T.ink)),
          const SizedBox(height: 6),
          Text('换个关键词，或者清空当前筛选条件。', style: T.sans(size: 12.5, color: T.muted)),
          const SizedBox(height: 16),
          AppButton(
            label: '清空筛选',
            variant: BtnVariant.secondary,
            onPressed: onClear,
          ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final VoidCallback onStart;
  const _EmptyCard({required this.onStart});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 26),
      padding: const EdgeInsets.fromLTRB(30, 42, 30, 40),
      decoration: BoxDecoration(
        color: T.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: T.line),
        boxShadow: const [
          BoxShadow(color: Color(0x471B1C19), blurRadius: 48, offset: Offset(0, 24), spreadRadius: -32),
          ...T.shadowSm,
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            width: 120,
            height: 120,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 108,
                  height: 108,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [T.accentSoft, T.accentSoft.withValues(alpha: 0)],
                      stops: const [0, 0.7],
                    ),
                  ),
                ),
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: T.accent.withValues(alpha: 0.09)),
                  ),
                ),
                Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: T.accent.withValues(alpha: 0.18)),
                  ),
                ),
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: T.ink,
                    boxShadow: [
                      BoxShadow(
                        color: T.ink.withValues(alpha: 0.55),
                        blurRadius: 26,
                        offset: const Offset(0, 14),
                        spreadRadius: -12,
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.play_arrow_rounded, size: 28, color: T.bone),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '还没有录制脚本',
            style: T.sans(size: 20, weight: FontWeight.w700, color: T.ink, letterSpacing: -0.3),
          ),
          const SizedBox(height: 8),
          Text(
            '录制一段最长 10 秒的键鼠操作，保存后会生成本地脚本文件，\n你可以在列表里为它设置快捷键，或继续手动编辑步骤与间隔。',
            textAlign: TextAlign.center,
            style: T.sans(size: 13, color: T.muted, height: 1.7),
          ),
          const SizedBox(height: 20),
          AppButton(
            label: '开始第一次录制',
            variant: BtnVariant.record,
            large: true,
            leading: const RecDot(),
            onPressed: onStart,
          ),
          const SizedBox(height: 26),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _stepText('01', '录制操作'),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: SizedBox(width: 26, height: 1, child: ColoredBox(color: T.lineStrong)),
              ),
              _stepText('02', '生成本地脚本'),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: SizedBox(width: 26, height: 1, child: ColoredBox(color: T.lineStrong)),
              ),
              _stepText('03', '绑定快捷键执行'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepText(String num, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(num, style: T.mono(size: 10.5, weight: FontWeight.w600, color: T.accentDeep)),
        const SizedBox(width: 4),
        Text(label, style: T.sans(size: 11.5, color: T.muted)),
      ],
    );
  }
}
