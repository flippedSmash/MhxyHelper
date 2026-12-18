import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mhxy_helper/core/festival_quiz.dart';
import 'package:mhxy_helper/core/quiz_ocr.dart';

OcrSnapshot _snapshot(List<String> lines) => OcrSnapshot(
      width: 800,
      height: 600,
      lines: [for (final text in lines) OcrLine(text)],
    );

Uint8List _pattern(int kind, int size) {
  const palettes = [
    [(220, 40, 40), (240, 120, 40), (160, 20, 60), (250, 200, 80)],
    [(40, 180, 70), (20, 110, 90), (120, 220, 120), (30, 80, 40)],
    [(50, 80, 220), (30, 40, 150), (110, 160, 250), (200, 230, 255)],
    [(240, 200, 40), (170, 120, 20), (255, 240, 160), (90, 60, 20)],
  ];
  final palette = palettes[kind];
  final bytes = Uint8List(size * size * 4);
  final half = size ~/ 2;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final quadrant = (y < half ? 0 : 2) + (x < half ? 0 : 1);
      final color = palette[quadrant];
      final center = (x - size ~/ 2).abs() < size ~/ 7 && (y - size ~/ 2).abs() < size ~/ 7;
      final o = (y * size + x) * 4;
      if (center) {
        bytes[o] = 255 - color.$1;
        bytes[o + 1] = 255 - color.$2;
        bytes[o + 2] = 255 - color.$3;
      } else {
        bytes[o] = color.$1;
        bytes[o + 1] = color.$2;
        bytes[o + 2] = color.$3;
      }
      bytes[o + 3] = 255;
    }
  }
  return bytes;
}


Future<Uint8List> _decodeAssetIcon(String asset, int size) async {
  final data = await rootBundle.load(asset);
  final codec = await ui.instantiateImageCodec(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    targetWidth: size,
    targetHeight: size,
  );
  final frame = await codec.getNextFrame();
  final byteData = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
  frame.image.dispose();
  return Uint8List.fromList(byteData!.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes));
}

Uint8List _screenshotWithIcon(Uint8List icon, int iconSize, {int width = 320, int height = 200, int left = 130, int top = 60}) {
  final bytes = Uint8List(width * height * 4);
  for (var i = 0; i < width * height; i++) {
    bytes[i * 4] = 210;
    bytes[i * 4 + 1] = 214;
    bytes[i * 4 + 2] = 228;
    bytes[i * 4 + 3] = 255;
  }
  for (var y = 0; y < iconSize; y++) {
    for (var x = 0; x < iconSize; x++) {
      final s = (y * iconSize + x) * 4;
      final dst = ((top + y) * width + (left + x)) * 4;
      final alpha = icon[s + 3] / 255.0;
      bytes[dst] = (icon[s] * alpha + bytes[dst] * (1 - alpha)).round();
      bytes[dst + 1] = (icon[s + 1] * alpha + bytes[dst + 1] * (1 - alpha)).round();
      bytes[dst + 2] = (icon[s + 2] * alpha + bytes[dst + 2] * (1 - alpha)).round();
      bytes[dst + 3] = 255;
    }
  }
  return bytes;
}

