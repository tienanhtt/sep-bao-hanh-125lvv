use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
#[serde(default, rename_all = "camelCase")]
pub struct WarrantyOrder {
    pub so: String,
    pub tt: String,
    pub imei: String,
    pub ngay_tn: String,
    pub hen_khach: String,
    pub sdt: String,
    pub ten_khach: String,
    pub ket_qua_sua: String,
    pub san_pham: String,
    pub vi_tri: String,
    pub trang_thai: String,
    pub mo_ta_tn: String,
    pub loai_bh: String,
    pub ghi_chu_pbh: String,
    pub ngay_xuat_ban: String,
    pub ngay_chuyen: String,
    pub da_tra_khach: bool,
    pub ngay_ttbh_tra: String,
    pub ngay_shop_nhan: String,
    pub zalo_new: bool,
    pub return_date_src: String,
    pub lark_return_date: String,
    pub lark_note: String,
    pub lark_submitted_at: String,
    pub has_lark_info: bool,
    pub has_lark_repair_update: bool,
    pub skip_form_followup: bool,
    pub stock_status: String,
    pub stock_shop_qty: i32,
    pub stock_sn_list: String,
    pub stock_other_shops: String,
    pub stock_requested_by: String,
    pub stock_ack: String,
    pub synced_at: String,
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
#[serde(default, rename_all = "camelCase")]
pub struct LocalNote {
    pub so: String,
    pub checked_follow_up: bool,
    pub checked_ask_pbh: bool,
    pub checked_zalo: bool,
    pub personal_note: String,
    pub submitted_at_text: String,
    pub stock_requested_at: String,
    pub stock_request_eta_days: i32,
    pub stock_request_region_label: String,
    pub updated_at: i64,
}

pub fn import_legacy_orders(json: &str) -> Result<Vec<WarrantyOrder>, serde_json::Error> {
    serde_json::from_str(json)
}
