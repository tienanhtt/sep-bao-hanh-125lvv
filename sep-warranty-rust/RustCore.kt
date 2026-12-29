package com.cps.sepwarranty.domain

import org.json.JSONObject
import org.json.JSONArray
import java.time.LocalDate

internal object RustCore {
    init { System.loadLibrary("sep_warranty") }
    private external fun call(input: String): String
    fun request(input: JSONObject): JSONObject {
        val response = JSONObject(call(input.toString()))
        if (response.has("error")) error(response.getString("error"))
        return response
    }
}

fun computeStockEta(stockOtherShops: String): Pair<Int, String> {
    val result = RustCore.request(JSONObject().put("op","eta").put("shops",stockOtherShops))
    return result.getInt("days") to result.getString("label")
}

object WarrantyAnalyzer {
    fun batch(items: List<Pair<WarrantyOrderRaw, LocalNote>>, today: LocalDate,
              holidays: Set<LocalDate>): List<EvaluatedWarrantyOrder> {
        val dates = JSONArray(holidays.map { it.toString() })
        return items.chunked(64).flatMap { group ->
            val orders = JSONArray()
            group.forEach { orders.put(encode(it.first)) }
            val rows = RustCore.request(JSONObject().put("op","batch").put("orders",orders)
                .put("today",today.toString()).put("holidays",dates)).getJSONArray("rows")
            check(rows.length() == group.size)
            group.mapIndexed { index, (raw, note) -> decode(raw, note, rows.getJSONObject(index)) }
        }
    }

    fun evaluate(raw: WarrantyOrderRaw, note: LocalNote = LocalNote(raw.so),
                 today: LocalDate = LocalDate.now(),
                 holidays: Set<LocalDate> = BusinessCalendar.defaultVnHolidays): EvaluatedWarrantyOrder {
        return batch(listOf(raw to note), today, holidays).single()
    }

    private fun encode(raw: WarrantyOrderRaw) = JSONObject()
            .put("ngay_tn",raw.ngayTn).put("hen_khach",raw.henKhach)
            .put("loai_bh",raw.loaiBh).put("mo_ta_tn",raw.moTaTn)
            .put("trang_thai",raw.trangThai).put("vi_tri",raw.viTri)
            .put("da_tra_khach",raw.daTraKhach).put("ghi_chu_pbh",raw.ghiChuPbh)
            .put("lark_return_date",raw.larkReturnDate).put("ngay_ttbh_tra",raw.ngayTtbhTra)
            .put("ngay_chuyen",raw.ngayChuyen).put("ngay_shop_nhan",raw.ngayShopNhan)
            .put("ket_qua_sua",raw.ketQuaSua).put("lark_note",raw.larkNote)
            .put("has_lark_info",raw.hasLarkInfo).put("has_lark_repair_update",raw.hasLarkRepairUpdate)
            .put("skip_form_followup",raw.skipFormFollowup).put("zalo_new",raw.zaloNew)

    private fun decode(raw: WarrantyOrderRaw, note: LocalNote, data: JSONObject): EvaluatedWarrantyOrder {
        fun number(key:String) = if(data.isNull(key)) null else data.getInt(key)
        return EvaluatedWarrantyOrder(
            raw=raw, note=note, isShortSla=data.getBoolean("isShort"),
            slaWarnDays=data.getInt("slaWarn"), slaMaxDays=data.getInt("slaMax"),
            businessDaysElapsed=number("biz"), calendarDaysElapsed=number("cal"),
            calendarDaysToDue=number("calToDue"),
            expectedSlaDate=if(data.isNull("expectedSla")) null else LocalDate.parse(data.getString("expectedSla")),
            chartBucket=ChartBucket.valueOf(data.getString("bucket")),
            categoryBucket=CategoryBucket.valueOf(data.getString("cat")),
            slaBadgeText=data.getString("badge"), isShopToPbhDelayed=data.getBoolean("shopToPbhDelayed"),
            isInTransitBack=data.getBoolean("transit"), daysInTransitBack=number("back"),
            isPbhToShopDelayed=data.getBoolean("backDelayed"), isAtShopPostRepair=data.getBoolean("post"),
            daysSinceShopRecv=number("recv"), isShopRecvOver3d=data.getBoolean("recvOver"),
            isAskPbh10d=data.getBoolean("askPbh10d"), isNeedSoFollowup=data.getBoolean("needSubmit"),
            hasSepOrLarkInfo=data.getBoolean("hasSepOrLark"), isShopExchangeNew=data.getBoolean("isShopExchange"),
            locationShortLabel=data.getString("locationShortLabel"),
            ngayTnEpoch=BusinessCalendar.parseAnyDateTimeEpoch(raw.ngayTn), isZaloNew=raw.zaloNew
        )
    }
}