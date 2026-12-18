import 'package:flutter/foundation.dart';

/// 一道科举会试题，字段与梦幻西游官方题库接口一致。
/// `answers.first` 为正确答案，其余为干扰项。
@immutable
class QuizQuestion {
  final String question;
  final List<String> answers;
  final String category;

  const QuizQuestion({
    required this.question,
    required this.answers,
    this.category = '',
  });

  String get correctAnswer => answers.isEmpty ? '' : answers.first;
  List<String> get options => answers;

  factory QuizQuestion.fromJson(Map<String, dynamic> json) {
    final rawAnswers = json['answers'];
    final answers = <String>[
      if (rawAnswers is List)
        for (final a in rawAnswers)
          if (a != null) '$a'.trim(),
    ].where((a) => a.isNotEmpty).toList(growable: false);
    return QuizQuestion(
      question: (json['question'] ?? '').toString().trim(),
      answers: answers,
      category: (json['category'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toJson() => {
        'question': question,
        'answers': answers,
        'category': category,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuizQuestion &&
          other.question == question &&
          other.category == category &&
          listEquals(other.answers, answers);

  @override
  int get hashCode => Object.hash(question, category, Object.hashAll(answers));
}

/// 官方题库的九个分类（与 https://xyq.163.com/tools/tk.html 保持一致）。
const List<String> quizChannels = [
  '游戏小知识',
  '古代常识',
  '历史知识',
  '佛道礼仪',
  '音律棋牌',
  '茶酒中药',
  '古代工艺',
  '书画艺术',
  '诗词对联',
];
