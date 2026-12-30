import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:lpinyin/lpinyin.dart';

import 'dungeon_guide_transport.dart';
import 'storage.dart';

const dungeonGuideSourceUrl = 'https://ds.163.com/article/61ad6095849ee200016d0c1e/';

class GuideItem {
  final String id;
  final String badge;
  final String title;
  final String rawTitle;
  final String? url;
  final String _searchTitle;
  final String _initials;

  GuideItem({
    required this.id,
    required this.badge,
    required this.title,
    required this.rawTitle,
    required this.url,
  })  : _searchTitle = normalizeGuideSearch('$badge $rawTitle'),
        _initials = _initialsForTitle(rawTitle);

  bool get hasLink => url != null;

  String? get feedId => extractDungeonFeedId(url);

  bool get hasDetail => feedId != null;

  bool matchesNormalized(String query) {
    if (query.isEmpty) return true;
    return _searchTitle.contains(query) || _initials.contains(query);
  }
}

final RegExp _feedIdPattern = RegExp(r'^[0-9a-fA-F]{24}$');

String? extractDungeonFeedId(String? rawUrl) {
  if (rawUrl == null) return null;
  var text = rawUrl.trim();
  if (text.isEmpty) return null;
  if (text.startsWith('//')) text = 'https:$text';
  final uri = Uri.tryParse(text);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return null;
  final host = uri.host.toLowerCase();
  if (host != 'ds.163.com' && !host.endsWith('.ds.163.com')) return null;
  final segments = uri.pathSegments.where((segment) => segment.isNotEmpty).toList();
  for (var i = 0; i < segments.length - 1; i++) {
    final kind = segments[i].toLowerCase();
    if ((kind == 'article' || kind == 'feed') && _feedIdPattern.hasMatch(segments[i + 1])) {
      return segments[i + 1].toLowerCase();
    }
  }
  return null;
}

class GuideArticle {
  final String feedId;
  final String title;
  final String subtitle;
  final List<GuideArticleBlock> blocks;

  const GuideArticle({
    required this.feedId,
    required this.title,
    required this.subtitle,
    required this.blocks,
  });
}

sealed class GuideArticleBlock {
  const GuideArticleBlock();
}

class GuideArticleTextBlock extends GuideArticleBlock {
  final List<GuideArticleSpan> spans;
  final bool heading;
  final bool centered;

  const GuideArticleTextBlock({
    required this.spans,
    required this.heading,
    required this.centered,
  });

  String get plainText => spans.map((span) => span.text).join();
}

class GuideArticleSpan {
  final String text;
  final bool bold;
  final String? linkFeedId;

  const GuideArticleSpan({
    required this.text,
    this.bold = false,
    this.linkFeedId,
  });
}

class GuideArticleImageBlock extends GuideArticleBlock {
  final String url;
  final double? width;
  final double? height;

  const GuideArticleImageBlock({
    required this.url,
    this.width,
    this.height,
  });
}

class GuideGroup {
  final String? sectionNumber;
  final String sectionTitle;
  final String? subTitle;
  final List<GuideItem> items;

  const GuideGroup({
    required this.sectionNumber,
    required this.sectionTitle,
    required this.subTitle,
    required this.items,
  });

  GuideGroup withItems(List<GuideItem> next) {
    return GuideGroup(
      sectionNumber: sectionNumber,
      sectionTitle: sectionTitle,
      subTitle: subTitle,
      items: next,
    );
  }
}

class DungeonGuide {
  final List<GuideGroup> groups;
  final int matchedItems;

  const DungeonGuide({required this.groups, required this.matchedItems});

  int get totalItems => groups.fold(0, (sum, group) => sum + group.items.length);

