import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'core/state/app_controller.dart';
import 'core/theme/palette.dart';
import 'features/home/home_screen.dart';
import 'features/pause/pause_screen.dart';
import 'features/permissions/permission_setup_screen.dart';

class OpenPauseApp extends StatefulWidget {
  const OpenPauseApp({super.key, required this.controller});
  final AppController controller;

  @override
  State<OpenPauseApp> createState() => _OpenPauseAppState();
}

class _OpenPauseAppState extends State<OpenPauseApp>
    with WidgetsBindingObserver {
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
    // Rebuild the whole app when the user changes theme, accent or pause colours.
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _app(),
    );
  }

  Widget _app() {
    final cfg = widget.controller.config;
    final seed = Color((cfg?.accentColor ?? 0xFFCFCBF2) | 0xFF000000);
    final palette = PausePalette.from(
      accent: cfg?.accentColor ?? 0xFFCFCBF2,
      background: cfg?.pauseBackground ?? 'black',
      image: cfg?.backgroundImage ?? '',
      dim: cfg?.imageDim ?? 55,
      blur: cfg?.imageBlur ?? true,
      fit: cfg?.imageFit ?? 'fill',
      zoom: cfg?.imageZoom ?? 100,
      panX: cfg?.imageX ?? 0,
      panY: cfg?.imageY ?? 0,
    );
    final options = PauseOptions.fromConfig(cfg);
    return MaterialApp(
      title: 'Open Pause',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(seed, Brightness.light),
      darkTheme: buildTheme(seed, Brightness.dark),
      themeMode: themeModeFrom(cfg?.themeMode ?? 'dark'),
      home: _SetupGate(controller: widget.controller),
      // A pending pause (iOS) covers whatever screen is open, like the Android overlay does.
      builder: (context, child) => ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final p = widget.controller.pendingPause;
          return Stack(
            children: [
              child ?? const SizedBox.shrink(),
              if (p != null)
                Positioned.fill(
                  child: PauseScreen(
                    key: ValueKey('pause_${p.pkg}'),
                    request: p,
                    palette: palette,
                    options: options,
                    onGoBack: () =>
                        widget.controller.finishPause(continued: false),
                    onContinue: (r) => widget.controller.finishPause(
                      continued: true,
                      reason: r,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Decides what the user sees first. On Android, until both required permissions are on, the only
/// screen is the setup guide: nothing else in the app can work without them. Once they are
/// on, the user taps Continue (after the battery reminder) and lands on the home screen. If a
/// permission is removed later, the guide comes back.
class _SetupGate extends StatefulWidget {
  const _SetupGate({required this.controller});
  final AppController controller;

  @override
  State<_SetupGate> createState() => _SetupGateState();
}

class _SetupGateState extends State<_SetupGate> {
  bool _inSetup = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final p = c.permissions;
        if (defaultTargetPlatform == TargetPlatform.android) {
          // Still reading the first answer: show an empty black screen (matches the splash).
          if (p == null && c.error == null) return const Scaffold();
          if (p != null && !p.requiredGranted) _inSetup = true;
          if (_inSetup) {
            return PermissionSetupScreen(
              controller: c,
              onDone: () => setState(() => _inSetup = false),
            );
          }
        }
        return HomeScreen(controller: c);
      },
    );
  }
}
