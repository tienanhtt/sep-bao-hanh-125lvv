class FirestoreSyncClient {
    private val json = Json { ignoreUnknownKeys = true; coerceInputValues = true }

    suspend fun fetchLatestSnapshot(config: FirebaseSyncConfig): Result<RemoteSnapshotResult> =
        requestRemoteSyncAndFetch(config, "").map { it.first }

    suspend fun requestRemoteSyncAndFetch(config: FirebaseSyncConfig, mode: String = "SYNC_SEP"):
        Result<Pair<RemoteSnapshotResult, Boolean>> = withContext(Dispatchers.IO) {
        runCatching {
            val defaults = com.cps.sepwarranty.BuildConfig.FIREBASE_SYNC_PASSWORD
            val useDefaults = defaults.isNotBlank()
            val profile = if (useDefaults) FirebaseSyncConfig(
                projectId = com.cps.sepwarranty.BuildConfig.FIREBASE_PROJECT_ID,
                webApiKey = com.cps.sepwarranty.BuildConfig.FIREBASE_WEB_API_KEY,
                syncEmail = com.cps.sepwarranty.BuildConfig.FIREBASE_SYNC_EMAIL,
                syncPassword = defaults,
                shopDocId = com.cps.sepwarranty.BuildConfig.SHOP_DOC_ID
            ) else config
            require(profile.isConfigured) { "Chưa cấu hình Firebase Project ID hoặc Web API Key trong Cài đặt." }
            require(profile.syncEmail.isNotBlank() && profile.syncPassword.isNotBlank()) {
                "Vào Cài đặt, nhập mật khẩu đồng bộ Firebase rồi chọn Lưu & Đồng bộ."
            }
            require(mode in setOf("", "SYNC_SEP", "CHECK_STOCK", "RUN_WORK_CHECK", "RUN_COURSES_CHECK"))
            val key = profile.webApiKey.trim()
            val project = profile.projectId.trim()
            val shop = profile.shopDocId.trim()
            require(listOf(key, project, shop).all { it.matches(Regex("[a-zA-Z0-9_.-]+")) }) { "Sai cấu hình Firebase" }
            val auth = org.json.JSONObject().put("email",profile.syncEmail.trim())
                .put("password",profile.syncPassword).put("returnSecureToken",true)
            val token = request("Firebase Auth", "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$key",
                "POST", "", auth).optString("idToken")
            check(token.isNotBlank()) { "Firebase Auth không trả về phiên đăng nhập" }
            val base = "https://firestore.googleapis.com/v1/projects/$project/databases/(default)/documents"
            val completed = mode.isNotEmpty() && remote("$base/sync_requests/$shop", token, mode)
            val fields = request("Đọc phiếu", "$base/shops/$shop", "GET", token).getJSONObject("fields")
            fun value(name: String) = fields.optJSONObject(name)?.optString("stringValue").orEmpty()
            val at = value("updatedAt")
            val orders = fields.optJSONObject("ordersJson")?.getString("stringValue") ?: error("Thiếu danh sách phiếu")
            val dtos = json.decodeFromString<List<SyncedOrderDto>>(orders.ifBlank { "[]" })
            RemoteSnapshotResult(at,value("shiftLabel"),dtos.map { it.toDomain(at) }) to completed
        }
    }

    private suspend fun remote(url: String, token: String, mode: String): Boolean {
        val stamp = System.currentTimeMillis().toString()
        fun field(type: String, value: String) = org.json.JSONObject().put(type, value)
        val fields = org.json.JSONObject().put("requestedAt",field("integerValue",stamp))
            .put("mode",field("stringValue",mode)).put("status",field("stringValue","PENDING"))
            .put("handledAt",field("integerValue","0"))
        request("Gửi lệnh PC",url,"PATCH",token,org.json.JSONObject().put("fields",fields))
        val start = android.os.SystemClock.elapsedRealtime()
        val limit = if (mode == "SYNC_SEP") 60000L else 95000L
        while (android.os.SystemClock.elapsedRealtime() - start < limit) {
            kotlinx.coroutines.delay(2500)
            val reply = request("Đọc trạng thái PC",url,"GET",token).getJSONObject("fields")
            check(reply.getJSONObject("requestedAt").getString("integerValue") == stamp &&
                reply.getJSONObject("mode").getString("stringValue") == mode) { "Lệnh đã bị thay thế trên PC" }
            when (reply.getJSONObject("status").getString("stringValue")) {
                "DONE" -> return true
                "ERROR" -> error("PC báo lỗi khi chạy $mode")
                "PENDING" -> if (android.os.SystemClock.elapsedRealtime() - start >= 18000) return false
            }
        }
        return false
    }

    private fun request(stage: String, url: String, verb: String, token: String,
                        payload: org.json.JSONObject? = null): org.json.JSONObject {
        val connection = URL(url).openConnection() as javax.net.ssl.HttpsURLConnection
        try {
            connection.apply {
                requestMethod = verb
                connectTimeout = 15000
                readTimeout = 20000
                instanceFollowRedirects = false
                useCaches = false
                setRequestProperty("Accept","application/json")
                if (token.isNotBlank()) setRequestProperty("Authorization","Bearer $token")
                if (payload != null) {
                    doOutput = true
                    setRequestProperty("Content-Type","application/json; charset=utf-8")
                    outputStream.use { it.write(payload.toString().toByteArray(Charsets.UTF_8)) }
                }
            }
            val code = connection.responseCode
            if (code !in 200..299) {
                val msg = connection.errorStream?.bufferedReader()?.use { it.readText() }.orEmpty()
                val reason = when {
                    "INVALID_LOGIN_CREDENTIALS" in msg || "INVALID_PASSWORD" in msg || "EMAIL_NOT_FOUND" in msg -> "Tài khoản không khớp"
                    "USER_DISABLED" in msg -> "Tài khoản bị khóa"
                    "TOO_MANY_ATTEMPTS" in msg || code == 429 -> "Thử lại sau"
                    "API_KEY_INVALID" in msg -> "Sai cấu hình dự án"
                    code == 403 -> "Bị từ chối quyền truy cập"
                    else -> "Yêu cầu thất bại"
                }
                error("$stage ($code) – $reason")
            }
            return connection.inputStream.bufferedReader().use { org.json.JSONObject(it.readText()) }
        } catch (e: java.net.UnknownHostException) { error("$stage – lỗi DNS") }
          catch (e: java.net.SocketTimeoutException) { error("$stage – hết thời gian kết nối") }
          catch (e: javax.net.ssl.SSLException) { error("$stage – lỗi kết nối TLS") }
          catch (e: java.io.IOException) { error("$stage – lỗi mạng (${e.javaClass.simpleName})") }
          catch (e: org.json.JSONException) { error("$stage – phản hồi không hợp lệ") }
        finally { connection.disconnect() }
    }
}