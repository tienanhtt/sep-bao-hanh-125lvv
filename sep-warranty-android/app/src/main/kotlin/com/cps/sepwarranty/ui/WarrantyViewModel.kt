package com.cps.sepwarranty.ui

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.cps.sepwarranty.data.WarrantyRepository
import com.cps.sepwarranty.data.local.CustomHolidayEntity
import com.cps.sepwarranty.data.remote.FirebaseSyncConfig
import com.cps.sepwarranty.domain.AlertChip
import com.cps.sepwarranty.domain.CategoryBucket
import com.cps.sepwarranty.domain.ChartBucket
import com.cps.sepwarranty.domain.EvaluatedWarrantyOrder
import com.cps.sepwarranty.domain.GroupMode
import com.cps.sepwarranty.domain.LocalNote
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

data class WarrantyUiState(
    val allOrders: List<EvaluatedWarrantyOrder> = emptyList(),
    val filteredOrders: List<EvaluatedWarrantyOrder> = emptyList(),
    val statusCounts: Map<ChartBucket, Int> = emptyMap(),
    val categoryCounts: Map<CategoryBucket, Int> = emptyMap(),
    val alertCounts: Map<AlertChip, Int> = emptyMap(),
    val groupMode: GroupMode = GroupMode.BY_STATUS,
    val selectedStatusBucket: ChartBucket? = null,
    val selectedCategoryBucket: CategoryBucket? = null,
    val selectedAlertChip: AlertChip? = null,
    val searchQuery: String = "",
    val isSyncing: Boolean = false,
    val lastSyncAt: String = "",
    val lastShiftLabel: String = "",
    val snackbarMessage: String? = null,
    val customHolidays: List<CustomHolidayEntity> = emptyList(),
    val syncConfig: FirebaseSyncConfig = FirebaseSyncConfig("", "", "", "")
)

private data class FilterState(
    val groupMode: GroupMode = GroupMode.BY_STATUS,
    val selectedStatusBucket: ChartBucket? = null,
    val selectedCategoryBucket: CategoryBucket? = null,
    val selectedAlertChip: AlertChip? = null,
    val searchQuery: String = ""
)

private data class MetaState(
    val isSyncing: Boolean = false,
    val lastSyncAt: String = "",
    val lastShiftLabel: String = "",
    val snackbarMessage: String? = null,
    val syncConfig: FirebaseSyncConfig = FirebaseSyncConfig("", "", "", "")
)

class WarrantyViewModel(application: Application) : AndroidViewModel(application) {

    private val repository = WarrantyRepository(application)

    private val filterFlow = MutableStateFlow(FilterState())
    private var lastAutoSyncMillis = 0L
    private val metaFlow = MutableStateFlow(
        MetaState(
            lastSyncAt = repository.getLastSyncMeta().first,
            lastShiftLabel = repository.getLastSyncMeta().second,
            syncConfig = repository.getSyncConfig()
        )
    )