  DungeonGuide filter(String query) {
    final normalized = normalizeGuideSearch(query);
    if (normalized.isEmpty) return this;
    final filtered = <GuideGroup>[];
    var matched = 0;
    for (final group in groups) {
      final items = group.items.where((item) => item.matchesNormalized(normalized)).toList();
      if (items.isEmpty) continue;
      matched += items.length;
      filtered.add(group.withItems(items));
    }
    return DungeonGuide(groups: filtered, matchedItems: matched);
  }
}

final RegExp _hanPattern = RegExp(r'[\u4e00-\u9fff]');
final RegExp _notePattern = RegExp(r'[（(][^）)]*[）)]');
final RegExp _annotatedReadingPattern = RegExp(r'([\u4e00-\u9fff])([a-zA-Z\u00c0-\u024f]+)');

String _initialsForTitle(String rawTitle) {
  final overrides = <String, String>{};
  for (final note in _notePattern.allMatches(rawTitle)) {
    for (final match in _annotatedReadingPattern.allMatches(note.group(0)!)) {
      final reading = match.group(2)!;
      overrides[match.group(1)!] = reading[0].toLowerCase();
    }
  }
  final stripped = rawTitle.replaceAll(_notePattern, '');
  final buffer = StringBuffer();
  for (final rune in stripped.runes) {
    final char = String.fromCharCode(rune);
    if (!_hanPattern.hasMatch(char)) continue;
    buffer.write(overrides[char] ?? PinyinHelper.getShortPinyin(char));
  }
  return normalizeGuideSearch(buffer.toString());
}

String normalizeGuideSearch(String input) {
  return input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fff]'), '');
}

class DungeonGuideRepository {
  static const String _guideCacheKey = 'mhxyhelper.dungeonGuide.feed.v1';
  static const String _articleCachePrefix = 'mhxyhelper.dungeonGuide.article.v1.';

  final Future<String> Function() fetcher;
  final Future<String> Function(String feedId) articleFetcher;
  final ScriptStorage? storage;
  DungeonGuide? _cache;
  Future<DungeonGuide>? _inflight;
  final Map<String, GuideArticle> _articleCache = <String, GuideArticle>{};
  final Map<String, Future<GuideArticle>> _articleInflight = <String, Future<GuideArticle>>{};

  DungeonGuideRepository({
    Future<String> Function()? fetcher,
    Future<String> Function(String feedId)? articleFetcher,
    this.storage,
  })  : fetcher = fetcher ?? fetchDungeonGuideFeed,
        articleFetcher = articleFetcher ?? fetchDsFeed;

  Future<DungeonGuide> load({bool force = false}) {
    if (!force) {
      final cached = _cache;
      if (cached != null) return Future<DungeonGuide>.value(cached);
      final local = _readCachedGuide();
      if (local != null) {
        _cache = local;
        return Future<DungeonGuide>.value(local);
      }
      final inflight = _inflight;
      if (inflight != null) return inflight;
    }
    final request = _fetch();
    _inflight = request;
    request.whenComplete(() {
      if (identical(_inflight, request)) _inflight = null;
    }).ignore();
    return request;
  }

  DungeonGuide? _readCachedGuide() {
    final raw = storage?.read(_guideCacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return parseDungeonGuideFeed(raw);
    } catch (_) {
      return null;
    }
  }

  Future<DungeonGuide> _fetch() async {
    final raw = await fetcher();
    final guide = parseDungeonGuideFeed(raw);
    _cache = guide;
    storage?.write(_guideCacheKey, raw);
    return guide;
  }

  Future<GuideArticle> loadArticle(String feedId, {bool force = false}) {
    if (!force) {
      final cached = _articleCache[feedId];
      if (cached != null) return Future<GuideArticle>.value(cached);
      final local = _readCachedArticle(feedId);
      if (local != null) {
        _articleCache[feedId] = local;
        return Future<GuideArticle>.value(local);
      }
      final inflight = _articleInflight[feedId];
      if (inflight != null) return inflight;
    }
    final request = _fetchArticle(feedId);
    _articleInflight[feedId] = request;
    request.whenComplete(() {
      if (identical(_articleInflight[feedId], request)) _articleInflight.remove(feedId);
    }).ignore();
    return request;
  }

