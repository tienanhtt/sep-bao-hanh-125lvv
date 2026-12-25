package com.cps.sepwarranty.ui.theme

import androidx.compose.ui.graphics.Color

val PrimaryBlue = Color(0xFF1D4ED8)
val PrimaryDark = Color(0xFF0F172A)
val SurfaceLight = Color(0xFFF8FAFC)
val CardLight = Color(0xFFFFFFFF)
val SurfaceDark = Color(0xFF0B1120)
val CardDark = Color(0xFF1E293B)

// 5-stage status colors in exact requested order:
// Vừa tiếp nhận (Đỏ) -> Đang xử lý ở TTBH (Vàng) -> Sắp quá hạn (Cam) -> Quá hạn (Đỏ) -> Chờ hoàn tất tại shop (Xanh lá)
val StatusJustReceived = Color(0xFFEF4444)
val StatusInProgress = Color(0xFFCA8A04)
val StatusWarning = Color(0xFFF97316)
val StatusOverdue = Color(0xFFB91C1C)
val StatusReadyReturn = Color(0xFF16A34A)
val StatusShopExchange = Color(0xFF0284C7) // Xanh nước: PBH yêu cầu Shop đổi mới cho khách

val AlertDelayColor = Color(0xFFB45309)
val AlertAskPbhColor = Color(0xFF7C3AED)
val AlertZaloColor = Color(0xFF0284C7)
