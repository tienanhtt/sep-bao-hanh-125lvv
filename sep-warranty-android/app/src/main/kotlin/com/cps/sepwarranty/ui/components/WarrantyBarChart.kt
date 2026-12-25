package com.cps.sepwarranty.ui.components

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.KeyboardArrowDown
import androidx.compose.material.icons.outlined.KeyboardArrowUp
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.cps.sepwarranty.domain.AlertChip
import com.cps.sepwarranty.domain.CategoryBucket
import com.cps.sepwarranty.domain.ChartBucket
import com.cps.sepwarranty.domain.GroupMode
import com.cps.sepwarranty.ui.theme.AlertAskPbhColor
import com.cps.sepwarranty.ui.theme.AlertDelayColor
import com.cps.sepwarranty.ui.theme.AlertZaloColor
import com.cps.sepwarranty.ui.theme.StatusInProgress
import com.cps.sepwarranty.ui.theme.StatusJustReceived
import com.cps.sepwarranty.ui.theme.StatusOverdue
import com.cps.sepwarranty.ui.theme.StatusReadyReturn
import com.cps.sepwarranty.ui.theme.StatusWarning

private data class BarItem(
    val id: String,
    val label: String,
    val count: Int,
    val color: Color,
    val selected: Boolean,
    val onClick: () -> Unit
)

