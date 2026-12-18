import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import '../models/quiz.dart';
import 'quiz_ocr.dart';
import 'tiku_search.dart';

/// 答题器可选的题库。科举会试在线检索官方接口，教师节与元宵节使用内置官方题库。
enum QuizBank { keju, teacher, yuanxiao }

extension QuizBankInfo on QuizBank {
  String get label => switch (this) {
        QuizBank.keju => '科举会试',
        QuizBank.teacher => '教师节',
        QuizBank.yuanxiao => '元宵节',
      };

  bool get supportsSearch => this == QuizBank.keju;

  String get selectorHint => switch (this) {
        QuizBank.keju => '手动搜索 + 自动答题',
        QuizBank.teacher => '仅窗口自动答题',
        QuizBank.yuanxiao => '仅窗口自动答题',
      };
}

class TeacherSkill {
  final String name;
  final String category;
  final String asset;

  const TeacherSkill({required this.name, required this.category, required this.asset});

  String get displayCategory => category == '加上几个落单的' ? '其他技能' : category;
}

List<QuizQuestion> parseLocalQuizBank(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! List) return const [];
  final out = <QuizQuestion>[];
  final seen = <String>{};
  for (final raw in decoded) {
    if (raw is! Map) continue;
    final item = QuizQuestion.fromJson(Map<String, dynamic>.from(raw));
    if (item.question.isEmpty || item.answers.isEmpty) continue;
    if (seen.add('${item.category}|${item.question}')) out.add(item);
  }
  return out;
}

List<TeacherSkill> parseTeacherSkills(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! List) return const [];
  final out = <TeacherSkill>[];
  for (final raw in decoded) {
    if (raw is! Map) continue;
    final name = (raw['name'] ?? '').toString().trim();
    final category = (raw['category'] ?? '').toString().trim();
    final asset = (raw['icon'] ?? '').toString().trim();
    if (name.isEmpty || asset.isEmpty) continue;
    out.add(TeacherSkill(name: name, category: category, asset: asset));
  }
  return out;
}

const Set<String> _festivalNoise = {
  '梦幻西游', '梦幻西游电脑版', '连答模式', '查询图鉴', '离开答题', '灯谜老人',
  '元宵灯谜', '元宵节题库', '教师节题库', '看图说话', '谁是学霸', '开始答题',
  '答题', '答题界面', '下一题', '上一题', '继续答题', '提交答案', '提交', '离开',
  '取消', '确定', '关闭', '帮助', '回答', '请选择', '请选择正确的答案', '答对',
  '答错', '回答正确', '回答错误', '恭喜你', '很遗憾', '正确', '错误', '对', '错',
  '√', '×', '勾', '叉', '积分', '体力', '消耗', '活动时间', '剩余时间',
  '请指出下图中所对应的技能或法术名称',
};

bool _isFestivalNoise(String text) {
  final norm = normalizeQuizText(text);
  if (norm.isEmpty) return true;
  if (_festivalNoise.contains(norm)) return true;
  if (norm.contains('请指出下图')) return true;
  if (norm.length <= 1) return true;
  return false;
}

final RegExp _festivalPrefix = RegExp(r'^(灯谜|题目|问题|第[0-9一二三四五六七八九十]+题)\s*[:：]?\s*');

String _cleanFestivalLine(String text) => text.trim().replaceFirst(_festivalPrefix, '').trim();

/// 过滤掉界面按钮、提示语等噪声后留下的有效文字行。
List<OcrLine> festivalMeaningfulLines(OcrSnapshot snapshot) {
  final out = <OcrLine>[];
  for (final line in snapshot.lines) {
    final text = line.text.trim();
    if (text.isEmpty || _isFestivalNoise(text)) continue;
    out.add(line);
  }
  return out;
}

String festivalSignature(OcrSnapshot snapshot) {
  final parts = <String>[];
  for (final line in festivalMeaningfulLines(snapshot)) {
    final norm = normalizeQuizText(_cleanFestivalLine(line.text));
    if (norm.isEmpty) continue;
    parts.add(norm);
  }
  return parts.join('|');
}

