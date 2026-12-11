package com.example.helloworld

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val updater by lazy { AppUpdater(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "checkForUpdate" -> updater.checkForUpdate { info -> result.success(info) }
                    "downloadAndInstall" -> updater.downloadAndInstall { status -> result.success(status) }
                    "checkAndInstall" -> updater.checkAndInstall { status -> result.success(status) }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onResume() {
        super.onResume()
        updater.resumePendingInstall()
    }

    companion object {
        private const val CHANNEL = "com.example.helloworld/updater"
    }
}