  GuideArticle? _readCachedArticle(String feedId) {
    final raw = storage?.read('$_articleCachePrefix$feedId');
    if (raw == null || raw.isEmpty) return null;
    try {
      return parseDungeonArticleFeed(raw, fallbackFeedId: feedId);
    } catch (_) {
      return null;
    }
  }

  Future<GuideArticle> _fetchArticle(String feedId) async {
    final raw = await articleFetcher(feedId);
    final article = parseDungeonArticleFeed(raw, fallbackFeedId: feedId);
    _articleCache[feedId] = article;
    storage?.write('$_articleCachePrefix$feedId', raw);
    return article;
  }
}

DungeonGuide parseDungeonGuideFeed(String raw) {
  dynamic root;
  try {
    root = jsonDecode(raw);
  } catch (_) {
    throw const FormatException('攻略接口返回内容无法解析');
  }
  if (root is! Map) throw const FormatException('攻略接口返回内容格式异常');
  final code = root['code'];
  if (code != null && code != 200) {
    throw FormatException('攻略接口返回异常状态 $code');
  }
  final result = root['result'];
  if (result is! Map) throw const FormatException('攻略接口缺少内容数据');
  final feed = result['feed'];
  if (feed is! Map) throw const FormatException('攻略接口缺少文章数据');
  final contentRaw = feed['content'];
  dynamic content = contentRaw;
  if (content is String) {
    try {
      content = jsonDecode(content);
    } catch (_) {
      throw const FormatException('攻略正文数据无法解析');
    }
  }
  if (content is! Map) throw const FormatException('攻略正文数据格式异常');
  final body = content['body'];
  if (body is! Map) throw const FormatException('攻略正文缺少 body 数据');
  final longText = body['longText'];
  if (longText is! String || longText.trim().isEmpty) {
    throw const FormatException('攻略正文为空');
  }
  return parseDungeonGuideHtml(longText);
}

class _MainHeading {
  final String number;
  final String title;
  final bool stop;

  const _MainHeading(this.number, this.title, {this.stop = false});
}

const Map<String, _MainHeading> _mainHeadings = {
  '031352-ustbdr6he8.png': _MainHeading('01', '日常活动'),
  '031438-yq4lw85hfo.png': _MainHeading('02', '副本'),
  '031508-tf74jy51nd.png': _MainHeading('03', '奇遇'),
  '230219-sg5tioe8nb.png': _MainHeading('04', '奇谭（看戏）'),
  '230236-mkc1in8t2d.png': _MainHeading('05', '神器'),
  '230313-736wkh9n0z.png': _MainHeading('06', '玩家之家', stop: true),
};

const Map<String, String> _subHeadings = {
  '110153-p73nzghfd2.png': '普通本',
  '110248-8s6alygjp9.png': '侠士本',
  '1_kol_20250115_bb5a1b2548588e55972efcaeb67a92bc.png': '英雄本',
  '110320-cusvz3w8g6.png': '特殊本',
  '204454-gd3eq52vor.png': '新手本',
  '112732-zsynbqrvdo.png': '如梦前尘',
  '112931-nl5ev4atui.png': '凤啸龙吟',
  '112849-bscoqljtgm.png': '无相菩提',
  '110428-mfoseihjwq.png': '基础',
  '110501-gz21ql30us.png': '起',
  '110539-inezgfvlqp.png': '转',
  '192608-i0pk4l7wba.png': '合',
};

