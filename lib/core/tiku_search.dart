import 'dart:async';
import 'dart:convert';

import '../models/quiz.dart';
import 'tiku_transport.dart';

/// 梦幻西游官方题库（https://xyq.163.com/tools/tk.html）使用的检索接口。
const String tikuSearchEndpoint = 'https://xyqtbq.webapp.163.com/tiku/search';
const String tikuSourcePage = 'https://xyq.163.com/tools/tk.html';

typedef TikuFetcher = Future<String> Function(Uri uri);

/// 官网题库搜索接口只按「题干包含关键词」匹配且不支持拼音/纠错，
/// 这里先请求原文关键词，取不到结果时再用候选片段与本地相似度做模糊匹配。
Uri buildTikuSearchUri({String keyword = '', String category = ''}) {
  final query = 'c=${Uri.encodeQueryComponent(category)}'
      '&q=${Uri.encodeQueryComponent(keyword)}'
      '&f=show';
  return Uri.parse('$tikuSearchEndpoint?$query');
}

/// 解析 JSONP（`show({...});`），也兼容直接返回的 JSON。
List<QuizQuestion> parseTikuJsonp(String body) {
  var text = body.trim();
  if (text.isEmpty) return const [];
  if (!text.startsWith('{') && !text.startsWith('[')) {
    final open = text.indexOf('(');
    final close = text.lastIndexOf(')');
    if (open < 0 || close <= open) {
      throw const FormatException('题库返回格式无法解析');
    }
    text = text.substring(open + 1, close).trim();
  }
  final decoded = jsonDecode(text);
  if (decoded is! Map) return const [];
  final result = decoded['result'];
  if (result != null && result != 'ok') return const [];
  final data = decoded['data'];
  if (data is! List) return const [];
  final out = <QuizQuestion>[];
  final seen = <String>{};
  for (final raw in data) {
    if (raw is! Map) continue;
    final item = QuizQuestion.fromJson(Map<String, dynamic>.from(raw));
    if (item.question.isEmpty || item.answers.isEmpty) continue;
    if (seen.add(item.question)) out.add(item);
  }
  return out;
}

final RegExp _quizPunct = RegExp(
  r'''[\s\u3000，。、？！：；,.?!:;"'“”‘’（）()【】\[\]《》<>…—\-_·~`|/\\]''',
);

/// 去掉空白与中英文标点、统一小写，用于相似度比较与接口匹配。
String normalizeQuizText(String input) => input.toLowerCase().replaceAll(_quizPunct, '');

final RegExp _tokenSplit = RegExp(r'''[\s\u3000，。、？！：；,.?!:;"“”‘’（）()【】《》<>…—\-_·]+''');

/// 当整句关键词在官方题库里查不到时，生成依次尝试的降级查询词：
/// 去标点整句 → 标点切分出的长片段 → 滑窗片段（应对个别错字）。
List<String> buildFuzzyQueries(String rawQuery, {int limit = 5}) {
  final rawTrimmed = rawQuery.trim();
  final rawNorm = normalizeQuizText(rawTrimmed);
  if (rawNorm.length < 2) return const [];

  final result = <String>[];
  final seen = <String>{};
  void add(String candidate) {
    final trimmed = candidate.trim();
    if (trimmed.length < 2) return;
    final norm = normalizeQuizText(trimmed);
    if (norm.length < 2) return;
    if (seen.add(norm)) result.add(trimmed);
  }

  add(rawNorm);

  final tokens = rawTrimmed
      .split(_tokenSplit)
      .map((s) => s.trim())
      .where((s) => normalizeQuizText(s).length >= 2)
      .toList()
    ..sort((a, b) => normalizeQuizText(b).length.compareTo(normalizeQuizText(a).length));
  for (final token in tokens.take(2)) {
    add(token);
  }

  final len = rawNorm.length;
  final window = len <= 5 ? 2 : (len <= 10 ? 4 : 6);
  if (len > window) {
    final starts = <int>{0, (len - window) ~/ 3, ((len - window) * 2) ~/ 3, len - window}.toList()
      ..sort();
    for (final start in starts) {
      add(rawNorm.substring(start, start + window));
    }
  } else if (len > 3) {
    for (var i = 0; i < len; i++) {
      add(rawNorm.substring(0, i) + rawNorm.substring(i + 1));
    }
  }

  if (result.length > limit) result.removeRange(limit, result.length);
  return result;
}

int _multisetIntersection(String a, String b) {
  final counts = <String, int>{};
  for (final ch in b.split('')) {
    counts[ch] = (counts[ch] ?? 0) + 1;
  }
  var overlap = 0;
  for (final ch in a.split('')) {
    final c = counts[ch] ?? 0;
    if (c > 0) {
      overlap++;
      counts[ch] = c - 1;
    }
  }
  return overlap;
}

double _bigramDice(String query, String text) {
  if (query.length < 2 || text.length < 2) return 0;
  final grams = <String, int>{};
  for (var i = 0; i < text.length - 1; i++) {
    final g = text.substring(i, i + 2);
    grams[g] = (grams[g] ?? 0) + 1;
  }
  var hits = 0;
  for (var i = 0; i < query.length - 1; i++) {
    final g = query.substring(i, i + 2);
    final c = grams[g] ?? 0;
    if (c > 0) {
      hits++;
      grams[g] = c - 1;
    }
  }
  return hits / (query.length - 1);
}

