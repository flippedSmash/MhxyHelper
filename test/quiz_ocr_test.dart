import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/quiz_ocr.dart';

OcrSnapshot _snap(List<String> lines) => OcrSnapshot(
      width: 1280,
      height: 720,
      lines: [
        for (var i = 0; i < lines.length; i++) OcrLine(lines[i], y: 0.08 + i * 0.08),
      ],
    );

void main() {
  test('extracts the question line and filters game UI noise', () {
    final candidates = extractQuestionCandidates(_snap([
      '梦幻西游',
      '科举会试',
      '第 1 题',
      '剩余时间 28:30',
      '被称为“七绝圣手”的唐代诗人是？',
      'A. 王昌龄',
      'B. 苏轼',
      'C. 杜甫',
      'D. 王维',
    ]));
    expect(candidates, isNotEmpty);
    expect(candidates.first.text, '被称为“七绝圣手”的唐代诗人是？');
    expect(candidates.any((c) => c.text.startsWith('A.')), isFalse);
  });

  test('merges wrapped question lines into a full-sentence candidate', () {
    final candidates = extractQuestionCandidates(_snap([
      '梦幻西游',
      '被称为“七绝圣手”的',
      '唐代诗人是？',
      '王昌龄　苏轼　杜甫　王维',
    ]));
    final texts = candidates.map((c) => c.text).toList();
    expect(texts, contains('被称为“七绝圣手”的唐代诗人是？'));
    expect(texts, contains('唐代诗人是？'));
    expect(texts.first, '唐代诗人是？');
  });

  test('prefers a follow-up line over a leading line when joining', () {
    final candidates = extractQuestionCandidates(_snap([
      '古诗名句“空山不见人”',
      '的下一句是？',
    ]));
    final texts = candidates.map((c) => c.text).toList();
    expect(texts, contains('古诗名句“空山不见人”的下一句是？'));
  });

  test('returns empty for empty or noise-only snapshots', () {
    expect(extractQuestionCandidates(const OcrSnapshot()), isEmpty);
    expect(
      extractQuestionCandidates(_snap(['梦幻西游', '科举会试', '第 2 题', '12:30', '确定', '取消'])),
      isEmpty,
    );
  });

  test('falls back to the longest non-noise line when nothing looks like a question', () {
    final candidates = extractQuestionCandidates(_snap([
      '梦幻西游',
      '科举会试',
      '不知所云的短句内容',
    ]));
    expect(candidates, hasLength(1));
    expect(candidates.single.text, '不知所云的短句内容');
  });
}