DungeonGuide parseDungeonGuideHtml(String htmlText) {
  final fragment = html_parser.parseFragment(htmlText);
  final groups = <GuideGroup>[];
  final summaryItems = <GuideItem>[];
  var itemSeq = 0;

  String? sectionNumber;
  String? sectionTitle;
  String? subTitle;
  var stopped = false;

  GuideItem buildItem(String rawTitle, String? rawUrl) {
    final text = rawTitle.replaceAll(RegExp(r'\s+'), ' ').trim();
    var badge = '';
    var title = text;
    final weekly = RegExp(r'^第\s*(\d+)\s*周\s*[：:]\s*(\d{1,2})(?=\D|$)\s*(.*)$').firstMatch(text);
    if (weekly != null) {
      badge = '第${weekly.group(1)}周 · ${weekly.group(2)}';
      final rest = weekly.group(3)!.trim();
      if (rest.isNotEmpty) title = rest;
    } else {
      final numbered = RegExp(r'^(\d{1,2})(?=\D|$)\s*(.*)$').firstMatch(text);
      if (numbered != null) {
        final rest = numbered.group(2)!.trim();
        if (rest.isNotEmpty) {
          badge = numbered.group(1)!;
          title = rest;
        }
      }
    }
    String? url;
    if (rawUrl != null && rawUrl.trim().isNotEmpty) {
      final parsed = Uri.tryParse(rawUrl.trim());
      if (parsed != null && (parsed.scheme == 'http' || parsed.scheme == 'https')) {
        url = parsed.toString();
      }
    }
    return GuideItem(
      id: 'g${itemSeq++}',
      badge: badge,
      title: title,
      rawTitle: text,
      url: url,
    );
  }

  void addItem(GuideItem item) {
    if (sectionNumber == null || sectionTitle == null) return;
    final existingIndex = groups.indexWhere(
      (group) => group.sectionNumber == sectionNumber && group.sectionTitle == sectionTitle && group.subTitle == subTitle,
    );
    if (existingIndex == -1) {
      groups.add(GuideGroup(
        sectionNumber: sectionNumber,
        sectionTitle: sectionTitle,
        subTitle: subTitle,
        items: <GuideItem>[item],
      ));
    } else {
      final items = List<GuideItem>.of(groups[existingIndex].items)..add(item);
      groups[existingIndex] = groups[existingIndex].withItems(List<GuideItem>.unmodifiable(items));
    }
  }

  void handleList(dom.Element list) {
    if (sectionNumber != null || summaryItems.isNotEmpty) return;
    for (final li in list.querySelectorAll('li')) {
      final text = li.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (text.isEmpty) continue;
      final anchor = li.querySelector('a');
      summaryItems.add(buildItem(text, anchor?.attributes['href']));
    }
  }

  for (final node in fragment.nodes) {
    if (stopped) break;
    if (node is! dom.Element) continue;
    final tag = node.localName;
    if (tag == 'ul') {
      handleList(node);
      continue;
    }
    if (tag != 'p') continue;

    final images = node.querySelectorAll('img');
    if (images.isNotEmpty) {
      for (final image in images) {
        final src = image.attributes['src'];
        if (src == null || src.isEmpty) continue;
        final fileName = src.split('?').first.split('/').last;
        final main = _mainHeadings[fileName];
        if (main != null) {
          if (main.stop) {
            stopped = true;
            break;
          }
          sectionNumber = main.number;
          sectionTitle = main.title;
          subTitle = null;
          continue;
        }
        final sub = _subHeadings[fileName];
        if (sub != null && sectionNumber != null) {
          subTitle = sub;
        }
      }
      continue;
    }

    if (sectionNumber == null) continue;
    final rawText = node.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (rawText.isEmpty) continue;
    final anchor = node.querySelector('a');
    addItem(buildItem(rawText, anchor?.attributes['href']));
  }

  final merged = <GuideGroup>[];
  if (summaryItems.isNotEmpty) {
    merged.add(GuideGroup(
      sectionNumber: null,
      sectionTitle: '攻略汇总',
      subTitle: null,
      items: List<GuideItem>.unmodifiable(summaryItems),
    ));
  }
  for (final group in groups) {
    final last = merged.isEmpty ? null : merged.last;
    if (last != null &&
        last.sectionNumber == group.sectionNumber &&
        last.sectionTitle == group.sectionTitle &&
        last.subTitle == group.subTitle) {
      merged[merged.length - 1] = last.withItems(
        List<GuideItem>.unmodifiable([...last.items, ...group.items]),
      );
    } else {
      merged.add(GuideGroup(
        sectionNumber: group.sectionNumber,
        sectionTitle: group.sectionTitle,
        subTitle: group.subTitle,
        items: List<GuideItem>.unmodifiable(group.items),
      ));
    }
  }
  final guide = DungeonGuide(groups: List<GuideGroup>.unmodifiable(merged), matchedItems: 0);
  return DungeonGuide(groups: guide.groups, matchedItems: guide.totalItems);
}

