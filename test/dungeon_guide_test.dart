import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/dungeon_guide.dart';
import 'package:mhxy_helper/core/storage.dart';

const _summaryId = '5f32266166636f0e24d11e7a';
const _hgfzId = '61ad6095849ee200016d0c11';
const _txmsId = '61ad6095849ee200016d0c12';
const _shihouId = '61ad6095849ee200016d0c13';
const _wmjId = '61ad6095849ee200016d0c14';
const _yhzId = '61ad6095849ee200016d0c15';
const _hjjId = '61ad6095849ee200016d0c16';
const _czhjjId = '61ad6095849ee200016d0c17';
const _shmyzId = '61ad6095849ee200016d0c18';

class _MemStorage extends ScriptStorage {
  final Map<String, String> memory = {};

  @override
  String? read(String key) => memory[key];

  @override
  void write(String key, String value) => memory[key] = value;
}

const _fixtureHtml = '''
<ul>
  <li><a href="https://ds.163.com/article/$_summaryId/?x=1&amp;y=2" target="_blank">副本任务汇总（副本攻略库）</a></li>
  <li>无链接汇总</li>
</ul>
<p align="center"><img src="https://img.example/20201204/131243-blqyjso7m9.png" height="338" width="516"></p>
<p align="center"><img src="https://img.example/20200811/031352-ustbdr6he8.png"></p>
<p>01<a href="https://ds.163.com/article/$_hgfzId/" target="_blank">皇宫飞贼</a></p>
<p>02<a href="https://m.ds.163.com/user/53271a3a25944da6b05956c226366f3c/article/$_txmsId?a=1&amp;b=2" target="_blank">天下美食</a>（蜜儿呀）</p>
<p>07校场演兵（暂无）</p>
<p align="center"><img src="https://img.example/20200811/031438-yq4lw85hfo.png"></p>
<p align="center"><img src="https://img.example/1_kol_20250115_17685bd2b253bdb8a5b95c319a026d3c.png"></p>
<p align="center"><img src="https://img.example/20201229/110153-p73nzghfd2.png"></p>
<p>01<a href="https://ds.163.com/article/$_shihouId" target="_blank">石猴授徒</a></p>
<p align="center"><img src="https://img.example/20201229/110248-8s6alygjp9.png"></p>
<p>12蟠桃宴</p>
<p align="center"><img src="https://img.example/20200811/031508-tf74jy51nd.png"></p>
<p>03<a href="https://ds.163.com/article/$_wmjId" target="_blank">维摩诘经变</a></p>
<p align="center"><img src="https://img.example/20200829/230219-sg5tioe8nb.png"></p>
<p>01<a href="https://ds.163.com/article/$_yhzId" target="_blank">一斛珠（斛hú）</a></p>
<p align="center"><img src="https://img.example/20200829/230236-mkc1in8t2d.png"></p>
<p>01<a href="https://ds.163.com/article/$_hjjId" target="_blank">黄金甲之谜</a></p>
<p align="center"><img src="https://img.example/20201229/110539-inezgfvlqp.png"></p>
<p>01<a href="https://ds.163.com/article/$_czhjjId" target="_blank">重铸黄金甲</a></p>
<p align="center"><img src="https://img.example/20211109/192608-i0pk4l7wba.png"></p>
<p>第1周：13<a href="https://ds.163.com/feed/$_shmyzId" target="_blank">噬魂迷勇志</a></p>
<p align="center"><img src="https://img.example/20200829/230313-736wkh9n0z.png"></p>
<p>01<a href="https://ds.163.com/article/$_shihouId" target="_blank">六艺修行</a></p>
<p>02<a href="https://ds.163.com/article/$_hjjId" target="_blank">不该出现</a></p>
''';

String _feedJson(String longText) {
  final content = jsonEncode({
    'body': {'longText': longText},
  });
  return jsonEncode({
    'code': 200,
    'errmsg': 'OK',
    'result': {
      'feed': {'id': '61ad6095849ee200016d0c1e', 'content': content},
    },
  });
}

String _articleFeedJson({
  String? id,
  int type = 6,
  Map<String, dynamic> body = const {},
}) {
  final content = jsonEncode({'body': body});
  return jsonEncode({
    'code': 200,
    'errmsg': 'OK',
    'result': {
      'feed': {
        'id': ?id,
        'type': type,
        'content': content,
      },
    },
  });
}

List<GuideItem> _allItems(DungeonGuide guide) => [
      for (final group in guide.groups) ...group.items,
    ];

