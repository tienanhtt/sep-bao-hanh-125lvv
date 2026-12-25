package com.cps.sepwarranty.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class BusinessCalendarTest {

    @Test
    fun businessDays_skipsWeekendsAndVietnamHolidays() {
        // 2026-04-29 (Wed) -> 2026-05-04 (Mon):
        // Apr 30 (Thu - VN Holiday), May 1 (Fri - VN Holiday), May 2 (Sat), May 3 (Sun) are all skipped!
        // Only May 4 (Mon) counts = 1 business day.
        val start = LocalDate.of(2026, 4, 29)
        val end = LocalDate.of(2026, 5, 4)
        assertEquals(1, BusinessCalendar.businessDaysBetween(start, end))
    }

    @Test
    fun addBusinessDays_skipsTet2026Holidays() {
        // 2026-02-13 (Fri) + 2 business days:
        // Sat 14, Sun 15, Mon 16..Fri 20 (Tet), Sat 21, Sun 22 all skipped!
        // Day 1 = Mon 2026-02-23, Day 2 = Tue 2026-02-24
        val start = LocalDate.of(2026, 2, 13)
        assertEquals(LocalDate.of(2026, 2, 24), BusinessCalendar.addBusinessDays(start, 2))
    }

    @Test
    fun analyzer_appliesShortAndStandardSlaRulesCorrectly() {
        // 2026-12-09 (Wed) to 2026-12-18 (Fri) = 7 working days (skips Sat 12, Sun 13)
        val today = LocalDate.of(2026, 12, 18)
        val shortSlaOrder = WarrantyOrderRaw(
            so = "SO-TEST-1",
            ngayTn = "09/12/2026",
            henKhach = "25/12/2026",
            loaiBh = "Bảo hành 1 đổi 1",
            trangThai = "Đang sửa",
            viTri = "Phòng bảo hành CellphoneS:Đ.phối"
        )
        val eval = WarrantyAnalyzer.evaluate(shortSlaOrder, today = today)
        assertTrue(eval.isShortSla)
        assertEquals(7, eval.businessDaysElapsed)
        assertEquals(ChartBucket.WARNING, eval.chartBucket) // 7/7 = warning (overdue is > 7)

        // One more working day -> Mon 2026-12-21 = 8 working days -> OVERDUE
        val evalOverdue = WarrantyAnalyzer.evaluate(shortSlaOrder, today = LocalDate.of(2026, 12, 21))
        assertEquals(8, evalOverdue.businessDaysElapsed)
        assertEquals(ChartBucket.OVERDUE, evalOverdue.chartBucket)
    }

    @Test
    fun analyzer_keepsCustomerDueDateAndDelay3dOnCalendarDays() {
        val today = LocalDate.of(2026, 12, 19) // Saturday
        val order = WarrantyOrderRaw(
            so = "SO-TEST-2",
            ngayTn = "16/12/2026", // 3 calendar days ago (Wed -> Sat)
            henKhach = "18/12/2026", // 1 calendar day overdue
            loaiBh = "Bảo hành hãng",
            trangThai = "Đang tiếp nhận",
            viTri = "CPS-HCM-Q09-125LVV:T.tân"
        )
        val eval = WarrantyAnalyzer.evaluate(order, today = today)
        assertFalse(eval.isShortSla)
        assertEquals(3, eval.calendarDaysElapsed)
        assertEquals(2, eval.businessDaysElapsed) // Thu 17, Fri 18 (Sat 19 skipped)
        assertTrue(eval.isShopToPbhDelayed) // calendar days >= 3
        assertEquals(ChartBucket.OVERDUE, eval.chartBucket) // customer due date passed
    }

    @Test
    fun submitPbhButton_onlyEnabledWhenPastThresholdAndNoSepOrLarkInfo() {
        val today = LocalDate.of(2026, 12, 18)
        // 8 working days elapsed (past >7N LV standard threshold), NO SEP info, NO Lark info -> ENABLED
        val eligible = WarrantyOrderRaw(
            so = "SO-SUBMIT-1",
            ngayTn = "08/12/2026",
            loaiBh = "Bảo hành hãng",
            trangThai = "Đang sửa",
            viTri = "Phòng bảo hành CellphoneS:Đ.phối",
            ketQuaSua = "gửi hãng 09/12" // boilerplate only, not real repair info
        )
        assertTrue(WarrantyAnalyzer.evaluate(eligible, today = today).isNeedSoFollowup)

        // Same SO once SEP has real fault/repair info -> AUTO DISABLED
        val hasSep = eligible.copy(ketQuaSua = "Đã báo giá thay mainboard")
        val evalSep = WarrantyAnalyzer.evaluate(hasSep, today = today)
        assertFalse(evalSep.isNeedSoFollowup)
        assertTrue(evalSep.hasSepOrLarkInfo)

        // Same SO once Lark has repair update -> AUTO DISABLED
        val hasLark = eligible.copy(hasLarkRepairUpdate = true)
        val evalLark = WarrantyAnalyzer.evaluate(hasLark, today = today)
        assertFalse(evalLark.isNeedSoFollowup)
        assertTrue(evalLark.hasSepOrLarkInfo)
    }

    @Test
    fun readyReturn_detectsShopExchangeNewFromSepOrLarkIncludingNfd() {
        val larkExample = WarrantyOrderRaw(
            so = "SO.125LVV.26.12.000025",
            ngayTn = "12/12/2026",
            trangThai = "Hoàn thành",
            viTri = "Phòng bảo hành CellphoneS:Đ.phối -> CPS-HCM-Q09-125LVV:T.tân",
            larkNote = "THÔNG TIN \u200CĐỔI LỖI TỪ PBH : SO.125LVV.26.12.000025 SHOP ĐO\u0302\u0309I MO\u031B\u0301I CHO KHA\u0301CH"
        )
        val eval1 = WarrantyAnalyzer.evaluate(larkExample, today = LocalDate.of(2026, 12, 19))
        assertEquals(ChartBucket.READY_RETURN, eval1.chartBucket)
        assertTrue(eval1.isShopExchangeNew)

        val sepExample = WarrantyOrderRaw(
            so = "SO.125LVV.26.12.000026",
            ngayTn = "12/12/2026",
            trangThai = "Hoàn thành",
            viTri = "CPS-HCM-Q09-125LVV:T.tân",
            ketQuaSua = "Shop đổi mới cho khách - hoàn thành"
        )
        val eval2 = WarrantyAnalyzer.evaluate(sepExample, today = LocalDate.of(2026, 12, 19))
        assertEquals(ChartBucket.READY_RETURN, eval2.chartBucket)
        assertTrue(eval2.isShopExchangeNew)
    }
}