String? festivalPreviewText(OcrSnapshot snapshot) {
  final lines = festivalMeaningfulLines(snapshot);
  if (lines.isEmpty) return null;
  for (final line in lines) {
    final cleaned = _cleanFestivalLine(line.text);
    if (normalizeQuizText(cleaned).length >= 4) return cleaned;
  }
  return _cleanFestivalLine(lines.first.text);
}

List<QuestionCandidate> extractFestivalCandidates(OcrSnapshot snapshot) {
  final filtered = OcrSnapshot(
    width: snapshot.width,
    height: snapshot.height,
    lines: [
      for (final line in festivalMeaningfulLines(snapshot))
        OcrLine(_cleanFestivalLine(line.text), x: line.x, y: line.y, width: line.width, height: line.height),
    ],
  );
  return [
    for (final c in extractQuestionCandidates(filtered))
      if (normalizeQuizText(c.text).length >= 4) c,
  ];
}

QuizHit? matchFestivalQuestion(
  OcrSnapshot snapshot,
  List<QuizQuestion> bank, {
  double minFuzzyScore = 0.62,
}) {
  if (bank.isEmpty) return null;
  final candidates = extractFestivalCandidates(snapshot);
  if (candidates.isEmpty) return null;
  QuizHit? best;
  for (final candidate in candidates) {
    final query = normalizeQuizText(candidate.text);
    if (query.length < 4) continue;
    final hits = rankQuizHits(candidate.text, bank);
    for (final hit in hits.take(3)) {
      final question = normalizeQuizText(hit.question.question);
      double score;
      if (hit.direct) {
        final cover = question.isEmpty ? 0.0 : query.length / question.length;
        if (cover < 0.55) break;
        score = hit.score;
      } else {
        if (hit.score < minFuzzyScore) break;
        score = hit.score;
      }
      if (best == null || score > best.score) best = hit;
      break;
    }
  }
  return best;
}

/* ------------------------------------------------------------------ */
/* 教师节「看图说话」：OCR 选项 + 图标模板匹配                          */
/* ------------------------------------------------------------------ */

class TeacherOption {
  final String text;
  final List<TeacherSkill> skills;
  final OcrLine line;

  const TeacherOption({required this.text, required this.skills, required this.line});
}

bool _isTeacherPromptText(String text) {
  final norm = normalizeQuizText(text);
  return norm.contains('请指出下图') ||
      (norm.contains('下图') && (norm.contains('技能') || norm.contains('法术') || norm.contains('对应')));
}

OcrLine? findTeacherPrompt(OcrSnapshot snapshot) {
  for (final line in snapshot.lines) {
    if (_isTeacherPromptText(line.text)) return line;
  }
  return null;
}

final RegExp _leadingOptionLetter = RegExp(r'^[a-d]');

List<TeacherOption> extractTeacherOptions(OcrSnapshot snapshot, List<TeacherSkill> skills) {
  if (skills.isEmpty) return const [];
  final byNorm = <String, List<TeacherSkill>>{};
  for (final skill in skills) {
    final key = normalizeQuizText(skill.name);
    if (key.isEmpty) continue;
    byNorm.putIfAbsent(key, () => []).add(skill);
  }
  final names = byNorm.keys.toList(growable: false);

  final options = <TeacherOption>[];
  final seenAssets = <String>{};
  for (final line in snapshot.lines) {
    final raw = line.text.trim();
    if (raw.isEmpty || _isFestivalNoise(raw) || _isTeacherPromptText(raw)) continue;
    final norm = normalizeQuizText(raw);
    if (norm.length < 2 || norm.length > 10) continue;

    List<TeacherSkill>? matched = byNorm[norm];
    if (matched == null) {
      final stripped = norm.replaceFirst(_leadingOptionLetter, '');
      if (stripped != norm) matched = byNorm[stripped];
    }
    if (matched == null) {
      // OCR 偶尔认错一个字，尝试在技能名里做模糊匹配。
      var bestScore = 0.0;
      String? bestName;
      for (final name in names) {
        final score = fuzzySimilarity(raw, QuizQuestion(question: name, answers: const ['x']));
        if (score > bestScore) {
          bestScore = score;
          bestName = name;
        }
      }
      if (bestName != null && bestScore >= 0.72) {
        matched = byNorm[bestName];
      }
    }
    if (matched == null) continue;
    final fresh = [
      for (final skill in matched)
        if (seenAssets.add(skill.asset)) skill,
    ];
    if (fresh.isEmpty) continue;
    options.add(TeacherOption(text: raw, skills: fresh, line: line));
    if (options.length >= 4) break;
  }
  return options;
}

