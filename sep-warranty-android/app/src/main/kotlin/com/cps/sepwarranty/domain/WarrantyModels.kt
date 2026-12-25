package com.cps.sepwarranty.domain

import java.text.Normalizer
import java.time.LocalDate

enum class ChartBucket(val label: String, val shortLabel: String) {
    JUST_RECEIVED("Vừa tiếp nhận", "Tiếp nhận"),
    IN_PROGRESS("Đang xử lý ở TTBH", "Đang TTBH"),
    WARNING("Sắp quá hạn", "Sắp hạn"),
    OVERDUE("Quá hạn", "Quá hạn"),
    READY_RETURN("Về shop chờ hoàn tất", "Chờ trả")
}

enum class CategoryBucket(val label: String, val shortLabel: String) {
    SHORT_SLA("1 đổi 1 / RV-RN / TĐ", "5–7N LV"),
    BRAND_WARRANTY("BH Hãng / Thường", "BH Hãng"),
    PAID_REPAIR("Sửa chữa dịch vụ", "Sửa DV"),
    READY_RETURN("Chờ trả khách", "Chờ trả")
}

enum class GroupMode(val label: String) {
    BY_STATUS("Theo trạng thái"),
    BY_CATEGORY("Theo loại BH")
}

enum class AlertChip(val label: String) {
    DELAY_3D("Tồn ≥3N"),
    ASK_PBH("Hỏi PBH"),
    ZALO_UPDATE("Cập nhật Zalo")
}

data class WarrantyOrderRaw(
    val so: String,
    val tt: String = "",
    val imei: String = "",
    val ngayTn: String = "",
    val henKhach: String = "",
    val sdt: String = "",
    val tenKhach: String = "",
    val ketQuaSua: String = "",
    val sanPham: String = "",
    val viTri: String = "",
    val trangThai: String = "",
    val moTaTn: String = "",
    val loaiBh: String = "",
    val ghiChuPbh: String = "",
    val ngayXuatBan: String = "",
    val ngayChuyen: String = "",
    val daTraKhach: Boolean = false,
    val ngayTtbhTra: String = "",
    val ngayShopNhan: String = "",
    val zaloNew: Boolean = false,
    val returnDateSrc: String = "",
    val larkReturnDate: String = "",
    val larkNote: String = "",
    val larkSubmittedAt: String = "",
    val hasLarkInfo: Boolean = false,
    val hasLarkRepairUpdate: Boolean = false,
    val skipFormFollowup: Boolean = false,
    val stockStatus: String = "",
    val stockShopQty: Int = 0,
    val stockSnList: String = "",
    val stockOtherShops: String = "",
    val stockRequestedBy: String = "",
    val stockAck: String = "",
    val syncedAt: String = ""
)

data class LocalNote(
    val so: String,
    val checkedFollowUp: Boolean = false,
    val checkedAskPbh: Boolean = false,
    val checkedZalo: Boolean = false,
    val personalNote: String = "",
    val submittedAtText: String = "",
    val stockRequestedAt: String = "",
    val stockRequestEtaDays: Int = -1,
    val stockRequestRegionLabel: String = "",
    val updatedAt: Long = 0L
)

fun computeStockEta(stockOtherShops: String): Pair<Int, String> {
    val firstShop = stockOtherShops.split(",").firstOrNull()?.trim().orEmpty()
    val q9TdRegex = Regex("(?i)^HCM\\.(241DXH|18VVN|59QT|.*LVV|.*DXH|.*VVN|.*KVC|.*TND|.*NTD|.*XLHN|.*NXT|.*Q9|.*Q2|.*TD)")
    return when {
        q9TdRegex.containsMatchIn(firstShop) -> 0 to "Trong ngày (Q9/Thủ Đức)"
        firstShop.startsWith("HCM.", ignoreCase = true) -> 3 to "~3 ngày (Nội thành HCM)"
        else -> 5 to "~5 ngày (Shop tỉnh)"
    }
}

