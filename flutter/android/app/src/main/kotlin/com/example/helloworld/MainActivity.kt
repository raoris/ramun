package com.example.helloworld

import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.os.Build
import android.view.View
import android.widget.FrameLayout
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val updater by lazy { AppUpdater(this) }
    private var cameraGlowView: CameraGlowView? = null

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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HARDWARE_CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "getCameraLocation" -> result.success(noCutout())
                        "manageSystemNavigation" -> {
                            val args = (call.arguments as? Map<*, *>)
                                ?.entries
                                ?.associate { it.key.toString() to it.value }
                                ?: emptyMap()
                            result.success(manageSystemNavigation(args))
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Throwable) {
                    result.success(if (call.method == "getCameraLocation") noCutout() else noSystemNavigation())
                }
            }
    }

    override fun onResume() {
        super.onResume()
        updater.resumePendingInstall()
        window.decorView.post { attachCameraGlow() }
    }


    companion object {
        private const val CHANNEL = "com.example.helloworld/updater"
        private const val HARDWARE_CHANNEL = "com.alsefa/hardware"
    }
}