GuideArticle parseDungeonArticleFeed(String raw, {String? fallbackFeedId}) {
  dynamic root;
  try {
    root = jsonDecode(raw);
  } catch (_) {
    throw const FormatException('攻略接口返回内容无法解析');
  }
  if (root is! Map) throw const FormatException('攻略接口返回内容格式异常');
  final code = root['code'];
  if (code != null && code != 200) {
    throw FormatException('攻略接口返回异常状态 $code');
  }
  final result = root['result'];
  if (result is! Map) throw const FormatException('攻略接口缺少内容数据');
  final feed = result['feed'];
  if (feed is! Map) throw const FormatException('攻略接口缺少文章数据');
  final contentRaw = feed['content'];
  dynamic content = contentRaw;
  if (content is String) {
    try {
      content = jsonDecode(content);
    } catch (_) {
      throw const FormatException('攻略正文数据无法解析');
    }
  }
  if (content is! Map) throw const FormatException('攻略正文数据格式异常');
  final body = content['body'];
  if (body is! Map) throw const FormatException('攻略正文缺少 body 数据');

  final rawId = feed['id'];
  final feedId = rawId is String && rawId.trim().isNotEmpty
      ? rawId.trim()
      : (fallbackFeedId ?? '');
  if (feedId.isEmpty) throw const FormatException('攻略数据缺少文章编号');

  if (feed['type'] == 2) {
    return _parsePostArticle(body, feedId);
  }
  final longText = body['longText'];
  if (longText is! String || longText.trim().isEmpty) {
    throw const FormatException('攻略正文为空');
  }
  final blocks = _parseArticleHtml(longText);
  if (blocks.isEmpty) throw const FormatException('攻略正文为空');
  final rawTitle = body['title'];
  final title = rawTitle is String && rawTitle.trim().isNotEmpty ? rawTitle.trim() : '攻略详情';
  final rawSubtitle = body['subTitle'];
  final subtitle = rawSubtitle is String ? rawSubtitle.trim() : '';
  return GuideArticle(
    feedId: feedId,
    title: title,
    subtitle: subtitle,
    blocks: List<GuideArticleBlock>.unmodifiable(blocks),
  );
}

GuideArticle _parsePostArticle(Map body, String feedId) {
  final blocks = <GuideArticleBlock>[];
  final rawText = body['text'];
  final text = rawText is String ? rawText : '';
  var derivedTitle = '';
  for (final line in text.split(RegExp(r'\r?\n'))) {
    final cleaned = _cleanPostLine(line);
    if (cleaned.isEmpty) continue;
    if (derivedTitle.isEmpty) derivedTitle = _postTitleFromLine(cleaned);
    blocks.add(GuideArticleTextBlock(
      spans: <GuideArticleSpan>[GuideArticleSpan(text: cleaned)],
      heading: false,
      centered: false,
    ));
  }
  final media = body['media'];
  if (media is List) {
    for (final item in media) {
      if (item is! Map) continue;
      final rawUrl = item['url'];
      final url = _normalizeArticleImageUrl(rawUrl is String ? rawUrl : null);
      if (url == null) continue;
      blocks.add(GuideArticleImageBlock(
        url: url,
        width: _parseDimension(item['width']),
        height: _parseDimension(item['height']),
      ));
    }
  }
  if (blocks.isEmpty) throw const FormatException('攻略正文为空');
  return GuideArticle(
    feedId: feedId,
    title: derivedTitle.isEmpty ? '攻略详情' : derivedTitle,
    subtitle: '',
    blocks: List<GuideArticleBlock>.unmodifiable(blocks),
  );
}

