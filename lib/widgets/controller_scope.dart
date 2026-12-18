import 'package:flutter/material.dart';

import '../state/app_controller.dart';

class ControllerScope extends InheritedNotifier<AppController> {
  const ControllerScope({super.key, required AppController controller, required super.child})
      : super(notifier: controller);

  /// Subscribes the calling widget to controller changes.
  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ControllerScope>();
    assert(scope != null, 'ControllerScope not found in widget tree');
    return scope!.notifier!;
  }

  /// Reads the controller without subscribing (for callbacks).
  static AppController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<ControllerScope>();
    assert(scope != null, 'ControllerScope not found in widget tree');
    return scope!.notifier!;
  }
}
