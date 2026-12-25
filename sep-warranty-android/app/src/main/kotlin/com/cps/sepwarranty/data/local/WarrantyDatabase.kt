package com.cps.sepwarranty.data.local

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Transaction
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import com.cps.sepwarranty.domain.LocalNote
import com.cps.sepwarranty.domain.WarrantyOrderRaw
import kotlinx.coroutines.flow.Flow

@Entity(tableName = "warranty_orders")
data class WarrantyOrderEntity(
    @PrimaryKey val so: String,
    val tt: String = "",
    val imei: String = "",
    val ngayTn: String = "",
    val henKhach: String = "",
    val sdt: String = "",
    val tenKhach: String = "",
    val ketQuaSua: String = "",
    val sanPham: String = "",
    val viTri: String = "",
    val trangThai: String = "",
    val moTaTn: String = "",
    val loaiBh: String = "",
    val ghiChuPbh: String = "",
    val ngayXuatBan: String = "",
    val ngayChuyen: String = "",
    val daTraKhach: Boolean = false,
    val ngayTtbhTra: String = "",
    val ngayShopNhan: String = "",
    val zaloNew: Boolean = false,
    val returnDateSrc: String = "",
    val larkReturnDate: String = "",
    val larkNote: String = "",
    val larkSubmittedAt: String = "",
    val hasLarkInfo: Boolean = false,
    val hasLarkRepairUpdate: Boolean = false,
    val skipFormFollowup: Boolean = false,
    val stockStatus: String = "",
    val stockShopQty: Int = 0,
    val stockSnList: String = "",
    val stockOtherShops: String = "",
    val stockRequestedBy: String = "",
    val stockAck: String = "",
    val syncedAt: String = ""
) {
    fun toDomain(): WarrantyOrderRaw = WarrantyOrderRaw(
        so = so,
        tt = tt,
        imei = imei,
        ngayTn = ngayTn,
        henKhach = henKhach,
        sdt = sdt,
        tenKhach = tenKhach,
        ketQuaSua = ketQuaSua,
        sanPham = sanPham,
        viTri = viTri,
        trangThai = trangThai,
        moTaTn = moTaTn,
        loaiBh = loaiBh,
        ghiChuPbh = ghiChuPbh,
        ngayXuatBan = ngayXuatBan,
        ngayChuyen = ngayChuyen,
        daTraKhach = daTraKhach,
        ngayTtbhTra = ngayTtbhTra,
        ngayShopNhan = ngayShopNhan,
        zaloNew = zaloNew,
        returnDateSrc = returnDateSrc,
        larkReturnDate = larkReturnDate,
        larkNote = larkNote,
        larkSubmittedAt = larkSubmittedAt,
        hasLarkInfo = hasLarkInfo,
        hasLarkRepairUpdate = hasLarkRepairUpdate,
        skipFormFollowup = skipFormFollowup,
        stockStatus = stockStatus,
        stockShopQty = stockShopQty,
        stockSnList = stockSnList,
        stockOtherShops = stockOtherShops,
        stockRequestedBy = stockRequestedBy,
        stockAck = stockAck,
        syncedAt = syncedAt
    )

    companion object {
        fun fromDomain(d: WarrantyOrderRaw): WarrantyOrderEntity = WarrantyOrderEntity(
            so = d.so.uppercase(),
            tt = d.tt,
            imei = d.imei,
            ngayTn = d.ngayTn,
            henKhach = d.henKhach,
            sdt = d.sdt,
            tenKhach = d.tenKhach,
            ketQuaSua = d.ketQuaSua,
            sanPham = d.sanPham,
            viTri = d.viTri,
            trangThai = d.trangThai,
            moTaTn = d.moTaTn,
            loaiBh = d.loaiBh,
            ghiChuPbh = d.ghiChuPbh,
            ngayXuatBan = d.ngayXuatBan,
            ngayChuyen = d.ngayChuyen,
            daTraKhach = d.daTraKhach,
            ngayTtbhTra = d.ngayTtbhTra,
            ngayShopNhan = d.ngayShopNhan,
            zaloNew = d.zaloNew,
            returnDateSrc = d.returnDateSrc,
            larkReturnDate = d.larkReturnDate,
            larkNote = d.larkNote,
            larkSubmittedAt = d.larkSubmittedAt,
            hasLarkInfo = d.hasLarkInfo,
            hasLarkRepairUpdate = d.hasLarkRepairUpdate,
            skipFormFollowup = d.skipFormFollowup,
            stockStatus = d.stockStatus,
            stockShopQty = d.stockShopQty,
            stockSnList = d.stockSnList,
            stockOtherShops = d.stockOtherShops,
            stockRequestedBy = d.stockRequestedBy,
            stockAck = d.stockAck,
            syncedAt = d.syncedAt
        )
    }
}