data class EvaluatedWarrantyOrder(
    val raw: WarrantyOrderRaw,
    val note: LocalNote,
    val isShortSla: Boolean,
    val slaWarnDays: Int,
    val slaMaxDays: Int,
    val businessDaysElapsed: Int?,
    val calendarDaysElapsed: Int?,
    val calendarDaysToDue: Int?,
    val expectedSlaDate: LocalDate?,
    val chartBucket: ChartBucket,
    val categoryBucket: CategoryBucket,
    val slaBadgeText: String,
    val isShopToPbhDelayed: Boolean,
    val isInTransitBack: Boolean,
    val daysInTransitBack: Int?,
    val isPbhToShopDelayed: Boolean,
    val isAtShopPostRepair: Boolean,
    val daysSinceShopRecv: Int?,
    val isShopRecvOver3d: Boolean,
    val isAskPbh10d: Boolean,
    val isNeedSoFollowup: Boolean,
    val hasSepOrLarkInfo: Boolean,
    val isShopExchangeNew: Boolean,
    val locationShortLabel: String,
    val ngayTnEpoch: Long,
    val isZaloNew: Boolean
) {
    val hasDelay3dAlert: Boolean
        get() = isShopToPbhDelayed || isPbhToShopDelayed || isShopRecvOver3d

    val hasAskPbhAlert: Boolean
        get() = isAskPbh10d || isNeedSoFollowup

    val slaProgressRatio: Float
        get() {
            val biz = businessDaysElapsed ?: return 0f
            return (biz.toFloat() / slaMaxDays.toFloat()).coerceIn(0f, 1.25f)
        }
}

object WarrantyAnalyzer {
    private const val SHOP_LOC = "CPS-HCM-Q09-125LVV:T.tân"
    private const val PBH_LOC = "Phòng bảo hành CellphoneS:Đ.phối"
    private const val TRANSIT_TO_SHOP = "$PBH_LOC -> $SHOP_LOC"

    private val targetStatuses = setOf("Đang tiếp nhận", "Đang sửa", "Đang điều phối")
    private val excludedClosedStatuses = setOf("Đã hủy", "Chờ xử lý kiểm kê")

    private val shortSlaLoaiRegex = Regex("(?i)thẩm định|1 đổi 1|1-1|rv-rn|đổi mới")
    private val shortSlaMoTaRegex = Regex("(?i)thẩm định|1 đổi 1|5\\s*[-–]\\s*7\\s*ngày")
    private val paidRepairRegex = Regex("(?i)dịch vụ|sửa chữa|tính phí")
    private val abandonedRegex = Regex("(?i)KHÁCH BỎ KHÔNG NHẬN LẠI")
    private val shopExchangeNewRegex = Regex(
        "(?i)(shop\\s*(test\\s*lại\\s*đúng\\s*lỗi\\s*)?đổi\\s*mới|đổi\\s*mới\\s*(cho\\s*khách|tại\\s*shop)|thông\\s*tin\\s*đổi\\s*lỗi\\s*từ\\s*pbh|chờ\\s*đổi\\s*lỗi|yêu\\s*cầu\\s*shop\\s*đổi)"
    )

    fun formatLocationLabel(viTri: String): String {
        val v = viTri.trim()
        if (v.isBlank()) return "—"
        val lower = v.lowercase()
        return when {
            lower.contains("->") -> {
                val parts = lower.split("->").map { it.trim() }
                val from = parts.getOrNull(0) ?: ""
                val to = parts.getOrNull(1) ?: ""
                when {
                    from.contains("t.tân") && (to.contains("bảo hành") || to.contains("đ.phối")) -> "Tiếp Tân > PBH"
                    (from.contains("bảo hành") || from.contains("đ.phối")) && to.contains("t.tân") -> "PBH > Tiếp Tân"
                    from.contains("t.tân") && to.contains("t.ngân") -> "Tiếp Tân > Thu Ngân"
                    else -> v
                }
            }
            lower.contains("bảo hành") || lower.contains("đ.phối") -> "PBH đang xử lý"
            lower.contains("t.ngân") -> "Thu Ngân"
            lower.contains("t.tân") -> "Tiếp Tân"
            else -> v
        }
    }

    fun isShopExchangeNew(vararg texts: String?): Boolean {
        val combined = texts.filterNotNull().joinToString(" ")
        if (combined.isBlank()) return false
        val normalized = Normalizer.normalize(combined, Normalizer.Form.NFC)
            .replace("\u200C", "")
            .replace("\u200B", "")
            .lowercase()
        return shopExchangeNewRegex.containsMatchIn(normalized)
    }

