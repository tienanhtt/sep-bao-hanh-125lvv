use crate::cloud::field;
use chrono::{Datelike, NaiveDate as Date, Weekday};
use regex::Regex;
use serde_json::{Value as V, json};
use std::{collections::HashSet, sync::LazyLock};
use unicode_normalization::UnicodeNormalization;
const SHOP: &str = "CPS-HCM-Q09-125LVV:T.tân";
const PBH: &str = "Phòng bảo hành CellphoneS:Đ.phối";
const BACK: &str = "Phòng bảo hành CellphoneS:Đ.phối -> CPS-HCM-Q09-125LVV:T.tân";
macro_rules! pattern {
    ($name:ident,$p:literal) => {
        static $name: LazyLock<Regex> = LazyLock::new(|| Regex::new($p).unwrap());
    };
}
pattern!(SHORT, r"(?i)thẩm định|1 đổi 1|1-1|rv-rn|đổi mới");
pattern!(DESC, r"(?i)thẩm định|1 đổi 1|5\s*[-–]\s*7\s*ngày");
pattern!(LONG_WINDOW, r"(?i)7\s*[-–]\s*14\s*(ngày|n)");
pattern!(SHORT_WINDOW, r"(?i)5\s*[-–]\s*7\s*(ngày|n)");
pattern!(SHORT_KIND, r"(?i)thẩm định|1 đổi 1|1-1|chưa rơi|đổi mới");

fn intake_short_sla(service: &str, description: &str) -> bool {
    let kind = service.split_whitespace().collect::<Vec<_>>().join(" ").to_lowercase();
    match kind.as_str() {
        "thẩm định" | "bảo hành 1 đổi 1" | "bảo hành rv-rn (chưa rơi)" => true,
        "bảo hành" | "sửa chữa dịch vụ" | "bảo hành hãng" | "bảo hành rv-rn" | "bảo hành dịch vụ" => false,
        _ if LONG_WINDOW.is_match(description) => false,
        _ if SHORT_WINDOW.is_match(description) => true,
        _ => SHORT_KIND.is_match(&kind),
    }
}

#[cfg(test)]
mod intake_sla_tests {
    use super::intake_short_sla;

