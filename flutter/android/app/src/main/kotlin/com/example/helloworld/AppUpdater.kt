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

    fun checkForUpdate(onResult: (Map<String, Any?>) -> Unit) {
        Thread {
            val result: Map<String, Any?> = try {
                val release = fetchLatestRelease()
                val latestCode = versionCodeFromTag(release.first)
                mapOf(
                    "available" to (release.second != null && latestCode > appVersion()),
                    "latestTag" to release.first,
                    "latestCode" to latestCode,
                    "currentCode" to appVersion(),
                    "releaseUrl" to RELEASES_PAGE
                )
            } catch (error: Exception) {
                mapOf("available" to false, "error" to (error.message ?: "Update check failed"))
            }
            Handler(Looper.getMainLooper()).post { onResult(result) }
        }.start()
    }

    fun downloadAndInstall(onResult: (String) -> Unit) {
        Thread {
            val status = try {
                val apk = downloadLatestIfNeeded()
                if (apk == null) {
                    "up_to_date"
                } else {
                    try {
                        promptInstall(apk)
                        "install_prompted"
                    } catch (error: Exception) {
                        "error: ${error.message ?: "Install failed"}"
                    }
                }
            } catch (error: Exception) {
                "error: ${error.message ?: "Update failed"}"
            }
            Handler(Looper.getMainLooper()).post { onResult(status) }
        }.start()
    }

    fun checkAndInstall(onResult: (String) -> Unit) {
        downloadAndInstall(onResult)
    }

    fun resumePendingInstall() {
        val path = preferences.getString(KEY_PENDING_APK, null) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !appContext.packageManager.canRequestPackageInstalls()
        ) {
            return
        }
        val apk = File(path)
        if (!apk.exists()) {
            preferences.edit().remove(KEY_PENDING_APK).apply()
            return
        }
        runCatching { promptInstall(apk) }
            .onFailure { preferences.edit().remove(KEY_PENDING_APK).apply() }
    }

    private fun downloadLatestIfNeeded(): File? {
        val release = fetchLatestRelease()
        val releaseCode = versionCodeFromTag(release.first)
        val url = release.second ?: return null
        if (releaseCode <= appVersion()) return null
        val directory = File(appContext.filesDir, APK_DIRECTORY).apply { mkdirs() }
        val apk = File(directory, APK_NAME)
        if (apk.exists() && preferences.getInt(KEY_DOWNLOADED_VERSION, 0) == releaseCode) {
            try {
                return validateApk(apk, releaseCode)
            } catch (_: Exception) {
                apk.delete()
            }
        }
        val downloaded = downloadApk(url)
        val validated = validateApk(downloaded, releaseCode)
        preferences.edit().putInt(KEY_DOWNLOADED_VERSION, releaseCode).apply()
        return validated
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
        val temp = File(directory, "$APK_NAME.tmp")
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
                temp.outputStream().use { output -> input.copyTo(output) }
            }
            if (apk.exists()) apk.delete()
            if (!temp.renameTo(apk)) {
                temp.copyTo(apk, overwrite = true)
                temp.delete()
            }
        } catch (error: Exception) {
            temp.delete()
            throw error
        } finally {
            connection.disconnect()
        }
        return apk
    }

    @Suppress("DEPRECATION")
    private fun validateApk(apk: File, expectedCode: Int): File {
        if (!apk.exists() || apk.length() == 0L) {
            throw IllegalStateException("Downloaded APK is empty")
        }
        val info = appContext.packageManager.getPackageArchiveInfo(apk.absolutePath, 0)
            ?: throw IllegalStateException("Downloaded file is not an APK")
        if (info.packageName != appContext.packageName) {
            throw IllegalStateException("Downloaded APK package does not match")
        }
        val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            info.versionCode.toLong()
        }
        if (code != expectedCode.toLong() || code <= appVersion().toLong()) {
            throw IllegalStateException("Downloaded APK is not a newer version")
        }
        return apk
    }

    private fun promptInstall(apk: File) {
        if (!apk.exists()) {
            throw IllegalStateException("Downloaded APK is missing")
        }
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
        val installIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, APK_MIME_TYPE)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            appContext.startActivity(installIntent)
        } catch (error: Exception) {
            preferences.edit().putString(KEY_PENDING_APK, apk.absolutePath).apply()
            throw error
        }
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
        const val RELEASES_PAGE = "https://github.com/raoris/ramun/releases/latest"
        const val RELEASE_APK_NAME = "app-release.apk"
        const val APK_DIRECTORY = "apks"
        const val APK_NAME = "ramun-update.apk"
        const val APK_MIME_TYPE = "application/vnd.android.package-archive"
        const val USER_AGENT = "alsefa-updater"
        const val PREFS_NAME = "alsefa_updater"
        const val KEY_DOWNLOADED_VERSION = "downloaded_version"
        const val KEY_PENDING_APK = "pending_apk"
    }
}
