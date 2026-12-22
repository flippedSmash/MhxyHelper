import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/dungeon_guide.dart';
import '../core/guide_image_repository.dart';
import '../theme/tokens.dart';
import 'bits.dart';
import 'buttons.dart';

class GuideArticleView extends StatelessWidget {
  final GuideArticle article;
  final GuideImageRepository repository;
  final void Function(String feedId, String label) onOpenFeed;

  const GuideArticleView({
    super.key,
    required this.article,
    required this.repository,
    required this.onOpenFeed,
  });

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    final blocks = article.blocks;
    for (var i = 0; i < blocks.length; i++) {
      final block = blocks[i];
      var topSpace = 0.0;
      if (i > 0) {
        if (block is GuideArticleImageBlock) {
          topSpace = 16;
        } else if (block is GuideArticleTextBlock && block.heading) {
          topSpace = 16;
        } else {
          topSpace = 8;
        }
      }
      if (block is GuideArticleTextBlock) {
        children.add(Padding(
          padding: EdgeInsets.only(top: topSpace),
          child: _GuideArticleParagraph(
            key: ValueKey('guide-article-block-$i'),
            block: block,
            onOpenFeed: onOpenFeed,
          ),
        ));
      } else if (block is GuideArticleImageBlock) {
        children.add(Padding(
          padding: EdgeInsets.only(top: topSpace),
          child: _GuideArticleImage(
            key: ValueKey('guide-image-$i'),
            index: i,
            url: block.url,
            width: block.width,
            height: block.height,
            repository: repository,
          ),
        ));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Eyebrow('DUNGEON GUIDE · ARTICLE'),
        const SizedBox(height: 10),
        Text(
          article.title,
          key: const ValueKey('guide-detail-title'),
          style: T.sans(
            size: 24,
            weight: FontWeight.w700,
            color: T.ink,
            height: 1.35,
            letterSpacing: -0.4,
          ),
        ),
        if (article.subtitle.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              article.subtitle,
              style: T.sans(size: 13, color: T.muted, height: 1.6),
            ),
          ),
        const SizedBox(height: 16),
        Container(height: 1, color: T.line),
        const SizedBox(height: 18),
        ...children,
      ],
    );
  }
}

class _GuideArticleParagraph extends StatelessWidget {
  final GuideArticleTextBlock block;
  final void Function(String feedId, String label) onOpenFeed;

  const _GuideArticleParagraph({
    super.key,
    required this.block,
    required this.onOpenFeed,
  });

  TextStyle get _baseStyle {
    if (block.heading) {
      return T.sans(
        size: block.centered ? 19 : 16.5,
        weight: FontWeight.w700,
        color: T.ink,
        height: block.centered ? 1.5 : 1.6,
        letterSpacing: block.centered ? -0.2 : 0,
      );
    }
    if (block.centered) {
      return T.sans(size: 15, weight: FontWeight.w600, color: T.ink2, height: 1.7);
    }
    return T.sans(size: 14.5, weight: FontWeight.w400, color: T.ink2, height: 1.85);
  }

  @override
  Widget build(BuildContext context) {
    final base = _baseStyle;
    final spans = <InlineSpan>[];
    for (final span in block.spans) {
      final linkFeedId = span.linkFeedId;
      if (linkFeedId != null) {
        final linkStyle = base.copyWith(
          color: T.accentDeep,
          fontWeight: span.bold ? FontWeight.w700 : FontWeight.w600,
          decoration: TextDecoration.underline,
          decorationColor: T.accentDeep.withValues(alpha: 0.45),
        );
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              key: ValueKey('guide-link-$linkFeedId'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onOpenFeed(linkFeedId, span.text.trim()),
              child: Text(span.text, style: linkStyle),
            ),
          ),
        ));
      } else {
        final style = span.bold && !block.heading
            ? base.copyWith(fontWeight: FontWeight.w700, color: T.ink)
            : base;
        spans.add(TextSpan(text: span.text, style: style));
      }
    }
    return Text.rich(
      TextSpan(style: base, children: spans),
      textAlign: block.centered ? TextAlign.center : TextAlign.start,
    );
  }
}

class _GuideArticleImage extends StatefulWidget {
  final int index;
  final String url;
  final double? width;
  final double? height;
  final GuideImageRepository repository;

  const _GuideArticleImage({
    super.key,
    required this.index,
    required this.url,
    required this.width,
    required this.height,
    required this.repository,
  });

  @override
  State<_GuideArticleImage> createState() => _GuideArticleImageState();
}

class _GuideArticleImageState extends State<_GuideArticleImage> {
  late Future<Uint8List> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.load(widget.url);
  }

  @override
  void didUpdateWidget(covariant _GuideArticleImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.repository != widget.repository) {
      _future = widget.repository.load(widget.url);
    }
  }

  void _retry() {
    setState(() {
      _future = widget.repository.load(widget.url);
    });
  }

  double? get _aspectRatio {
    final w = widget.width;
    final h = widget.height;
    if (w != null && h != null && w > 0 && h > 0) return w / h;
    return null;
  }

  double _placeholderHeight(double displayWidth) {
    final ratio = _aspectRatio;
    if (ratio == null) return 160;
    final height = displayWidth / ratio;
    return height.clamp(120.0, 340.0).toDouble();
  }

  Widget _buildError(double displayWidth) {
    return Container(
      key: ValueKey('guide-image-error-${widget.index}'),
      width: displayWidth,
      height: 150,
      decoration: BoxDecoration(
        color: T.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: T.line),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.broken_image_outlined, size: 22, color: T.muted),
          const SizedBox(height: 8),
          Text('图片加载失败', style: T.sans(size: 12.5, color: T.muted)),
          const SizedBox(height: 10),
          AppButton(
            key: ValueKey('guide-image-retry-${widget.index}'),
            label: '重试',
            variant: BtnVariant.secondary,
            height: 28,
            fontSize: 11.5,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            onPressed: _retry,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite ? constraints.maxWidth : 800.0;
        final naturalWidth = widget.width;
        final displayWidth = naturalWidth != null && naturalWidth > 0
            ? math.min(naturalWidth, maxWidth)
            : maxWidth;
        return Center(
          child: SizedBox(
            width: displayWidth,
            child: FutureBuilder<Uint8List>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return Container(
                    key: ValueKey('guide-image-loading-${widget.index}'),
                    height: _placeholderHeight(displayWidth),
                    decoration: BoxDecoration(
                      color: T.surfaceSink,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: T.line),
                    ),
                    alignment: Alignment.center,
                    child: const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.0, color: T.accent),
                    ),
                  );
                }
                final bytes = snapshot.data;
                if (snapshot.hasError || bytes == null) {
                  return _buildError(displayWidth);
                }
                return ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    bytes,
                    width: displayWidth,
                    fit: BoxFit.fitWidth,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (context, error, stackTrace) => _buildError(displayWidth),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