    #[test]
    fn service_selection_wins_over_boilerplate_and_old_description() {
        let boilerplate = "Nhận gửi trung tâm bảo hành kiểm tra thẩm định lỗi thời gian từ 7 - 14 ngày làm việc";
        for service in ["Bảo hành", "Sửa chữa dịch vụ", "Bảo hành hãng", "Bảo hành RV-RN", "Bảo hành dịch vụ"] {
            assert!(!intake_short_sla(service, boilerplate), "{service}");
        }
        for service in ["Thẩm định", "Bảo hành 1 đổi 1", "Bảo hành RV-RN (chưa rơi)"] {
            assert!(intake_short_sla(service, boilerplate), "{service}");
        }
        assert!(!intake_short_sla("Bảo hành hãng (7-14N LV)", boilerplate));
        assert!(intake_short_sla("", "Hẹn 5-7 ngày làm việc"));
    }
}
pattern!(
    EXCHANGE,
    r"(?i)shop\s*(test\s*lại\s*đúng\s*lỗi\s*)?đổi\s*mới|đổi\s*mới\s*(cho\s*khách|tại\s*shop)|thông\s*tin\s*đổi\s*lỗi\s*từ\s*pbh|chờ\s*đổi\s*lỗi|yêu\s*cầu\s*shop\s*đổi"
);
pattern!(
    DATES,
    r"(?i)\b(ngày\s*)?\d{1,2}[./-]\d{1,2}([./-]\d{2,4})?\b"
);
pattern!(
    BOILER,
    r"(?i)\b(gửi\s*(hãng|dell|asus|lenovo|apple|samsung|xiaomi|ttbh|đtv|dtv|cares(\s*\d+\w*)?)|tđl|tdl|bhmr|chưa\s*rơi|bảo\s*hành|bh|đtv|dtv)\b"
);
pattern!(PUNCT, r"[\s\-–—_.,:;()/]+");
pattern!(
    LOCAL,
    r"(?i)^HCM\.(241DXH|18VVN|59QT|.*(LVV|DXH|VVN|KVC|TND|NTD|XLHN|NXT|Q9|Q2|TD))"
);
pub fn eta(s: &str) -> V {
    let first = s.split(',').next().unwrap_or("").trim();
    if LOCAL.is_match(first) {
        json!({"days":0,"label":"Trong ngày (Q9/Thủ Đức)"})
    } else if first.to_uppercase().starts_with("HCM.") {
        json!({"days":3,"label":"~3 ngày (Nội thành HCM)"})
    } else {
        json!({"days":5,"label":"~5 ngày (Shop tỉnh)"})
    }
}
fn location(s: &str) -> &str {
    let s = s.trim();
    let l = s.to_lowercase();
    let p = |v: &str| v.contains("bảo hành") || v.contains("đ.phối");
    if let Some((a, b)) = l.split_once("->") {
        if a.contains("t.tân") && p(b) {
            return "Tiếp Tân > PBH";
        }
        if p(a) && b.contains("t.tân") {
            return "PBH > Tiếp Tân";
        }
        if a.contains("t.tân") && b.contains("t.ngân") {
            return "Tiếp Tân > Thu Ngân";
        }
    } else if p(&l) {
        return "PBH đang xử lý";
    } else if l.contains("t.ngân") {
        return "Thu Ngân";
    } else if l.contains("t.tân") {
        return "Tiếp Tân";
    }
    if s.is_empty() { "—" } else { s }
}
fn parse(s: &str, android: bool) -> Option<Date> {
    let s = s.trim().split(' ').next()?;
    if android && s.as_bytes().get(4) == Some(&b'-') {
        return s.parse().ok();
    }
    if !android && !s.contains('/') {
        return None;
    }
    let (d, m, y) = if android {
        let mut it = s.split(['-', '/']);
        (it.next()?, it.next()?, it.next()?)
    } else {
        let mut it = s.split('/');
        (it.next()?, it.next()?, it.next()?)
    };
    if d.len() != 2 || m.len() != 2 || !matches!(y.len(), 2 | 4) {
        return None;
    }
    Date::from_ymd_opt(
        y.parse::<i32>().ok()? + if y.len() == 2 { 2000 } else { 0 },
        m.parse().ok()?,
        d.parse().ok()?,
    )
}
pub struct Calendar(pub HashSet<Date>);
impl Calendar {
    fn work(&self, d: Date) -> bool {
        !matches!(d.weekday(), Weekday::Sat | Weekday::Sun) && !self.0.contains(&d)
    }
    fn count(&self, a: Date, b: Date) -> i64 {
        let mut d = a.min(b);
        let mut n = 0;
        while d < a.max(b) {
            d = d.succ_opt().unwrap();
            if self.work(d) {
                n += 1
            }
        }
        if b < a { -n } else { n }
    }
    fn add(&self, mut d: Date, mut n: i64) -> Option<Date> {
        while n > 0 {
            d = d.succ_opt()?;
            if self.work(d) {
                n -= 1
            }
        }
        Some(d)
    }
    pub fn evaluate(&self, r: &V, today: Date, android: bool) -> V {
        let s = |k| field(r, k);
        let flag = |k: &str| r[k].as_bool().unwrap_or(false);
        let date = |k| parse(s(k), android);
        let age = |d: Date| (today - d).num_days();
        let tn = date("ngay_tn");
        let biz = tn.map(|d| self.count(d, today));
        let cal = tn.map(age);
        let due = date("hen_khach").map(|d| -age(d));
        let short = if android { SHORT.is_match(s("loai_bh")) || DESC.is_match(s("mo_ta_tn")) }
            else { intake_short_sla(s("loai_bh"), s("mo_ta_tn")) };
        let (warn, max, miss) = if short { (5, 7, 5) } else { (11, 14, 7) };
        let status = s("trang_thai");
        let loc = s("vi_tri");
        let active = matches!(status, "Đang tiếp nhận" | "Đang sửa" | "Đang điều phối");
        let open = !matches!(status, "Đã hủy" | "Chờ xử lý kiểm kê");
        let transit = loc == BACK && (!android || open);
        let back = if transit {
            date("lark_return_date")
                .or_else(|| date("ngay_ttbh_tra"))
                .or_else(|| date("ngay_chuyen"))
                .map(age)
        } else {
            None
        };
        let recv = date("ngay_shop_nhan").map(age);
        let waiting = !flag("da_tra_khach")
            && (!android
                || !s("ghi_chu_pbh")
                    .to_uppercase()
                    .contains("KHÁCH BỎ KHÔNG NHẬN LẠI"));
        let post = (loc == SHOP
            || (loc.starts_with(&format!("{SHOP} ->")) && loc.contains("T.ngân")))
            && open
            && waiting;
        let ready = transit || (android && post && !active) || (status == "Hoàn thành" && waiting);
        let exchange = EXCHANGE.is_match(
            &[s("ket_qua_sua"), s("ghi_chu_pbh"), s("lark_note")]
                .join(" ")
                .nfc()
                .filter(|c| !matches!(c, '\u{200b}' | '\u{200c}'))
                .collect::<String>(),
        );
        let delayed =
            active && loc != PBH && loc != BACK && cal >= Some(3) && !flag("has_lark_info");
        let ask = active && cal >= Some(10);
        let stripped = DATES.replace_all(s("ket_qua_sua"), " ");
        let clean = BOILER.replace_all(&stripped, " ");
        let has = PUNCT.replace_all(&clean, "").encode_utf16().count() >= 3
            || flag("has_lark_repair_update")
            || flag("skip_form_followup");
        let need = active && loc != BACK && loc != SHOP && biz > Some(miss) && !has;

        let new = status == "Đang tiếp nhận";
        let mut bucket = if new { "JUST_RECEIVED" } else { "IN_PROGRESS" };
        let b = biz.map(|n| n.to_string()).unwrap_or("null".into());
        let mut badge = if android && (!active || biz.is_none()) {
            String::new()
        } else if new && !android {
            format!("Vừa tiếp nhận ({b}N LV)")
        } else {
            format!("{b}/{max} ngày làm việc")
        };
        if active && let Some(n) = biz {
            if let Some(left) = due.filter(|v| *v < 0) {
                bucket = "OVERDUE";
                badge = format!(
                    "Quá hẹn{} {}N ({b}N LV)",
                    if android { " khách" } else { "" },
                    -left
                )
            } else if n > max {
                bucket = "OVERDUE";
                badge = if android {
                    format!("Quá hạn SLA ({n}/{max} N LV)")
                } else {
                    format!("Quá SLA ({n}/{max}N LV)")
                }
            } else if n >= warn {
                bucket = "WARNING";
                badge = if android {
                    format!("Sắp đến hạn SLA ({n}/{max} N LV)")
                } else {
                    format!("Sắp hạn ({n}/{max}N LV)")
                }
            } else if let Some(left) = due.filter(|v| *v <= 2) {
                bucket = "WARNING";
                badge = if android {
                    format!("Sắp đến hẹn khách còn {left}N ({n}N LV)")
                } else {
                    format!("Còn {left}N tới hẹn ({n}N LV)")
                }
            }
        }
        if ready {
            bucket = "READY_RETURN";
            if exchange {
                badge = "Shop đổi mới cho khách".into()
            } else if !android || badge.is_empty() {
                badge = match (recv, back) {
                    _ if !android => "Về shop chờ hoàn tất".into(),
                    (Some(n), _) if post && n > 3 => format!("Shop nhận {n}N chưa trả"),
                    (_, Some(n)) if n >= 3 => format!("Chuyển về {n}N chưa nhận"),
                    _ if transit => "Đang chuyển về shop".into(),
                    _ => "Về shop chờ hoàn tất".into(),
                }
            }
        }
        let kind = s("loai_bh").to_lowercase();
        let cat = if ready {
            "READY_RETURN"
        } else if short {
            "SHORT_SLA"
        } else if kind.contains("dịch vụ")
            || kind.contains("sửa chữa")
            || (android && kind.contains("tính phí"))
        {
            "PAID_REPAIR"
        } else {
            "BRAND_WARRANTY"
        };
        json!({"isShort":short,"slaWarn":warn,"slaMax":max,"missThr":miss,"biz":biz,"cal":cal,"calToDue":due,
 "expectedSla":tn.and_then(|d|self.add(d,max)).map(|d|d.to_string()),"bucket":bucket,"cat":cat,"badge":badge,
 "shopToPbhDelayed":delayed,"askPbh10d":ask,"needSubmit":need,"hasSepOrLark":has,"isShopExchange":exchange,
 "locationShortLabel":location(loc),"hasDelay3d":delayed,"hasAskPbh":ask||need,"isZaloNew":flag("zalo_new"),
 "transit":transit,"back":back,"post":post,"recv":recv,"backDelayed":back>=Some(3),"recvOver":post&&recv>Some(3)})
    }
}
