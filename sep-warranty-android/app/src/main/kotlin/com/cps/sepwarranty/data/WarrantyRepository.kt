package com.cps.sepwarranty.data

import android.content.Context
import com.cps.sepwarranty.BuildConfig
import com.cps.sepwarranty.data.local.CustomHolidayEntity
import com.cps.sepwarranty.data.local.LocalNoteEntity
import com.cps.sepwarranty.data.local.WarrantyDatabase
import com.cps.sepwarranty.data.local.WarrantyOrderEntity
import com.cps.sepwarranty.data.remote.FirebaseSyncConfig
import com.cps.sepwarranty.data.remote.FirestoreSyncClient
import com.cps.sepwarranty.data.remote.SyncedOrderDto
import com.cps.sepwarranty.domain.BusinessCalendar
import com.cps.sepwarranty.domain.EvaluatedWarrantyOrder
import com.cps.sepwarranty.domain.LocalNote
import com.cps.sepwarranty.domain.WarrantyAnalyzer
import com.cps.sepwarranty.domain.WarrantyOrderRaw
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

@Serializable
data class BackupBundle(
    val version: Int = 1,
    val exportedAt: String,
    val lastSyncAt: String = "",
    val shiftLabel: String = "",
    val orders: List<SyncedOrderDto> = emptyList(),
    val notes: List<LocalNoteDto> = emptyList(),
    val customHolidays: List<CustomHolidayDto> = emptyList()
)

@Serializable
data class LocalNoteDto(
    val so: String,
    val checkedFollowUp: Boolean = false,
    val checkedAskPbh: Boolean = false,
    val checkedZalo: Boolean = false,
    val personalNote: String = "",
    val submittedAtText: String = "",
    val updatedAt: Long = 0L
)

@Serializable
data class CustomHolidayDto(
    val dateIso: String,
    val label: String
)

class WarrantyRepository(context: Context) {

    private val db = WarrantyDatabase.getInstance(context)
    private val dao = db.warrantyDao()
    private val prefs = context.getSharedPreferences("sep_warranty_prefs", Context.MODE_PRIVATE)
    private val remoteClient = FirestoreSyncClient()
    private val json = Json {
        ignoreUnknownKeys = true
        prettyPrint = true
        coerceInputValues = true
    }

    fun observeEvaluatedOrders(): Flow<List<EvaluatedWarrantyOrder>> {
        return combine(
            dao.observeAllOrders(),
            dao.observeAllNotes(),
            dao.observeCustomHolidays()
        ) { orderEntities, noteEntities, holidayEntities ->
            val notesMap = noteEntities.associateBy { it.so.uppercase() }
            val allHolidays = buildHolidaySet(holidayEntities)
            val today = LocalDate.now()
            orderEntities.map { entity ->
                val raw = entity.toDomain()
                val note = notesMap[raw.so.uppercase()]?.toDomain() ?: LocalNote(raw.so.uppercase())
                WarrantyAnalyzer.evaluate(
                    raw = raw,
                    note = note,
                    today = today,
                    holidays = allHolidays
                )
            }
        }
    }

    fun observeCustomHolidays(): Flow<List<CustomHolidayEntity>> = dao.observeCustomHolidays()

    private fun buildHolidaySet(custom: List<CustomHolidayEntity>): Set<LocalDate> {
        val result = BusinessCalendar.defaultVnHolidays.toMutableSet()
        custom.forEach { entity ->
            BusinessCalendar.parseAnyDate(entity.dateIso)?.let { result.add(it) }
        }
        return result
    }

    fun getSyncConfig(): FirebaseSyncConfig {
        return FirebaseSyncConfig(
            projectId = prefs.getString("fb_project_id", null)?.takeIf { it.isNotBlank() }
                ?: BuildConfig.FIREBASE_PROJECT_ID,
            webApiKey = prefs.getString("fb_api_key", null)?.takeIf { it.isNotBlank() }
                ?: BuildConfig.FIREBASE_WEB_API_KEY,
            syncEmail = prefs.getString("fb_sync_email", null)?.takeIf { it.isNotBlank() }
                ?: BuildConfig.FIREBASE_SYNC_EMAIL,
            syncPassword = prefs.getString("fb_sync_password", null)?.takeIf { it.isNotBlank() }
                ?: BuildConfig.FIREBASE_SYNC_PASSWORD,
            shopDocId = prefs.getString("fb_shop_doc_id", null)?.takeIf { it.isNotBlank() }
                ?: BuildConfig.SHOP_DOC_ID
        )
    }