@Entity(tableName = "so_local_notes")
data class LocalNoteEntity(
    @PrimaryKey val so: String,
    val checkedFollowUp: Boolean = false,
    val checkedAskPbh: Boolean = false,
    val checkedZalo: Boolean = false,
    val personalNote: String = "",
    val submittedAtText: String = "",
    val stockRequestedAt: String = "",
    val stockRequestEtaDays: Int = -1,
    val stockRequestRegionLabel: String = "",
    val updatedAt: Long = 0L
) {
    fun toDomain(): LocalNote = LocalNote(
        so = so,
        checkedFollowUp = checkedFollowUp,
        checkedAskPbh = checkedAskPbh,
        checkedZalo = checkedZalo,
        personalNote = personalNote,
        submittedAtText = submittedAtText,
        stockRequestedAt = stockRequestedAt,
        stockRequestEtaDays = stockRequestEtaDays,
        stockRequestRegionLabel = stockRequestRegionLabel,
        updatedAt = updatedAt
    )

    companion object {
        fun fromDomain(n: LocalNote): LocalNoteEntity = LocalNoteEntity(
            so = n.so.uppercase(),
            checkedFollowUp = n.checkedFollowUp,
            checkedAskPbh = n.checkedAskPbh,
            checkedZalo = n.checkedZalo,
            personalNote = n.personalNote,
            submittedAtText = n.submittedAtText,
            stockRequestedAt = n.stockRequestedAt,
            stockRequestEtaDays = n.stockRequestEtaDays,
            stockRequestRegionLabel = n.stockRequestRegionLabel,
            updatedAt = n.updatedAt
        )
    }
}

@Entity(tableName = "custom_holidays")
data class CustomHolidayEntity(
    @PrimaryKey val dateIso: String,
    val label: String
)

@Dao
interface WarrantyDao {
    @Query("SELECT * FROM warranty_orders ORDER BY so DESC")
    fun observeAllOrders(): Flow<List<WarrantyOrderEntity>>

    @Query("SELECT * FROM warranty_orders ORDER BY so DESC")
    suspend fun getAllOrdersOnce(): List<WarrantyOrderEntity>

    @Query("DELETE FROM warranty_orders")
    suspend fun deleteAllOrders()

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertAllOrders(orders: List<WarrantyOrderEntity>)

    @Transaction
    suspend fun replaceAllOrders(orders: List<WarrantyOrderEntity>) {
        deleteAllOrders()
        insertAllOrders(orders)
    }

    @Query("SELECT * FROM so_local_notes")
    fun observeAllNotes(): Flow<List<LocalNoteEntity>>

    @Query("SELECT * FROM so_local_notes")
    suspend fun getAllNotesOnce(): List<LocalNoteEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertNote(note: LocalNoteEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertNotes(notes: List<LocalNoteEntity>)

    @Query("SELECT * FROM custom_holidays ORDER BY dateIso ASC")
    fun observeCustomHolidays(): Flow<List<CustomHolidayEntity>>

    @Query("SELECT * FROM custom_holidays ORDER BY dateIso ASC")
    suspend fun getCustomHolidaysOnce(): List<CustomHolidayEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertHoliday(holiday: CustomHolidayEntity)

    @Query("DELETE FROM custom_holidays WHERE dateIso = :dateIso")
    suspend fun deleteHoliday(dateIso: String)
}

@Database(
    entities = [WarrantyOrderEntity::class, LocalNoteEntity::class, CustomHolidayEntity::class],
    version = 9,
    exportSchema = false
)
abstract class WarrantyDatabase : RoomDatabase() {
    abstract fun warrantyDao(): WarrantyDao

    companion object {
        @Volatile
        private var INSTANCE: WarrantyDatabase? = null

        private val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE so_local_notes ADD COLUMN submittedAtText TEXT NOT NULL DEFAULT ''")
            }
        }

        private val MIGRATION_2_3 = object : Migration(2, 3) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE warranty_orders ADD COLUMN ngayXuatBan TEXT NOT NULL DEFAULT ''")
            }
        }

        private val MIGRATION_3_4 = object : Migration(3, 4) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE warranty_orders ADD COLUMN larkNote TEXT NOT NULL DEFAULT ''")
            }
        }

        private val MIGRATION_4_5 = object : Migration(4, 5) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE warranty_orders ADD COLUMN stockStatus TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE warranty_orders ADD COLUMN stockShopQty INTEGER NOT NULL DEFAULT 0")
                db.execSQL("ALTER TABLE warranty_orders ADD COLUMN stockSnList TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE warranty_orders ADD COLUMN stockOtherShops TEXT NOT NULL DEFAULT ''")
            }
        }

        private val MIGRATION_5_6 = object : Migration(5, 6) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE so_local_notes ADD COLUMN stockRequestedAt TEXT NOT NULL DEFAULT ''")
                db.execSQL("ALTER TABLE so_local_notes ADD COLUMN stockRequestEtaDays INTEGER NOT NULL DEFAULT -1")
                db.execSQL("ALTER TABLE so_local_notes ADD COLUMN stockRequestRegionLabel TEXT NOT NULL DEFAULT ''")
            }
        }

        private val MIGRATION_6_7 = object : Migration(6, 7) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE warranty_orders ADD COLUMN stockRequestedBy TEXT NOT NULL DEFAULT ''")
            }
        }

        private val MIGRATION_7_8 = object : Migration(7, 8) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE warranty_orders ADD COLUMN stockAck TEXT NOT NULL DEFAULT ''")
            }
        }

        private val MIGRATION_8_9 = object : Migration(8, 9) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("ALTER TABLE warranty_orders ADD COLUMN larkSubmittedAt TEXT NOT NULL DEFAULT ''")
            }
        }

        fun getInstance(context: Context): WarrantyDatabase {
            return INSTANCE ?: synchronized(this) {
                INSTANCE ?: Room.databaseBuilder(
                    context.applicationContext,
                    WarrantyDatabase::class.java,
                    "sep_warranty.db"
                )
                    .addMigrations(MIGRATION_1_2, MIGRATION_2_3, MIGRATION_3_4, MIGRATION_4_5, MIGRATION_5_6, MIGRATION_6_7, MIGRATION_7_8, MIGRATION_8_9)
                    .build().also { INSTANCE = it }
            }
        }
    }
}
