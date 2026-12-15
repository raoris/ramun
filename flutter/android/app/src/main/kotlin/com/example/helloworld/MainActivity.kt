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
                        "getCameraLocation" -> result.success(getCameraLocation())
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
        window.decorView.post { attachCameraGlow() }
        window.decorView.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ -> attachCameraGlow() }
        ViewCompat.setOnApplyWindowInsetsListener(window.decorView) { v, insets ->
            attachCameraGlow()
            insets
        }
    }

    override fun onResume() {
        super.onResume()
        updater.resumePendingInstall()
        window.decorView.post { attachCameraGlow() }
    }

    private fun attachCameraGlow() {
        try {
            val content = findViewById<FrameLayout>(android.R.id.content) ?: return
            if (cameraGlowView == null) {
                val glow = CameraGlowView(this)
                content.addView(
                    glow,
                    FrameLayout.LayoutParams(
                        FrameLayout.LayoutParams.MATCH_PARENT,
                        FrameLayout.LayoutParams.MATCH_PARENT
                    )
                )
                cameraGlowView = glow
            }
            val info = getCameraLocationRaw()
            val loc = IntArray(2)
            content.getLocationOnScreen(loc)
            cameraGlowView?.updateFrom(info, resources.displayMetrics.density, loc[0], loc[1], content.width, content.height)
            cameraGlowView?.bringToFront()
            if (info["supported"] != true || ((info["widthDp"] as? Number)?.toFloat() ?: 0f) <= 0f) {
                window.decorView.postDelayed({ attachCameraGlow() }, 500)
                window.decorView.postDelayed({ attachCameraGlow() }, 1500)
            }
        } catch (_: Throwable) {
        }
    }

    private fun getCameraLocationRaw(): Map<String, Any> = getCameraLocation()

    private class CameraGlowView(context: android.content.Context) : View(context) {
        private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 4f
            color = Color.parseColor("#66E6FF")
            setShadowLayer(18f, 0f, 0f, Color.parseColor("#66E6FF"))
        }
        private val ringPaint2 = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 2f
            color = Color.parseColor("#B3FFC400")
        }
        private val corePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = Color.parseColor("#2200E5FF")
        }
        private var cxPx = -1f
        private var cyPx = -1f
        private var radiusPx = 0f
        private var visibleCutout = false

        init {
            setLayerType(LAYER_TYPE_SOFTWARE, null)
            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
            isClickable = false
            isFocusable = false
        }

        fun updateFrom(info: Map<String, Any>, density: Float, hostX: Int = 0, hostY: Int = 0, hostW: Int = 0, hostH: Int = 0) {
            val w = (info["widthDp"] as? Number)?.toFloat() ?: 0f
            val h = (info["heightDp"] as? Number)?.toFloat() ?: 0f
            val l = (info["leftDp"] as? Number)?.toFloat() ?: 0f
            val t = (info["topDp"] as? Number)?.toFloat() ?: 0f
            val cxDp = (info["centerXDp"] as? Number)?.toFloat()
            val cyDp = (info["centerYDp"] as? Number)?.toFloat()
            val supported = info["supported"] == true
            visibleCutout = supported && w > 0f && h > 0f
            if (visibleCutout) {
                val centerX = ((cxDp ?: (l + w / 2f)) * density) - hostX
                val centerY = ((cyDp ?: (t + h / 2f)) * density) - hostY
                cxPx = centerX
                cyPx = centerY
                radiusPx = (maxOf(w, h) * density / 2f) + (18f * density)
            } else {
                cxPx = -1f; cyPx = -1f; radiusPx = 0f
            }
            visibility = if (visibleCutout) VISIBLE else GONE
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            if (!visibleCutout || cxPx < 0f || cyPx < 0f) return
            canvas.drawCircle(cxPx, cyPx, radiusPx, corePaint)
            canvas.drawCircle(cxPx, cyPx, radiusPx, ringPaint)
            canvas.drawCircle(cxPx, cyPx, radiusPx + 8f, ringPaint2)
        }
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

    private fun getCameraLocation(): Map<String, Any> {
        val insetsCompat = ViewCompat.getRootWindowInsets(window.decorView)
        val cutoutAny: Any? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try { windowManager.currentWindowMetrics.windowInsets.displayCutout } catch (_: Throwable) { null }
                ?: insetsCompat?.displayCutout
        } else {
            insetsCompat?.displayCutout
        }
        val cutout = cutoutAny ?: return noCutout()
        val densityValue = density()
        fun dp(px: Int): Double = px / densityValue

        val safeLeft = (cutout.javaClass.methods.firstOrNull { it.name == "getSafeInsetLeft" }?.invoke(cutout) as? Int) ?: 0
        val safeTop = (cutout.javaClass.methods.firstOrNull { it.name == "getSafeInsetTop" }?.invoke(cutout) as? Int) ?: 0
        val safeRight = (cutout.javaClass.methods.firstOrNull { it.name == "getSafeInsetRight" }?.invoke(cutout) as? Int) ?: 0
        val safeBottom = (cutout.javaClass.methods.firstOrNull { it.name == "getSafeInsetBottom" }?.invoke(cutout) as? Int) ?: 0
        val safeInsets = mapOf(
            "left" to dp(safeLeft),
            "top" to dp(safeTop),
            "right" to dp(safeRight),
            "bottom" to dp(safeBottom),
        )

        val boundsAny = cutout.javaClass.methods.firstOrNull { it.name == "getBoundingRects" }?.invoke(cutout)
        val bounds = (boundsAny as? List<*>)?.mapNotNull { it as? Rect } ?: emptyList()
        val screenWidth = resources.displayMetrics.widthPixels
        val screenHeight = resources.displayMetrics.heightPixels
        var rect: Rect? = if (bounds.isEmpty()) null else bounds.minWithOrNull(compareBy<Rect>({ r ->
            minOf(
                kotlin.math.abs(r.top.toDouble()),
                kotlin.math.abs(r.left.toDouble()),
                kotlin.math.abs((screenWidth - r.right).toDouble()),
                kotlin.math.abs((screenHeight - r.bottom).toDouble())
            )
        }, { r -> -(r.width() * r.height()) }))
        if (rect == null) {
            val w = (screenWidth * 0.08).toInt().coerceAtLeast(48)
            val h = (w * 0.6).toInt().coerceAtLeast(24)
            rect = when {
                safeTop > 0 -> Rect((screenWidth - w) / 2, safeTop / 2, (screenWidth + w) / 2, (safeTop / 2) + h)
                safeLeft > 0 -> Rect(safeLeft / 2, (screenHeight * 0.15).toInt(), (safeLeft / 2) + w, (screenHeight * 0.15).toInt() + h)
                safeRight > 0 -> Rect(screenWidth - (safeRight / 2) - w, (screenHeight * 0.15).toInt(), screenWidth - (safeRight / 2), (screenHeight * 0.15).toInt() + h)
                safeBottom > 0 -> Rect((screenWidth - w) / 2, screenHeight - safeBottom - h, (screenWidth + w) / 2, screenHeight - safeBottom)
                else -> null
            }
        }
        if (rect == null) {
            val result = noCutout().toMutableMap()
            result["safeInsetsDp"] = safeInsets
            return result
        }
        val distances = listOf(
            "top" to rect.top.toDouble(),
            "left" to rect.left.toDouble(),
            "right" to (screenWidth - rect.right).toDouble(),
            "bottom" to (screenHeight - rect.bottom).toDouble(),
        )
        val position = distances.minByOrNull { it.second }?.first ?: "none"
        return mapOf(
            "supported" to true,
            "position" to position,
            "widthPx" to rect.width(),
            "heightPx" to rect.height(),
            "leftPx" to rect.left,
            "topPx" to rect.top,
            "rightPx" to rect.right,
            "bottomPx" to rect.bottom,
            "widthDp" to dp(rect.width()),
            "heightDp" to dp(rect.height()),
            "leftDp" to dp(rect.left),
            "topDp" to dp(rect.top),
            "rightDp" to dp(rect.right),
            "bottomDp" to dp(rect.bottom),
            "centerXDp" to dp(rect.centerX()),
            "centerYDp" to dp(rect.centerY()),
            "orientation" to orientation(),
            "safeInsetsDp" to safeInsets,
        )
    }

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
