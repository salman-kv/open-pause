import 'package:flutter/material.dart';

import 'app.dart';
import 'core/platform/pause_platform_service.dart';
import 'core/state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AppController(MethodChannelPauseService());
  // Read the saved settings before the first frame so the app opens in the user's own theme
  // and accent colour instead of flashing the default look first (the call takes a few ms).
  await controller.refresh();
  runApp(OpenPauseApp(controller: controller));
}
