import 'package:flutter/material.dart';

import '../core/jingmai_sim.dart';
import '../core/tool_calc.dart';
import '../models/tools.dart';
import 'jingmai_modal.dart';
import 'tool_calculator_modal.dart';

class ToolModal extends StatelessWidget {
  final MiniToolKind kind;
  final JingmaiData? jingmaiData;

  const ToolModal({super.key, required this.kind, this.jingmaiData});

  @override
  Widget build(BuildContext context) {
    return switch (kind) {
      MiniToolKind.wuse => const CalculatorModal(kind: CalcKind.wuse),
      MiniToolKind.xinghui => const CalculatorModal(kind: CalcKind.xinghui),
      MiniToolKind.gem => const CalculatorModal(kind: CalcKind.gem),
      MiniToolKind.jingmai => JingmaiModal(data: jingmaiData),
      MiniToolKind.dungeon => const SizedBox.shrink(),
    };
  }
}
