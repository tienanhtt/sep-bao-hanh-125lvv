package com.cps.sepwarranty.ui.components

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import com.cps.sepwarranty.BuildConfig
import com.cps.sepwarranty.data.local.CustomHolidayEntity
import com.cps.sepwarranty.data.remote.AppUpdateChecker
import com.cps.sepwarranty.data.remote.AppUpdateInfo
import com.cps.sepwarranty.data.remote.FirebaseSyncConfig
import com.cps.sepwarranty.domain.BusinessCalendar
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsSheet(
    syncConfig: FirebaseSyncConfig,
    customHolidays: List<CustomHolidayEntity>,
    onDismiss: () -> Unit,
    onSaveSyncConfig: (FirebaseSyncConfig) -> Unit,
    onSyncNow: () -> Unit,
    onAddHoliday: (dateIso: String, label: String) -> Unit,
    onRemoveHoliday: (dateIso: String) -> Unit,
    onExportJson: () -> Unit,
    onImportJson: () -> Unit,
    onLoadDemoData: () -> Unit
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    var projectId by remember(syncConfig) { mutableStateOf(syncConfig.projectId) }
    var apiKey by remember(syncConfig) { mutableStateOf(syncConfig.webApiKey) }
    var email by remember(syncConfig) { mutableStateOf(syncConfig.syncEmail) }
    var password by remember(syncConfig) { mutableStateOf(syncConfig.syncPassword) }
    var shopDocId by remember(syncConfig) { mutableStateOf(syncConfig.shopDocId) }

    var newHolidayDate by remember { mutableStateOf("") }
    var newHolidayLabel by remember { mutableStateOf("") }

    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var checkingUpdate by remember { mutableStateOf(false) }
    var updateInfo by remember { mutableStateOf<AppUpdateInfo?>(null) }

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
            Text(
                text = "Cài đặt & Dữ liệu",
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold
            )

            Spacer(modifier = Modifier.height(14.dp))

            // Section 0: App Update via GitHub Releases
            Text(
                text = "Cập nhật ứng dụng (v${BuildConfig.VERSION_NAME})",
                style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.Bold
            )
            Spacer(modifier = Modifier.height(8.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                OutlinedButton(
                    onClick = {
                        if (!checkingUpdate) {
                            checkingUpdate = true
                            scope.launch {
                                updateInfo = AppUpdateChecker.checkLatestRelease(BuildConfig.VERSION_NAME)
                                checkingUpdate = false
                            }
                        }
                    },
                    enabled = !checkingUpdate,
                    modifier = Modifier.weight(1f)
                ) {
                    if (checkingUpdate) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(16.dp),
                            strokeWidth = 2.dp
                        )
                        Spacer(modifier = Modifier.size(8.dp))
                        Text("Đang kiểm tra…")
                    } else {
                        Text("Kiểm tra bản mới")
                    }
                }
                val info = updateInfo
                if (info != null && info.hasUpdate && info.apkUrl.isNotBlank()) {
                    Button(
                        onClick = {
                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(info.apkUrl)))
                        },
                        modifier = Modifier.weight(1f)
                    ) {
                        Text("Tải v${info.latestVersion}")
                    }
                }
            }
            updateInfo?.let { info ->
                Spacer(modifier = Modifier.height(6.dp))
                val statusText = when {
                    info.error != null -> info.error
                    info.noReleaseYet -> "Chưa có bản phát hành trên GitHub (đang dùng v${info.currentVersion})"
                    info.hasUpdate -> buildString {
                        append("Có bản mới v${info.latestVersion}")
                        if (info.apkSizeBytes > 0) {
                            append(" (${String.format("%.1f", info.apkSizeBytes / 1048576.0)} MB)")
                        }
                        if (info.releaseNotes.isNotBlank()) {
                            append("\n${info.releaseNotes.take(220)}")
                        }
                    }
                    else -> "Bạn đang dùng phiên bản mới nhất (v${info.currentVersion})"
                }
                Text(
                    text = statusText,
                    style = MaterialTheme.typography.bodySmall,
                    color = when {
                        info.error != null -> Color(0xFFFCA5A5)
                        info.hasUpdate -> Color(0xFF6EE7B7)
                        else -> Color(0xFF94A3B8)
                    }
                )
            }

            Spacer(modifier = Modifier.height(14.dp))
            HorizontalDivider(color = Color(0x3394A3B8))
            Spacer(modifier = Modifier.height(14.dp))

            // Section 1: Backup & Import JSON
            Text(
                text = "Sao lưu & Nhập dữ liệu (JSON)",
                style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.Bold
            )
            Spacer(modifier = Modifier.height(8.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedButton(
                    onClick = onExportJson,
                    modifier = Modifier.weight(1f)
                ) {
                    Text("Xuất Backup JSON")
                }
                OutlinedButton(
                    onClick = onImportJson,
                    modifier = Modifier.weight(1f)
                ) {
                    Text("Nhập JSON / SEP")
                }
            }
            Spacer(modifier = Modifier.height(6.dp))
            OutlinedButton(
                onClick = {
                    onLoadDemoData()
                    onDismiss()
                },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Nạp 8 đơn SO mẫu để xem thử giao diện")
            }

            Spacer(modifier = Modifier.height(16.dp))
            HorizontalDivider()
            Spacer(modifier = Modifier.height(16.dp))

            // Section 2: Vietnam Holidays (Auto-deducted from TTBH SLA)
            Text(
                text = "Lịch nghỉ lễ Việt Nam (trừ hao SLA TTBH)",
                style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.Bold
            )
            Text(
                text = "Đã tích hợp sẵn ${BusinessCalendar.defaultVnHolidays.size} ngày lễ VN (2025–2030) + Thứ 7 & Chủ nhật. Bạn có thể thêm ngày nghỉ bù mới bên dưới:",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            Spacer(modifier = Modifier.height(8.dp))

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedTextField(
                    value = newHolidayDate,
                    onValueChange = { newHolidayDate = it },
                    label = { Text("dd/MM/yyyy") },
                    singleLine = true,
                    modifier = Modifier.weight(1f)
                )
                OutlinedTextField(
                    value = newHolidayLabel,
                    onValueChange = { newHolidayLabel = it },
                    label = { Text("Tên ngày lễ") },
                    singleLine = true,
                    modifier = Modifier.weight(1.2f)
                )
            }
            Spacer(modifier = Modifier.height(6.dp))
            OutlinedButton(
                onClick = {
                    if (newHolidayDate.isNotBlank()) {
                        onAddHoliday(newHolidayDate.trim(), newHolidayLabel.trim())
                        newHolidayDate = ""
                        newHolidayLabel = ""
                    }
                },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text("Thêm ngày nghỉ lễ / nghỉ bù")
            }

            if (customHolidays.isNotEmpty()) {
                Spacer(modifier = Modifier.height(8.dp))
                customHolidays.forEach { h ->
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "${h.dateIso} — ${h.label}",
                            style = MaterialTheme.typography.bodySmall
                        )
                        IconButton(
                            onClick = { onRemoveHoliday(h.dateIso) },
                            modifier = Modifier.size(32.dp)
                        ) {
                            Icon(
                                Icons.Outlined.Delete,
                                contentDescription = "Xóa ngày lễ",
                                modifier = Modifier.size(18.dp)
                            )
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.height(16.dp))
            HorizontalDivider()
            Spacer(modifier = Modifier.height(16.dp))

            // Section 3: Firebase Sync Config
            Text(
                text = "Kết nối đồng bộ Firebase Firestore (PC → Điện thoại)",
                style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.Bold
            )
            Spacer(modifier = Modifier.height(8.dp))

            OutlinedTextField(
                value = projectId,
                onValueChange = { projectId = it },
                label = { Text("Firebase Project ID") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
            Spacer(modifier = Modifier.height(6.dp))
            OutlinedTextField(
                value = apiKey,
                onValueChange = { apiKey = it },
                label = { Text("Firebase Web API Key") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
            Spacer(modifier = Modifier.height(6.dp))
            OutlinedTextField(
                value = email,
                onValueChange = { email = it },
                label = { Text("Email đồng bộ (tùy chọn)") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
            Spacer(modifier = Modifier.height(6.dp))
            OutlinedTextField(
                value = password,
                onValueChange = { password = it },
                label = { Text("Mật khẩu đồng bộ (tùy chọn)") },
                singleLine = true,
                visualTransformation = PasswordVisualTransformation(),
                modifier = Modifier.fillMaxWidth()
            )
            Spacer(modifier = Modifier.height(6.dp))
            OutlinedTextField(
                value = shopDocId,
                onValueChange = { shopDocId = it },
                label = { Text("Mã Shop Document") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )

            Spacer(modifier = Modifier.height(12.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedButton(
                    onClick = {
                        onSaveSyncConfig(
                            FirebaseSyncConfig(
                                projectId = projectId,
                                webApiKey = apiKey,
                                syncEmail = email,
                                syncPassword = password,
                                shopDocId = shopDocId
                            )
                        )
                    },
                    modifier = Modifier.weight(1f)
                ) {
                    Text("Lưu cấu hình")
                }
                Button(
                    onClick = {
                        onSaveSyncConfig(
                            FirebaseSyncConfig(
                                projectId = projectId,
                                webApiKey = apiKey,
                                syncEmail = email,
                                syncPassword = password,
                                shopDocId = shopDocId
                            )
                        )
                        onSyncNow()
                        onDismiss()
                    },
                    modifier = Modifier.weight(1f)
                ) {
                    Text("Lưu & Đồng bộ")
                }
            }

            Spacer(modifier = Modifier.height(24.dp))
        }
    }
}
