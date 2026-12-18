import 'package:flutter/material.dart';

import '../models/script.dart';
import '../theme/tokens.dart';

enum Tone { accent, blue, amber, green }

extension ToneStyle on Tone {
  Color get fg {
    switch (this) {
      case Tone.accent:
        return T.accentDeep;
      case Tone.blue:
        return T.blue;
      case Tone.amber:
        return T.amber;
      case Tone.green:
        return T.green;
    }
  }

  Color get bg {
    switch (this) {
      case Tone.accent:
        return T.accentSoft;
      case Tone.blue:
        return T.blueSoft;
      case Tone.amber:
        return T.amberSoft;
      case Tone.green:
        return T.greenSoft;
    }
  }
}

const List<Tone> tonesByIndex = [Tone.accent, Tone.blue, Tone.amber, Tone.green];

Tone toneForIndex(int index) => tonesByIndex[index % tonesByIndex.length];

Tone toneForScript(Script script, int index) => toneForIndex(index);

IconData stepIcon(StepType type) {
  switch (type) {
    case StepType.click:
      return Icons.ads_click_rounded;
    case StepType.text:
      return Icons.text_fields_rounded;
    case StepType.key:
      return Icons.key_rounded;
    case StepType.scroll:
      return Icons.swap_vert_rounded;
  }
}

Tone stepTone(StepType type) {
  switch (type) {
    case StepType.click:
      return Tone.accent;
    case StepType.text:
      return Tone.blue;
    case StepType.key:
      return Tone.amber;
    case StepType.scroll:
      return Tone.green;
  }
}

StepType scriptPrimaryType(List<ScriptStep> steps) {
  final counts = {for (final t in StepType.values) t: 0};
  for (final s in steps) {
    counts[s.type] = counts[s.type]! + 1;
  }
  const order = [StepType.click, StepType.text, StepType.key, StepType.scroll];
  var winner = StepType.click;
  for (final type in order) {
    if (counts[type]! > counts[winner]!) winner = type;
  }
  return winner;
}
