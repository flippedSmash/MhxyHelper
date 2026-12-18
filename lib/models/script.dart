enum StepType { click, text, key, scroll }

enum ClickButton { left, right, double_ }

enum ScrollDirection { up, down }

const Object _unset = Object();

class ScriptStep {
  final String id;
  final StepType type;
  final int waitMs;
  final int x;
  final int y;
  final ClickButton button;
  final String text;
  final String key;
  final ScrollDirection direction;
  final int amount;

  const ScriptStep({
    required this.id,
    required this.type,
    this.waitMs = 0,
    this.x = 0,
    this.y = 0,
    this.button = ClickButton.left,
    this.text = '',
    this.key = '',
    this.direction = ScrollDirection.down,
    this.amount = 1,
  });

  ScriptStep copyWith({
    String? id,
    StepType? type,
    int? waitMs,
    int? x,
    int? y,
    ClickButton? button,
    String? text,
    String? key,
    ScrollDirection? direction,
    int? amount,
  }) {
    return ScriptStep(
      id: id ?? this.id,
      type: type ?? this.type,
      waitMs: waitMs ?? this.waitMs,
      x: x ?? this.x,
      y: y ?? this.y,
      button: button ?? this.button,
      text: text ?? this.text,
      key: key ?? this.key,
      direction: direction ?? this.direction,
      amount: amount ?? this.amount,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{'id': id, 'type': type.name, 'waitMs': waitMs};
    switch (type) {
      case StepType.click:
        map['x'] = x;
        map['y'] = y;
        map['button'] = button.name == 'double_' ? 'double' : button.name;
      case StepType.text:
        map['text'] = text;
      case StepType.key:
        map['key'] = key;
      case StepType.scroll:
        map['direction'] = direction.name;
        map['amount'] = amount;
    }
    return map;
  }

  /// Payload written into exported `.mhxy.json` files (ids omitted).
  Map<String, dynamic> toExportJson() {
    final map = toJson()..remove('id');
    return map;
  }

  factory ScriptStep.fromJson(Map<String, dynamic> json) {
    final rawButton = json['button'] as String? ?? 'left';
    final rawDirection = json['direction'] as String? ?? 'down';
    return ScriptStep(
      id: json['id'] as String? ?? '',
      type: StepType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => StepType.click,
      ),
      waitMs: (json['waitMs'] as num?)?.round() ?? 0,
      x: (json['x'] as num?)?.round() ?? 0,
      y: (json['y'] as num?)?.round() ?? 0,
      button: rawButton == 'double'
          ? ClickButton.double_
          : ClickButton.values.firstWhere(
              (b) => b.name == rawButton,
              orElse: () => ClickButton.left,
            ),
      text: json['text'] as String? ?? '',
      key: json['key'] as String? ?? '',
      direction: rawDirection == 'up' ? ScrollDirection.up : ScrollDirection.down,
      amount: (json['amount'] as num?)?.round() ?? 1,
    );
  }
}

class Script {
  final String id;
  final String name;
  final String description;
  final String fileName;
  final List<ScriptStep> steps;
  final String? shortcut;
  final int createdAt;
  final int updatedAt;
  final int? lastRunAt;
  final int runCount;
  final bool sample;

  const Script({
    required this.id,
    required this.name,
    required this.description,
    required this.fileName,
    required this.steps,
    this.shortcut,
    required this.createdAt,
    required this.updatedAt,
    this.lastRunAt,
    this.runCount = 0,
    this.sample = false,
  });

  Script copyWith({
    String? id,
    String? name,
    String? description,
    String? fileName,
    List<ScriptStep>? steps,
    Object? shortcut = _unset,
    int? createdAt,
    int? updatedAt,
    Object? lastRunAt = _unset,
    int? runCount,
    bool? sample,
  }) {
    return Script(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      fileName: fileName ?? this.fileName,
      steps: steps ?? this.steps,
      shortcut: identical(shortcut, _unset) ? this.shortcut : shortcut as String?,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastRunAt: identical(lastRunAt, _unset) ? this.lastRunAt : lastRunAt as int?,
      runCount: runCount ?? this.runCount,
      sample: sample ?? this.sample,
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'id': id,
      'name': name,
      'description': description,
      'fileName': fileName,
      'steps': steps.map((s) => s.toJson()).toList(),
      'shortcut': shortcut,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'runCount': runCount,
      'sample': sample,
    };
    if (lastRunAt != null) map['lastRunAt'] = lastRunAt;
    return map;
  }

  factory Script.fromJson(Map<String, dynamic> json) {
    final rawSteps = json['steps'] as List<dynamic>? ?? const [];
    return Script(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '未命名脚本',
      description: json['description'] as String? ?? '',
      fileName: json['fileName'] as String? ?? 'script.mhxy.json',
      steps: rawSteps
          .whereType<Map>()
          .map((s) => ScriptStep.fromJson(Map<String, dynamic>.from(s)))
          .toList(),
      shortcut: json['shortcut'] as String?,
      createdAt: (json['createdAt'] as num?)?.round() ?? 0,
      updatedAt: (json['updatedAt'] as num?)?.round() ?? 0,
      lastRunAt: (json['lastRunAt'] as num?)?.round(),
      runCount: (json['runCount'] as num?)?.round() ?? 0,
      sample: json['sample'] == true,
    );
  }
}