const int teacherIconGrid = 16;

class IconTemplate {
  final String asset;
  final int grid;
  final Float32List centered;

  const IconTemplate({required this.asset, required this.grid, required this.centered});
}

IconTemplate? buildIconTemplate(String asset, Uint8List rgba, int width, int height, {int grid = teacherIconGrid}) {
  if (width <= 0 || height <= 0 || grid <= 0) return null;
  if (rgba.length < width * height * 4) return null;
  final values = Float64List(grid * grid * 3);
  var k = 0;
  var sum = 0.0;
  for (var gy = 0; gy < grid; gy++) {
    final sy = ((gy * 2 + 1) * height) ~/ (grid * 2);
    for (var gx = 0; gx < grid; gx++) {
      final sx = ((gx * 2 + 1) * width) ~/ (grid * 2);
      final o = (sy * width + sx) * 4;
      final r = rgba[o].toDouble();
      final g = rgba[o + 1].toDouble();
      final b = rgba[o + 2].toDouble();
      values[k++] = r;
      values[k++] = g;
      values[k++] = b;
      sum += r + g + b;
    }
  }
  final n = values.length;
  final mean = sum / n;
  var variance = 0.0;
  for (var i = 0; i < n; i++) {
    final d = values[i] - mean;
    variance += d * d;
  }
  if (variance <= 1e-6) return null;
  final invNorm = 1.0 / math.sqrt(variance);
  final centered = Float32List(n);
  for (var i = 0; i < n; i++) {
    centered[i] = (values[i] - mean) * invNorm;
  }
  return IconTemplate(asset: asset, grid: grid, centered: centered);
}

class _IconRegion {
  final int left;
  final int top;
  final int right;
  final int bottom;
  final double minSize;
  final double maxSize;

  const _IconRegion({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.minSize,
    required this.maxSize,
  });
}

_IconRegion? _iconSearchRegion(CapturedImage image, {OcrLine? prompt, OcrLine? anchor}) {
  final w = image.width.toDouble();
  final h = image.height.toDouble();
  if (w <= 0 || h <= 0) return null;

  double left;
  double right;
  double top;
  double bottom;
  double minSize;
  double maxSize;

  if (prompt != null && prompt.height > 0 && prompt.width > 0) {
    final ph = (prompt.height * h).clamp(6.0, h * 0.5);
    final px = prompt.x * w;
    final py = prompt.y * h;
    final pht = prompt.height * h;
    left = px - ph * 4.6;
    right = px - ph * 0.5;
    top = py - ph * 1.8;
    bottom = py + pht + ph * 1.4;
    minSize = ph * 1.4;
    maxSize = ph * 3.6;
  } else if (anchor != null && anchor.height > 0 && anchor.width > 0) {
    final oh = (anchor.height * h).clamp(6.0, h * 0.3);
    final ox = anchor.x * w;
    final oy = anchor.y * h;
    left = ox - oh * 4.5;
    right = ox + oh * 3.5;
    top = oy - oh * 5.2;
    bottom = oy - oh * 0.4;
    minSize = oh * 1.3;
    maxSize = oh * 3.8;
  } else {
    return null;
  }
  final l = left.floor().clamp(0, image.width);
  final t = top.floor().clamp(0, image.height);
  final r = right.ceil().clamp(0, image.width);
  final b = bottom.ceil().clamp(0, image.height);
  if (r - l < 6 || b - t < 6) return null;
  final maxPossible = math.min(r - l, b - t).toDouble();
  var minS = math.max(6.0, minSize);
  var maxS = math.min(maxPossible, maxSize);
  if (maxS < minS) {
    if (maxPossible - minS >= 4) {
      maxS = maxPossible;
    } else {
      minS = maxPossible * 0.5;
      maxS = maxPossible;
    }
  }
  if (maxS < 4) return null;
  return _IconRegion(left: l, top: t, right: r, bottom: b, minSize: minS, maxSize: maxS);
}

