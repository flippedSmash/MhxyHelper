import 'package:flutter/material.dart';

import '../core/jingmai_sim.dart';
import '../core/paohuan.dart';
import '../core/tool_calc.dart';
import '../core/yecha.dart';
import '../models/tools.dart';
import 'jingmai_modal.dart';
import 'paohuan_modal.dart';
import 'tool_calculator_modal.dart';
import 'yecha_modal.dart';

class ToolModal extends StatelessWidget {
  final MiniToolKind kind;
  final JingmaiData? jingmaiData;
  final PaohuanStore? paohuanStore;
  final YechaStore? yechaStore;

  const ToolModal({
    super.key,
    required this.kind,
    this.jingmaiData,
    this.paohuanStore,
    this.yechaStore,
  });

  @override
  Widget build(BuildContext context) {
    return switch (kind) {
      MiniToolKind.quiz => const SizedBox.shrink(),
      MiniToolKind.wuse => const CalculatorModal(kind: CalcKind.wuse),
      MiniToolKind.xinghui => const CalculatorModal(kind: CalcKind.xinghui),
      MiniToolKind.gem => const CalculatorModal(kind: CalcKind.gem),
      MiniToolKind.jingmai => JingmaiModal(data: jingmaiData),
      MiniToolKind.dungeon => const SizedBox.shrink(),
      MiniToolKind.paohuan => PaohuanModal(store: paohuanStore!),
      MiniToolKind.yecha => YechaModal(store: yechaStore!),
    };
  }
}