@Composable
fun WarrantyBarChartSection(
    totalCount: Int,
    expanded: Boolean,
    onToggleExpand: () -> Unit,
    groupMode: GroupMode,
    statusCounts: Map<ChartBucket, Int>,
    categoryCounts: Map<CategoryBucket, Int>,
    alertCounts: Map<AlertChip, Int>,
    selectedStatusBucket: ChartBucket?,
    selectedCategoryBucket: CategoryBucket?,
    selectedAlertChip: AlertChip?,
    onGroupModeChange: (GroupMode) -> Unit,
    onStatusBucketClick: (ChartBucket) -> Unit,
    onCategoryBucketClick: (CategoryBucket) -> Unit,
    onAlertChipClick: (AlertChip) -> Unit,
    modifier: Modifier = Modifier
) {
    val bars: List<BarItem> = when (groupMode) {
        GroupMode.BY_STATUS -> listOf(
            BarItem(
                id = ChartBucket.JUST_RECEIVED.name,
                label = ChartBucket.JUST_RECEIVED.shortLabel,
                count = statusCounts[ChartBucket.JUST_RECEIVED] ?: 0,
                color = StatusJustReceived,
                selected = selectedStatusBucket == ChartBucket.JUST_RECEIVED,
                onClick = { onStatusBucketClick(ChartBucket.JUST_RECEIVED) }
            ),
            BarItem(
                id = ChartBucket.IN_PROGRESS.name,
                label = ChartBucket.IN_PROGRESS.shortLabel,
                count = statusCounts[ChartBucket.IN_PROGRESS] ?: 0,
                color = StatusInProgress,
                selected = selectedStatusBucket == ChartBucket.IN_PROGRESS,
                onClick = { onStatusBucketClick(ChartBucket.IN_PROGRESS) }
            ),
            BarItem(
                id = ChartBucket.WARNING.name,
                label = ChartBucket.WARNING.shortLabel,
                count = statusCounts[ChartBucket.WARNING] ?: 0,
                color = StatusWarning,
                selected = selectedStatusBucket == ChartBucket.WARNING,
                onClick = { onStatusBucketClick(ChartBucket.WARNING) }
            ),
            BarItem(
                id = ChartBucket.OVERDUE.name,
                label = ChartBucket.OVERDUE.shortLabel,
                count = statusCounts[ChartBucket.OVERDUE] ?: 0,
                color = StatusOverdue,
                selected = selectedStatusBucket == ChartBucket.OVERDUE,
                onClick = { onStatusBucketClick(ChartBucket.OVERDUE) }
            ),
            BarItem(
                id = ChartBucket.READY_RETURN.name,
                label = ChartBucket.READY_RETURN.shortLabel,
                count = statusCounts[ChartBucket.READY_RETURN] ?: 0,
                color = StatusReadyReturn,
                selected = selectedStatusBucket == ChartBucket.READY_RETURN,
                onClick = { onStatusBucketClick(ChartBucket.READY_RETURN) }
            )
        )
        GroupMode.BY_CATEGORY -> listOf(
            BarItem(
                id = CategoryBucket.SHORT_SLA.name,
                label = CategoryBucket.SHORT_SLA.shortLabel,
                count = categoryCounts[CategoryBucket.SHORT_SLA] ?: 0,
                color = StatusWarning,
                selected = selectedCategoryBucket == CategoryBucket.SHORT_SLA,
                onClick = { onCategoryBucketClick(CategoryBucket.SHORT_SLA) }
            ),
            BarItem(
                id = CategoryBucket.BRAND_WARRANTY.name,
                label = CategoryBucket.BRAND_WARRANTY.shortLabel,
                count = categoryCounts[CategoryBucket.BRAND_WARRANTY] ?: 0,
                color = StatusInProgress,
                selected = selectedCategoryBucket == CategoryBucket.BRAND_WARRANTY,
                onClick = { onCategoryBucketClick(CategoryBucket.BRAND_WARRANTY) }
            ),
            BarItem(
                id = CategoryBucket.PAID_REPAIR.name,
                label = CategoryBucket.PAID_REPAIR.shortLabel,
                count = categoryCounts[CategoryBucket.PAID_REPAIR] ?: 0,
                color = AlertAskPbhColor,
                selected = selectedCategoryBucket == CategoryBucket.PAID_REPAIR,
                onClick = { onCategoryBucketClick(CategoryBucket.PAID_REPAIR) }
            ),
            BarItem(
                id = CategoryBucket.READY_RETURN.name,
                label = CategoryBucket.READY_RETURN.shortLabel,
                count = categoryCounts[CategoryBucket.READY_RETURN] ?: 0,
                color = StatusReadyReturn,
                selected = selectedCategoryBucket == CategoryBucket.READY_RETURN,
                onClick = { onCategoryBucketClick(CategoryBucket.READY_RETURN) }
            )
        )
    }

    val haptic = LocalHapticFeedback.current
    val hasAnySelection = bars.any { it.selected }
    val maxVal = (bars.maxOfOrNull { it.count } ?: 1).coerceAtLeast(1)

    Card(
        modifier = modifier
            .fillMaxWidth()
            .animateContentSize(
                animationSpec = spring(
                    dampingRatio = 0.88f,
                    stiffness = 180f
                )
            )
            .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(20.dp)),
        shape = RoundedCornerShape(20.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
        elevation = CardDefaults.cardElevation(defaultElevation = 0.dp)
    ) {
        AnimatedContent(
            targetState = expanded,
            transitionSpec = {
                (fadeIn(tween(380)) + expandVertically(
                    animationSpec = spring(dampingRatio = 0.88f, stiffness = 180f)
                )) togetherWith (fadeOut(tween(260)) + shrinkVertically(
                    animationSpec = spring(dampingRatio = 0.88f, stiffness = 180f)
                ))
            },
            label = "overviewCollapse"
        ) { isExpanded ->
            if (!isExpanded) {
                // Sleek 1-line compact collapsed summary bar (tap to expand)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            onToggleExpand()
                        }
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text(
                        text = "Tổng quan ($totalCount)",
                        style = MaterialTheme.typography.labelLarge,
                        fontWeight = FontWeight.Bold
                    )
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        bars.forEach { b ->
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(3.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(7.dp)
                                        .clip(CircleShape)
                                        .background(b.color)
                                )
                                Text(
                                    text = b.count.toString(),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = b.color
                                )
                            }
                        }
                        Icon(
                            imageVector = Icons.Outlined.KeyboardArrowDown,
                            contentDescription = "Mở rộng tổng quan",
                            modifier = Modifier.size(18.dp),
                            tint = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            } else {
                Column(modifier = Modifier.padding(14.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.clickable {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onToggleExpand()
                            }
                        ) {
                            Column {
                                Text(
                                    text = "Tổng quan $totalCount đơn SO",
                                    style = MaterialTheme.typography.titleSmall,
                                    fontWeight = FontWeight.Bold
                                )
                                Text(
                                    text = "Chạm cột để lọc danh sách bên dưới",
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                            Icon(
                                imageVector = Icons.Outlined.KeyboardArrowUp,
                                contentDescription = "Thu gọn tổng quan",
                                modifier = Modifier
                                    .padding(start = 4.dp)
                                    .size(18.dp),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }

                SingleChoiceSegmentedButtonRow {
                    GroupMode.entries.forEachIndexed { idx, mode ->
                        SegmentedButton(
                            shape = SegmentedButtonDefaults.itemShape(idx, GroupMode.entries.size),
                            selected = groupMode == mode,
                            onClick = { onGroupModeChange(mode) },
                            icon = {}
                        ) {
                            Text(
                                text = if (mode == GroupMode.BY_STATUS) "Trạng thái" else "Loại BH",
                                fontSize = 11.sp,
                                maxLines = 1
                            )
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.height(14.dp))

            // 4-column interactive bar chart
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(148.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.Bottom
            ) {
                bars.forEach { bar ->
                    val targetFraction = if (bar.count == 0) 0.06f else (bar.count.toFloat() / maxVal.toFloat()).coerceIn(0.14f, 1f)
                    val animatedFraction by animateFloatAsState(
                        targetValue = targetFraction,
                        animationSpec = spring(
                            dampingRatio = 0.74f,
                            stiffness = Spring.StiffnessLow
                        ),
                        label = "bar_${bar.id}"
                    )
                    val barInteraction = remember { MutableInteractionSource() }
                    val isBarPressed by barInteraction.collectIsPressedAsState()
                    val barScale by animateFloatAsState(
                        targetValue = when {
                            isBarPressed -> 0.94f
                            bar.selected -> 1.03f
                            else -> 1f
                        },
                        animationSpec = spring(
                            dampingRatio = 0.65f,
                            stiffness = Spring.StiffnessMedium
                        ),
                        label = "scale_${bar.id}"
                    )
                    val dimAlpha by animateFloatAsState(
                        targetValue = if (hasAnySelection && !bar.selected) 0.36f else 1f,
                        animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
                        label = "alpha_${bar.id}"
                    )

                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .graphicsLayer {
                                scaleX = barScale
                                scaleY = barScale
                            }
                            .clip(RoundedCornerShape(12.dp))
                            .clickable(
                                interactionSource = barInteraction,
                                indication = null,
                                onClick = {
                                    haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    bar.onClick()
                                }
                            )
                            .then(
                                if (bar.selected) {
                                    Modifier
                                        .background(bar.color.copy(alpha = 0.09f))
                                        .border(1.5.dp, bar.color, RoundedCornerShape(12.dp))
                                } else {
                                    Modifier
                                }
                            )
                            .padding(vertical = 6.dp, horizontal = 4.dp)
                            .alpha(dimAlpha),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Bottom
                    ) {
                        Text(
                            text = bar.count.toString(),
                            style = MaterialTheme.typography.titleMedium,
                            fontWeight = FontWeight.ExtraBold,
                            color = bar.color
                        )
                        Spacer(modifier = Modifier.height(4.dp))
                        Box(
                            modifier = Modifier
                                .fillMaxWidth(0.72f)
                                .height(84.dp),
                            contentAlignment = Alignment.BottomCenter
                        ) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height((84f * animatedFraction).dp)
                                    .clip(RoundedCornerShape(topStart = 10.dp, topEnd = 10.dp, bottomStart = 4.dp, bottomEnd = 4.dp))
                                    .background(bar.color)
                            )
                        }
                        Spacer(modifier = Modifier.height(6.dp))
                        Text(
                            text = bar.label,
                            style = MaterialTheme.typography.labelSmall,
                            fontWeight = if (bar.selected) FontWeight.Bold else FontWeight.Medium,
                            textAlign = TextAlign.Center,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            color = MaterialTheme.colorScheme.onSurface
                        )
                    }
                }
            }

            Spacer(modifier = Modifier.height(10.dp))

            // 3 sleek operational alert pill chips
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                AlertChip.entries.forEach { chip ->
                    val count = alertCounts[chip] ?: 0
                    val accent = when (chip) {
                        AlertChip.DELAY_3D -> AlertDelayColor
                        AlertChip.ASK_PBH -> AlertAskPbhColor
                        AlertChip.ZALO_UPDATE -> AlertZaloColor
                    }
                    val shortTitle = when (chip) {
                        AlertChip.DELAY_3D -> "Tồn ≥3N"
                        AlertChip.ASK_PBH -> "Hỏi PBH"
                        AlertChip.ZALO_UPDATE -> "Zalo"
                    }
                    val selected = selectedAlertChip == chip
                    val chipInteraction = remember { MutableInteractionSource() }
                    val isChipPressed by chipInteraction.collectIsPressedAsState()
                    val chipScale by animateFloatAsState(
                        targetValue = if (isChipPressed) 0.94f else 1f,
                        animationSpec = spring(dampingRatio = 0.65f, stiffness = Spring.StiffnessMedium),
                        label = "chipScale_${chip.name}"
                    )
                    val bgColor by animateColorAsState(
                        targetValue = if (selected) accent.copy(alpha = 0.16f) else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f),
                        animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
                        label = "chipBg_${chip.name}"
                    )
                    val borderColor by animateColorAsState(
                        targetValue = if (selected) accent else MaterialTheme.colorScheme.outlineVariant,
                        animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
                        label = "chipBorder_${chip.name}"
                    )
                    Row(
                        modifier = Modifier
                            .weight(1f)
                            .graphicsLayer {
                                scaleX = chipScale
                                scaleY = chipScale
                            }
                            .clip(RoundedCornerShape(999.dp))
                            .background(bgColor)
                            .border(1.dp, borderColor, RoundedCornerShape(999.dp))
                            .clickable(
                                interactionSource = chipInteraction,
                                indication = null
                            ) {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                onAlertChipClick(chip)
                            }
                            .padding(horizontal = 8.dp, vertical = 7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.Center
                    ) {
                        Text(
                            text = shortTitle,
                            fontSize = 11.sp,
                            fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
                            color = if (selected) accent else MaterialTheme.colorScheme.onSurface,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        Box(
                            modifier = Modifier
                                .padding(start = 5.dp)
                                .clip(RoundedCornerShape(999.dp))
                                .background(if (selected) accent else accent.copy(alpha = 0.16f))
                                .padding(horizontal = 6.dp, vertical = 1.dp)
                        ) {
                            Text(
                                text = count.toString(),
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (selected) Color.White else accent
                            )
                        }
                            }
                        }
                    }
                }
            }
        }
    }
}
