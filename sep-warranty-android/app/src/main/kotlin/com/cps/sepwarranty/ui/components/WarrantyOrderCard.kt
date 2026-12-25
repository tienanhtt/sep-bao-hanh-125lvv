package com.cps.sepwarranty.ui.components

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.outlined.Bookmark
import androidx.compose.material.icons.outlined.ContentCopy
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.cps.sepwarranty.domain.BusinessCalendar
import com.cps.sepwarranty.domain.ChartBucket
import com.cps.sepwarranty.domain.EvaluatedWarrantyOrder
import com.cps.sepwarranty.domain.computeStockEta
import com.cps.sepwarranty.ui.theme.AlertAskPbhColor
import com.cps.sepwarranty.ui.theme.AlertDelayColor
import com.cps.sepwarranty.ui.theme.AlertZaloColor
import com.cps.sepwarranty.ui.theme.StatusInProgress
import com.cps.sepwarranty.ui.theme.StatusJustReceived
import com.cps.sepwarranty.ui.theme.StatusOverdue
import com.cps.sepwarranty.ui.theme.StatusReadyReturn
import com.cps.sepwarranty.ui.theme.StatusShopExchange
import com.cps.sepwarranty.ui.theme.StatusWarning

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun WarrantyOrderCard(
    item: EvaluatedWarrantyOrder,
    onClick: () -> Unit,
    onCopySo: (String) -> Unit,
    onSubmitPbh: (EvaluatedWarrantyOrder) -> Unit,
    onRequestStock: (EvaluatedWarrantyOrder) -> Unit,
    modifier: Modifier = Modifier
) {
    val accentColor = when (item.chartBucket) {
        ChartBucket.JUST_RECEIVED -> StatusJustReceived
        ChartBucket.IN_PROGRESS -> StatusInProgress
        ChartBucket.WARNING -> StatusWarning
        ChartBucket.OVERDUE -> StatusOverdue
        ChartBucket.READY_RETURN -> if (item.isShopExchangeNew) StatusShopExchange else StatusReadyReturn
    }

    val hasPersonalMark = item.note.checkedFollowUp ||
        item.note.checkedAskPbh ||
        item.note.checkedZalo ||
        item.note.personalNote.isNotBlank()

    val cardInteraction = remember { MutableInteractionSource() }
    val isPressed by cardInteraction.collectIsPressedAsState()
    val cardScale by animateFloatAsState(
        targetValue = if (isPressed) 0.975f else 1f,
        animationSpec = spring(dampingRatio = 0.68f, stiffness = Spring.StiffnessMedium),
        label = "cardScale_${item.raw.so}"
    )
    val animatedProgress by animateFloatAsState(
        targetValue = item.slaProgressRatio.coerceIn(0f, 1f),
        animationSpec = spring(dampingRatio = 0.82f, stiffness = Spring.StiffnessLow),
        label = "progress_${item.raw.so}"
    )

    Card(
        modifier = modifier
            .fillMaxWidth()
            .graphicsLayer {
                scaleX = cardScale
                scaleY = cardScale
            }
            .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(16.dp))
            .clickable(
                interactionSource = cardInteraction,
                indication = null,
                onClick = onClick
            ),
        shape = RoundedCornerShape(16.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
        elevation = CardDefaults.cardElevation(defaultElevation = 0.dp)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(IntrinsicSize.Min)
        ) {
            Box(
                modifier = Modifier
                    .width(5.dp)
                    .fillMaxHeight()
                    .background(accentColor)
            )
            Column(
                modifier = Modifier
                    .weight(1f)
                    .padding(horizontal = 12.dp, vertical = 10.dp)
            ) {
                // Header: SO code + copy + SLA badge
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.weight(1f)
                    ) {
                        Text(
                            text = item.raw.so,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Bold,
                            fontSize = 13.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        IconButton(
                            onClick = { onCopySo(item.raw.so) },
                            modifier = Modifier.size(28.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Outlined.ContentCopy,
                                contentDescription = "Copy mã SO",
                                modifier = Modifier.size(15.dp),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                        if (hasPersonalMark) {
                            Icon(
                                imageVector = Icons.Outlined.Bookmark,
                                contentDescription = "Có ghi chú ngoài ca",
                                modifier = Modifier.size(15.dp),
                                tint = MaterialTheme.colorScheme.primary
                            )
                        }
                    }

                    StatusPill(
                        text = item.slaBadgeText.ifBlank { item.chartBucket.shortLabel },
                        color = accentColor
                    )
                }

                Spacer(modifier = Modifier.height(3.dp))

                // Product name
                Text(
                    text = item.raw.sanPham.ifBlank { "(Chưa có tên sản phẩm)" },
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )

                Spacer(modifier = Modifier.height(4.dp))

                // Business-day SLA progress bar (excludes Sat/Sun/VN holidays)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    LinearProgressIndicator(
                        progress = { animatedProgress },
                        modifier = Modifier
                            .weight(1f)
                            .height(6.dp)
                            .clip(RoundedCornerShape(3.dp)),
                        color = accentColor,
                        trackColor = accentColor.copy(alpha = 0.16f)
                    )
                    Text(
                        text = "Hạn TTBH: ${BusinessCalendar.formatVnDate(item.expectedSlaDate)}",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontSize = 11.sp
                    )
                }

                Spacer(modifier = Modifier.height(6.dp))

                // SEP location status ("Tại") & customer due date
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = item.locationShortLabel,
                        style = MaterialTheme.typography.labelSmall,
                        fontWeight = FontWeight.SemiBold,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    Text(
                        text = "Hẹn: ${item.raw.henKhach.ifBlank { "—" }}",
                        style = MaterialTheme.typography.labelSmall,
                        fontWeight = FontWeight.Medium,
                        color = if ((item.calendarDaysToDue ?: 99) < 0) StatusOverdue else MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }

                // Compact operational alert badges + personal note preview
                val isExchangeIncompleteSep = item.raw.larkNote.contains("CHƯA HOÀN THÀNH TRÊN SEP", ignoreCase = true)
                val hasVisibleCardTags = item.hasDelay3dAlert ||
                    item.isNeedSoFollowup ||
                    item.isZaloNew ||
                    isExchangeIncompleteSep ||
                    (item.chartBucket == ChartBucket.READY_RETURN && item.isShopExchangeNew)
                if (hasVisibleCardTags || item.note.personalNote.isNotBlank()) {
                    Spacer(modifier = Modifier.height(6.dp))
                    if (hasVisibleCardTags) {
                        FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            if (isExchangeIncompleteSep) {
                                MiniTag("⚠ Đổi lỗi chưa HT trên SEP", StatusWarning)
                            }
                            if (item.chartBucket == ChartBucket.READY_RETURN && item.isShopExchangeNew) {
                                MiniTag("Đổi mới tại Shop", StatusShopExchange)
                                when (item.raw.stockStatus) {
                                    "IN_SHOP" -> MiniTag("Có hàng tại Shop (SL: ${item.raw.stockShopQty})", StatusReadyReturn)
                                    "OTHER_SHOPS" -> MiniTag("Shop khác có hàng", StatusWarning)
                                    "OUT_OF_STOCK" -> MiniTag("Hết hàng khả dụng", StatusOverdue)
                                }
                            }
                            if (item.isShopToPbhDelayed) {
                                MiniTag("Shop→PBH ${item.calendarDaysElapsed}N", AlertDelayColor)
                            }
                            if (item.isPbhToShopDelayed) {
                                MiniTag("PBH→Shop ${item.daysInTransitBack}N", AlertDelayColor)
                            }
                            if (item.isShopRecvOver3d) {
                                MiniTag("Shop nhận ${item.daysSinceShopRecv}N", AlertDelayColor)
                            }
                            if (item.isNeedSoFollowup) {
                                MiniTag("Thiếu TT >${if (item.isShortSla) 5 else 7}N LV", AlertAskPbhColor)
                            }
                            if (item.isZaloNew) {
                                MiniTag("Mới sang PBH", AlertZaloColor)
                            }
                        }
                    }
                    if (item.note.personalNote.isNotBlank()) {
                        Spacer(modifier = Modifier.height(4.dp))
                        Text(
                            text = "Ghi chú: ${item.note.personalNote}",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.primary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }

                // Shop exchange SO: "Xin hàng" -> "Đã xin hàng" (local or Lark 125LVV _ ĐƠN HÀNG) -> "Đã có hàng"
                if (item.isShopExchangeNew) {
                    val reqAt = item.note.stockRequestedAt
                    val reqBy = item.raw.stockRequestedBy
                    val isRequested = reqAt.isNotBlank() || reqBy.isNotBlank()
                    if (item.raw.stockStatus == "IN_SHOP" && isRequested) {
                        Spacer(modifier = Modifier.height(8.dp))
                        FilledTonalButton(
                            onClick = { onClick() },
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(34.dp),
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.filledTonalButtonColors(
                                containerColor = StatusReadyReturn,
                                contentColor = Color.White
                            ),
                            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 12.dp, vertical = 0.dp)
                        ) {
                            Text(
                                text = "✓ Đã có hàng tại Shop (SL: ${item.raw.stockShopQty})",
                                fontSize = 11.5.sp,
                                fontWeight = FontWeight.Bold,
                                maxLines = 1
                            )
                        }
                    } else if (isRequested && item.raw.stockStatus != "IN_SHOP") {
                        val lbl = item.raw.stockAck.ifBlank { reqBy.ifBlank { item.note.stockRequestRegionLabel.ifBlank { computeStockEta(item.raw.stockOtherShops).second } } }
                        Spacer(modifier = Modifier.height(8.dp))
                        FilledTonalButton(
                            onClick = { onRequestStock(item) },
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(34.dp),
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.filledTonalButtonColors(
                                containerColor = Color(0xFFD97706),
                                contentColor = Color.White
                            ),
                            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 12.dp, vertical = 0.dp)
                        ) {
                            Text(
                                text = "✓ Đã xin hàng • $lbl",
                                fontSize = 11.5.sp,
                                fontWeight = FontWeight.Bold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    } else if (item.raw.stockStatus == "OTHER_SHOPS") {
                        Spacer(modifier = Modifier.height(8.dp))
                        FilledTonalButton(
                            onClick = { onRequestStock(item) },
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(34.dp),
                            shape = RoundedCornerShape(10.dp),
                            colors = ButtonDefaults.filledTonalButtonColors(
                                containerColor = StatusShopExchange,
                                contentColor = Color.White
                            ),
                            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 12.dp, vertical = 0.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Outlined.ContentCopy,
                                contentDescription = null,
                                modifier = Modifier.size(14.dp)
                            )
                            Spacer(modifier = Modifier.width(6.dp))
                            Text(
                                text = "Xin hàng (Copy mẫu Lark)",
                                fontSize = 11.5.sp,
                                fontWeight = FontWeight.Bold,
                                maxLines = 1
                            )
                        }
                    }
                } else if (item.isNeedSoFollowup || item.raw.larkSubmittedAt.isNotBlank() || item.note.submittedAtText.isNotBlank()) {
                    // Conditional Submit hỏi PBH button: switches to "Đã submit" when asked in PBH_125LVV_HCM or clicked
                    val subAt = item.raw.larkSubmittedAt.ifBlank { item.note.submittedAtText }
                    val isAlreadySubmitted = subAt.isNotBlank()
                    Spacer(modifier = Modifier.height(8.dp))
                    FilledTonalButton(
                        onClick = { onSubmitPbh(item) },
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(34.dp),
                        shape = RoundedCornerShape(10.dp),
                        colors = ButtonDefaults.filledTonalButtonColors(
                            containerColor = if (isAlreadySubmitted) Color(0xFF0F766E) else AlertAskPbhColor,
                            contentColor = Color.White
                        ),
                        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 12.dp, vertical = 0.dp)
                    ) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Outlined.Send,
                            contentDescription = null,
                            modifier = Modifier.size(14.dp)
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            text = if (isAlreadySubmitted) {
                                "✓ Đã submit hỏi PBH ($subAt)"
                            } else {
                                "Submit hỏi PBH (Copy SO & mở Form)"
                            },
                            fontSize = 11.5.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun StatusPill(text: String, color: Color) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(color.copy(alpha = 0.14f))
            .padding(horizontal = 8.dp, vertical = 3.dp)
    ) {
        Text(
            text = text,
            color = color,
            fontSize = 10.5.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1
        )
    }
}

@Composable
private fun MiniTag(text: String, color: Color) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .background(color.copy(alpha = 0.12f))
            .padding(horizontal = 6.dp, vertical = 2.dp)
    ) {
        Text(
            text = text,
            color = color,
            fontSize = 10.sp,
            fontWeight = FontWeight.SemiBold
        )
    }
}
