package com.cps.sepwarranty.domain

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

/**
 * Vietnam business-day calendar for warranty center SLA calculations.
 * Automatically excludes Saturdays, Sundays, and Vietnam statutory public holidays
 * (2025-2030 built-in + user-configurable custom holidays).
 */
object BusinessCalendar {

    private val isoFormatter = DateTimeFormatter.ISO_LOCAL_DATE

    val defaultVnHolidays: Set<LocalDate> = setOf(
        // 2025
        "2025-01-01", "2025-01-27", "2025-01-28", "2025-01-29", "2025-01-30", "2025-01-31",
        "2025-04-07", "2025-04-30", "2025-05-01", "2025-09-01", "2025-09-02",
        // 2026
        "2026-01-01", "2026-02-16", "2026-02-17", "2026-02-18", "2026-02-19", "2026-02-20",
        "2026-04-26", "2026-04-27", "2026-04-30", "2026-05-01", "2026-09-02", "2026-09-03",
        // 2027
        "2027-01-01", "2027-02-05", "2027-02-06", "2027-02-07", "2027-02-08", "2027-02-09", "2027-02-10",
        "2027-04-16", "2027-04-30", "2027-05-01", "2027-05-03", "2027-09-02", "2027-09-03",
        // 2028
        "2028-01-01", "2028-01-03", "2028-01-25", "2028-01-26", "2028-01-27", "2028-01-28", "2028-01-31",
        "2028-04-04", "2028-04-30", "2028-05-01", "2028-05-02", "2028-09-02", "2028-09-04",
        // 2029
        "2029-01-01", "2029-02-12", "2029-02-13", "2029-02-14", "2029-02-15", "2029-02-16",
        "2029-04-23", "2029-04-30", "2029-05-01", "2029-09-02", "2029-09-03",
        // 2030
        "2030-01-01", "2030-02-02", "2030-02-03", "2030-02-04", "2030-02-05", "2030-02-06", "2030-02-07",
        "2030-04-12", "2030-04-30", "2030-05-01", "2030-09-02", "2030-09-03"
    ).map { LocalDate.parse(it, isoFormatter) }.toSet()

    fun isWorkingDay(date: LocalDate, holidays: Set<LocalDate> = defaultVnHolidays): Boolean {
        if (date.dayOfWeek == DayOfWeek.SATURDAY || date.dayOfWeek == DayOfWeek.SUNDAY) {
            return false
        }
        return !holidays.contains(date)
    }

    /**
     * Counts working days strictly after [startDate] up to and including [endDate].
     * Negative if [endDate] is before [startDate].
     * Matches Get-BusinessDays in analyze_sep.ps1.
     */
    fun businessDaysBetween(
        startDate: LocalDate,
        endDate: LocalDate,
        holidays: Set<LocalDate> = defaultVnHolidays
    ): Int {
        if (endDate == startDate) return 0
        val sign = if (endDate.isBefore(startDate)) -1 else 1
        val from = if (sign == 1) startDate else endDate
        val to = if (sign == 1) endDate else startDate
        var days = 0
        var cur = from.plusDays(1)
        while (!cur.isAfter(to)) {
            if (isWorkingDay(cur, holidays)) {
                days++
            }
            cur = cur.plusDays(1)
        }
        return days * sign
    }

    /**
     * Adds [businessDays] working days to [startDate], automatically skipping
     * Saturdays, Sundays, and Vietnam public holidays.
     */
    fun addBusinessDays(
        startDate: LocalDate,
        businessDays: Int,
        holidays: Set<LocalDate> = defaultVnHolidays
    ): LocalDate {
        if (businessDays <= 0) return startDate
        var remaining = businessDays
        var cur = startDate
        while (remaining > 0) {
            cur = cur.plusDays(1)
            if (isWorkingDay(cur, holidays)) {
                remaining--
            }
        }
        return cur
    }

    fun calendarDaysBetween(startDate: LocalDate, endDate: LocalDate): Int {
        return ChronoUnit.DAYS.between(startDate, endDate).toInt()
    }

    fun parseAnyDate(raw: String?): LocalDate? {
        if (raw.isNullOrBlank()) return null
        val cleaned = raw.trim()
        val dateOnly = cleaned.substringBefore(" ")
        val patterns = listOf(
            "yyyy-MM-dd",
            "dd/MM/yyyy",
            "dd/MM/yy",
            "dd-MM-yyyy",
            "dd-MM-yy"
        )
        for (pattern in patterns) {
            try {
                return LocalDate.parse(dateOnly, DateTimeFormatter.ofPattern(pattern))
            } catch (_: Exception) {
                // try next pattern
            }
        }
        return null
    }

    fun parseAnyDateTimeEpoch(raw: String?): Long {
        if (raw.isNullOrBlank()) return 0L
        val cleaned = raw.trim()
        val dtPatterns = listOf(
            "yyyy-MM-dd HH:mm",
            "dd/MM/yyyy HH:mm",
            "dd/MM/yy HH:mm",
            "dd-MM-yyyy HH:mm",
            "dd-MM-yy HH:mm"
        )
        for (pattern in dtPatterns) {
            try {
                return LocalDateTime.parse(cleaned, DateTimeFormatter.ofPattern(pattern))
                    .toEpochSecond(ZoneOffset.UTC)
            } catch (_: Exception) {
                // try next
            }
        }
        return parseAnyDate(cleaned)?.atStartOfDay()?.toEpochSecond(ZoneOffset.UTC) ?: 0L
    }

    fun formatVnDate(date: LocalDate?): String {
        if (date == null) return "—"
        return date.format(DateTimeFormatter.ofPattern("dd/MM/yyyy"))
    }
}
