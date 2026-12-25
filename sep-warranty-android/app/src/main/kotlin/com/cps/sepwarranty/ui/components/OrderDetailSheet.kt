package com.cps.sepwarranty.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Send
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.ContentCopy
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.cps.sepwarranty.domain.BusinessCalendar
import com.cps.sepwarranty.domain.EvaluatedWarrantyOrder
import com.cps.sepwarranty.domain.LocalNote
import com.cps.sepwarranty.domain.computeStockEta
import com.cps.sepwarranty.ui.theme.AlertAskPbhColor
import com.cps.sepwarranty.ui.theme.StatusReadyReturn
import com.cps.sepwarranty.ui.theme.StatusShopExchange

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun OrderDetailSheet(
    item: EvaluatedWarrantyOrder,
    onDismiss: () -> Unit,
    onCopyText: (label: String, text: String) -> Unit,
    onSubmitPbh: (EvaluatedWarrantyOrder) -> Unit,
    onRequestStock: (EvaluatedWarrantyOrder) -> Unit,
    onSaveNote: (LocalNote) -> Unit
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var checkedFollowUp by remember(item.raw.so) { mutableStateOf(item.note.checkedFollowUp) }
    var checkedAskPbh by remember(item.raw.so) { mutableStateOf(item.note.checkedAskPbh) }
    var checkedZalo by remember(item.raw.so) { mutableStateOf(item.note.checkedZalo) }
    var noteText by remember(item.raw.so) { mutableStateOf(item.note.personalNote) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = Color(0xF21E293B),
        contentColor = Color(0xFFF8FAFC)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 18.dp, vertical = 8.dp)
        ) {
            // SO code + Copy
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = item.raw.so,
                        style = MaterialTheme.typography.titleLarge,
                        fontFamily = FontFamily.Monospace,
                        fontWeight = FontWeight.Bold
                    )
                    Text(
                        text = item.slaBadgeText.ifBlank { item.chartBucket.label },
                        style = MaterialTheme.typography.labelMedium,
                        color = MaterialTheme.colorScheme.primary
                    )
                }
                val hasSn = item.raw.imei.isNotBlank() && item.raw.imei !in setOf(".", "-", "x", "X")
                IconButton(
                    onClick = { onCopyText("S/N / IMEI", item.raw.imei) },
                    enabled = hasSn
                ) {
                    Icon(Icons.Outlined.ContentCopy, contentDescription = "Copy S/N / Serial")
                }
            }

            Spacer(modifier = Modifier.height(6.dp))
            Text(
                text = item.raw.sanPham.ifBlank { "(Chưa có tên sản phẩm)" },
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold
            )

            Spacer(modifier = Modifier.height(10.dp))
            HorizontalDivider()
            Spacer(modifier = Modifier.height(10.dp))

            // IMEI / Serial
            DetailRow(
                label = "S/N / IMEI",
                value = item.raw.imei.ifBlank { "(Chưa có)" }
            )

            DetailRow("Thời gian xuất bán", item.raw.ngayXuatBan.ifBlank { "—" })
            DetailRow("Loại bảo hành", "${item.raw.loaiBh.ifBlank { "Bảo hành" }} (${if (item.isShortSla) "Nhóm 5–7N LV" else "Nhóm 7–14N LV"})")
            DetailRow("Ngày tiếp nhận", item.raw.ngayTn.ifBlank { "—" })
            DetailRow(
                "Hạn SLA dự kiến (tự trừ T7, CN & lễ)",
                BusinessCalendar.formatVnDate(item.expectedSlaDate)
            )
            DetailRow("Ngày hẹn khách (mốc cũ)", item.raw.henKhach.ifBlank { "—" })
            DetailRow("Khách hàng (chỉ tra cứu)", "${item.raw.tenKhach.ifBlank { "—" }} • ${item.raw.sdt.ifBlank { "—" }}")
            DetailRow("Trạng thái SEP", item.raw.trangThai.ifBlank { "—" })
            DetailRow("Vị trí hiện tại", item.raw.viTri.ifBlank { "—" })
            if (item.raw.ngayTtbhTra.isNotBlank()) {
                DetailRow("Ngày TTBH trả", item.raw.ngayTtbhTra)
            }
            if (item.raw.ngayShopNhan.isNotBlank()) {
                DetailRow("Ngày Shop nhận", item.raw.ngayShopNhan)
            }
            if (item.raw.ketQuaSua.isNotBlank()) {
                DetailRow("Kết quả sửa / Mô tả", item.raw.ketQuaSua)
            }
            if (item.raw.ghiChuPbh.isNotBlank()) {
                DetailRow("Ghi chú PBH", item.raw.ghiChuPbh)
            }
            if (item.raw.larkNote.isNotBlank()) {
                DetailRow("Thông tin từ Lark PBH", item.raw.larkNote)
            }
            if (item.isShopExchangeNew) {
                val stockText = when (item.raw.stockStatus) {
                    "IN_SHOP" -> "Có hàng tại Shop 125LVV (Khả dụng: ${item.raw.stockShopQty})"
                    "OTHER_SHOPS" -> "Shop 125LVV hết khả dụng — Có ở shop khác: ${item.raw.stockOtherShops.ifBlank { "Xem tồn kho V2" }}"
                    "OUT_OF_STOCK" -> "Không có hàng khả dụng${if (item.raw.stockOtherShops.isNotBlank()) " (${item.raw.stockOtherShops})" else ""}"
                    else -> "Chưa kiểm tra tồn kho (mở tab Tồn kho hiện hành shop trên SEP khi đồng bộ)"
                }
                DetailRow("Tồn kho đổi mới (Khả dụng)", stockText)
                if (item.raw.stockSnList.isNotBlank()) {
                    DetailRow("S/N khả dụng tại 125LVV", item.raw.stockSnList)
                }
            }

            Spacer(modifier = Modifier.height(12.dp))
            HorizontalDivider()
            Spacer(modifier = Modifier.height(12.dp))

            if (item.isShopExchangeNew) {
                // Shop exchange SO (blue tag): Xin hàng -> Đã xin hàng (local or Lark 125LVV _ ĐƠN HÀNG) -> Đã có hàng
                val reqAt = item.note.stockRequestedAt
                val reqBy = item.raw.stockRequestedBy
                val isRequested = reqAt.isNotBlank() || reqBy.isNotBlank()
                val (_, defaultEtaLbl) = computeStockEta(item.raw.stockOtherShops)
                val etaLbl = item.note.stockRequestRegionLabel.ifBlank { defaultEtaLbl }

                if (item.raw.stockStatus == "IN_SHOP") {
                    val arrivedReason = if (isRequested) {
                        val who = if (reqBy.isNotBlank()) "đã xin bởi $reqBy" else "đã xin lúc $reqAt"
                        "Hàng đã về khả dụng tại Shop 125LVV ($who) — Sẵn sàng đổi mới cho khách!"
                    } else {
                        "Shop 125LVV đang có sẵn hàng khả dụng (SL: ${item.raw.stockShopQty}) — không cần xin hàng"
                    }
                    Button(
                        onClick = {},
                        enabled = true,
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = StatusReadyReturn,
                            contentColor = Color.White
                        )
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.Check,
                            contentDescription = null,
                            modifier = Modifier.size(16.dp)
                        )
                        Spacer(modifier = Modifier.width(8.dp))
                        Text(text = "Đã có hàng tại Shop 125LVV (SL: ${item.raw.stockShopQty})")
                    }
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(
                        text = arrivedReason,
                        style = MaterialTheme.typography.labelSmall,
                        color = StatusReadyReturn
                    )
                } else if (isRequested) {
                    val reqTitle = if (item.raw.stockAck.isNotBlank()) {
                        "Đã xin hàng • ${item.raw.stockAck}"
                    } else if (reqBy.isNotBlank()) {
                        "Đã xin hàng ($reqBy) • $etaLbl"
                    } else {
                        "Đã xin hàng ($reqAt) • $etaLbl"
                    }
                    Button(
                        onClick = { onRequestStock(item) },
                        enabled = true,
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = Color(0xFFD97706),
                            contentColor = Color.White
                        )
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.Check,
                            contentDescription = null,
                            modifier = Modifier.size(16.dp)
                        )
                        Spacer(modifier = Modifier.width(8.dp))
                        Text(text = reqTitle)
                    }
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(
                        text = "Tự chuyển sang \"Đã có hàng\" & báo Telegram khi hàng về 125LVV (bấm lại để copy mẫu)",
                        style = MaterialTheme.typography.labelSmall,
                        color = Color(0xFFF59E0B)
                    )
                } else {
                    val canRequestStock = item.raw.stockStatus == "OTHER_SHOPS"
                    val requestBtnText = if (canRequestStock) "Xin hàng (Copy mẫu nhắn Lark)" else "Xin hàng (Chưa có tồn ở shop khác)"
                    val requestReason = if (canRequestStock) {
                        "Dự kiến chuyển về: $defaultEtaLbl — Bấm để copy mẫu & chuyển sang Đã xin hàng"
                    } else {
                        "Hiện chưa có shop nào có tồn khả dụng để xin hàng"
                    }
                    Button(
                        onClick = { onRequestStock(item) },
                        enabled = canRequestStock,
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = StatusShopExchange,
                            contentColor = Color.White,
                            disabledContainerColor = Color(0xFFCBD5E1),
                            disabledContentColor = Color(0xFF64748B)
                        )
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.ContentCopy,
                            contentDescription = null,
                            modifier = Modifier.size(16.dp)
                        )
                        Spacer(modifier = Modifier.width(8.dp))
                        Text(text = requestBtnText)
                    }
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(
                        text = requestReason,
                        style = MaterialTheme.typography.labelSmall,
                        color = if (canRequestStock) StatusShopExchange else MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            } else {
                // Conditional Submit hỏi PBH section (switches to "Đã submit" when asked in PBH_125LVV_HCM or clicked)
                val thresholdDays = if (item.isShortSla) 5 else 7
                val subAt = item.raw.larkSubmittedAt.ifBlank { item.note.submittedAtText }
                val isAlreadySubmitted = subAt.isNotBlank()
                val submitReason = when {
                    item.raw.larkSubmittedAt.isNotBlank() ->
                        "Đã có tin nhắn hỏi trên group PBH_125LVV_HCM lúc ${item.raw.larkSubmittedAt} (bấm lại nếu cần gửi nhắc)"
                    item.note.submittedAtText.isNotBlank() ->
                        "Đã bấm submit lúc ${item.note.submittedAtText} (bấm lại nếu cần mở Form)"
                    item.isNeedSoFollowup ->
                        "Đủ điều kiện (chưa có TT trên SEP/Lark quá >${thresholdDays}N LV) — Bấm để tự copy SO & mở Form Lark"
                    item.hasSepOrLarkInfo ->
                        "Tự tắt — Đã có thông tin xử lý trên SEP hoặc Lark"
                    item.isInTransitBack || item.isAtShopPostRepair ->
                        "Tự tắt — Đơn đang chuyển về hoặc đã về cửa hàng"
                    else ->
                        "Tự tắt — Chưa vượt ngưỡng >${thresholdDays} ngày làm việc"
                }

                Button(
                    onClick = { onSubmitPbh(item) },
                    enabled = item.isNeedSoFollowup || isAlreadySubmitted,
                    modifier = Modifier.fillMaxWidth(),
                    colors = ButtonDefaults.buttonColors(
                        containerColor = if (isAlreadySubmitted) Color(0xFF0F766E) else AlertAskPbhColor,
                        contentColor = Color.White,
                        disabledContainerColor = Color(0xFFCBD5E1),
                        disabledContentColor = Color(0xFF64748B)
                    )
                ) {
                    Icon(
                        imageVector = if (isAlreadySubmitted) Icons.Outlined.Check else Icons.AutoMirrored.Outlined.Send,
                        contentDescription = null,
                        modifier = Modifier.size(16.dp)
                    )
                    Spacer(modifier = Modifier.width(8.dp))
                    Text(
                        text = when {
                            isAlreadySubmitted -> "Đã submit hỏi PBH ($subAt)"
                            item.isNeedSoFollowup -> "Submit hỏi tình trạng PBH"
                            else -> "Submit hỏi PBH (Không khả dụng)"
                        }
                    )
                }
                Spacer(modifier = Modifier.height(4.dp))
                Text(
                    text = submitReason,
                    style = MaterialTheme.typography.labelSmall,
                    color = when {
                        isAlreadySubmitted -> Color(0xFF2DD4BF)
                        item.isNeedSoFollowup -> AlertAskPbhColor
                        else -> MaterialTheme.colorScheme.onSurfaceVariant
                    }
                )
            }

            Spacer(modifier = Modifier.height(12.dp))
            HorizontalDivider()
            Spacer(modifier = Modifier.height(12.dp))

            // Off-shift management checklist & personal note (preserved across PC syncs)
            Text(
                text = "Đánh dấu & Ghi chú ngoài ca (giữ nguyên khi đồng bộ SEP)",
                style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.Bold
            )
            Spacer(modifier = Modifier.height(8.dp))

            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                FilterChip(
                    selected = checkedFollowUp,
                    onClick = { checkedFollowUp = !checkedFollowUp },
                    label = { Text("Ưu tiên ca tới") },
                    leadingIcon = if (checkedFollowUp) {
                        { Icon(Icons.Outlined.Check, contentDescription = null, modifier = Modifier.size(16.dp)) }
                    } else null
                )
                FilterChip(
                    selected = checkedAskPbh,
                    onClick = { checkedAskPbh = !checkedAskPbh },
                    label = { Text("Cần hỏi PBH") },
                    leadingIcon = if (checkedAskPbh) {
                        { Icon(Icons.Outlined.Check, contentDescription = null, modifier = Modifier.size(16.dp)) }
                    } else null
                )
                FilterChip(
                    selected = checkedZalo,
                    onClick = { checkedZalo = !checkedZalo },
                    label = { Text("Nhắn Zalo vào ca") },
                    leadingIcon = if (checkedZalo) {
                        { Icon(Icons.Outlined.Check, contentDescription = null, modifier = Modifier.size(16.dp)) }
                    } else null
                )
            }

            Spacer(modifier = Modifier.height(10.dp))

            OutlinedTextField(
                value = noteText,
                onValueChange = { noteText = it },
                label = { Text("Ghi chú riêng cho ca sau...") },
                modifier = Modifier.fillMaxWidth(),
                minLines = 2,
                maxLines = 4
            )

            Spacer(modifier = Modifier.height(12.dp))

            Button(
                onClick = {
                    onSaveNote(
                        LocalNote(
                            so = item.raw.so,
                            checkedFollowUp = checkedFollowUp,
                            checkedAskPbh = checkedAskPbh,
                            checkedZalo = checkedZalo,
                            personalNote = noteText.trim(),
                            submittedAtText = item.note.submittedAtText
                        )
                    )
                    onDismiss()
                },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Lưu đánh dấu & ghi chú")
            }

            Spacer(modifier = Modifier.height(22.dp))
        }
    }
}

@Composable
private fun DetailRow(
    label: String,
    value: String,
    modifier: Modifier = Modifier
) {
    Column(modifier = modifier.padding(vertical = 4.dp)) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
        Text(
            text = value,
            style = MaterialTheme.typography.bodyMedium,
            fontWeight = FontWeight.Medium
        )
    }
}