double _nccAt(CapturedImage image, IconTemplate template, int left, int top, int size) {
  final grid = template.grid;
  final w = image.width;
  final bytes = image.rgba;
  final t = template.centered;
  var sum = 0.0;
  var sumSq = 0.0;
  var dot = 0.0;
  var k = 0;
  for (var gy = 0; gy < grid; gy++) {
    final sy = top + ((gy * 2 + 1) * size) ~/ (grid * 2);
    final rowBase = sy * w * 4;
    for (var gx = 0; gx < grid; gx++) {
      final sx = left + ((gx * 2 + 1) * size) ~/ (grid * 2);
      final o = rowBase + sx * 4;
      final r = bytes[o].toDouble();
      final g = bytes[o + 1].toDouble();
      final b = bytes[o + 2].toDouble();
      sum += r + g + b;
      sumSq += r * r + g * g + b * b;
      dot += r * t[k] + g * t[k + 1] + b * t[k + 2];
      k += 3;
    }
  }
  final n = grid * grid * 3;
  final variance = sumSq - (sum * sum) / n;
  if (variance <= 1e-6) return 0;
  return dot / math.sqrt(variance);
}

double? _searchTemplate(
  CapturedImage image,
  IconTemplate template,
  _IconRegion region,
) {
  final sizes = <int>[];
  final minS = region.minSize.round();
  final maxS = region.maxSize.round();
  if (maxS >= minS) {
    final span = maxS - minS;
    final step = math.max(1, (span / 10).ceil());
    for (var s = minS; s <= maxS; s += step) {
      sizes.add(s);
    }
    if (sizes.isEmpty || sizes.last != maxS) sizes.add(maxS);
  }
  if (sizes.isEmpty) return null;

  var bestScore = -2.0;
  var bestLeft = region.left;
  var bestTop = region.top;
  var bestSize = sizes.first;
  const posStep = 2;
  for (final size in sizes) {
    final maxLeft = region.right - size;
    final maxTop = region.bottom - size;
    if (maxLeft < region.left || maxTop < region.top) continue;
    for (var top = region.top; top <= maxTop; top += posStep) {
      for (var left = region.left; left <= maxLeft; left += posStep) {
        final score = _nccAt(image, template, left, top, size);
        if (score > bestScore) {
          bestScore = score;
          bestLeft = left;
          bestTop = top;
          bestSize = size;
        }
      }
    }
  }
  if (bestScore <= -1.5) return null;

  // 在粗搜索结果附近按 1px 精修。
  final refineLeft = math.max(region.left, bestLeft - 2);
  final refineTop = math.max(region.top, bestTop - 2);
  final refineMaxLeft = math.min(region.right - bestSize, bestLeft + 2);
  final refineMaxTop = math.min(region.bottom - bestSize, bestTop + 2);
  for (var top = refineTop; top <= refineMaxTop; top++) {
    for (var left = refineLeft; left <= refineMaxLeft; left++) {
      final score = _nccAt(image, template, left, top, bestSize);
      if (score > bestScore) {
        bestScore = score;
        bestLeft = left;
        bestTop = top;
      }
    }
  }
  return bestScore;
}

class TeacherIconMatch {
  final TeacherSkill skill;
  final double score;
  final double margin;

  const TeacherIconMatch({required this.skill, required this.score, required this.margin});
}

const double teacherIconMinScore = 0.42;
const double teacherIconMinMargin = 0.015;

