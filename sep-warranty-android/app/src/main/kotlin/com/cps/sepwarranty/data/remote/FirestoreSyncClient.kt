package com.cps.sepwarranty.data.remote

import com.cps.sepwarranty.domain.WarrantyOrderRaw
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL

data class FirebaseSyncConfig(
    val projectId: String,
    val webApiKey: String,
    val syncEmail: String,
    val syncPassword: String,
    val shopDocId: String = "CPS-HCM-Q09-125LVV"
) {
    val isConfigured: Boolean
        get() = projectId.isNotBlank() && webApiKey.isNotBlank()
}

@Serializable
data class SyncedOrderDto(
    val so: String,
    val tt: String = "",
    val imei: String = "",
    @SerialName("ngay_tn") val ngayTn: String = "",
    @SerialName("hen_khach") val henKhach: String = "",
    val sdt: String = "",
    @SerialName("ten_khach") val tenKhach: String = "",
    @SerialName("ket_qua_sua") val ketQuaSua: String = "",
    @SerialName("san_pham") val sanPham: String = "",
    @SerialName("vi_tri") val viTri: String = "",
    @SerialName("trang_thai") val trangThai: String = "",
    @SerialName("mo_ta_tn") val moTaTn: String = "",
    @SerialName("loai_bh") val loaiBh: String = "",
    @SerialName("ghi_chu_pbh") val ghiChuPbh: String = "",
    @SerialName("ngay_xuat_ban") val ngayXuatBan: String = "",
    @SerialName("ngay_chuyen") val ngayChuyen: String = "",
    @SerialName("da_tra_khach") val daTraKhach: Boolean = false,
    @SerialName("ngay_ttbh_tra") val ngayTtbhTra: String = "",
    @SerialName("ngay_shop_nhan") val ngayShopNhan: String = "",
    @SerialName("zalo_new") val zaloNew: Boolean = false,
    @SerialName("return_date_src") val returnDateSrc: String = "",
    @SerialName("lark_return_date") val larkReturnDate: String = "",
    @SerialName("lark_note") val larkNote: String = "",
    @SerialName("lark_submitted_at") val larkSubmittedAt: String = "",
    @SerialName("has_lark_info") val hasLarkInfo: Boolean = false,
    @SerialName("has_lark_repair_update") val hasLarkRepairUpdate: Boolean = false,
    @SerialName("skip_form_followup") val skipFormFollowup: Boolean = false,
    @SerialName("stock_status") val stockStatus: String = "",
    @SerialName("stock_shop_qty") val stockShopQty: Int = 0,
    @SerialName("stock_sn_list") val stockSnList: String = "",
    @SerialName("stock_other_shops") val stockOtherShops: String = "",
    @SerialName("stock_requested_by") val stockRequestedBy: String = "",
    @SerialName("stock_ack") val stockAck: String = ""
) {
    fun toDomain(syncedAt: String): WarrantyOrderRaw = WarrantyOrderRaw(
        so = so.trim().uppercase(),
        tt = tt,
        imei = imei,
        ngayTn = ngayTn,
        henKhach = henKhach,
        sdt = sdt,
        tenKhach = tenKhach,
        ketQuaSua = ketQuaSua,
        sanPham = sanPham,
        viTri = viTri,
        trangThai = trangThai,
        moTaTn = moTaTn,
        loaiBh = loaiBh,
        ghiChuPbh = ghiChuPbh,
        ngayXuatBan = ngayXuatBan,
        ngayChuyen = ngayChuyen,
        daTraKhach = daTraKhach,
        ngayTtbhTra = ngayTtbhTra,
        ngayShopNhan = ngayShopNhan,
        zaloNew = zaloNew,
        returnDateSrc = returnDateSrc,
        larkReturnDate = larkReturnDate,
        larkNote = larkNote,
        larkSubmittedAt = larkSubmittedAt,
        hasLarkInfo = hasLarkInfo,
        hasLarkRepairUpdate = hasLarkRepairUpdate,
        skipFormFollowup = skipFormFollowup,
        stockStatus = stockStatus,
        stockShopQty = stockShopQty,
        stockSnList = stockSnList,
        stockOtherShops = stockOtherShops,
        stockRequestedBy = stockRequestedBy,
        stockAck = stockAck,
        syncedAt = syncedAt
    )
}