    fun saveSyncConfig(config: FirebaseSyncConfig) {
        prefs.edit()
            .putString("fb_project_id", config.projectId.trim())
            .putString("fb_api_key", config.webApiKey.trim())
            .putString("fb_sync_email", config.syncEmail.trim())
            .putString("fb_sync_password", config.syncPassword)
            .putString("fb_shop_doc_id", config.shopDocId.trim().ifBlank { "CPS-HCM-Q09-125LVV" })
            .apply()
    }

    fun getLastSyncMeta(): Pair<String, String> {
        val at = prefs.getString("last_sync_at", "") ?: ""
        val shift = prefs.getString("last_shift_label", "") ?: ""
        return at to shift
    }

    private fun saveLastSyncMeta(updatedAt: String, shiftLabel: String) {
        prefs.edit()
            .putString("last_sync_at", updatedAt)
            .putString("last_shift_label", shiftLabel)
            .apply()
    }

    suspend fun syncFromFirestore(): Result<Int> {
        val config = getSyncConfig()
        val result = remoteClient.fetchLatestSnapshot(config)
        return result.map { snapshot ->
            dao.replaceAllOrders(snapshot.orders.map { WarrantyOrderEntity.fromDomain(it) })
            saveLastSyncMeta(snapshot.updatedAt, snapshot.shiftLabel)
            snapshot.orders.size
        }
    }

    suspend fun requestRemoteSyncAndFetch(mode: String = "SYNC_SEP"): Result<Pair<Int, Boolean>> {
        val config = getSyncConfig()
        val result = remoteClient.requestRemoteSyncAndFetch(config, mode)
        return result.map { (snapshot, pcCompleted) ->
            dao.replaceAllOrders(snapshot.orders.map { WarrantyOrderEntity.fromDomain(it) })
            saveLastSyncMeta(snapshot.updatedAt, snapshot.shiftLabel)
            snapshot.orders.size to pcCompleted
        }
    }

    suspend fun saveLocalNote(note: LocalNote) {
        dao.upsertNote(
            LocalNoteEntity.fromDomain(
                note.copy(updatedAt = System.currentTimeMillis())
            )
        )
    }

    suspend fun addCustomHoliday(dateIso: String, label: String): Result<Unit> = runCatching {
        val parsed = BusinessCalendar.parseAnyDate(dateIso)
            ?: error("Định dạng ngày không hợp lệ (dùng YYYY-MM-DD hoặc dd/MM/yyyy)")
        val normalized = parsed.format(DateTimeFormatter.ISO_LOCAL_DATE)
        dao.upsertHoliday(CustomHolidayEntity(normalized, label.ifBlank { "Ngày lễ / nghỉ bù" }))
    }

    suspend fun removeCustomHoliday(dateIso: String) {
        dao.deleteHoliday(dateIso)
    }

    suspend fun exportBackupJson(): String {
        val orders = dao.getAllOrdersOnce().map { e ->
            SyncedOrderDto(
                so = e.so,
                tt = e.tt,
                imei = e.imei,
                ngayTn = e.ngayTn,
                henKhach = e.henKhach,
                sdt = e.sdt,
                tenKhach = e.tenKhach,
                ketQuaSua = e.ketQuaSua,
                sanPham = e.sanPham,
                viTri = e.viTri,
                trangThai = e.trangThai,
                moTaTn = e.moTaTn,
                loaiBh = e.loaiBh,
                ghiChuPbh = e.ghiChuPbh,
                ngayXuatBan = e.ngayXuatBan,
                ngayChuyen = e.ngayChuyen,
                daTraKhach = e.daTraKhach,
                ngayTtbhTra = e.ngayTtbhTra,
                ngayShopNhan = e.ngayShopNhan,
                zaloNew = e.zaloNew,
                returnDateSrc = e.returnDateSrc,
                larkReturnDate = e.larkReturnDate,
                larkNote = e.larkNote,
                hasLarkInfo = e.hasLarkInfo,
                hasLarkRepairUpdate = e.hasLarkRepairUpdate,
                skipFormFollowup = e.skipFormFollowup,
                stockStatus = e.stockStatus,
                stockShopQty = e.stockShopQty,
                stockSnList = e.stockSnList,
                stockOtherShops = e.stockOtherShops
            )
        }
        val notes = dao.getAllNotesOnce().map { n ->
            LocalNoteDto(
                so = n.so,
                checkedFollowUp = n.checkedFollowUp,
                checkedAskPbh = n.checkedAskPbh,
                checkedZalo = n.checkedZalo,
                personalNote = n.personalNote,
                submittedAtText = n.submittedAtText,
                updatedAt = n.updatedAt
            )
        }
        val holidays = dao.getCustomHolidaysOnce().map { h ->
            CustomHolidayDto(dateIso = h.dateIso, label = h.label)
        }
        val (lastSync, shift) = getLastSyncMeta()
        val bundle = BackupBundle(
            exportedAt = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm")),
            lastSyncAt = lastSync,
            shiftLabel = shift,
            orders = orders,
            notes = notes,
            customHolidays = holidays
        )
        return json.encodeToString(bundle)
    }