int _lcsLength(String a, String b) {
  if (a.isEmpty || b.isEmpty) return 0;
  var prev = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    final curr = List<int>.filled(b.length + 1, 0);
    final ca = a.codeUnitAt(i - 1);
    for (var j = 1; j <= b.length; j++) {
      curr[j] = ca == b.codeUnitAt(j - 1)
          ? prev[j - 1] + 1
          : (prev[j] > curr[j - 1] ? prev[j] : curr[j - 1]);
    }
    prev = curr;
  }
  return prev[b.length];
}

/// 字面覆盖 + 二元组重合 + 最长公共子序列的加权相似度（0–1）。
double fuzzySimilarity(String rawQuery, QuizQuestion item) {
  final q = normalizeQuizText(rawQuery);
  final question = normalizeQuizText(item.question);
  if (q.isEmpty || question.isEmpty) return 0;
  final coverage = _multisetIntersection(q, question) / q.length;
  final bigram = _bigramDice(q, question);
  final lcs = _lcsLength(q, question) / q.length;
  return (0.42 * coverage + 0.33 * bigram + 0.25 * lcs).clamp(0.0, 0.98);
}

class QuizHit {
  final QuizQuestion question;
  final double score;
  final bool direct;

  const QuizHit({required this.question, required this.score, required this.direct});

  int get confidence => (score * 100).round().clamp(0, 100);
}

/// 对候选题目排序：原文包含原关键词的排在前面，其余按字词相似度降序。
List<QuizHit> rankQuizHits(String rawQuery, Iterable<QuizQuestion> items) {
  final q = normalizeQuizText(rawQuery);
  final hits = <QuizHit>[];
  for (final item in items) {
    final question = normalizeQuizText(item.question);
    if (question.isEmpty) continue;
    final pos = q.isEmpty ? -1 : question.indexOf(q);
    if (pos >= 0) {
      final cover = q.length / question.length;
      final score = (0.84 + 0.14 * cover + (pos == 0 ? 0.02 : 0.0)).clamp(0.0, 1.0);
      hits.add(QuizHit(question: item, score: score, direct: true));
    } else {
      final score = fuzzySimilarity(rawQuery, item);
      if (score <= 0) continue;
      hits.add(QuizHit(question: item, score: score, direct: false));
    }
  }
  hits.sort((a, b) {
    if (a.direct != b.direct) return a.direct ? -1 : 1;
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    return a.question.question.length.compareTo(b.question.question.length);
  });
  return hits;
}

class QuizSearchOutcome {
  final String query;
  final List<QuizHit> hits;
  final bool fuzzy;
  final String? error;

  const QuizSearchOutcome({
    required this.query,
    this.hits = const [],
    this.fuzzy = false,
    this.error,
  });

  bool get hasError => error != null;
  QuizHit? get top => hits.isEmpty ? null : hits.first;
}

class TikuSearchService {
  TikuSearchService({TikuFetcher? fetcher, Duration timeout = const Duration(seconds: 9)})
      : _fetch = fetcher ?? fetchTikuJsonp,
        _timeout = timeout;

  final TikuFetcher _fetch;
  final Duration _timeout;
  final Map<String, List<QuizQuestion>> _cache = {};
  final List<String> _cacheOrder = [];
  static const int _cacheLimit = 80;

  Future<List<QuizQuestion>> _query(String keyword, String category) async {
    final key = '$category|${normalizeQuizText(keyword)}';
    final cached = _cache[key];
    if (cached != null) return cached;
    final body = await _fetch(buildTikuSearchUri(keyword: keyword, category: category)).timeout(_timeout);
    final items = parseTikuJsonp(body);
    _cache[key] = items;
    _cacheOrder.add(key);
    if (_cacheOrder.length > _cacheLimit) {
      _cache.remove(_cacheOrder.removeAt(0));
    }
    return items;
  }

  Future<QuizSearchOutcome> search(String rawQuery, {String category = '', int limit = 30}) async {
    final query = rawQuery.trim();
    if (query.isEmpty || normalizeQuizText(query).isEmpty) {
      return QuizSearchOutcome(query: query);
    }
    try {
      final directItems = await _query(query, category);
      if (directItems.isNotEmpty) {
        final ranked = rankQuizHits(query, directItems);
        return QuizSearchOutcome(query: query, hits: ranked.take(limit).toList(growable: false));
      }
      final fuzzyQueries = buildFuzzyQueries(query);
      final collected = <QuizQuestion>[];
      final seen = <String>{};
      for (final candidate in fuzzyQueries) {
        final items = await _query(candidate, category);
        if (items.isEmpty) continue;
        for (final item in items) {
          if (seen.add(item.question)) collected.add(item);
        }
        final preview = rankQuizHits(query, collected);
        if (preview.isNotEmpty && preview.first.score >= 0.74) break;
      }
      if (collected.isEmpty) {
        return QuizSearchOutcome(query: query, fuzzy: fuzzyQueries.isNotEmpty);
      }
      final ranked = rankQuizHits(query, collected);
      return QuizSearchOutcome(
        query: query,
        hits: ranked.take(limit).toList(growable: false),
        fuzzy: true,
      );
    } on TimeoutException {
      return QuizSearchOutcome(query: query, error: '请求官方题库超时，请检查网络后重试');
    } catch (_) {
      return QuizSearchOutcome(query: query, error: '无法连接官方题库，请检查网络后重试');
    }
  }
}
