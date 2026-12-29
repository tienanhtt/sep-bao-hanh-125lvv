package com.cps.sepwarranty.data.remote

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

data class AppUpdateInfo(
    val currentVersion: String,
    val latestVersion: String,
    val hasUpdate: Boolean,
    val noReleaseYet: Boolean = false,
    val releaseNotes: String = "",
    val apkName: String = "",
    val apkUrl: String = "",
    val apkSizeBytes: Long = 0L,
    val releasePageUrl: String = "https://github.com/tienanhtt/sep-bao-hanh-125lvv/releases",
    val error: String? = null
)

object AppUpdateChecker {
    private const val REPO = "tienanhtt/sep-bao-hanh-125lvv"
    private const val LATEST_API = "https://api.github.com/repos/$REPO/releases/latest"
    private const val RELEASES_PAGE = "https://github.com/$REPO/releases"

    fun parseSemver(raw: String): Triple<Int, Int, Int>? {
        val core = raw.trim().trimStart('v', 'V').substringBefore('-').substringBefore('+')
        val parts = core.split('.').mapNotNull { it.toIntOrNull() }
        return when (parts.size) {
            3 -> Triple(parts[0], parts[1], parts[2])
            2 -> Triple(parts[0], parts[1], 0)
            else -> null
        }
    }

    fun isNewer(current: String, latest: String): Boolean {
        val c = parseSemver(current) ?: return false
        val l = parseSemver(latest) ?: return false
        if (l.first != c.first) return l.first > c.first
        if (l.second != c.second) return l.second > c.second
        return l.third > c.third
    }

    private fun isAllowedDownloadUrl(url: String): Boolean =
        url.startsWith("https://github.com/$REPO/") ||
            url.startsWith("https://objects.githubusercontent.com/") ||
            url.startsWith("https://release-assets.githubusercontent.com/")

    suspend fun checkLatestRelease(currentVersion: String): AppUpdateInfo = withContext(Dispatchers.IO) {
        try {
            val conn = (URL(LATEST_API).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 10_000
                readTimeout = 12_000
                setRequestProperty("User-Agent", "SEP-BaoHanh-Android/$currentVersion")
                setRequestProperty("Accept", "application/vnd.github+json")
            }
            try {
                val code = conn.responseCode
                if (code == 404) {
                    return@withContext AppUpdateInfo(
                        currentVersion = currentVersion,
                        latestVersion = currentVersion,
                        hasUpdate = false,
                        noReleaseYet = true
                    )
                }
                if (code !in 200..299) {
                    return@withContext AppUpdateInfo(
                        currentVersion = currentVersion,
                        latestVersion = currentVersion,
                        hasUpdate = false,
                        error = "GitHub trả lỗi HTTP $code"
                    )
                }
                val raw = conn.inputStream.bufferedReader().use { it.readText() }
                val json = JSONObject(raw)
                val tag = json.optString("tag_name", "").trim()
                val latest = tag.trimStart('v', 'V').ifBlank { currentVersion }
                val notes = json.optString("body", "").trim()
                val htmlUrl = json.optString("html_url", RELEASES_PAGE).ifBlank { RELEASES_PAGE }
                val assets = json.optJSONArray("assets")

                var apkName = ""
                var apkUrl = ""
                var apkSize = 0L
                if (assets != null) {
                    for (i in 0 until assets.length()) {
                        val a = assets.optJSONObject(i) ?: continue
                        val name = a.optString("name", "")
                        val dl = a.optString("browser_download_url", "")
                        if (name.endsWith(".apk", ignoreCase = true) && isAllowedDownloadUrl(dl)) {
                            apkName = name
                            apkUrl = dl
                            apkSize = a.optLong("size", 0L)
                            break
                        }
                    }
                }
                val newer = isNewer(currentVersion, latest)
                AppUpdateInfo(
                    currentVersion = currentVersion,
                    latestVersion = latest,
                    hasUpdate = newer && apkUrl.isNotBlank(),
                    releaseNotes = notes,
                    apkName = apkName,
                    apkUrl = apkUrl,
                    apkSizeBytes = apkSize,
                    releasePageUrl = htmlUrl
                )
            } finally {
                conn.disconnect()
            }
        } catch (e: Exception) {
            AppUpdateInfo(
                currentVersion = currentVersion,
                latestVersion = currentVersion,
                hasUpdate = false,
                error = "Không kết nối được GitHub: ${e.message ?: "Lỗi mạng"}"
            )
        }
    }
}