    suspend fun importBackupOrSepJson(rawText: String): Result<Int> = runCatching {
        val trimmed = rawText.trim()
        val nowStr = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"))
        if (trimmed.startsWith("[")) {
            val dtos = json.decodeFromString<List<SyncedOrderDto>>(trimmed)
            dao.replaceAllOrders(dtos.map { WarrantyOrderEntity.fromDomain(it.toDomain(nowStr)) })
            saveLastSyncMeta(nowStr, "IMPORT JSON")
            dtos.size
        } else {
            val bundle = json.decodeFromString<BackupBundle>(trimmed)
            if (bundle.orders.isNotEmpty()) {
                val syncTime = bundle.lastSyncAt.ifBlank { nowStr }
                dao.replaceAllOrders(bundle.orders.map { WarrantyOrderEntity.fromDomain(it.toDomain(syncTime)) })
                saveLastSyncMeta(syncTime, bundle.shiftLabel.ifBlank { "IMPORT BACKUP" })
            }
            if (bundle.notes.isNotEmpty()) {
                dao.upsertNotes(bundle.notes.map { n ->
                    LocalNoteEntity(
                        so = n.so.uppercase(),
                        checkedFollowUp = n.checkedFollowUp,
                        checkedAskPbh = n.checkedAskPbh,
                        checkedZalo = n.checkedZalo,
                        personalNote = n.personalNote,
                        submittedAtText = n.submittedAtText,
                        updatedAt = n.updatedAt
                    )
                })
            }
            bundle.customHolidays.forEach { h ->
                dao.upsertHoliday(CustomHolidayEntity(h.dateIso, h.label))
            }
            bundle.orders.size
        }
    }

