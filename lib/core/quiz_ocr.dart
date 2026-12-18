import 'dart:typed_data';

import 'tiku_search.dart' show normalizeQuizText;

/// 原生 OCR 返回的一行文字（坐标归一化到 0–1，原点在左上角）。
class OcrLine {
  final String text;
  final double x;
  final double y;
  final double width;
  final double height;

  const OcrLine(this.text, {this.x = 0, this.y = 0, this.width = 0, this.height = 0});

  @override
  String toString() => 'OcrLine($text @ $x,$y ${width}x$height)';
}

class OcrSnapshot {
  final int width;
  final int height;
  final List<OcrLine> lines;

  const OcrSnapshot({this.width = 0, this.height = 0, this.lines = const []});

  bool get isEmpty => lines.isEmpty;
}

/// 原生截屏返回的降采样 RGBA 图像（像素按行排列，每像素 4 字节）。
class CapturedImage {
  final int width;
  final int height;
  final Uint8List rgba;

  const CapturedImage({required this.width, required this.height, required this.rgba});
}

/// 从截屏文字中提取出的候选题干（可能包含整行、合并换行后的整句）。
class QuestionCandidate {
  final String text;
  const QuestionCandidate(this.text);

  @override
  String toString() => 'QuestionCandidate($text)';
}

const Set<String> _ocrNoiseLines = {
  '梦幻西游', '梦幻西游电脑版', '科举大赛', '科举会试', '科举乡试', '科举殿试',
  '会试', '乡试', '殿试', '开始答题', '开始考试', '下一题', '上一题', '提交答案',
  '提交', '离开', '取消', '确定', '关闭', '帮助', '活动时间', '剩余时间',
  '答题时间', '答题说明', '题目', '答案', '正确', '错误',
};

final RegExp _optionPrefix = RegExp(r'^[A-Da-d][.、．:：\)）]\s*');
final RegExp _pureNumbers = RegExp(r'^[\d一二三四五六七八九十百]+$');
final RegExp _questionIndex = RegExp(r'^第?[\d一二三四五六七八九十]+题?$');
final RegExp _questionEnding = RegExp(r'(的|是|哪|什么|谁|吗|呢)$');

bool _isNoiseLine(String text) {
  final norm = normalizeQuizText(text);
  if (norm.isEmpty) return true;
  if (_ocrNoiseLines.contains(norm)) return true;
  if (_pureNumbers.hasMatch(norm)) return true;
  if (_questionIndex.hasMatch(norm)) return true;
  return false;
}

double _questionScore(String text) {
  final trimmed = text.trim();
  final norm = normalizeQuizText(trimmed);
  if (norm.length < 4) return 0;
  if (_optionPrefix.hasMatch(trimmed)) return 0;
  var score = 0.0;
  if (norm.length >= 8) score += 1.0;
  if (norm.length >= 12) score += 0.5;
  if (trimmed.contains('？') || trimmed.contains('?')) score += 1.6;
  if (_questionEnding.hasMatch(trimmed)) score += 0.5;
  if (norm.length > 70) score -= 1.5;
  if (RegExp(r'(点击|按钮|人数|服务器|右键|左键)').hasMatch(trimmed)) score -= 0.8;
  return score;
}

/// 从 OCR 行中挑选最像题目的候选文本，供官方题库检索。
/// 返回值按可信度排序，最多 3 条。
List<QuestionCandidate> extractQuestionCandidates(OcrSnapshot snapshot) {
  if (snapshot.lines.isEmpty) return const [];
  final lines = [for (final line in snapshot.lines) line.text.trim()];

  final scored = <({int index, String text, double score})>[];
  for (var i = 0; i < lines.length; i++) {
    final text = lines[i];
    if (text.isEmpty || _isNoiseLine(text)) continue;
    final score = _questionScore(text);
    if (score > 0) scored.add((index: i, text: text, score: score));
  }

  if (scored.isEmpty) {
    var bestIndex = -1;
    var bestLength = 0;
    for (var i = 0; i < lines.length; i++) {
      final text = lines[i];
      if (text.isEmpty || _isNoiseLine(text) || _optionPrefix.hasMatch(text)) continue;
      final length = normalizeQuizText(text).length;
      if (length > bestLength) {
        bestLength = length;
        bestIndex = i;
      }
    }
    if (bestIndex < 0 || bestLength < 2) return const [];
    return [QuestionCandidate(lines[bestIndex])];
  }

  scored.sort((a, b) => b.score.compareTo(a.score));
  final out = <QuestionCandidate>[];
  final seen = <String>{};
  void add(String text) {
    final trimmed = text.trim();
    final norm = normalizeQuizText(trimmed);
    if (norm.length < 2) return;
    if (seen.add(norm)) out.add(QuestionCandidate(trimmed));
  }

  String? continuation(int from, int step) {
    final idx = from + step;
    if (idx < 0 || idx >= lines.length) return null;
    final text = lines[idx];
    if (text.isEmpty || _isNoiseLine(text) || _optionPrefix.hasMatch(text)) return null;
    final length = normalizeQuizText(text).length;
    if (length < 4 || length > 40) return null;
    return text;
  }

  for (final entry in scored) {
    if (out.length >= 3) break;
    final text = entry.text;
    final normLength = normalizeQuizText(text).length;
    add(text);
    if (normLength < 12) {
      final next = continuation(entry.index, 1);
      final prev = continuation(entry.index, -1);
      if (prev != null) {
        add('$prev$text');
      } else if (next != null) {
        add('$text$next');
      }
    }
  }
  return out;
}