CapturedImage _fakeScreenshot(Uint8List icon, int iconSize, {int left = 130, int top = 60}) {
  const width = 320;
  const height = 200;
  final bytes = Uint8List(width * height * 4);
  for (var i = 0; i < width * height; i++) {
    bytes[i * 4] = 210;
    bytes[i * 4 + 1] = 214;
    bytes[i * 4 + 2] = 228;
    bytes[i * 4 + 3] = 255;
  }
  for (var y = 0; y < iconSize; y++) {
    for (var x = 0; x < iconSize; x++) {
      final s = (y * iconSize + x) * 4;
      final dst = ((top + y) * width + (left + x)) * 4;
      bytes[dst] = icon[s];
      bytes[dst + 1] = icon[s + 1];
      bytes[dst + 2] = icon[s + 2];
      bytes[dst + 3] = icon[s + 3];
    }
  }
  return CapturedImage(width: width, height: height, rgba: bytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('built-in festival banks load from official assets', () async {
    final service = FestivalQuizService();
    final yuanxiao = await service.loadYuanxiao();
    final xueba = await service.loadXueba();
    final skills = await service.loadTeacherSkills();
    expect(yuanxiao, hasLength(383));
    expect(xueba, hasLength(574));
    expect(skills, hasLength(320));
    expect(yuanxiao.first.question, '中国古代的“上元节”指的是哪个节日');
    expect(yuanxiao.first.correctAnswer, '元宵节');

    final yuanxiaoSummary = await service.loadBank(QuizBank.yuanxiao);
    expect(yuanxiaoSummary.questionCount, 383);
    final teacherSummary = await service.loadBank(QuizBank.teacher);
    expect(teacherSummary.questionCount, 574);
    expect(teacherSummary.skillCount, 320);
  });

  test('yuanxiao bank matches exact and prefixed questions', () async {
    final service = FestivalQuizService();
    final result = await service.resolve(
      QuizBank.yuanxiao,
      _snapshot(['元宵灯谜', '连答模式', '灯谜：中国古代的“上元节”指的是哪个节日']),
    );
    expect(result.hasAnswer, isTrue);
    expect(result.hit!.question.correctAnswer, '元宵节');
    expect(result.hit!.direct, isTrue);

    final bank = await service.loadYuanxiao();
    final shortItem = bank.firstWhere((q) => q.question == '陶渊明号');
    final shortResult = await service.resolve(
      QuizBank.yuanxiao,
      _snapshot(['连答模式', '陶渊明号']),
    );
    expect(shortResult.hasAnswer, isTrue);
    expect(shortResult.hit!.question.correctAnswer, shortItem.correctAnswer);
  });

  test('yuanxiao bank tolerates OCR typos and ignores noise', () async {
    final service = FestivalQuizService();
    final noisy = await service.resolve(
      QuizBank.yuanxiao,
      _snapshot(['查询图鉴', '离开答题', '连答模式']),
    );
    expect(noisy.hasAnswer, isFalse);

    final typo = await service.resolve(
      QuizBank.yuanxiao,
      _snapshot(['连答模式', '中国古代的“上元节”指的是哪个节曰']),
    );
    expect(typo.hasAnswer, isTrue);
    expect(typo.hit!.question.correctAnswer, '元宵节');
  });

  test('teacher xueba bank answers true and false statements', () async {
    final service = FestivalQuizService();
    final right = await service.resolve(
      QuizBank.teacher,
      _snapshot(['谁是学霸', '连答模式', '成语昙花一现原本出自佛经？']),
    );
    expect(right.hasAnswer, isTrue);
    expect(right.hit!.question.correctAnswer, '√');

    final wrong = await service.resolve(
      QuizBank.teacher,
      _snapshot(['谁是学霸', '连答模式', '成语昙花一现原本出自诗经？']),
    );
    expect(wrong.hasAnswer, isTrue);
    expect(wrong.hit!.question.correctAnswer, '×');
  });

  test('teacher options extract skill names including duplicate skill names', () async {
    final service = FestivalQuizService();
    final skills = await service.loadTeacherSkills();
    final snapshot = OcrSnapshot(
      width: 800,
      height: 600,
      lines: const [
        OcrLine('请指出下图中所对应的技能或法术名称:', x: 0.38, y: 0.3, width: 0.3, height: 0.04),
        OcrLine('连答模式'),
        OcrLine('A 龙吟'),
        OcrLine('B 活血'),
        OcrLine('C 巨岩破'),
        OcrLine('D 莲步轻舞'),
      ],
    );
    final options = extractTeacherOptions(snapshot, skills);
    expect(options.map((o) => o.skills.first.name).toList(), ['龙吟', '活血', '巨岩破', '莲步轻舞']);

    final duplicate = extractTeacherOptions(_snapshot(['破釜沉舟']), skills);
    expect(duplicate, hasLength(1));
    expect(duplicate.first.skills, hasLength(2));
    expect(
      duplicate.first.skills.map((s) => s.category).toSet(),
      {'坐骑技能', '大唐官府'},
    );
  });

  test('teacher icon matching ranks the visual template on the prompt side', () {
    const names = ['龙吟', '活血', '巨岩破', '莲步轻舞'];
    final assets = [for (var i = 0; i < names.length; i++) 'test/$i.png'];
    final templates = <String, IconTemplate>{};
    for (var i = 0; i < names.length; i++) {
      final rgba = _pattern(i, teacherIconGrid);
      final template = buildIconTemplate(assets[i], rgba, teacherIconGrid, teacherIconGrid);
      expect(template, isNotNull);
      templates[assets[i]] = template!;
    }
    final options = [
      for (var i = 0; i < names.length; i++)
        TeacherOption(
          text: names[i],
          skills: [TeacherSkill(name: names[i], category: '门派', asset: assets[i])],
          line: OcrLine(names[i], x: 0.48, y: 0.66, width: 0.12, height: 0.05),
        ),
    ];
    final screenshot = _fakeScreenshot(_pattern(2, 42), 42);
    const prompt = OcrLine('请指出下图中所对应的技能或法术名称:', x: 190 / 320, y: 80 / 200, width: 0.375, height: 14 / 200);

    final match = rankTeacherIcon(
      image: screenshot,
      options: options,
      prompt: prompt,
      templates: templates,
    );
    expect(match, isNotNull);
    expect(match!.skill.name, '巨岩破');
    expect(match.score, greaterThan(0.75));
    expect(match.margin, greaterThan(0.2));

    final fallback = rankTeacherIcon(
      image: screenshot,
      options: options,
      prompt: null,
      anchor: const OcrLine('龙吟', x: 180 / 320, y: 140 / 200, width: 0.12, height: 0.06),
      templates: templates,
    );
    expect(fallback, isNotNull);
    expect(fallback!.skill.name, '巨岩破');
  });
  test('teacher icon matching resolves the real bundled icon from a captured screenshot', () async {
    final rgba = await _decodeAssetIcon('assets/quiz/teacher/204.png', 42);
    final image = CapturedImage(
      width: 320,
      height: 200,
      rgba: _screenshotWithIcon(rgba, 42),
    );
    const snapshot = OcrSnapshot(
      width: 320,
      height: 200,
      lines: [
        OcrLine('连答模式', x: 0.05, y: 0.02, width: 0.12, height: 0.05),
        OcrLine('请指出下图中所对应的技能或法术名称:', x: 190 / 320, y: 80 / 200, width: 120 / 320, height: 14 / 200),
        OcrLine('龙吟', x: 0.48, y: 0.68, width: 0.12, height: 0.06),
        OcrLine('活血', x: 0.65, y: 0.68, width: 0.12, height: 0.06),
        OcrLine('巨岩破', x: 0.48, y: 0.82, width: 0.12, height: 0.06),
        OcrLine('莲步轻舞', x: 0.65, y: 0.82, width: 0.12, height: 0.06),
      ],
    );
    final service = FestivalQuizService();
    final result = await service.resolve(QuizBank.teacher, snapshot, image: image);
    expect(result.hasAnswer, isTrue);
    expect(result.hit!.question.correctAnswer, '巨岩破');
    expect(result.hit!.question.category, '普陀山');
    expect(result.iconAsset, 'assets/quiz/teacher/204.png');
    expect(result.recognized, '龙吟 / 活血 / 巨岩破 / 莲步轻舞');
    expect(result.matchNote, contains('图标识别匹配'));
  });

  test('teacher options without image explain that the screenshot is missing', () async {
    final service = FestivalQuizService();
    final snapshot = OcrSnapshot(
      width: 800,
      height: 600,
      lines: const [
        OcrLine('请指出下图中所对应的技能或法术名称:', x: 0.38, y: 0.3, width: 0.3, height: 0.04),
        OcrLine('龙吟'),
        OcrLine('活血'),
        OcrLine('巨岩破'),
        OcrLine('莲步轻舞'),
      ],
    );
    final result = await service.resolve(QuizBank.teacher, snapshot);
    expect(result.hasAnswer, isFalse);
    expect(result.notice, '已识别到选项，但未获取到截屏图像，无法确认题目图标对应的答案。');
    expect(result.recognized, '龙吟 / 活血 / 巨岩破 / 莲步轻舞');
  });

}