TeacherIconMatch? rankTeacherIcon({
  required CapturedImage image,
  required List<TeacherOption> options,
  OcrLine? prompt,
  OcrLine? anchor,
  required Map<String, IconTemplate> templates,
}) {
  if (image.width <= 0 || image.height <= 0) return null;
  if (image.rgba.length < image.width * image.height * 4) return null;
  final region = _iconSearchRegion(image, prompt: prompt, anchor: anchor);
  if (region == null) return null;

  final byName = <String, List<TeacherSkill>>{};
  for (final option in options) {
    for (final skill in option.skills) {
      if (!templates.containsKey(skill.asset)) continue;
      byName.putIfAbsent(skill.name, () => []).add(skill);
    }
  }
  if (byName.isEmpty) return null;

  final bestByName = <String, ({TeacherSkill skill, double score})>{};
  for (final entry in byName.entries) {
    ({TeacherSkill skill, double score})? best;
    for (final skill in entry.value) {
      final template = templates[skill.asset];
      if (template == null) continue;
      final score = _searchTemplate(image, template, region);
      if (score == null) continue;
      if (best == null || score > best.score) {
        best = (skill: skill, score: score);
      }
    }
    if (best != null) bestByName[entry.key] = best;
  }
  if (bestByName.isEmpty) return null;

  final ranked = bestByName.values.toList()
    ..sort((a, b) => b.score.compareTo(a.score));
  final top = ranked.first;
  final secondScore = ranked.length > 1 ? ranked[1].score : -1.0;
  final margin = ranked.length > 1 ? top.score - secondScore : top.score;
  if (top.score < teacherIconMinScore) return null;
  if (ranked.length > 1 && margin < teacherIconMinMargin) return null;
  return TeacherIconMatch(skill: top.skill, score: top.score, margin: margin);
}

/* ------------------------------------------------------------------ */
/* 本地题库服务                                                        */
/* ------------------------------------------------------------------ */

class QuizBankSummary {
  final int questionCount;
  final int skillCount;

  const QuizBankSummary({this.questionCount = 0, this.skillCount = 0});
}

class AutoAnswerResult {
  final QuizHit? hit;
  final String? iconAsset;
  final String? notice;
  final String? matchNote;
  final String? recognized;

  const AutoAnswerResult({this.hit, this.iconAsset, this.notice, this.matchNote, this.recognized});

  const AutoAnswerResult.noMatch({this.notice, this.recognized})
      : hit = null,
        iconAsset = null,
        matchNote = null;

  bool get hasAnswer => hit != null;
}

class FestivalQuizService {
  FestivalQuizService({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  static const yuanxiaoAsset = 'assets/quiz/yuanxiao.json';
  static const xuebaAsset = 'assets/quiz/xueba.json';
  static const teacherAsset = 'assets/quiz/teacher.json';

  final AssetBundle _bundle;
  Future<List<QuizQuestion>>? _yuanxiaoFuture;
  Future<List<QuizQuestion>>? _xuebaFuture;
  Future<List<TeacherSkill>>? _teacherFuture;
  final Map<String, Future<IconTemplate?>> _templateFutures = {};

  Future<List<QuizQuestion>> _loadLocalBank(String key) async {
    final body = await _bundle.loadString(key);
    return parseLocalQuizBank(body);
  }

  Future<List<QuizQuestion>> loadYuanxiao() {
    return _yuanxiaoFuture ??= _loadLocalBank(yuanxiaoAsset);
  }

  Future<List<QuizQuestion>> loadXueba() {
    return _xuebaFuture ??= _loadLocalBank(xuebaAsset);
  }

  Future<List<TeacherSkill>> loadTeacherSkills() {
    return _teacherFuture ??= () async {
      final body = await _bundle.loadString(teacherAsset);
      return parseTeacherSkills(body);
    }();
  }

  Future<QuizBankSummary> loadBank(QuizBank bank) async {
    switch (bank) {
      case QuizBank.keju:
        return const QuizBankSummary();
      case QuizBank.yuanxiao:
        final items = await loadYuanxiao();
        return QuizBankSummary(questionCount: items.length);
      case QuizBank.teacher:
        final results = await Future.wait([loadXueba(), loadTeacherSkills()]);
        final xueba = results[0] as List<QuizQuestion>;
        final skills = results[1] as List<TeacherSkill>;
        return QuizBankSummary(questionCount: xueba.length, skillCount: skills.length);
    }
  }

  Future<IconTemplate?> _templateFor(String asset) {
    return _templateFutures.putIfAbsent(asset, () async {
      try {
        final data = await _bundle.load(asset);
        final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: teacherIconGrid,
          targetHeight: teacherIconGrid,
        );
        final frame = await codec.getNextFrame();
        final image = frame.image;
        final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final width = image.width;
        final height = image.height;
        image.dispose();
        codec.dispose();
        if (byteData == null) return null;
        final rgba = byteData.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes);
        return buildIconTemplate(asset, rgba, width, height);
      } catch (_) {
        return null;
      }
    });
  }

