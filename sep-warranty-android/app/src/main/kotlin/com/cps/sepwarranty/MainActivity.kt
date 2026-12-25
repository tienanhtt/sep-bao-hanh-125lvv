package com.cps.sepwarranty

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color as AndroidColor
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Refresh
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.cps.sepwarranty.domain.EvaluatedWarrantyOrder
import com.cps.sepwarranty.domain.computeStockEta
import com.cps.sepwarranty.ui.WarrantyViewModel
import com.cps.sepwarranty.ui.components.OrderDetailSheet
import com.cps.sepwarranty.ui.components.SettingsSheet
import com.cps.sepwarranty.ui.components.WarrantyBarChartSection
import com.cps.sepwarranty.ui.components.WarrantyOrderCard
import com.cps.sepwarranty.ui.theme.SepWarrantyTheme
import kotlinx.coroutines.launch
import java.time.LocalDate

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(AndroidColor.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(AndroidColor.TRANSPARENT)
        )
        // Prefer highest 120Hz LTPO display mode on OPPO Find X9 Pro / ColorOS
        runCatching {
            val disp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display else null
            val bestMode = disp?.supportedModes?.maxByOrNull { it.refreshRate }
            if (bestMode != null) {
                window.attributes = window.attributes.apply {
                    preferredDisplayModeId = bestMode.modeId
                }
            }
        }
        setContent {
            SepWarrantyTheme {
                SepWarrantyApp()
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SepWarrantyApp(vm: WarrantyViewModel = viewModel()) {
    val state by vm.uiState.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val haptic = LocalHapticFeedback.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()
    val snackbarHostState = remember { SnackbarHostState() }

    // Manual refresh only (no auto-refresh on launch/resume)

    var selectedOrder by remember { mutableStateOf<EvaluatedWarrantyOrder?>(null) }
    var showSettings by remember { mutableStateOf(false) }
    val listState = rememberLazyListState()
    var isOverviewExpanded by remember { mutableStateOf(true) }

    // Auto-collapse overview when scrolling down; auto-expand when scrolled all the way to top
    LaunchedEffect(listState) {
        var prevIndex = 0
        var prevOffset = 0
        snapshotFlow { listState.firstVisibleItemIndex to listState.firstVisibleItemScrollOffset }
            .collect { (idx, off) ->
                val atTop = idx == 0 && off == 0
                val scrollingDown = idx > prevIndex || (idx == prevIndex && off > prevOffset + 12)
                if (atTop) {
                    isOverviewExpanded = true
                } else if (scrollingDown && (idx > 0 || off > 36)) {
                    isOverviewExpanded = false
                }
                prevIndex = idx
                prevOffset = off
            }
    }

    val exportLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("application/json")
    ) { uri ->
        if (uri != null) {
            scope.launch {
                runCatching {
                    val payload = vm.exportBackupJson()
                    context.contentResolver.openOutputStream(uri)?.use { out ->
                        out.write(payload.toByteArray(Charsets.UTF_8))
                    }
                }.onSuccess {
                    vm.showMessage("Đã xuất file sao lưu JSON thành công")
                }.onFailure { e ->
                    vm.showMessage("Lỗi xuất JSON: ${e.message}")
                }
            }
        }
    }

    val importLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) {
            scope.launch {
                runCatching {
                    context.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                        ?: error("Không đọc được file")
                }.onSuccess { content ->
                    vm.importBackupJson(content)
                }.onFailure { e ->
                    vm.showMessage("Lỗi đọc file: ${e.message}")
                }
            }
        }
    }

    LaunchedEffect(state.snackbarMessage) {
        val msg = state.snackbarMessage
        if (!msg.isNullOrBlank()) {
            snackbarHostState.showSnackbar(msg)
            vm.consumeSnackbar()
        }
    }

    fun copyToClipboard(label: String, text: String) {
        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.setPrimaryClip(ClipData.newPlainText(label, text))
        vm.showMessage("Đã copy $label: $text")
    }

    fun submitPbhFollowup(item: EvaluatedWarrantyOrder) {
        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.setPrimaryClip(ClipData.newPlainText("Mã SO", item.raw.so))
        vm.markSubmittedPbh(item)
        vm.showMessage("Đã copy ${item.raw.so} — đang mở Form hỏi PBH")
        runCatching {
            val formUrl = "https://dieuphuc.sg.larksuite.com/share/base/form/shrlgkk3ydH9NmkBPfgHdp4MSFb"
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(formUrl))
            context.startActivity(intent)
        }.onFailure {
            vm.showMessage("Đã copy ${item.raw.so} (không mở được trình duyệt)")
        }
    }

    fun requestStockTransfer(item: EvaluatedWarrantyOrder) {
        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        val faultSummary = item.raw.moTaTn
            .replace(Regex("(?i)[,;.-]?\\s*(nhận\\s*gửi\\s*(trung\\s*tâm\\s*bảo\\s*hành|ttbh|hãng)|gửi\\s*(hãng|ttbh)\\s*kiểm\\s*tra|điều\\s*kiện\\s*bảo\\s*hành|thời\\s*gian\\s*(dự\\s*kiến|xử\\s*lý))[^\\r\\n]*"), "")
            .replace(Regex("[\\r\\n]+"), " - ")
            .replace(Regex("\\s*-\\s*-\\s*"), " - ")
            .replace(Regex("\\s+"), " ")
            .trim(' ', '-', ',', ';', '.')
            .take(120)
            .ifBlank { "Lỗi sản phẩm" }
        val top3Shops = item.raw.stockOtherShops
            .replace(Regex("\\s*\\(\\+\\d+\\s*shop\\s*khác\\)", RegexOption.IGNORE_CASE), "")
            .split(",")
            .map { it.trim() }
            .filter { it.isNotBlank() }
            .take(3)
            .joinToString(", ")
            .ifBlank { "(Kiểm tra lại tồn kho V2)" }
        val msg = buildString {
            appendLine("Số SO: ${item.raw.so}")
            appendLine("Tên hàng: ${item.raw.sanPham.ifBlank { "(Chưa có tên SP)" }}")
            appendLine("Lý do xin: $faultSummary + PBH báo shop đổi mới")
            append("3 kho gần nhất có hàng: $top3Shops")
        }
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.setPrimaryClip(ClipData.newPlainText("Mẫu xin hàng Lark", msg))
        val (etaDays, etaLabel) = computeStockEta(item.raw.stockOtherShops)
        vm.markStockRequested(item, etaDays, etaLabel)
        vm.showMessage("Đã copy mẫu & chuyển Đã xin hàng ($etaLabel)")
    }

    val hasActiveFilters = state.selectedStatusBucket != null ||
        state.selectedCategoryBucket != null ||
        state.selectedAlertChip != null ||
        state.searchQuery.isNotBlank()

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(snackbarHostState) },
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text(
                            text = "SEP Bảo Hành • 125LVV",
                            style = MaterialTheme.typography.titleMedium,
                            fontWeight = FontWeight.Bold
                        )
                        Text(
                            text = if (state.lastSyncAt.isNotBlank()) {
                                "Cập nhật: ${state.lastSyncAt} (${state.lastShiftLabel.ifBlank { "SEP" }})"
                            } else {
                                "Quản lý ngoài ca • Trừ T7, CN & lễ VN"
                            },
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                },
                actions = {
                    if (state.isSyncing) {
                        CircularProgressIndicator(
                            modifier = Modifier
                                .padding(horizontal = 12.dp)
                                .size(22.dp),
                            strokeWidth = 2.5.dp
                        )
                    } else {
                        TextButton(
                            onClick = {
                                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                vm.requestManualSync(mode = "CHECK_STOCK")
                            },
                            contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)
                        ) {
                            Text(
                                text = "Check kho",
                                style = MaterialTheme.typography.labelMedium,
                                fontWeight = FontWeight.Bold,
                                color = Color(0xFF38BDF8)
                            )
                        }
                        IconButton(onClick = {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            vm.requestManualSync(mode = "SYNC_SEP")
                        }) {
                            Icon(Icons.Outlined.Refresh, contentDescription = "Làm mới thủ công từ SEP")
                        }
                    }
                    IconButton(onClick = {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        showSettings = true
                    }) {
                        Icon(Icons.Outlined.Settings, contentDescription = "Cài đặt")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.background
                )
            )
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .padding(horizontal = 12.dp)
        ) {
            // Manual Trigger Quick Bar (0 AI tokens — triggers PC scripts & sends Telegram)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(bottom = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedButton(
                    onClick = {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        vm.requestManualSync(mode = "RUN_WORK_CHECK")
                    },
                    enabled = !state.isSyncing,
                    modifier = Modifier
                        .weight(1f)
                        .height(34.dp),
                    shape = RoundedCornerShape(12.dp),
                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)
                ) {
                    Text(
                        text = "📋 KT Công việc",
                        style = MaterialTheme.typography.labelSmall,
                        fontWeight = FontWeight.Bold,
                        color = Color(0xFF34D399),
                        maxLines = 1
                    )
                }
                OutlinedButton(
                    onClick = {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        vm.requestManualSync(mode = "RUN_COURSES_CHECK")
                    },
                    enabled = !state.isSyncing,
                    modifier = Modifier
                        .weight(1f)
                        .height(34.dp),
                    shape = RoundedCornerShape(12.dp),
                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)
                ) {
                    Text(
                        text = "🎓 KT Khóa học",
                        style = MaterialTheme.typography.labelSmall,
                        fontWeight = FontWeight.Bold,
                        color = Color(0xFFC4B5FD),
                        maxLines = 1
                    )
                }
            }

            // Top Half: Collapsible 5-Column Grouped Bar Chart + 3 Alert Chips
            WarrantyBarChartSection(
                totalCount = state.allOrders.size,
                expanded = isOverviewExpanded,
                onToggleExpand = { isOverviewExpanded = !isOverviewExpanded },
                groupMode = state.groupMode,
                statusCounts = state.statusCounts,
                categoryCounts = state.categoryCounts,
                alertCounts = state.alertCounts,
                selectedStatusBucket = state.selectedStatusBucket,
                selectedCategoryBucket = state.selectedCategoryBucket,
                selectedAlertChip = state.selectedAlertChip,
                onGroupModeChange = vm::setGroupMode,
                onStatusBucketClick = vm::toggleStatusBucket,
                onCategoryBucketClick = vm::toggleCategoryBucket,
                onAlertChipClick = vm::toggleAlertChip
            )

            Spacer(modifier = Modifier.height(10.dp))

            // Search Bar (frosted dark glass)
            OutlinedTextField(
                value = state.searchQuery,
                onValueChange = vm::setSearchQuery,
                placeholder = { Text("Tìm mã SO, IMEI, SĐT, tên khách, sản phẩm...") },
                leadingIcon = { Icon(Icons.Outlined.Search, contentDescription = null) },
                trailingIcon = {
                    if (state.searchQuery.isNotBlank()) {
                        IconButton(onClick = { vm.setSearchQuery("") }) {
                            Icon(Icons.Outlined.Close, contentDescription = "Xóa tìm kiếm")
                        }
                    }
                },
                singleLine = true,
                shape = RoundedCornerShape(16.dp),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedContainerColor = MaterialTheme.colorScheme.surface,
                    unfocusedContainerColor = MaterialTheme.colorScheme.surface,
                    unfocusedBorderColor = MaterialTheme.colorScheme.outlineVariant
                ),
                modifier = Modifier.fillMaxWidth()
            )

            Spacer(modifier = Modifier.height(6.dp))

            // Filter summary bar
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    text = "Hiển thị ${state.filteredOrders.size} / ${state.allOrders.size} đơn",
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                AnimatedVisibility(
                    visible = hasActiveFilters,
                    enter = fadeIn(tween(180)),
                    exit = fadeOut(tween(140))
                ) {
                    TextButton(onClick = vm::clearAllFilters) {
                        Text("Xóa bộ lọc")
                    }
                }
            }

            // Bottom Half: Filtered SO List
            if (state.allOrders.isEmpty()) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f),
                    contentAlignment = Alignment.Center
                ) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier.padding(24.dp)
                    ) {
                        Text(
                            text = "Chưa có dữ liệu đơn SO",
                            style = MaterialTheme.typography.titleMedium,
                            fontWeight = FontWeight.Bold
                        )
                        Spacer(modifier = Modifier.height(6.dp))
                        Text(
                            text = "Bấm Đồng bộ để kéo danh sách từ SEP (PC) qua Firebase, nhập file JSON, hoặc nạp dữ liệu mẫu để xem thử.",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            textAlign = TextAlign.Center
                        )
                        Spacer(modifier = Modifier.height(14.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Button(onClick = { vm.syncNow(silent = false) }) {
                                Text("Đồng bộ ngay")
                            }
                            OutlinedButton(onClick = vm::loadDemoData) {
                                Text("Nạp mẫu")
                            }
                        }
                    }
                }
            } else if (state.filteredOrders.isEmpty()) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "Không có đơn SO nào khớp bộ lọc hiện tại.",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            } else {
                LazyColumn(
                    state = listState,
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f),
                    contentPadding = PaddingValues(bottom = 20.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(
                        items = state.filteredOrders,
                        key = { it.raw.so }
                    ) { item ->
                        WarrantyOrderCard(
                            item = item,
                            onClick = { selectedOrder = item },
                            onCopySo = { so -> copyToClipboard("Mã SO", so) },
                            onSubmitPbh = { target -> submitPbhFollowup(target) },
                            onRequestStock = { target -> requestStockTransfer(target) },
                            modifier = Modifier.animateItem(
                                fadeInSpec = tween(220),
                                fadeOutSpec = tween(160),
                                placementSpec = spring(
                                    dampingRatio = 0.82f,
                                    stiffness = Spring.StiffnessMediumLow
                                )
                            )
                        )
                    }
                }
            }
        }
    }

    selectedOrder?.let { order ->
        val latest = state.allOrders.find { it.raw.so == order.raw.so } ?: order
        OrderDetailSheet(
            item = latest,
            onDismiss = { selectedOrder = null },
            onCopyText = { label, text -> copyToClipboard(label, text) },
            onSubmitPbh = { target -> submitPbhFollowup(target) },
            onRequestStock = { target -> requestStockTransfer(target) },
            onSaveNote = vm::saveNote
        )
    }

    if (showSettings) {
        SettingsSheet(
            syncConfig = state.syncConfig,
            customHolidays = state.customHolidays,
            onDismiss = { showSettings = false },
            onSaveSyncConfig = vm::saveSyncConfig,
            onSyncNow = { vm.syncNow(silent = false) },
            onAddHoliday = vm::addCustomHoliday,
            onRemoveHoliday = vm::removeCustomHoliday,
            onExportJson = {
                exportLauncher.launch("sep_baohanh_backup_${LocalDate.now()}.json")
            },
            onImportJson = {
                importLauncher.launch(arrayOf("application/json", "text/plain", "*/*"))
            },
            onLoadDemoData = vm::loadDemoData
        )
    }
}
