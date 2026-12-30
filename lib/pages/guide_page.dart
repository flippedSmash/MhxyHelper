import 'dart:async';

import 'package:flutter/material.dart';

import '../core/dungeon_guide.dart';
import '../models/state.dart';
import '../state/app_controller.dart';
import '../theme/tokens.dart';
import '../widgets/bits.dart';
import '../widgets/buttons.dart';
import '../widgets/guide_article_view.dart';
import '../widgets/text_fields.dart';

class GuidePage extends StatefulWidget {
  final AppController controller;

  const GuidePage({super.key, required this.controller});

  @override
  State<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends State<GuidePage> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _listScrollCtrl = ScrollController();
  final ScrollController _detailScrollCtrl = ScrollController();
  final List<_GuideDetailRoute> _routes = <_GuideDetailRoute>[];
  double _savedListOffset = 0;
  int _detailToken = 0;
  DungeonGuide? _guide;
  String? _error;
  bool _loading = true;
  String _query = '';
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _listScrollCtrl.dispose();
    _detailScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final token = ++_loadToken;
    if (force) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final guide = await widget.controller.guideRepository.load(force: force);
      if (!mounted || token != _loadToken) return;
      setState(() {
        _guide = guide;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      if (force && _guide != null) {
        setState(() => _loading = false);
        widget.controller.pushToast('刷新失败，请检查网络后重试', ToastTone.error);
        return;
      }
      setState(() {
        _loading = false;
        _error = _friendlyError(e);
      });
    }
  }

  String _friendlyError(Object error) {
    if (error is FormatException) return error.message;
    if (error is TimeoutException) return '加载超时，请检查网络后重试';
    if (error is UnsupportedError) return '当前平台暂不支持获取攻略内容';
    return '攻略加载失败，请检查网络后重试';
  }

  Future<void> _openItem(GuideItem item) async {
    if (!item.hasLink) {
      final name = item.title.replaceAll('（暂无）', '').replaceAll('(暂无)', '').trim();
      widget.controller.pushToast('「$name」攻略还没发布，敬请期待', ToastTone.info);
      return;
    }
    final feedId = item.feedId;
    if (feedId == null) {
      widget.controller.pushToast('该攻略暂不支持内置查看，请稍后重试', ToastTone.error);
      return;
    }
    await _openArticle(feedId, titleHint: item.title);
  }

  void _saveListOffset() {
    if (_listScrollCtrl.hasClients) {
      _savedListOffset = _listScrollCtrl.offset;
    }
  }