    val uiState: StateFlow<WarrantyUiState> = combine(
        repository.observeEvaluatedOrders(),
        repository.observeCustomHolidays(),
        filterFlow,
        metaFlow
    ) { orders, holidays, filter, meta ->
        val statusCounts = ChartBucket.entries.associateWith { b ->
            orders.count { it.chartBucket == b }
        }
        val categoryCounts = CategoryBucket.entries.associateWith { c ->
            orders.count { it.categoryBucket == c }
        }
        val alertCounts = mapOf(
            AlertChip.DELAY_3D to orders.count { it.hasDelay3dAlert },
            AlertChip.ASK_PBH to orders.count { it.hasAskPbhAlert },
            AlertChip.ZALO_UPDATE to orders.count { it.isZaloNew }
        )

        val q = filter.searchQuery.trim().lowercase()
        val filtered = orders.filter { item ->
            val matchBucket = when (filter.groupMode) {
                GroupMode.BY_STATUS -> filter.selectedStatusBucket == null || item.chartBucket == filter.selectedStatusBucket
                GroupMode.BY_CATEGORY -> filter.selectedCategoryBucket == null || item.categoryBucket == filter.selectedCategoryBucket
            }
            val matchAlert = when (filter.selectedAlertChip) {
                null -> true
                AlertChip.DELAY_3D -> item.hasDelay3dAlert
                AlertChip.ASK_PBH -> item.hasAskPbhAlert
                AlertChip.ZALO_UPDATE -> item.isZaloNew
            }
            val matchQuery = if (q.isEmpty()) true else {
                item.raw.so.lowercase().contains(q) ||
                    item.raw.imei.lowercase().contains(q) ||
                    item.raw.sanPham.lowercase().contains(q) ||
                    item.raw.tenKhach.lowercase().contains(q) ||
                    item.raw.sdt.lowercase().contains(q) ||
                    item.raw.loaiBh.lowercase().contains(q) ||
                    item.note.personalNote.lowercase().contains(q)
            }
            matchBucket && matchAlert && matchQuery
        }.sortedWith(
            compareByDescending<EvaluatedWarrantyOrder> { it.ngayTnEpoch }
                .thenByDescending { it.raw.so }
        )

        WarrantyUiState(
            allOrders = orders,
            filteredOrders = filtered,
            statusCounts = statusCounts,
            categoryCounts = categoryCounts,
            alertCounts = alertCounts,
            groupMode = filter.groupMode,
            selectedStatusBucket = filter.selectedStatusBucket,
            selectedCategoryBucket = filter.selectedCategoryBucket,
            selectedAlertChip = filter.selectedAlertChip,
            searchQuery = filter.searchQuery,
            isSyncing = meta.isSyncing,
            lastSyncAt = meta.lastSyncAt,
            lastShiftLabel = meta.lastShiftLabel,
            snackbarMessage = meta.snackbarMessage,
            customHolidays = holidays,
            syncConfig = meta.syncConfig
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(5_000),
        initialValue = WarrantyUiState()
    )

    init {
        // Manual refresh only — do not auto-sync on app launch
    }

    fun setGroupMode(mode: GroupMode) {
        filterFlow.update {
            it.copy(
                groupMode = mode,
                selectedStatusBucket = null,
                selectedCategoryBucket = null
            )
        }
    }

    fun toggleStatusBucket(bucket: ChartBucket) {
        filterFlow.update {
            it.copy(selectedStatusBucket = if (it.selectedStatusBucket == bucket) null else bucket)
        }
    }

    fun toggleCategoryBucket(bucket: CategoryBucket) {
        filterFlow.update {
            it.copy(selectedCategoryBucket = if (it.selectedCategoryBucket == bucket) null else bucket)
        }
    }

    fun toggleAlertChip(chip: AlertChip) {
        filterFlow.update {
            it.copy(selectedAlertChip = if (it.selectedAlertChip == chip) null else chip)
        }
    }

    fun clearAllFilters() {
        filterFlow.update {
            it.copy(
                selectedStatusBucket = null,
                selectedCategoryBucket = null,
                selectedAlertChip = null,
                searchQuery = ""
            )
        }
    }

    fun setSearchQuery(query: String) {
        filterFlow.update { it.copy(searchQuery = query) }
    }

    fun onAppResumed() {
        // Manual refresh only — no automatic refresh on resume
    }

    fun syncNow(silent: Boolean = false) {
        viewModelScope.launch {
            lastAutoSyncMillis = System.currentTimeMillis()
            metaFlow.update { it.copy(isSyncing = true) }
            val result = repository.syncFromFirestore()
            val (at, shift) = repository.getLastSyncMeta()
            result.onSuccess { count ->
                metaFlow.update {
                    it.copy(
                        isSyncing = false,
                        lastSyncAt = at,
                        lastShiftLabel = shift,
                        snackbarMessage = if (silent) null else "Đã tải $count đơn SO từ Cloud"
                    )
                }
            }.onFailure { err ->
                metaFlow.update {
                    it.copy(
                        isSyncing = false,
                        snackbarMessage = if (silent) null else (err.message ?: "Đồng bộ thất bại")
                    )
                }
            }
        }
    }

    fun requestManualSync(mode: String = "SYNC_SEP") {
        if (metaFlow.value.isSyncing) return
        viewModelScope.launch {
            val label = when (mode) {
                "CHECK_STOCK" -> "check tồn kho trên SEP"
                "RUN_WORK_CHECK" -> "chạy Kiểm tra định kỳ công việc"
                "RUN_COURSES_CHECK" -> "chạy Kiểm tra khóa học Lark"
                else -> "chạy SEP & đối chiếu Lark"
            }
            metaFlow.update { it.copy(isSyncing = true, snackbarMessage = "Đang gửi lệnh lên PC để $label...") }
            val result = repository.requestRemoteSyncAndFetch(mode)
            val (at, shift) = repository.getLastSyncMeta()
            result.onSuccess { (count, pcCompleted) ->
                val msg = if (pcCompleted) {
                    when (mode) {
                        "CHECK_STOCK" -> "PC đã check tồn kho xong & trả về $count đơn mới nhất!"
                        "RUN_WORK_CHECK" -> "PC đã chạy Kiểm tra công việc & gửi 3 tin Telegram!"
                        "RUN_COURSES_CHECK" -> "PC đã chạy Kiểm tra khóa học Lark & gửi Telegram!"
                        else -> "PC đã chạy SEP + Lark xong & trả về $count đơn mới nhất!"
                    }
                } else {
                    "PC đang tắt/chưa phản hồi — đã tải $count đơn gần nhất từ Cloud"
                }
                metaFlow.update {
                    it.copy(
                        isSyncing = false,
                        lastSyncAt = at,
                        lastShiftLabel = shift,
                        snackbarMessage = msg
                    )
                }
            }.onFailure { err ->
                metaFlow.update {
                    it.copy(
                        isSyncing = false,
                        snackbarMessage = err.message ?: "Đồng bộ thất bại"
                    )
                }
            }
        }
    }

    fun saveNote(note: LocalNote) {
        viewModelScope.launch {
            repository.saveLocalNote(note)
            metaFlow.update { it.copy(snackbarMessage = "Đã lưu ghi chú cho ${note.so}") }
        }
    }

    fun markSubmittedPbh(item: EvaluatedWarrantyOrder) {
        viewModelScope.launch {
            val stamp = java.time.LocalDateTime.now()
                .format(java.time.format.DateTimeFormatter.ofPattern("dd/MM HH:mm"))
            repository.saveLocalNote(
                item.note.copy(
                    so = item.raw.so,
                    checkedAskPbh = true,
                    submittedAtText = stamp
                )
            )
        }
    }

    fun markStockRequested(item: EvaluatedWarrantyOrder, etaDays: Int, regionLabel: String) {
        viewModelScope.launch {
            val stamp = java.time.LocalDateTime.now()
                .format(java.time.format.DateTimeFormatter.ofPattern("dd/MM HH:mm"))
            repository.saveLocalNote(
                item.note.copy(
                    so = item.raw.so,
                    stockRequestedAt = stamp,
                    stockRequestEtaDays = etaDays,
                    stockRequestRegionLabel = regionLabel
                )
            )
        }
    }

    fun saveSyncConfig(config: FirebaseSyncConfig) {
        repository.saveSyncConfig(config)
        metaFlow.update {
            it.copy(
                syncConfig = repository.getSyncConfig(),
                snackbarMessage = "Đã lưu cấu hình Firebase"
            )
        }
    }

    fun addCustomHoliday(dateIso: String, label: String) {
        viewModelScope.launch {
            repository.addCustomHoliday(dateIso, label)
                .onSuccess {
                    metaFlow.update { it.copy(snackbarMessage = "Đã thêm ngày lễ $dateIso") }
                }
                .onFailure { e ->
                    metaFlow.update { it.copy(snackbarMessage = e.message ?: "Lỗi thêm ngày lễ") }
                }
        }
    }

    fun removeCustomHoliday(dateIso: String) {
        viewModelScope.launch {
            repository.removeCustomHoliday(dateIso)
            metaFlow.update { it.copy(snackbarMessage = "Đã xóa ngày lễ $dateIso") }
        }
    }

    suspend fun exportBackupJson(): String = repository.exportBackupJson()

    fun importBackupJson(rawText: String) {
        viewModelScope.launch {
            repository.importBackupOrSepJson(rawText)
                .onSuccess { count ->
                    val (at, shift) = repository.getLastSyncMeta()
                    metaFlow.update {
                        it.copy(
                            lastSyncAt = at,
                            lastShiftLabel = shift,
                            snackbarMessage = "Đã nhập $count đơn SO thành công"
                        )
                    }
                }
                .onFailure { e ->
                    metaFlow.update {
                        it.copy(snackbarMessage = "Lỗi nhập JSON: ${e.message}")
                    }
                }
        }
    }

    fun loadDemoData() {
        viewModelScope.launch {
            repository.loadDemoSampleData()
            val (at, shift) = repository.getLastSyncMeta()
            metaFlow.update {
                it.copy(
                    lastSyncAt = at,
                    lastShiftLabel = shift,
                    snackbarMessage = "Đã nạp 8 đơn SO mẫu để xem thử"
                )
            }
        }
    }

    fun showMessage(msg: String) {
        metaFlow.update { it.copy(snackbarMessage = msg) }
    }

    fun consumeSnackbar() {
        metaFlow.update { it.copy(snackbarMessage = null) }
    }
}
