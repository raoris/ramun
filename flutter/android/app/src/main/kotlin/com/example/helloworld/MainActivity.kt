package com.example.helloworld

import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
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
                        "haptic" -> {
                            val kind = call.argument<String>("kind") ?: "light"
                            haptic(kind)
                            result.success(mapOf("ok" to true, "kind" to kind))
                        }
                        "shareText" -> {
                            val text = call.argument<String>("text") ?: ""
                            val subject = call.argument<String>("subject") ?: "ALSEFA"
                            shareText(subject, text)
                            result.success(mapOf("ok" to true))
                        }
                        "canAuthenticate" -> result.success(mapOf("supported" to false, "reason" to "not_configured"))
                        "openAppSettings" -> result.success(mapOf("ok" to false))
                        else -> result.notImplemented()
                    }
                } catch (_: Throwable) {
                    result.success(if (call.method == "getCameraLocation") noCutout() else mapOf("ok" to false))
                }
            }
    }

    override fun onResume() {
        super.onResume()
        updater.resumePendingInstall()
    }

    private fun orientation(): String =
        if (resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE) "landscape" else "portrait"

    private fun density(): Double {
        val value = resources.displayMetrics.density
        return if (value <= 0f) 1.0 else value.toDouble()
    }

    private fun noCutout(): Map<String, Any> = mapOf(
        "supported" to false,
        "position" to "none",
        "widthDp" to 0.0,
        "heightDp" to 0.0,
        "leftDp" to 0.0,
        "topDp" to 0.0,
        "rightDp" to 0.0,
        "bottomDp" to 0.0,
        "widthPx" to 0,
        "heightPx" to 0,
        "orientation" to orientation(),
        "safeInsetsDp" to mapOf("left" to 0.0, "top" to 0.0, "right" to 0.0, "bottom" to 0.0),
    )

    private fun noSystemNavigation(): Map<String, Any> = mapOf(
        "edgeToEdge" to true,
        "navigationMode" to "unknown",
        "navigationBarDp" to 0.0,
        "statusBarDp" to 0.0,
        "gestureInsetDp" to 0.0,
        "safeAreaDp" to mapOf("left" to 0.0, "top" to 0.0, "right" to 0.0, "bottom" to 0.0),
        "orientation" to orientation(),
        "sdkInt" to Build.VERSION.SDK_INT,
    )

    private fun haptic(kind: String) {
        val view = window?.decorView ?: return
        val constant = when (kind.lowercase()) {
            "heavy" -> HapticFeedbackConstants.LONG_PRESS
            "medium" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) HapticFeedbackConstants.CONTEXT_CLICK else HapticFeedbackConstants.KEYBOARD_TAP
            "success" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY
            "warning" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) HapticFeedbackConstants.REJECT else HapticFeedbackConstants.LONG_PRESS
            else -> HapticFeedbackConstants.KEYBOARD_TAP
        }
        view.performHapticFeedback(constant)
    }

    private fun shareText(subject: String, text: String) {
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_SUBJECT, subject)
            putExtra(Intent.EXTRA_TEXT, text)
        }
        startActivity(Intent.createChooser(intent, "Share"))
    }

    @Suppress("DEPRECATION")
    private fun manageSystemNavigation(args: Map<String, Any?>): Map<String, Any> {
        val edgeToEdge = args["edgeToEdge"] as? Boolean ?: true
        val transparentStatus = args["transparentStatusBar"] as? Boolean ?: true
        val transparentNavigation = args["transparentNavigationBar"] as? Boolean ?: true
        val contrastEnforced = args["contrastEnforced"] as? Boolean ?: false

        if (edgeToEdge) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                window.setDecorFitsSystemWindows(false)
            } else {
                @Suppress("DEPRECATION")
                window.decorView.systemUiVisibility = window.decorView.systemUiVisibility or
                    View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                    View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                    View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
            }
        }
        if (transparentStatus) {
            @Suppress("DEPRECATION")
            window.statusBarColor = Color.TRANSPARENT
        }
        if (transparentNavigation) {
            @Suppress("DEPRECATION")
            window.navigationBarColor = Color.TRANSPARENT
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = contrastEnforced
        }

        val insets = ViewCompat.getRootWindowInsets(window.decorView)
        val densityValue = density()
        fun dp(px: Int): Double = px / densityValue
        val statusInsets = insets?.getInsets(WindowInsetsCompat.Type.statusBars())
        val navigationInsets = insets?.getInsets(WindowInsetsCompat.Type.navigationBars())
        val gestureInsets = insets?.getInsets(WindowInsetsCompat.Type.systemGestures())
        val safeInsets = insets?.getInsets(WindowInsetsCompat.Type.systemBars())
        val statusBarDp = dp(statusInsets?.top ?: 0)
        val navigationBarDp = dp(navigationInsets?.bottom ?: 0)
        val gestureInsetDp = dp(gestureInsets?.bottom ?: 0)
        val navigationMode = when {
            navigationBarDp <= 0.0 -> "gesture"
            gestureInsetDp > 0.0 && navigationBarDp <= gestureInsetDp + 8.0 -> "gesture"
            else -> "threeButton"
        }
        return mapOf(
            "edgeToEdge" to edgeToEdge,
            "navigationMode" to navigationMode,
            "navigationBarDp" to navigationBarDp,
            "statusBarDp" to statusBarDp,
            "gestureInsetDp" to gestureInsetDp,
            "safeAreaDp" to mapOf(
                "left" to dp(safeInsets?.left ?: 0),
                "top" to dp(safeInsets?.top ?: 0),
                "right" to dp(safeInsets?.right ?: 0),
                "bottom" to maxOf(navigationBarDp, gestureInsetDp),
            ),
            "orientation" to orientation(),
            "sdkInt" to Build.VERSION.SDK_INT,
        )
    }

    companion object {
        private const val CHANNEL = "com.example.helloworld/updater"
        private const val HARDWARE_CHANNEL = "com.alsefa/hardware"
    }
}
