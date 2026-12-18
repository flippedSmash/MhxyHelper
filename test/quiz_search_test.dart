import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/tiku_search.dart';
import 'package:mhxy_helper/models/quiz.dart';

const Map<String, Object> _qSeven = {
  'category': '古代常识',
  'question': '被称为“七绝圣手”的唐代诗人是',
  'answers': ['王昌龄', '苏轼', '杜甫', '王维'],
};

const Map<String, Object> _qKong = {
  'category': '诗词对联',
  'question': '古诗名句“空山不见人”的下一句是',
  'answers': ['但闻人语响', '复照青苔上', '言师采药去', '云深不知处'],
};

String _jsonp(List<Map<String, Object>> items) =>
    'show(${jsonEncode({'data': items, 'result': 'ok'})});';

void main() {
  group('parseTikuJsonp', () {
    test('parses the official JSONP envelope into questions', () {
      final items = parseTikuJsonp(_jsonp([_qSeven]));
      expect(items, hasLength(1));
      final q = items.single;
      expect(q.question, '被称为“七绝圣手”的唐代诗人是');
      expect(q.category, '古代常识');
      expect(q.correctAnswer, '王昌龄');
      expect(q.options, ['王昌龄', '苏轼', '杜甫', '王维']);
    });

    test('also accepts raw JSON, drops duplicates and incomplete rows', () {
      final raw = jsonEncode({
        'result': 'ok',
        'data': [
          _qSeven,
          _qSeven,
          {'question': '缺少答案的题目', 'answers': <String>[]},
          {'question': '', 'answers': ['A']},
        ],
      });
      final items = parseTikuJsonp(raw);
      expect(items, hasLength(1));
      expect(items.single.question, '被称为“七绝圣手”的唐代诗人是');
    });

    test('returns empty on error envelopes and throws on non-JSONP garbage', () {
      expect(parseTikuJsonp('show({"result":"error","data":[]});'), isEmpty);
      expect(parseTikuJsonp('show([1,2,3]);'), isEmpty);
      expect(parseTikuJsonp(''), isEmpty);
      expect(() => parseTikuJsonp('not-jsonp'), throwsFormatException);
    });
  });

  test('buildTikuSearchUri talks to the official search endpoint', () {
    final uri = buildTikuSearchUri(keyword: '七绝 圣手', category: '诗词对联');
    expect(uri.scheme, 'https');
    expect(uri.host, 'xyqtbq.webapp.163.com');
    expect(uri.path, '/tiku/search');
    expect(uri.queryParameters['c'], '诗词对联');
    expect(uri.queryParameters['q'], '七绝 圣手');
    expect(uri.queryParameters['f'], 'show');
    expect(uri.toString(), isNot(contains('七绝')));
  });

  group('fuzzy helpers', () {
    test('normalizeQuizText strips punctuation and whitespace', () {
      expect(normalizeQuizText(' 被称为“七绝圣手”的唐代诗人是？ '), '被称为七绝圣手的唐代诗人是');
      expect(normalizeQuizText('“空山不见人”，\n下一句！'), '空山不见人下一句');
      expect(normalizeQuizText('  ，。？！ '), '');
    });

    test('buildFuzzyQueries emits cleaned text, tokens and sliding windows', () {
      final windows = buildFuzzyQueries('被称为七绝胜手的唐代诗人是');
      expect(windows.first, '被称为七绝胜手的唐代诗人是');
      expect(windows.length, lessThanOrEqualTo(5));
      expect(windows.every((q) => q.trim().length >= 2), isTrue);
      expect(windows, contains('的唐代诗人是'));

      final withPunct = buildFuzzyQueries('“空山不见人”的下一句是？');
      expect(withPunct.first, '空山不见人的下一句是');
      expect(withPunct, contains('空山不见人'));

      expect(buildFuzzyQueries('诗'), isEmpty);
      expect(buildFuzzyQueries('  ？！ '), isEmpty);
    });

    test('rankQuizHits puts direct matches first and scores typos by similarity', () {
      final exact = QuizQuestion.fromJson(Map<String, dynamic>.from(_qSeven));
      final other = QuizQuestion.fromJson(Map<String, dynamic>.from(_qKong));

      final direct = rankQuizHits('七绝圣手', [other, exact]);
      expect(direct.first.question.question, exact.question);
      expect(direct.first.direct, isTrue);

      final typo = rankQuizHits('被称为七绝胜手的唐代诗人是', [other, exact]);
      expect(typo.first.question.question, exact.question);
      expect(typo.first.direct, isFalse);
      expect(typo.first.confidence, greaterThan(70));
    });
  });

  group('TikuSearchService', () {
    test('returns direct hits, forwards the category and caches identical queries', () async {
      final uris = <Uri>[];
      final service = TikuSearchService(fetcher: (uri) async {
        uris.add(uri);
        final q = uri.queryParameters['q'] ?? '';
        if (q.contains('七绝圣手')) return _jsonp([_qSeven]);
        return _jsonp(const []);
      });

      final outcome = await service.search('七绝圣手', category: '古代常识');
      expect(outcome.hasError, isFalse);
      expect(outcome.fuzzy, isFalse);
      expect(outcome.hits, isNotEmpty);
      expect(outcome.hits.first.question.correctAnswer, '王昌龄');
      expect(outcome.hits.first.direct, isTrue);
      expect(uris, hasLength(1));
      expect(uris.single.queryParameters['q'], '七绝圣手');
      expect(uris.single.queryParameters['c'], '古代常识');

      final cached = await service.search('七绝圣手', category: '古代常识');
      expect(cached.hits.first.question.correctAnswer, '王昌龄');
      expect(uris, hasLength(1));
    });

    test('falls back to fuzzy candidate queries when the direct query is empty', () async {
      final fetched = <String>[];
      final service = TikuSearchService(fetcher: (uri) async {
        final q = uri.queryParameters['q'] ?? '';
        fetched.add(q);
        if (q.contains('七绝圣手') || q == '的唐代诗人是') return _jsonp([_qSeven]);
        return _jsonp(const []);
      });

      final outcome = await service.search('被称为七绝胜手的唐代诗人是');
      expect(outcome.hasError, isFalse);
      expect(outcome.fuzzy, isTrue);
      expect(outcome.hits, isNotEmpty);
      expect(outcome.hits.first.question.question, _qSeven['question']);
      expect(outcome.hits.first.direct, isFalse);
      expect(outcome.hits.first.confidence, greaterThan(70));
      expect(fetched.length, greaterThan(1));
      expect(fetched.first, '被称为七绝胜手的唐代诗人是');
    });

    test('returns an empty outcome when no candidate matches', () async {
      final service = TikuSearchService(fetcher: (_) async => _jsonp(const []));
      final outcome = await service.search('完全不存在的题目甲乙丙丁');
      expect(outcome.hasError, isFalse);
      expect(outcome.hits, isEmpty);
      expect(outcome.fuzzy, isTrue);
    });

    test('reports network failure and timeouts as user-facing errors', () async {
      final failing = TikuSearchService(fetcher: (_) async => throw Exception('boom'));
      final failed = await failing.search('七绝圣手');
      expect(failed.error, '无法连接官方题库，请检查网络后重试');
      expect(failed.hits, isEmpty);

      final slow = TikuSearchService(
        fetcher: (_) => Completer<String>().future,
        timeout: const Duration(milliseconds: 20),
      );
      final timedOut = await slow.search('七绝圣手');
      expect(timedOut.error, '请求官方题库超时，请检查网络后重试');
    });

    test('blank queries never hit the network', () async {
      var calls = 0;
      final service = TikuSearchService(fetcher: (_) async {
        calls++;
        return _jsonp(const []);
      });
      final blank = await service.search('  ');
      expect(blank.hits, isEmpty);
      final punct = await service.search('？！');
      expect(punct.hits, isEmpty);
      expect(calls, 0);
    });
  });
}