void main() {
  group('extractDungeonFeedId', () {
    test('extracts 24-char feed ids from DS article and feed urls', () {
      expect(
        extractDungeonFeedId('https://ds.163.com/article/$_summaryId/'),
        _summaryId,
      );
      expect(
        extractDungeonFeedId('https://m.ds.163.com/user/53271a3a25944da6b05956c226366f3c/article/$_txmsId?from=share#top'),
        _txmsId,
      );
      expect(
        extractDungeonFeedId('//ds.163.com/feed/ABCDEF0123456789ABCDEF01'),
        'abcdef0123456789abcdef01',
      );
      expect(
        extractDungeonFeedId('http://ds.163.com/feed/$_shmyzId/'),
        _shmyzId,
      );
    });

    test('rejects non-DS hosts, malformed ids and empty input', () {
      expect(extractDungeonFeedId(null), isNull);
      expect(extractDungeonFeedId(''), isNull);
      expect(extractDungeonFeedId('https://example.com/article/$_summaryId'), isNull);
      expect(extractDungeonFeedId('https://ds.163.com.evil.com/article/$_summaryId'), isNull);
      expect(extractDungeonFeedId('https://ds.163.com/article/12345/'), isNull);
      expect(extractDungeonFeedId('https://ds.163.com/article/${_summaryId}0/'), isNull);
      expect(extractDungeonFeedId('https://ds.163.com/user/$_summaryId'), isNull);
      expect(extractDungeonFeedId('ftp://ds.163.com/article/$_summaryId'), isNull);
    });
  });

  group('parseDungeonGuideFeed', () {
    late DungeonGuide guide;

    setUp(() {
      guide = parseDungeonGuideFeed(_feedJson(_fixtureHtml));
    });

    test('parses summary and sections 01-05 only, cutting off at 06 player home', () {
      expect(guide.groups.map((g) => g.sectionTitle).toList(), [
        '攻略汇总',
        '日常活动',
        '副本',
        '副本',
        '奇遇',
        '奇谭（看戏）',
        '神器',
        '神器',
        '神器',
      ]);
      expect(guide.totalItems, 12);
      expect(guide.matchedItems, 12);
      final items = _allItems(guide);
      expect(items.any((i) => i.rawTitle.contains('六艺修行')), isFalse);
      expect(items.any((i) => i.rawTitle.contains('玩家之家')), isFalse);

      final summary = guide.groups.first;
      expect(summary.sectionNumber, isNull);
      expect(summary.items.first.title, '副本任务汇总（副本攻略库）');
      expect(summary.items.first.url, 'https://ds.163.com/article/$_summaryId/?x=1&y=2');
      expect(summary.items.first.hasLink, isTrue);
      expect(summary.items.first.feedId, _summaryId);
      expect(summary.items.first.hasDetail, isTrue);
      expect(summary.items.last.hasLink, isFalse);
      expect(summary.items.last.feedId, isNull);

      final daily = guide.groups[1];
      expect(daily.sectionNumber, '01');
      expect(daily.subTitle, isNull);
      expect(daily.items.map((i) => i.badge).toList(), ['01', '02', '07']);
      expect(daily.items.map((i) => i.title).toList(), [
        '皇宫飞贼',
        '天下美食（蜜儿呀）',
        '校场演兵（暂无）',
      ]);
      expect(daily.items[0].url, 'https://ds.163.com/article/$_hgfzId/');
      expect(daily.items[0].feedId, _hgfzId);
      expect(
        daily.items[1].url,
        'https://m.ds.163.com/user/53271a3a25944da6b05956c226366f3c/article/$_txmsId?a=1&b=2',
      );
      expect(daily.items[1].feedId, _txmsId);
      expect(daily.items[2].url, isNull);
      expect(daily.items[2].hasLink, isFalse);

      final dungeonGroups = guide.groups.where((g) => g.sectionNumber == '02').toList();
      expect(dungeonGroups.map((g) => g.subTitle).toList(), ['普通本', '侠士本']);
      expect(dungeonGroups[0].items.single.title, '石猴授徒');
      expect(dungeonGroups[0].items.single.feedId, _shihouId);
      expect(dungeonGroups[1].items.single.badge, '12');
      expect(dungeonGroups[1].items.single.title, '蟠桃宴');
      expect(dungeonGroups[1].items.single.hasLink, isFalse);
    });

    test('parses weekly 神器 combos prefix and sub categories', () {
      final artifactGroups = guide.groups.where((g) => g.sectionNumber == '05').toList();
      expect(artifactGroups.map((g) => g.subTitle).toList(), [null, '转', '合']);
      final weekly = artifactGroups.last.items.single;
      expect(weekly.badge, '第1周 · 13');
      expect(weekly.title, '噬魂迷勇志');
      expect(weekly.url, 'https://ds.163.com/feed/$_shmyzId');
      expect(weekly.feedId, _shmyzId);
    });

    test('filters by title substring, pinyin initials and yields metadata', () {
      final byTitle = guide.filter('飞贼');
      expect(byTitle.matchedItems, 1);
      expect(byTitle.groups.single.items.single.title, '皇宫飞贼');
      expect(byTitle.groups.single.sectionNumber, '01');

      expect(guide.filter('皇宫').matchedItems, 1);
      expect(guide.filter('蜜儿').groups.single.items.single.title, '天下美食（蜜儿呀）');
      expect(guide.filter('  ').matchedItems, guide.totalItems);

      final byInitials = guide.filter('  SHST ');
      expect(byInitials.matchedItems, 1);
      expect(byInitials.groups.single.items.single.title, '石猴授徒');
      expect(byInitials.groups.single.subTitle, '普通本');

      final byPartialInitials = guide.filter('hgfz');
      expect(byPartialInitials.matchedItems, 1);
      expect(byPartialInitials.groups.single.items.single.title, '皇宫飞贼');

      final annotated = guide.filter('yhz');
      expect(annotated.matchedItems, 1);
      expect(annotated.groups.single.items.single.title, '一斛珠（斛hú）');

      final weekly = guide.filter('shmy');
      expect(weekly.matchedItems, 1);
      expect(weekly.groups.single.subTitle, '合');
      expect(weekly.groups.single.items.single.badge, '第1周 · 13');

      expect(guide.filter('不存在的攻略').matchedItems, 0);
      expect(guide.filter('bcdgz'.toUpperCase()).groups, isEmpty);
    });

    test('rejects malformed feed payloads', () {
      expect(() => parseDungeonGuideFeed('not-json'), throwsFormatException);
      expect(
        () => parseDungeonGuideFeed(jsonEncode({'code': 500, 'errmsg': 'bad'})),
        throwsFormatException,
      );
      expect(
        () => parseDungeonGuideFeed(jsonEncode({
          'code': 200,
          'result': {
            'feed': {'content': jsonEncode({'body': {'longText': ''}})},
          },
        })),
        throwsFormatException,
      );
    });
  });

  group('parseDungeonArticleFeed', () {
    const articleHtml = '''
<p align="center"><strong>一、玩法说明</strong></p>
<p>点击<a href="https://ds.163.com/article/61ad6095849ee200016d0c1e/" target="_blank">攻略大纲</a>查看，<strong>重点</strong>注意<br>第二行</p>
<p>外部<a href="http://xyq.163.com/demo/" target="_blank">官网链接</a>仅保留文字</p>
<blockquote align="center">（一）任务流程</blockquote>
<p align="center"><img src="https://ok.166.net/demo/head.png" width="636" height="374"></p>
<p><img src="//ok.166.net/demo/proto.png" width="300" height="200"></p>
''';

    test('parses type 6 html article blocks, DS links, images and ignores social fields', () {
      final raw = _articleFeedJson(
        id: _shihouId,
        type: 6,
        body: {
          'title': '石猴授徒',
          'subTitle': '副标题',
          'longText': articleHtml,
          'text': '#话题# 不应展示',
          'media': [
            {'url': 'https://cover.example/cover.png', 'width': 100, 'height': 100},
          ],
        },
      );
      final article = parseDungeonArticleFeed(raw);
      expect(article.feedId, _shihouId);
      expect(article.title, '石猴授徒');
      expect(article.subtitle, '副标题');
      expect(article.blocks, hasLength(6));

      final heading = article.blocks[0] as GuideArticleTextBlock;
      expect(heading.heading, isTrue);
      expect(heading.centered, isTrue);
      expect(heading.plainText, '一、玩法说明');
      expect(heading.spans.every((span) => span.bold), isTrue);

      final paragraph = article.blocks[1] as GuideArticleTextBlock;
      expect(paragraph.heading, isFalse);
      expect(paragraph.centered, isFalse);
      expect(
        paragraph.plainText,
        '点击攻略大纲查看，重点注意\n第二行',
      );
      final linkSpan = paragraph.spans.firstWhere((span) => span.linkFeedId != null);
      expect(linkSpan.text, '攻略大纲');
      expect(linkSpan.linkFeedId, '61ad6095849ee200016d0c1e');
      final boldSpan = paragraph.spans.firstWhere((span) => span.bold && span.linkFeedId == null);
      expect(boldSpan.text, '重点');

      final external = article.blocks[2] as GuideArticleTextBlock;
      expect(external.spans.any((span) => span.linkFeedId != null), isFalse);
      expect(external.plainText, '外部官网链接仅保留文字');

      final quote = article.blocks[3] as GuideArticleTextBlock;
      expect(quote.heading, isFalse);
      expect(quote.centered, isTrue);
      expect(quote.plainText, '（一）任务流程');

      final headImage = article.blocks[4] as GuideArticleImageBlock;
      expect(headImage.url, 'https://ok.166.net/demo/head.png');
      expect(headImage.width, 636);
      expect(headImage.height, 374);

      final protoImage = article.blocks[5] as GuideArticleImageBlock;
      expect(protoImage.url, 'https://ok.166.net/demo/proto.png');
      expect(protoImage.width, 300);
      expect(protoImage.height, 200);

      final allText = article.blocks
          .whereType<GuideArticleTextBlock>()
          .map((block) => block.plainText)
          .join(' ');
      expect(allText.contains('#话题#'), isFalse);
      final allImages = article.blocks.whereType<GuideArticleImageBlock>().map((b) => b.url).toList();
      expect(allImages.any((url) => url.contains('cover.example')), isFalse);
    });

    test('parses type 2 post text and media array', () {
      final raw = _articleFeedJson(
        id: _wmjId,
        type: 2,
        body: {
          'text': '#梦幻日常# 副本坐标图\n第二行说明\n',
          'media': [
            {'url': 'https://ok.166.net/demo/a.png', 'width': 278, 'height': 279},
            {'url': '//ok.166.net/demo/b.png'},
            {'url': 'not-a-url', 'width': 10, 'height': 10},
          ],
        },
      );
      final article = parseDungeonArticleFeed(raw);
      expect(article.feedId, _wmjId);
      expect(article.title, '副本坐标图');
      expect(article.subtitle, '');
      expect(article.blocks, hasLength(4));
      final first = article.blocks[0] as GuideArticleTextBlock;
      expect(first.plainText, '#梦幻日常# 副本坐标图');
      final second = article.blocks[1] as GuideArticleTextBlock;
      expect(second.plainText, '第二行说明');
      final imageA = article.blocks[2] as GuideArticleImageBlock;
      expect(imageA.url, 'https://ok.166.net/demo/a.png');
      expect(imageA.width, 278);
      expect(imageA.height, 279);
      final imageB = article.blocks[3] as GuideArticleImageBlock;
      expect(imageB.url, 'https://ok.166.net/demo/b.png');
      expect(imageB.width, isNull);
    });

    test('uses fallback feed id when feed payload omits id', () {
      final raw = _articleFeedJson(
        type: 6,
        body: {'longText': '<p>正文</p>'},
      );
      final article = parseDungeonArticleFeed(raw, fallbackFeedId: _hgfzId);
      expect(article.feedId, _hgfzId);
      expect(article.title, '攻略详情');
      expect((article.blocks.single as GuideArticleTextBlock).plainText, '正文');
    });

    test('rejects malformed article payloads', () {
      expect(() => parseDungeonArticleFeed('not-json'), throwsFormatException);
      expect(
        () => parseDungeonArticleFeed(jsonEncode({'code': 500, 'errmsg': 'bad'})),
        throwsFormatException,
      );
      expect(
        () => parseDungeonArticleFeed(_articleFeedJson(
          id: _hgfzId,
          type: 6,
          body: {'title': '空正文', 'longText': '   '},
        )),
        throwsFormatException,
      );
      expect(
        () => parseDungeonArticleFeed(_articleFeedJson(
          id: _hgfzId,
          type: 2,
          body: {'text': '', 'media': []},
        )),
        throwsFormatException,
      );
      expect(
        () => parseDungeonArticleFeed(_articleFeedJson(
          type: 6,
          body: {'longText': '<p>缺少编号</p>'},
        )),
        throwsFormatException,
      );
    });
  });

  group('DungeonGuideRepository', () {
    test('caches successful loads and refreshes only when forced', () async {
      var calls = 0;
      final repo = DungeonGuideRepository(fetcher: () async {
        calls++;
        return _feedJson(_fixtureHtml);
      });

      final first = await repo.load();
      final cached = await repo.load();
      expect(calls, 1);
      expect(identical(first, cached), isTrue);
      expect(first.totalItems, 12);

      final refreshed = await repo.load(force: true);
      expect(calls, 2);
      expect(identical(refreshed, first), isFalse);
      expect(refreshed.totalItems, 12);
    });

    test('does not cache failures and allows retry', () async {
      var calls = 0;
      final repo = DungeonGuideRepository(fetcher: () async {
        calls++;
        if (calls == 1) throw FormatException('临时失败');
        return _feedJson(_fixtureHtml);
      });

      await expectLater(repo.load(), throwsFormatException);
      final guide = await repo.load();
      expect(calls, 2);
      expect(guide.totalItems, 12);
    });

    test('caches articles per feed id, dedupes in-flight loads and supports force refresh', () async {
      final requested = <String>[];
      final gate = Completer<String>();
      final articleJson = _articleFeedJson(
        id: _shihouId,
        type: 6,
        body: {'title': '石猴授徒', 'longText': '<p>正文</p>'},
      );
      final repo = DungeonGuideRepository(articleFetcher: (feedId) {
        requested.add(feedId);
        return requested.length == 1 ? gate.future : Future<String>.value(articleJson);
      });

      final firstFuture = repo.loadArticle(_shihouId);
      final secondFuture = repo.loadArticle(_shihouId);
      expect(requested, [_shihouId]);
      gate.complete(articleJson);
      final first = await firstFuture;
      final second = await secondFuture;
      expect(identical(first, second), isTrue);
      expect(first.title, '石猴授徒');

      final cached = await repo.loadArticle(_shihouId);
      expect(identical(cached, first), isTrue);
      expect(requested, [_shihouId]);

      final refreshed = await repo.loadArticle(_shihouId, force: true);
      expect(requested, [_shihouId, _shihouId]);
      expect(identical(refreshed, first), isFalse);
    });

    test('persists the guide feed locally and reuses it on next launch', () async {
      final storage = _MemStorage();
      var calls = 0;
      Future<String> fetch() async {
        calls++;
        return _feedJson(_fixtureHtml);
      }

      final first = DungeonGuideRepository(storage: storage, fetcher: fetch);
      final loaded = await first.load();
      expect(calls, 1);
      expect(storage.memory, isNotEmpty);

      final reopened = DungeonGuideRepository(storage: storage, fetcher: fetch);
      final cached = await reopened.load();
      expect(calls, 1);
      expect(cached.totalItems, loaded.totalItems);

      final refreshed = await reopened.load(force: true);
      expect(calls, 2);
      expect(refreshed.totalItems, loaded.totalItems);
    });

    test('ignores corrupted local guide cache and fetches again', () async {
      final storage = _MemStorage();
      var calls = 0;
      Future<String> fetch() async {
        calls++;
        return _feedJson(_fixtureHtml);
      }

      await DungeonGuideRepository(storage: storage, fetcher: fetch).load();
      final cacheKey = storage.memory.keys.single;
      storage.memory[cacheKey] = 'not-json';

      final reopened = DungeonGuideRepository(storage: storage, fetcher: fetch);
      final guide = await reopened.load();
      expect(calls, 2);
      expect(guide.totalItems, 12);
      expect(storage.memory[cacheKey], _feedJson(_fixtureHtml));
    });

    test('persists articles locally and refetches only when forced', () async {
      final storage = _MemStorage();
      var calls = 0;
      Future<String> fetchArticle(String feedId) async {
        calls++;
        return _articleFeedJson(
          id: feedId,
          type: 6,
          body: {'title': '石猴授徒', 'longText': '<p>正文</p>'},
        );
      }

      final first = DungeonGuideRepository(storage: storage, articleFetcher: fetchArticle);
      final loaded = await first.loadArticle(_shihouId);
      expect(calls, 1);
      expect(storage.memory, isNotEmpty);

      final reopened = DungeonGuideRepository(storage: storage, articleFetcher: fetchArticle);
      final cached = await reopened.loadArticle(_shihouId);
      expect(calls, 1);
      expect(cached.title, loaded.title);

      final refreshed = await reopened.loadArticle(_shihouId, force: true);
      expect(calls, 2);
      expect(refreshed.title, loaded.title);
    });

    test('does not cache failed article loads and retries via fetcher', () async {
      var calls = 0;
      final repo = DungeonGuideRepository(articleFetcher: (feedId) async {
        calls++;
        if (calls == 1) throw const FormatException('临时失败');
        return _articleFeedJson(
          id: feedId,
          type: 6,
          body: {'title': '重试成功', 'longText': '<p>正文</p>'},
        );
      });

      await expectLater(repo.loadArticle(_shihouId), throwsFormatException);
      final article = await repo.loadArticle(_shihouId);
      expect(calls, 2);
      expect(article.title, '重试成功');
    });
  });
}