  Future<void> _openArticle(String feedId, {String? titleHint}) async {
    if (feedId.isEmpty) return;
    final current = _routes.isEmpty ? null : _routes.last;
    if (current != null && current.feedId == feedId) return;
    if (_routes.isEmpty) {
      _saveListOffset();
    } else if (_detailScrollCtrl.hasClients) {
      current!.scrollOffset = _detailScrollCtrl.offset;
    }
    final route = _GuideDetailRoute(
      feedId: feedId,
      titleHint: titleHint?.trim().isNotEmpty == true ? titleHint!.trim() : null,
    );
    setState(() => _routes.add(route));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _detailScrollCtrl.hasClients) {
        _detailScrollCtrl.jumpTo(0);
      }
    });
    await _loadDetail(route);
  }

  Future<void> _loadDetail(_GuideDetailRoute route, {bool force = false}) async {
    final token = ++_detailToken;
    route.requestToken = token;
    if (force) {
      setState(() {
        if (route.article == null) {
          route.loading = true;
          route.error = null;
        } else {
          route.refreshing = true;
        }
      });
    }
    try {
      final article = await widget.controller.guideRepository.loadArticle(route.feedId, force: force);
      if (!mounted || !_routes.contains(route) || route.requestToken != token) return;
      setState(() {
        route.article = article;
        route.error = null;
        route.loading = false;
        route.refreshing = false;
      });
    } catch (e) {
      if (!mounted || !_routes.contains(route) || route.requestToken != token) return;
      if (force && route.article != null) {
        setState(() => route.refreshing = false);
        widget.controller.pushToast('刷新失败，请检查网络后重试', ToastTone.error);
        return;
      }
      setState(() {
        route.error = _friendlyError(e);
        route.loading = false;
        route.refreshing = false;
      });
    }
  }

  void _retryDetail(_GuideDetailRoute route) {
    if (!_routes.contains(route) || route.loading || route.refreshing) return;
    _loadDetail(route, force: true);
  }

  void _popDetail() {
    if (_routes.isEmpty) return;
    final popped = _routes.removeLast();
    popped.requestToken = -1;
    setState(() {});
    final offset = _routes.isNotEmpty ? _routes.last.scrollOffset : _savedListOffset;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = _routes.isNotEmpty ? _detailScrollCtrl : _listScrollCtrl;
      if (!controller.hasClients) return;
      final max = controller.position.maxScrollExtent;
      controller.jumpTo(offset.clamp(0.0, max).toDouble());
    });
  }

  void _clearSearch() {
    _searchCtrl.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    if (_routes.isNotEmpty) return _buildDetailPage();
    return _buildListPage();
  }

  Widget _buildListPage() {
    final guide = _guide;
    final filtered = guide?.filter(_query);
    final queryActive = _query.trim().isNotEmpty;

    return SingleChildScrollView(
      controller: _listScrollCtrl,
      padding: const EdgeInsets.fromLTRB(34, 20, 34, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildBreadcrumb(),
              _buildTitleRow(),
              _buildSearchBar(guide, filtered, queryActive),
              const SizedBox(height: 16),
              if (guide == null && _loading) _buildLoading(),
              if (guide == null && _error != null) _buildError(_error!),
              if (guide != null && filtered != null) ...[
                if (filtered.groups.isEmpty)
                  _buildEmpty()
                else
                  _buildGuideList(filtered, queryActive),
                _buildFooter(guide, queryActive),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailPage() {
    final route = _routes.last;
    return SingleChildScrollView(
      controller: _detailScrollCtrl,
      padding: const EdgeInsets.fromLTRB(34, 20, 34, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildDetailBreadcrumb(route),
              if (route.loading)
                _buildDetailLoading()
              else if (route.error != null)
                _buildDetailError(route)
              else if (route.article != null)
                _buildArticleCard(route.article!),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailBreadcrumb(_GuideDetailRoute route) {
    final currentTitle = route.article?.title ?? route.titleHint ?? '攻略详情';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          AppButton(
            key: const ValueKey('guide-detail-back'),
            label: _routes.length > 1 ? '返回' : '返回列表',
            variant: BtnVariant.secondary,
            height: 30,
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            leading: const Icon(Icons.arrow_back_rounded, size: 14, color: T.ink3),
            onPressed: _popDetail,
          ),
          const SizedBox(width: 10),
          const Icon(Icons.chevron_right_rounded, size: 14, color: T.muted2),
          const SizedBox(width: 4),
          Text(
            '副本日常攻略',
            style: T.sans(size: 12.5, weight: FontWeight.w500, color: T.ink3),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, size: 14, color: T.muted2),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              currentTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.sans(size: 12.5, weight: FontWeight.w600, color: T.ink2),
            ),
          ),
          const SizedBox(width: 10),
          AppButton(
            key: const ValueKey('guide-detail-refresh'),
            label: route.loading || route.refreshing ? '刷新中' : '刷新',
            variant: BtnVariant.secondary,
            height: 30,
            fontSize: 12,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            leading: Icon(
              Icons.refresh_rounded,
              size: 14,
              color: route.loading || route.refreshing ? T.muted2 : T.ink3,
            ),
            onPressed: route.loading || route.refreshing
                ? null
                : () => _loadDetail(route, force: true),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailLoading() {
    return Container(
      key: const ValueKey('guide-detail-loading'),
      height: 320,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        boxShadow: T.shadowSm,
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: T.accent),
          ),
          const SizedBox(height: 14),
          Text('正在加载攻略正文…', style: T.sans(size: 13, color: T.muted)),
        ],
      ),
    );
  }

  Widget _buildDetailError(_GuideDetailRoute route) {
    return Container(
      key: const ValueKey('guide-detail-error'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        boxShadow: T.shadowSm,
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(color: T.accentSoft, shape: BoxShape.circle),
            child: const Icon(Icons.wifi_tethering_error_rounded, size: 22, color: T.accentDeep),
          ),
          const SizedBox(height: 14),
          Text('攻略加载失败', style: T.sans(size: 15.5, weight: FontWeight.w700, color: T.ink)),
          const SizedBox(height: 6),
          Text(
            route.error ?? '攻略加载失败，请检查网络后重试',
            style: T.sans(size: 12.5, color: T.muted, height: 1.5),
          ),
          const SizedBox(height: 18),
          AppButton(
            key: const ValueKey('guide-detail-retry'),
            label: '重新加载',
            variant: BtnVariant.ink,
            leading: const Icon(Icons.refresh_rounded, size: 15, color: T.bone),
            onPressed: () => _retryDetail(route),
          ),
        ],
      ),
    );
  }

  Widget _buildArticleCard(GuideArticle article) {
    return Container(
      key: const ValueKey('guide-detail-content'),
      padding: const EdgeInsets.fromLTRB(28, 26, 28, 30),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        boxShadow: T.shadowSm,
      ),
      child: GuideArticleView(
        article: article,
        repository: widget.controller.guideImageRepository,
        onOpenFeed: (feedId, label) => _openArticle(feedId, titleHint: label),
      ),
    );
  }

  Widget _buildBreadcrumb() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Transform.translate(
            offset: const Offset(-7, 0),
            child: HoverBuilder(
              onTap: widget.controller.backToHome,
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
          Text('副本日常攻略', style: T.sans(size: 12.5, weight: FontWeight.w500, color: T.ink3)),
        ],
      ),
    );
  }

  Widget _buildTitleRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Eyebrow('TOOL 05 · DUNGEON GUIDE'),
                ),
                Text(
                  '副本日常攻略',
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
                  constraints: const BoxConstraints(maxWidth: 660),
                  child: Text(
                    '日常活动、副本、奇遇、看戏与神器攻略一页查全；支持标题模糊查询和拼音首字母查询。资源来自大神小金金。',
                    style: T.sans(size: 13, color: T.muted, height: 1.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: T.lineStrong),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.auto_stories_outlined, size: 15, color: T.blue),
                const SizedBox(width: 6),
                Text(
                  '5 大分类 · 本地缓存',
                  style: T.sans(size: 12, weight: FontWeight.w600, color: T.ink3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          AppButton(
            key: const ValueKey('guide-refresh'),
            label: _loading ? '同步中' : '刷新',
            variant: BtnVariant.secondary,
            height: 36,
            fontSize: 12.5,
            leading: Icon(
              Icons.refresh_rounded,
              size: 15,
              color: _loading ? T.muted2 : T.ink3,
            ),
            onPressed: _loading ? null : () => _load(force: true),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(DungeonGuide? guide, DungeonGuide? filtered, bool queryActive) {
    final String countLabel;
    if (guide == null) {
      countLabel = _loading ? '加载中' : '暂无数据';
    } else if (queryActive) {
      countLabel = '找到 ${filtered?.matchedItems ?? 0} 条';
    } else {
      countLabel = '共 ${guide.totalItems} 条';
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: T.line),
        boxShadow: T.shadowSm,
      ),
      child: Row(
        children: [
          Expanded(
            child: AppTextField(
              key: const ValueKey('guide-search'),
              controller: _searchCtrl,
              height: 42,
              hintText: '搜索攻略标题，如「石猴」或「shst」',
              semanticsLabel: '搜索攻略',
              prefix: const Icon(Icons.search_rounded, size: 18, color: T.muted),
              suffix: _query.isEmpty
                  ? null
                  : GestureDetector(
                      key: const ValueKey('guide-search-clear'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _clearSearch,
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(Icons.close_rounded, size: 16, color: T.muted),
                      ),
                    ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: T.surfaceSink,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.filter_list_rounded, size: 15, color: queryActive ? T.accent : T.muted),
                const SizedBox(width: 6),
                Text(
                  countLabel,
                  key: const ValueKey('guide-count'),
                  style: T.sans(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: queryActive ? T.accentDeep : T.ink3,
                    tabular: true,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoading() {
    return Container(
      key: const ValueKey('guide-loading'),
      height: 280,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: T.accent),
          ),
          const SizedBox(height: 14),
          Text('正在加载攻略…', style: T.sans(size: 13, color: T.muted)),
        ],
      ),
    );
  }

  Widget _buildError(String message) {
    return Container(
      key: const ValueKey('guide-error'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(color: T.accentSoft, shape: BoxShape.circle),
            child: const Icon(Icons.wifi_tethering_error_rounded, size: 22, color: T.accentDeep),
          ),
          const SizedBox(height: 14),
          Text('攻略加载失败', style: T.sans(size: 15.5, weight: FontWeight.w700, color: T.ink)),
          const SizedBox(height: 6),
          Text(message, style: T.sans(size: 12.5, color: T.muted, height: 1.5)),
          const SizedBox(height: 18),
          AppButton(
            key: const ValueKey('guide-retry'),
            label: '重新加载',
            variant: BtnVariant.ink,
            leading: const Icon(Icons.refresh_rounded, size: 15, color: T.bone),
            onPressed: () => _load(force: true),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Container(
      key: const ValueKey('guide-empty'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(color: T.surfaceSink, shape: BoxShape.circle),
            child: const Icon(Icons.search_off_rounded, size: 22, color: T.muted),
          ),
          const SizedBox(height: 14),
          Text('没有找到相关攻略', style: T.sans(size: 15.5, weight: FontWeight.w700, color: T.ink)),
          const SizedBox(height: 6),
          Text(
            '试试更短的关键词或拼音首字母，例如输入 shst 查找「石猴授徒」',
            style: T.sans(size: 12.5, color: T.muted, height: 1.5),
          ),
          const SizedBox(height: 18),
          AppButton(
            key: const ValueKey('guide-empty-clear'),
            label: '清空搜索',
            variant: BtnVariant.secondary,
            onPressed: _clearSearch,
          ),
        ],
      ),
    );
  }

  Widget _buildGuideList(DungeonGuide guide, bool queryActive) {
    final sections = <_GuideSectionData>[];
    for (final group in guide.groups) {
      if (sections.isNotEmpty &&
          sections.last.number == group.sectionNumber &&
          sections.last.title == group.sectionTitle) {
        sections.last.groups.add(group);
      } else {
        sections.add(_GuideSectionData(
          number: group.sectionNumber,
          title: group.sectionTitle,
          groups: [group],
        ));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          _buildSectionCard(sections[i], queryActive),
        ],
      ],
    );
  }

  Widget _buildSectionCard(_GuideSectionData section, bool queryActive) {
    final palette = _GuidePalette.forNumber(section.number);
    final total = section.groups.fold<int>(0, (sum, group) => sum + group.items.length);
    return Container(
      key: ValueKey('guide-section-${section.number ?? 'summary'}'),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: T.line),
        boxShadow: T.shadowSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: palette.soft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  alignment: Alignment.center,
                  child: section.number == null
                      ? Icon(Icons.collections_bookmark_outlined, size: 18, color: palette.strong)
                      : Text(
                          section.number!,
                          style: T.mono(size: 12.5, weight: FontWeight.w700, color: palette.strong),
                        ),
                ),
                const SizedBox(width: 11),
                Text(
                  section.title,
                  style: T.sans(size: 16, weight: FontWeight.w700, color: T.ink, letterSpacing: -0.2),
                ),
                const SizedBox(width: 9),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: T.surfaceSink,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    queryActive ? '$total 条匹配' : '$total 项',
                    style: T.sans(size: 10.5, weight: FontWeight.w600, color: T.muted, tabular: true),
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: T.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final group in section.groups) ...[
                  if (group.subTitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 9),
                      child: Row(
                        children: [
                          Container(
                            width: 3,
                            height: 12,
                            decoration: BoxDecoration(
                              color: palette.strong,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            group.subTitle!,
                            style: T.sans(size: 12.5, weight: FontWeight.w700, color: T.ink2),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            '${group.items.length}',
                            style: T.mono(size: 10.5, weight: FontWeight.w600, color: T.muted2),
                          ),
                        ],
                      ),
                    ),
                  _buildItemWrap(group.items, palette),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemWrap(List<GuideItem> items, _GuidePalette palette) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 720 ? 2 : 1;
        const gap = 10.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final item in items)
              SizedBox(
                width: width,
                child: _GuideItemTile(
                  key: ValueKey('guide-item-${item.id}'),
                  item: item,
                  palette: palette,
                  onTap: () => _openItem(item),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildFooter(DungeonGuide guide, bool queryActive) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Center(
        child: Text(
          queryActive
              ? '匹配结果来自全部 ${guide.totalItems} 条攻略 · 点击条目在应用内查看正文'
              : '共收录 ${guide.totalItems} 条攻略 · 点击条目在应用内查看正文，未发布条目点击会提示',
          style: T.sans(size: 11.5, color: T.muted2),
        ),
      ),
    );
  }
}

class _GuideDetailRoute {
  _GuideDetailRoute({required this.feedId, this.titleHint});

  final String feedId;
  final String? titleHint;
  GuideArticle? article;
  String? error;
  bool loading = true;
  bool refreshing = false;
  int requestToken = 0;
  double scrollOffset = 0;
}

class _GuideSectionData {
  final String? number;
  final String title;
  final List<GuideGroup> groups;

  _GuideSectionData({required this.number, required this.title, required this.groups});
}

class _GuidePalette {
  final Color strong;
  final Color soft;

  const _GuidePalette(this.strong, this.soft);

  static _GuidePalette forNumber(String? number) {
    return switch (number) {
      '01' => const _GuidePalette(T.accentDeep, T.accentSoft),
      '02' => const _GuidePalette(T.blue, T.blueSoft),
      '03' => const _GuidePalette(T.green, T.greenSoft),
      '04' => const _GuidePalette(T.amber, T.amberSoft),
      '05' => const _GuidePalette(T.ink, T.surfaceSink),
      _ => const _GuidePalette(T.ink3, T.surfaceSink),
    };
  }
}

class _GuideItemTile extends StatefulWidget {
  final GuideItem item;
  final _GuidePalette palette;
  final VoidCallback onTap;

  const _GuideItemTile({
    super.key,
    required this.item,
    required this.palette,
    required this.onTap,
  });

  @override
  State<_GuideItemTile> createState() => _GuideItemTileState();
}

class _GuideItemTileState extends State<_GuideItemTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final palette = widget.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovered ? T.surface : T.surfaceSoft,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: _hovered ? palette.strong.withValues(alpha: 0.42) : T.line,
            ),
            boxShadow: _hovered ? T.shadowSm : const [],
          ),
          child: Row(
            children: [
              if (item.badge.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: _hovered ? palette.soft : T.surfaceSink,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.badge,
                    style: T.mono(
                      size: 10.5,
                      weight: FontWeight.w700,
                      color: _hovered ? palette.strong : T.ink3,
                    ),
                  ),
                )
              else
                Icon(
                  Icons.bookmark_border_rounded,
                  size: 15,
                  color: _hovered ? palette.strong : T.muted,
                ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.sans(
                    size: 13,
                    weight: FontWeight.w600,
                    color: _hovered ? T.ink : T.ink2,
                  ),
                ),
              ),
              if (!item.hasLink) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: T.surfaceSink,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '未发布',
                    style: T.sans(size: 10, weight: FontWeight.w600, color: T.muted),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.lock_outline_rounded, size: 13, color: T.muted2),
              ] else ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.menu_book_rounded,
                  size: 15,
                  color: _hovered ? palette.strong : T.muted2,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
