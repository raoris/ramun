package com.example.helloworld

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.content.FileProvider
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

class AppUpdater(private val context: Context) {
    private val appContext = context.applicationContext
    private val preferences = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun checkAndInstall() {
        Thread {
            val apk = runCatching { downloadLatestIfNeeded() }.getOrNull()
            if (apk != null) {
                Handler(Looper.getMainLooper()).post { promptInstall(apk) }
            }
        }.start()
    }

    fun resumePendingInstall() {
        val path = preferences.getString(KEY_PENDING_APK, null) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !appContext.packageManager.canRequestPackageInstalls()
        ) {
            return
        }
        val apk = File(path)
        if (apk.exists()) {
            promptInstall(apk)
        } else {
            preferences.edit().remove(KEY_PENDING_APK).apply()
        }
    }

    private fun downloadLatestIfNeeded(): File? {
        val release = fetchLatestRelease()
        val releaseCode = versionCodeFromTag(release.first)
        val url = release.second ?: return null
        val lastAttempt = preferences.getInt(KEY_LAST_ATTEMPT, 0)
        if (releaseCode <= appVersion() || releaseCode <= lastAttempt) return null
        val apk = downloadApk(url)
        preferences.edit().putInt(KEY_LAST_ATTEMPT, releaseCode).apply()
        return apk
    }

    private fun fetchLatestRelease(): Pair<String, String?> {
        val connection = URL(RELEASES_URL).openConnection() as HttpURLConnection
        connection.requestMethod = "GET"
        connection.setRequestProperty("Accept", "application/vnd.github+json")
        connection.setRequestProperty("User-Agent", USER_AGENT)
        connection.connectTimeout = 15_000
        connection.readTimeout = 30_000
        try {
            if (connection.responseCode !in 200..299) {
                throw IllegalStateException("Release check failed: ${connection.responseCode}")
            }
            val body = connection.inputStream.bufferedReader().use { it.readText() }
            val json = JSONObject(body)
            val tag = json.optString("tag_name", "")
            val assets = json.optJSONArray("assets")
            var url: String? = null
            if (assets != null) {
                for (index in 0 until assets.length()) {
                    val asset = assets.optJSONObject(index) ?: continue
                    if (asset.optString("name") == RELEASE_APK_NAME) {
                        url = asset.optString("browser_download_url").ifEmpty { null }
                        break
                    }
                }
            }
            return tag to url
        } finally {
            connection.disconnect()
        }
    }

    private fun downloadApk(url: String): File {
        val directory = File(appContext.filesDir, APK_DIRECTORY).apply { mkdirs() }
        val apk = File(directory, APK_NAME)
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.requestMethod = "GET"
        connection.setRequestProperty("User-Agent", USER_AGENT)
        connection.connectTimeout = 15_000
        connection.readTimeout = 30_000
        try {
            if (connection.responseCode !in 200..299) {
                throw IllegalStateException("Download failed: ${connection.responseCode}")
            }
            connection.inputStream.use { input ->
                apk.outputStream().use { output -> input.copyTo(output) }
            }
        } finally {
            connection.disconnect()
        }
        return apk
    }

    private fun promptInstall(apk: File) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !appContext.packageManager.canRequestPackageInstalls()
        ) {
            preferences.edit().putString(KEY_PENDING_APK, apk.absolutePath).apply()
            val settingsIntent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${appContext.packageName}")
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            appContext.startActivity(settingsIntent)
            return
        }
        preferences.edit().remove(KEY_PENDING_APK).apply()
        val uri = FileProvider.getUriForFile(appContext, "${appContext.packageName}.fileprovider", apk)
        val installIntent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
            setDataAndType(uri, APK_MIME_TYPE)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        appContext.startActivity(installIntent)
    }

    @Suppress("DEPRECATION")
    private fun appVersion(): Int = appContext.packageManager
        .getPackageInfo(appContext.packageName, 0)
        .versionCode
        .toInt()

    private fun versionCodeFromTag(tag: String): Int =
        tag.trim().removePrefix("v").substringAfterLast('.').toIntOrNull() ?: 0

    companion object {
        const val RELEASES_URL = "https://api.github.com/repos/raoris/ramun/releases/latest"
        const val RELEASE_APK_NAME = "app-release.apk"
        const val APK_DIRECTORY = "apks"
        const val APK_NAME = "ramun-update.apk"
        const val APK_MIME_TYPE = "application/vnd.android.package-archive"
        const val USER_AGENT = "alsefa-updater"
        const val PREFS_NAME = "alsefa_updater"
        const val KEY_LAST_ATTEMPT = "last_update_attempt"
        const val KEY_PENDING_APK = "pending_apk"
    }
}
