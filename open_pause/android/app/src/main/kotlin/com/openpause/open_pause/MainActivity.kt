package com.openpause.open_pause

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var plugin: PausePlatformPlugin? = null
    private val handler = Handler(Looper.getMainLooper())

    // Pressing Back on the last screen of an app only moves it to the background on Android 12+,
    // so the Flutter engine (about 100+ MB with its Dart threads) would stay alive for as long as
    // the protection service runs. The watcher is native and keeps running without it, so close
    // this screen a while after it leaves the foreground. Coming back starts a fresh UI; all
    // settings are stored natively. The delay lets someone visit system Settings to grant a
    // permission and return to the same screen.
    private val closeWhenIdle = Runnable { if (!isFinishing) finish() }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        plugin = PausePlatformPlugin(
            flutterEngine.dartExecutor.binaryMessenger,
            applicationContext,
        ) { this }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        if (plugin?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onStart() {
        super.onStart()
        handler.removeCallbacks(closeWhenIdle)
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations) handler.postDelayed(closeWhenIdle, CLOSE_AFTER_MS)
    }

    override fun onDestroy() {
        handler.removeCallbacks(closeWhenIdle)
        super.onDestroy()
    }

    private companion object {
        const val CLOSE_AFTER_MS = 45_000L
    }
}