    private val dateTokenRegex = Regex("(?i)\\b(ngày\\s*)?\\d{1,2}[./-]\\d{1,2}([./-]\\d{2,4})?\\b")
    private val boilerplateTokenRegex = Regex(
        "(?i)\\b(gửi\\s*hãng|gửi\\s*dell|gửi\\s*asus|gửi\\s*lenovo|gửi\\s*apple|gửi\\s*samsung|gửi\\s*xiaomi|gửi\\s*ttbh|gửi\\s*đtv|gửi\\s*dtv|gửi\\s*cares(\\s*\\d+\\w*)?|tđl|tdl|bhmr|chưa\\s*rơi|bảo\\s*hành|bh|đtv|dtv)\\b"
    )
    private val punctSpaceRegex = Regex("[\\s\\-–—_.,:;()/]+")

    fun hasFaultOrRepairInfo(text: String?): Boolean {
        if (text.isNullOrBlank()) return false
        val t = text.replace(Regex("[\\r\\n]+"), " ").trim()
        if (t in setOf(".", "-", "x", "X", "...")) return false
        var stripped = dateTokenRegex.replace(t, " ")
        stripped = boilerplateTokenRegex.replace(stripped, " ")
        stripped = punctSpaceRegex.replace(stripped, "").trim()
        return stripped.length >= 3
    }