data class RemoteSnapshotResult(
    val updatedAt: String,
    val shiftLabel: String,
    val orders: List<WarrantyOrderRaw>
)

class FirestoreSyncClient {

    private val json = Json {
        ignoreUnknownKeys = true
        coerceInputValues = true
    }

    suspend fun fetchLatestSnapshot(config: FirebaseSyncConfig): Result<RemoteSnapshotResult> =
        withContext(Dispatchers.IO) {
            runCatching {
                require(config.isConfigured) {
                    "Chưa cấu hình Firebase Project ID hoặc Web API Key trong Cài đặt."
                }

                val idToken = if (config.syncEmail.isNotBlank() && config.syncPassword.isNotBlank()) {
                    signInWithEmailPassword(config.webApiKey, config.syncEmail, config.syncPassword)
                } else {
                    null
                }

                val docUrl =
                    "https://firestore.googleapis.com/v1/projects/${config.projectId}/databases/(default)/documents/shops/${config.shopDocId}"
                val conn = (URL(docUrl).openConnection() as HttpURLConnection).apply {
                    requestMethod = "GET"
                    connectTimeout = 15_000
                    readTimeout = 20_000
                    setRequestProperty("Accept", "application/json")
                    if (!idToken.isNullOrBlank()) {
                        setRequestProperty("Authorization", "Bearer $idToken")
                    }
                }

                val code = conn.responseCode
                val body = (if (code in 200..299) conn.inputStream else conn.errorStream)
                    ?.bufferedReader()?.use { it.readText() } ?: ""
                conn.disconnect()

                if (code == 404) {
                    error("Chưa có dữ liệu đồng bộ từ PC (chưa thấy shops/${config.shopDocId} trên Firestore).")
                }
                if (code !in 200..299) {
                    error("Lỗi Firestore ($code): ${body.take(220)}")
                }

                val root = json.parseToJsonElement(body).jsonObject
                val fields = root["fields"]?.jsonObject
                    ?: error("Dữ liệu Firestore rỗng.")

                val updatedAt = fields.stringField("updatedAt")
                val shiftLabel = fields.stringField("shiftLabel")
                val ordersJson = fields.stringField("ordersJson")
                val dtos = if (ordersJson.isBlank()) {
                    emptyList()
                } else {
                    json.decodeFromString<List<SyncedOrderDto>>(ordersJson)
                }

                RemoteSnapshotResult(
                    updatedAt = updatedAt,
                    shiftLabel = shiftLabel,
                    orders = dtos.map { it.toDomain(updatedAt) }
                )
            }
        }

