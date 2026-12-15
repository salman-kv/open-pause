import 'package:flutter/material.dart';

import 'core/state/app_controller.dart';
import 'features/home/home_screen.dart';
import 'features/pause/pause_screen.dart';

class OpenPauseApp extends StatefulWidget {
  const OpenPauseApp({super.key, required this.controller});
  final AppController controller;

  @override
  State<OpenPauseApp> createState() => _OpenPauseAppState();
}

class _OpenPauseAppState extends State<OpenPauseApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The user may have just come back from system Settings.
    if (state == AppLifecycleState.resumed) {
      widget.controller.refresh();
      // iOS: the Shortcuts App Intent may have just opened us to show a pause.
      widget.controller.checkPendingPause();
    }
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF3E7CB1);
    return MaterialApp(
      title: 'Open Pause',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true),
      darkTheme: ThemeData(colorSchemeSeed: seed, brightness: Brightness.dark, useMaterial3: true),
      home: HomeScreen(controller: widget.controller),
      // A pending pause (iOS) covers whatever screen is open, like the Android overlay does.
      builder: (context, child) => ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final p = widget.controller.pendingPause;
          return Stack(children: [
            child ?? const SizedBox.shrink(),
            if (p != null)
              Positioned.fill(
                child: PauseScreen(
                  key: ValueKey('pause_${p.pkg}'),
                  request: p,
                  onGoBack: () => widget.controller.finishPause(continued: false),
                  onContinue: (r) => widget.controller.finishPause(continued: true, reason: r),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