String _cleanPostLine(String line) {
  final trimmed = line.trim();
  if (trimmed.isEmpty) return '';
  if (!trimmed.contains('<')) return trimmed;
  final parsed = html_parser.parseFragment(trimmed).text ?? '';
  return parsed.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _postTitleFromLine(String line) {
  return line.replaceAll(RegExp(r'#[^#\s]+#'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
}

class _MutableSpan {
  _MutableSpan(this.text, this.bold, this.linkFeedId);

  String text;
  final bool bold;
  final String? linkFeedId;
}

List<GuideArticleBlock> _parseArticleHtml(String htmlText) {
  final fragment = html_parser.parseFragment(htmlText);
  final blocks = <GuideArticleBlock>[];
  for (final node in fragment.nodes) {
    _appendArticleNode(node, blocks);
  }
  return blocks;
}

void _appendArticleNode(dom.Node node, List<GuideArticleBlock> blocks) {
  if (node is dom.Text) {
    final text = node.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) return;
    blocks.add(GuideArticleTextBlock(
      spans: <GuideArticleSpan>[GuideArticleSpan(text: text)],
      heading: false,
      centered: false,
    ));
    return;
  }
  if (node is! dom.Element) return;
  final tag = node.localName ?? '';
  if (tag == 'ul' || tag == 'ol') {
    for (final child in node.nodes) {
      _appendArticleNode(child, blocks);
    }
    return;
  }
  if (tag == 'img') {
    final block = _articleImageBlock(node);
    if (block != null) blocks.add(block);
    return;
  }
  if (tag == 'br') return;
  if (tag == 'p' ||
      tag == 'blockquote' ||
      tag == 'li' ||
      tag == 'div' ||
      tag == 'section' ||
      RegExp(r'^h[1-6]$').hasMatch(tag)) {
    _appendArticleParagraph(node, blocks);
    return;
  }
  final hasBlockChild = node.children.any((child) {
    final childTag = child.localName ?? '';
    return childTag == 'p' ||
        childTag == 'div' ||
        childTag == 'li' ||
        childTag == 'ul' ||
        childTag == 'ol' ||
        childTag == 'blockquote';
  });
  if (hasBlockChild) {
    for (final child in node.nodes) {
      _appendArticleNode(child, blocks);
    }
    return;
  }
  _appendArticleParagraph(node, blocks);
}

void _appendArticleParagraph(dom.Element element, List<GuideArticleBlock> blocks) {
  final spans = <_MutableSpan>[];
  final paragraphHasImage = element.querySelector('img') != null;
  final centered = _isCenteredElement(element);
  final tag = element.localName ?? '';
  final isHeadingTag = RegExp(r'^h[1-6]$').hasMatch(tag);

  void flush() {
    final finished = _finishSpans(spans);
    spans.clear();
    if (finished.isEmpty) return;
    final visible = finished.where((span) => span.text.trim().isNotEmpty).toList();
    final allBold = visible.isNotEmpty && visible.every((span) => span.bold);
    blocks.add(GuideArticleTextBlock(
      spans: finished,
      heading: isHeadingTag || (allBold && !paragraphHasImage),
      centered: centered,
    ));
  }

  void walk(dom.Node node, {required bool bold, String? linkFeedId}) {
    if (node is dom.Text) {
      final text = node.text.replaceAll(RegExp(r'\s+'), ' ');
      if (text.isEmpty) return;
      _addMutableSpan(spans, text, bold, linkFeedId);
      return;
    }
    if (node is! dom.Element) return;
    final tag = node.localName ?? '';
    if (tag == 'br') {
      _addMutableSpan(spans, '\n', bold, linkFeedId);
      return;
    }
    if (tag == 'img') {
      flush();
      final block = _articleImageBlock(node);
      if (block != null) blocks.add(block);
      return;
    }
    final childBold = bold || tag == 'strong' || tag == 'b';
    String? childLink = linkFeedId;
    if (tag == 'a') {
      childLink = extractDungeonFeedId(node.attributes['href']);
    }
    for (final child in node.nodes) {
      walk(child, bold: childBold, linkFeedId: childLink);
    }
  }

  for (final child in element.nodes) {
    walk(child, bold: false, linkFeedId: null);
  }
  flush();
}

void _addMutableSpan(List<_MutableSpan> spans, String text, bool bold, String? linkFeedId) {
  final normalized = text.replaceAll(RegExp(r' *\n *'), '\n');
  if (normalized.isEmpty) return;
  if (spans.isNotEmpty && spans.last.bold == bold && spans.last.linkFeedId == linkFeedId) {
    spans.last.text += normalized;
  } else {
    spans.add(_MutableSpan(normalized, bold, linkFeedId));
  }
}

List<GuideArticleSpan> _finishSpans(List<_MutableSpan> raw) {
  final working = List<_MutableSpan>.of(raw);
  while (working.isNotEmpty) {
    final trimmed = working.first.text.replaceFirst(RegExp(r'^\s+'), '');
    if (trimmed.isEmpty) {
      working.removeAt(0);
    } else {
      working.first.text = trimmed;
      break;
    }
  }
  while (working.isNotEmpty) {
    final trimmed = working.last.text.replaceFirst(RegExp(r'\s+$'), '');
    if (trimmed.isEmpty) {
      working.removeLast();
    } else {
      working.last.text = trimmed;
      break;
    }
  }
  final out = <GuideArticleSpan>[];
  for (final span in working) {
    if (span.text.isEmpty) continue;
    if (out.isNotEmpty && out.last.bold == span.bold && out.last.linkFeedId == span.linkFeedId) {
      out[out.length - 1] = GuideArticleSpan(
        text: out.last.text + span.text,
        bold: span.bold,
        linkFeedId: span.linkFeedId,
      );
    } else {
      out.add(GuideArticleSpan(text: span.text, bold: span.bold, linkFeedId: span.linkFeedId));
    }
  }
  return List<GuideArticleSpan>.unmodifiable(out);
}

bool _isCenteredElement(dom.Element element) {
  final align = element.attributes['align']?.trim().toLowerCase();
  if (align == 'center') return true;
  final style = element.attributes['style'];
  if (style == null) return false;
  return RegExp(r'text-align\s*:\s*center', caseSensitive: false).hasMatch(style);
}

GuideArticleImageBlock? _articleImageBlock(dom.Element image) {
  final url = _normalizeArticleImageUrl(image.attributes['src']);
  if (url == null) return null;
  return GuideArticleImageBlock(
    url: url,
    width: _parseDimension(image.attributes['width']),
    height: _parseDimension(image.attributes['height']),
  );
}

String? _normalizeArticleImageUrl(String? raw) {
  if (raw == null) return null;
  var text = raw.trim();
  if (text.isEmpty) return null;
  if (text.startsWith('//')) text = 'https:$text';
  final uri = Uri.tryParse(text);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
    return null;
  }
  return uri.toString();
}

double? _parseDimension(dynamic value) {
  if (value == null) return null;
  double? parsed;
  if (value is num) {
    parsed = value.toDouble();
  } else if (value is String) {
    parsed = double.tryParse(value.trim());
  }
  if (parsed == null || parsed <= 0 || !parsed.isFinite) return null;
  return parsed;
}