    suspend fun requestRemoteSyncAndFetch(
        config: FirebaseSyncConfig,
        mode: String = "SYNC_SEP"
    ): Result<Pair<RemoteSnapshotResult, Boolean>> = withContext(Dispatchers.IO) {
        runCatching {
            require(config.isConfigured) {
                "Chưa cấu hình Firebase Project ID hoặc Web API Key trong Cài đặt."
            }
            val idToken = if (config.syncEmail.isNotBlank() && config.syncPassword.isNotBlank()) {
                signInWithEmailPassword(config.webApiKey, config.syncEmail, config.syncPassword)
            } else {
                null
            }
            val nowMs = System.currentTimeMillis()
            val reqUrl =
                "https://firestore.googleapis.com/v1/projects/${config.projectId}/databases/(default)/documents/sync_requests/${config.shopDocId}"
            val reqPayload =
                """{"fields":{"requestedAt":{"integerValue":"$nowMs"},"mode":{"stringValue":"${escapeJson(mode)}"},"status":{"stringValue":"PENDING"},"handledAt":{"integerValue":"0"}}}"""

            // 1. Send remote sync command to PC via Firestore
            val patchConn = (URL(reqUrl).openConnection() as HttpURLConnection).apply {
                requestMethod = "PATCH"
                doOutput = true
                connectTimeout = 15_000
                readTimeout = 15_000
                setRequestProperty("Content-Type", "application/json; charset=utf-8")
                if (!idToken.isNullOrBlank()) {
                    setRequestProperty("Authorization", "Bearer $idToken")
                }
            }
            OutputStreamWriter(patchConn.outputStream, Charsets.UTF_8).use { it.write(reqPayload) }
            val patchCode = patchConn.responseCode
            patchConn.disconnect()

            var pcCompleted = false
            if (patchCode in 200..299) {
                // 2. Poll up to 95s for PC to pick up & finish running SEP/Courses (if still PENDING after 18s, PC is offline)
                val maxWaitMs = if (mode == "SYNC_SEP") 60_000L else 95_000L
                val startMs = System.currentTimeMillis()
                while (System.currentTimeMillis() - startMs < maxWaitMs) {
                    Thread.sleep(2500L)
                    val pollConn = (URL(reqUrl).openConnection() as HttpURLConnection).apply {
                        requestMethod = "GET"
                        connectTimeout = 10_000
                        readTimeout = 10_000
                        setRequestProperty("Accept", "application/json")
                        if (!idToken.isNullOrBlank()) {
                            setRequestProperty("Authorization", "Bearer $idToken")
                        }
                    }
                    val pCode = pollConn.responseCode
                    val pBody = (if (pCode in 200..299) pollConn.inputStream else pollConn.errorStream)
                        ?.bufferedReader()?.use { it.readText() } ?: ""
                    pollConn.disconnect()
                    if (pCode in 200..299) {
                        val f = json.parseToJsonElement(pBody).jsonObject["fields"]?.jsonObject
                        val st = f?.stringField("status") ?: ""
                        val handledAt = f?.get("handledAt")?.jsonObject?.get("integerValue")?.jsonPrimitive?.content?.toLongOrNull() ?: 0L
                        if (st == "DONE" && handledAt >= nowMs) {
                            pcCompleted = true
                            break
                        }
                        if (st == "ERROR" && handledAt >= nowMs) {
                            break
                        }
                        if (st == "PENDING" && (System.currentTimeMillis() - startMs) >= 18_000L) {
                            // PC did not pick up within 18s -> offline, return latest Cloud snapshot
                            break
                        }
                    }
                }
            }

            // 3. Fetch latest snapshot from shops/{shopDocId}
            val snap = fetchLatestSnapshot(config).getOrThrow()
            snap to pcCompleted
        }
    }

    private fun signInWithEmailPassword(apiKey: String, email: String, password: String): String {
        val authUrl =
            "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$apiKey"
        val payload =
            """{"email":"${escapeJson(email)}","password":"${escapeJson(password)}","returnSecureToken":true}"""
        val conn = (URL(authUrl).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            doOutput = true
            connectTimeout = 15_000
            readTimeout = 15_000
            setRequestProperty("Content-Type", "application/json")
        }
        OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { it.write(payload) }
        val code = conn.responseCode
        val body = (if (code in 200..299) conn.inputStream else conn.errorStream)
            ?.bufferedReader()?.use { it.readText() } ?: ""
        conn.disconnect()
        if (code !in 200..299) {
            error("Đăng nhập đồng bộ Firebase thất bại ($code): ${body.take(180)}")
        }
        val obj = json.parseToJsonElement(body).jsonObject
        return obj["idToken"]?.jsonPrimitive?.content
            ?: error("Không nhận được idToken từ Firebase Auth.")
    }

    private fun JsonObject.stringField(name: String): String {
        return this[name]?.jsonObject?.get("stringValue")?.jsonPrimitive?.content ?: ""
    }

    private fun escapeJson(value: String): String {
        return value.replace("\\", "\\\\").replace("\"", "\\\"")
    }
}
