package com.openpause.open_pause

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var plugin: PausePlatformPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        plugin = PausePlatformPlugin(
            flutterEngine.dartExecutor.binaryMessenger,
            applicationContext,
        ) { this }
    }
}