    fun evaluate(
        raw: WarrantyOrderRaw,
        note: LocalNote = LocalNote(raw.so),
        today: LocalDate = LocalDate.now(),
        holidays: Set<LocalDate> = BusinessCalendar.defaultVnHolidays
    ): EvaluatedWarrantyOrder {
        val ngayTnDt = BusinessCalendar.parseAnyDate(raw.ngayTn)
        val henKhachDt = BusinessCalendar.parseAnyDate(raw.henKhach)

        // SLA & TTBH elapsed time: strictly business days (excludes Sat, Sun, VN holidays)
        val bizDays = ngayTnDt?.let { BusinessCalendar.businessDaysBetween(it, today, holidays) }
        // Calendar days: kept for hẹn khách, tồn chuyển, nhắc hỏi PBH >= 10N
        val calDays = ngayTnDt?.let { BusinessCalendar.calendarDaysBetween(it, today) }
        val calToDue = henKhachDt?.let { BusinessCalendar.calendarDaysBetween(today, it) }

        val isShortSla = shortSlaLoaiRegex.containsMatchIn(raw.loaiBh) ||
            shortSlaMoTaRegex.containsMatchIn(raw.moTaTn)
        val slaWarn = if (isShortSla) 5 else 11
        val slaMax = if (isShortSla) 7 else 14
        val missingInfoThreshold = if (isShortSla) 5 else 7

        val expectedSlaDate = ngayTnDt?.let { BusinessCalendar.addBusinessDays(it, slaMax, holidays) }

        val inTargetStatus = raw.trangThai in targetStatuses

        // Transit back & post-repair at shop (calendar days)
        val inTransitBack = raw.viTri == TRANSIT_TO_SHOP && raw.trangThai !in excludedClosedStatuses
        val returnDateDt = if (inTransitBack) {
            BusinessCalendar.parseAnyDate(raw.larkReturnDate)
                ?: BusinessCalendar.parseAnyDate(raw.ngayTtbhTra)
                ?: BusinessCalendar.parseAnyDate(raw.ngayChuyen)
        } else null
        val daysInTransitBack = returnDateDt?.let { BusinessCalendar.calendarDaysBetween(it, today) }
        val pbhToShopDelayed = inTransitBack && daysInTransitBack != null && daysInTransitBack >= 3

        val shopRecvDt = BusinessCalendar.parseAnyDate(raw.ngayShopNhan)
        val daysSinceShopRecv = shopRecvDt?.let { BusinessCalendar.calendarDaysBetween(it, today) }
        val isAtShopPostRepair = (raw.viTri == SHOP_LOC ||
            (raw.viTri.startsWith("$SHOP_LOC ->") && raw.viTri.contains("T.ngân"))) &&
            raw.trangThai !in excludedClosedStatuses &&
            !raw.daTraKhach &&
            !abandonedRegex.containsMatchIn(raw.ghiChuPbh)
        val shopRecvOver3d = isAtShopPostRepair && daysSinceShopRecv != null && daysSinceShopRecv > 3

        val shopToPbhDelayed = inTargetStatus &&
            raw.viTri != PBH_LOC &&
            raw.viTri != TRANSIT_TO_SHOP &&
            calDays != null && calDays >= 3 &&
            !raw.hasLarkInfo

        val askPbh10d = inTargetStatus && calDays != null && calDays >= 10

        val hasSepRepairInfo = hasFaultOrRepairInfo(raw.ketQuaSua)
        val needSoFollowup = inTargetStatus &&
            raw.viTri != TRANSIT_TO_SHOP &&
            raw.viTri != SHOP_LOC &&
            bizDays != null && bizDays > missingInfoThreshold &&
            !hasSepRepairInfo &&
            !raw.hasLarkRepairUpdate &&
            !raw.skipFormFollowup

        // Determine SLA badge text & 4-column ChartBucket
        var slaBadge = ""
        var isOverdue = false
        var isWarning = false

        if (inTargetStatus && bizDays != null) {
            when {
                calToDue != null && calToDue < 0 -> {
                    isOverdue = true
                    slaBadge = "Quá hẹn khách ${-calToDue}N (${bizDays}N LV)"
                }
                bizDays > slaMax -> {
                    isOverdue = true
                    slaBadge = "Quá hạn SLA ($bizDays/$slaMax N LV)"
                }
                bizDays >= slaWarn -> {
                    isWarning = true
                    slaBadge = "Sắp đến hạn SLA ($bizDays/$slaMax N LV)"
                }
                calToDue != null && calToDue <= 2 -> {
                    isWarning = true
                    slaBadge = "Sắp đến hẹn khách còn ${calToDue}N (${bizDays}N LV)"
                }
                else -> {
                    slaBadge = "$bizDays/$slaMax ngày làm việc"
                }
            }
        }

        val isReadyReturn = inTransitBack ||
            (isAtShopPostRepair && !inTargetStatus) ||
            (raw.trangThai == "Hoàn thành" && !raw.daTraKhach && !abandonedRegex.containsMatchIn(raw.ghiChuPbh))
        val chartBucket = when {
            isReadyReturn -> ChartBucket.READY_RETURN
            isOverdue -> ChartBucket.OVERDUE
            isWarning -> ChartBucket.WARNING
            raw.trangThai == "Đang tiếp nhận" -> ChartBucket.JUST_RECEIVED
            else -> ChartBucket.IN_PROGRESS
        }

        val isShopExchange = isShopExchangeNew(raw.ketQuaSua, raw.ghiChuPbh, raw.larkNote)

        if (chartBucket == ChartBucket.READY_RETURN && slaBadge.isBlank()) {
            slaBadge = when {
                isShopExchange -> "Shop đổi mới cho khách"
                shopRecvOver3d -> "Shop nhận ${daysSinceShopRecv}N chưa trả"
                pbhToShopDelayed -> "Chuyển về ${daysInTransitBack}N chưa nhận"
                inTransitBack -> "Đang chuyển về shop"
                else -> "Về shop chờ hoàn tất"
            }
        } else if (chartBucket == ChartBucket.READY_RETURN && isShopExchange) {
            slaBadge = "Shop đổi mới cho khách"
        }

        val categoryBucket = when {
            chartBucket == ChartBucket.READY_RETURN -> CategoryBucket.READY_RETURN
            isShortSla -> CategoryBucket.SHORT_SLA
            paidRepairRegex.containsMatchIn(raw.loaiBh) -> CategoryBucket.PAID_REPAIR
            else -> CategoryBucket.BRAND_WARRANTY
        }

        return EvaluatedWarrantyOrder(
            raw = raw,
            note = note,
            isShortSla = isShortSla,
            slaWarnDays = slaWarn,
            slaMaxDays = slaMax,
            businessDaysElapsed = bizDays,
            calendarDaysElapsed = calDays,
            calendarDaysToDue = calToDue,
            expectedSlaDate = expectedSlaDate,
            chartBucket = chartBucket,
            categoryBucket = categoryBucket,
            slaBadgeText = slaBadge,
            isShopToPbhDelayed = shopToPbhDelayed,
            isInTransitBack = inTransitBack,
            daysInTransitBack = daysInTransitBack,
            isPbhToShopDelayed = pbhToShopDelayed,
            isAtShopPostRepair = isAtShopPostRepair,
            daysSinceShopRecv = daysSinceShopRecv,
            isShopRecvOver3d = shopRecvOver3d,
            isAskPbh10d = askPbh10d,
            isNeedSoFollowup = needSoFollowup,
            hasSepOrLarkInfo = hasSepRepairInfo || raw.hasLarkRepairUpdate || raw.skipFormFollowup,
            isShopExchangeNew = isShopExchange,
            locationShortLabel = formatLocationLabel(raw.viTri),
            ngayTnEpoch = BusinessCalendar.parseAnyDateTimeEpoch(raw.ngayTn),
            isZaloNew = raw.zaloNew
        )
    }
}