    suspend fun loadDemoSampleData() {
        val today = LocalDate.now()
        val fmt = DateTimeFormatter.ofPattern("dd/MM/yyyy")
        val demoOrders = listOf(
            WarrantyOrderRaw(
                so = "SO-125LVV-001042",
                imei = "359128114502918",
                ngayTn = today.minusDays(19).format(fmt),
                henKhach = today.minusDays(2).format(fmt),
                sdt = "0908123456",
                tenKhach = "Nguyễn Minh Quân",
                sanPham = "iPhone 16 Pro Max 256GB Titan Sa Mạc",
                loaiBh = "Bảo hành hãng",
                trangThai = "Đang sửa",
                viTri = "Phòng bảo hành CellphoneS:Đ.phối",
                ketQuaSua = "Đang chờ linh kiện màn hình từ Apple Care",
                ghiChuPbh = "Đã gửi hãng ngày 02/12"
            ),
            WarrantyOrderRaw(
                so = "SO-125LVV-001058",
                imei = "C02ZN34LMD6R",
                ngayTn = today.minusDays(11).format(fmt),
                henKhach = today.minusDays(1).format(fmt),
                sdt = "0912987654",
                tenKhach = "Trần Thị Bảo Ngọc",
                sanPham = "MacBook Air M3 13 inch 16GB/256GB",
                loaiBh = "Bảo hành 1 đổi 1",
                trangThai = "Đang điều phối",
                viTri = "Phòng bảo hành CellphoneS:Đ.phối",
                ketQuaSua = "",
                ghiChuPbh = "Chưa có phản hồi thẩm định"
            ),
            WarrantyOrderRaw(
                so = "SO-125LVV-001065",
                imei = "864201061239874",
                ngayTn = today.minusDays(7).format(fmt),
                henKhach = today.plusDays(1).format(fmt),
                sdt = "0977554433",
                tenKhach = "Lê Hoàng Nam",
                sanPham = "Tai nghe Sony WH-1000XM5 Đen",
                loaiBh = "Bảo hành 1 đổi 1",
                trangThai = "Đang sửa",
                viTri = "Phòng bảo hành CellphoneS:Đ.phối",
                ketQuaSua = "Đang test pin & chống ồn",
                zaloNew = true
            ),
            WarrantyOrderRaw(
                so = "SO-125LVV-001071",
                imei = "RF8R302ABCD",
                ngayTn = today.minusDays(15).format(fmt),
                henKhach = today.plusDays(2).format(fmt),
                sdt = "0933112299",
                tenKhach = "Phạm Anh Tuấn",
                sanPham = "Samsung Galaxy S25 Ultra 512GB",
                loaiBh = "Sửa chữa dịch vụ",
                trangThai = "Đang sửa",
                viTri = "Phòng bảo hành CellphoneS:Đ.phối",
                ketQuaSua = "Đã báo giá thay cụm sạc, khách đồng ý"
            ),
            WarrantyOrderRaw(
                so = "SO-125LVV-001080",
                imei = "SN-ASUS-88412",
                ngayTn = today.minusDays(4).format(fmt),
                henKhach = today.plusDays(10).format(fmt),
                sdt = "0988776655",
                tenKhach = "Võ Thanh Hà",
                sanPham = "Laptop ASUS ROG Strix G16",
                loaiBh = "Bảo hành hãng",
                trangThai = "Đang tiếp nhận",
                viTri = "CPS-HCM-Q09-125LVV:T.tân",
                ketQuaSua = "Chờ xe chuyển lên PBH"
            ),
            WarrantyOrderRaw(
                so = "SO-125LVV-001033",
                imei = "354911092233445",
                ngayTn = today.minusDays(14).format(fmt),
                henKhach = today.minusDays(1).format(fmt),
                sdt = "0909334455",
                tenKhach = "Đỗ Gia Huy",
                sanPham = "iPad Air M2 11 inch WiFi 128GB",
                loaiBh = "Bảo hành hãng",
                trangThai = "Hoàn thành",
                viTri = "Phòng bảo hành CellphoneS:Đ.phối -> CPS-HCM-Q09-125LVV:T.tân",
                ngayTtbhTra = today.minusDays(4).format(fmt),
                ketQuaSua = "Đã đổi máy mới nguyên seal"
            ),
            WarrantyOrderRaw(
                so = "SO-125LVV-001029",
                imei = "352099887766112",
                ngayTn = today.minusDays(16).format(fmt),
                henKhach = today.minusDays(2).format(fmt),
                sdt = "0918665544",
                tenKhach = "Huỳnh Kim Oanh",
                sanPham = "Apple Watch Series 10 GPS 42mm",
                loaiBh = "Bảo hành RV-RN",
                trangThai = "Hoàn thành",
                viTri = "CPS-HCM-Q09-125LVV:T.tân",
                ngayShopNhan = today.minusDays(4).format(fmt),
                ketQuaSua = "Đã sửa xong, máy về cửa hàng"
            ),
            WarrantyOrderRaw(
                so = "SO-125LVV-001088",
                imei = "XM15-992011",
                ngayTn = today.minusDays(2).format(fmt),
                henKhach = today.plusDays(12).format(fmt),
                sdt = "0944556677",
                tenKhach = "Bùi Quốc Khánh",
                sanPham = "Xiaomi 15 Ultra 16GB/512GB",
                loaiBh = "Bảo hành hãng",
                trangThai = "Đang điều phối",
                viTri = "Phòng bảo hành CellphoneS:Đ.phối",
                ketQuaSua = "Mới tiếp nhận tại PBH",
                zaloNew = true
            )
        )
        val nowStr = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"))
        dao.replaceAllOrders(demoOrders.map { WarrantyOrderEntity.fromDomain(it.copy(syncedAt = nowStr)) })
        saveLastSyncMeta(nowStr, "DỮ LIỆU MẪU")
    }
}
