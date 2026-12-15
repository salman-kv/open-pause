import 'package:flutter/material.dart';

import 'app.dart';
import 'core/platform/pause_platform_service.dart';
import 'core/state/app_controller.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(OpenPauseApp(controller: AppController(MethodChannelPauseService())));
}
