import 'package:flutter/material.dart';

import 'state/app_controller.dart';
import 'theme/tokens.dart';
import 'widgets/chrome.dart';
import 'widgets/controller_scope.dart';

class MhxyApp extends StatefulWidget {
  const MhxyApp({super.key});

  @override
  State<MhxyApp> createState() => _MhxyAppState();
}

class _MhxyAppState extends State<MhxyApp> {
  late final AppController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AppController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ControllerScope(
      controller: _controller,
      child: MaterialApp(
        title: 'MhxyHelper',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        scrollBehavior: const NoScrollbarBehavior(),
        home: const DesktopHost(),
      ),
    );
  }
}