  Future<AutoAnswerResult> resolve(
    QuizBank bank,
    OcrSnapshot snapshot, {
    CapturedImage? image,
  }) async {
    switch (bank) {
      case QuizBank.keju:
        return const AutoAnswerResult.noMatch();
      case QuizBank.yuanxiao:
        final items = await loadYuanxiao();
        final hit = matchFestivalQuestion(snapshot, items);
        if (hit == null) {
          return AutoAnswerResult.noMatch(
            notice: '未在元宵灯谜题库中找到对应题目，请确认已进入元宵灯谜答题界面后重试。',
            recognized: festivalPreviewText(snapshot),
          );
        }
        return AutoAnswerResult(hit: hit, recognized: hit.question.question);
      case QuizBank.teacher:
        final skills = await loadTeacherSkills();
        final options = extractTeacherOptions(snapshot, skills);
        if (options.isNotEmpty) {
          final optionSummary = _optionSummary(options);
          if (image == null) {
            return AutoAnswerResult.noMatch(
              notice: '已识别到选项，但未获取到截屏图像，无法确认题目图标对应的答案。',
              recognized: optionSummary,
            );
          }
          final templates = <String, IconTemplate>{};
          for (final option in options) {
            for (final skill in option.skills) {
              if (templates.containsKey(skill.asset)) continue;
              final tpl = await _templateFor(skill.asset);
              if (tpl != null) templates[skill.asset] = tpl;
            }
          }
          final anchor = _anchorOption(options);
          final match = rankTeacherIcon(
            image: image,
            options: options,
            prompt: findTeacherPrompt(snapshot),
            anchor: anchor,
            templates: templates,
          );
          if (match == null) {
            return AutoAnswerResult.noMatch(
              notice: '已识别到选项，但未能从截图中确认题目图标；请保持答题窗口清晰可见后重试。',
              recognized: optionSummary,
            );
          }
          final confidence = (match.score.clamp(0.0, 1.0) * 100).round();
          return AutoAnswerResult(
            hit: QuizHit(
              question: QuizQuestion(
                question: '看图说话 · 选项：$optionSummary',
                answers: [match.skill.name],
                category: match.skill.displayCategory,
              ),
              score: match.score.clamp(0.0, 1.0),
              direct: true,
            ),
            iconAsset: match.skill.asset,
            matchNote: '图标识别匹配 $confidence%',
            recognized: optionSummary,
          );
        }
        final xueba = await loadXueba();
        final hit = matchFestivalQuestion(snapshot, xueba);
        if (hit == null) {
          return AutoAnswerResult.noMatch(
            notice: '未在教师节题库中找到对应题目，请确认已进入「看图说话」或「谁是学霸」答题界面后重试。',
            recognized: festivalPreviewText(snapshot),
          );
        }
        return AutoAnswerResult(
          hit: hit,
          matchNote: hit.direct ? '题干与题库原文一致' : '按相似度匹配',
          recognized: hit.question.question,
        );
    }
  }

  static String _optionSummary(List<TeacherOption> options) {
    final names = <String>[];
    for (final option in options) {
      final name = option.skills.first.name;
      if (!names.contains(name)) names.add(name);
    }
    return names.join(' / ');
  }

  static OcrLine? _anchorOption(List<TeacherOption> options) {
    OcrLine? best;
    for (final option in options) {
      final line = option.line;
      if (best == null ||
          line.y < best.y - 0.01 ||
          ((line.y - best.y).abs() <= 0.01 && line.x < best.x)) {
        best = line;
      }
    }
    return best;
  }
}
