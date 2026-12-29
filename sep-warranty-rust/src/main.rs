#![windows_subsystem = "windows"]
mod desktop;
mod progress;
mod updater;

use anyhow::{Context, Result, anyhow, bail, ensure};
use chrono::{Local, Timelike};
use progress::Progress;
use sep_warranty::{
    cloud::{Cloud, MODES, field},
    warranty::Calendar,
};
use serde_json::{Value as V, json};
use std::{
    env, fs,
    io::{Read, Write},
    os::windows::process::CommandExt,
    path::{Path, PathBuf},
    process::{Command, Stdio},
    sync::{Arc, Mutex},
    thread,
    time::{Duration, Instant},
};
use tiny_http::{Header, Request, Response, Server};
use wait_timeout::ChildExt;
const HTML: &str = include_str!("../web/index.html");
const PRINT_SCRIPT: &[u8] = include_bytes!("../../sep-analyzer/sep_print_intake.ps1");
const STOCK_DRAFT_SCRIPT: &[u8] = include_bytes!("../../sep-analyzer/open_lark_stock_draft.ps1");
const BUNDLED_SCRIPTS: &[(&str, &[u8])] = &[
    ("check_missing_sdt.ps1", include_bytes!("../../sep-analyzer/check_missing_sdt.ps1")),
    ("sep_refresh_warranty.ps1", include_bytes!("../../sep-analyzer/sep_refresh_warranty.ps1")),
    ("sync_app_sep.ps1", include_bytes!("../../sep-analyzer/sync_app_sep.ps1")),
    ("sep_intake_helper.ps1", include_bytes!("../../sep-analyzer/sep_intake_helper.ps1")),
];
const ICON: &[u8] = include_bytes!("../assets/sep-app.jpg");

fn sync_bundled_scripts(ps_dir: &Path) {
    if env::var_os("SEP_KEEP_LOCAL_SCRIPTS").is_some() {
        return;
    }
    let marker = ps_dir.join(".sep_bundled_version");
    let current = env!("CARGO_PKG_VERSION");
    let same_version = fs::read_to_string(&marker)
        .map(|s| s.trim() == current)
        .unwrap_or(false);
    let mut updated = false;
    for (name, bytes) in BUNDLED_SCRIPTS {
        let target = ps_dir.join(name);
        if !same_version || !target.is_file() {
            if fs::write(&target, bytes).is_ok() {
                updated = true;
            }
        }
    }
    if updated || !same_version {
        let _ = fs::write(&marker, current);
    }
}
const ADDR: &str = "127.0.0.1:8787";
fn listen_addr() -> Result<String> {
    match env::var("SEP_PORT") {
        Ok(value) => {
            let port: u16 = value.parse().context("SEP_PORT không hợp lệ")?;
            ensure!(port >= 1024, "SEP_PORT phải từ 1024 trở lên");
            Ok(format!("127.0.0.1:{port}"))
        },
        Err(_) => Ok(ADDR.to_owned()),
    }
}
const ORDERS: &str = "sep_android_latest.json";
const PREFS: &str = "pc_intake_presets.json";
const SCHEDULE: &str = "weekly_staff_schedule.json";
struct App {
    pc: PathBuf,
    ps: PathBuf,
    calendar: Calendar,
    job: Mutex<()>,
    files: Mutex<()>,
    progress: Arc<Progress>,
}
fn read(p: &Path, default: V) -> Result<V> {
    match fs::read_to_string(p) {
        Ok(s) if s.trim().is_empty() => Ok(default),
        Ok(s) => Ok(
            serde_json::from_str(s.trim_start_matches('\u{feff}').trim())
                .with_context(|| format!("JSON lỗi tại {}", p.display()))?,
        ),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(default),
        Err(e) => Err(e.into()),
    }
}
fn save(p: &Path, data: &V) -> Result<()> {
    let mut f = tempfile::NamedTempFile::new_in(p.parent().context("Thiếu thư mục")?)?;
    serde_json::to_writer_pretty(&mut f, data)?;
    f.flush()?;
    f.persist(p)?;
    Ok(())
}
fn schedule(c: &V) -> V {
    let now = Local::now();
    let key = now.format("%d/%m/%Y").to_string();
    let am = now.hour() < 15;
    let d = &c["days"][&key];
    let on = |id| {
        let v = field(d, id).to_uppercase().replace(' ', "");
        let has = |words: &[&str]| words.iter().any(|w| v.contains(w));
        if has(&["OFF", "NGHỈ", "NGHI", "PHÉP"]) {
            return -1;
        }
        if has(&["FULL", "CẢ", "8-22"]) {
            return 1;
        }
        let morning = has(&["8-15", "SÁNG", "SANG", "CA7"]);
        let afternoon = has(&["15-22", "CHIỀU", "CHIEU", "CA8"]);
        if (am && morning) || (!am && (afternoon || v.contains("TỐI"))) {
            1
        } else if (am && afternoon) || (!am && morning) {
            -2
        } else {
            0
        }
    };
    let pick = |a, b, manager: bool| {
        if on(a) == 1 {
            a
        } else if on(b) == 1
            || field(d, a).to_uppercase().contains("OFF")
            || (manager && on(a) == -2)
        {
            b
        } else {
            a
        }
    };
    let mut result = json!({"cashier":pick("S11879","S05518",false),"manager":pick("S10364","S01552",true),
 "hasScheduleToday":d.is_object(),"updatedAt":field(c,"updatedAt"),"shiftNote":"Mặc định"});
    if d.is_object() {
        result["todayShifts"] = d.clone();
        result["shiftNote"] = json!(format!(
            "Tự đặt theo Lịch tuần {key} ({})",
            if am {
                "Ca sáng 8h–15h"
            } else {
                "Ca chiều 15h–22h"
            }
        ));
    }
    result
}
impl App {
    fn script(&self, name: &str, args: &[&str]) -> Result<String> {
        let out = tempfile::tempfile()?;
        let err = tempfile::tempfile()?;
        let reports_stages = Path::new(name).file_name().and_then(|p| p.to_str()).is_some_and(|p| {
            p == "sep_intake_helper.ps1" || p.starts_with("sep_print_intake_") || p.starts_with("sep_lark_draft_")
        });
        let progress_file = if reports_stages {
            Some(tempfile::NamedTempFile::new()?.into_temp_path())
        } else {
            None
        };
        let mut process = Command::new("powershell.exe");
        process.creation_flags(0x08000000)
            .args(["-NoProfile", "-ExecutionPolicy", "Bypass", "-File"])
            .arg(self.ps.join(name))
            .args(args)
            .current_dir(&self.ps)
            .stdout(Stdio::from(out.try_clone()?))
            .stderr(Stdio::from(err.try_clone()?));
        if let Some(path) = &progress_file {
            process.env("SEP_PROGRESS_FILE", path);
        } else {
            process.env_remove("SEP_PROGRESS_FILE");
        }
        let mut child = process.spawn()?;
        let deadline = Instant::now() + Duration::from_secs(180);
        let mut last_stage = String::new();
        let status = loop {
            let wait = if reports_stages { Duration::from_millis(200) } else { Duration::from_secs(180) };
            let done = child.wait_timeout(wait)?;
            if let Some(path) = &progress_file
                && let Ok(next) = fs::read_to_string(path)
                && next != last_stage
            {
                self.progress.read_stage(&next);
                last_stage = next;
            }
            if let Some(status) = done {
                break status;
            }
            if Instant::now() >= deadline {
                let _ = child.kill();
                let _ = child.wait();
                bail!("Quá thời gian chạy {name}");
            }
        };
        use std::io::Seek;
        let mut stream = if status.success() { out } else { err };
        stream.rewind()?;
        let mut bytes = vec![];
        stream.take(1048576).read_to_end(&mut bytes)?;
        let text = String::from_utf8_lossy(&bytes).trim().to_owned();
        ensure!(status.success(), "{name}: {text}");
        Ok(text)
    }
    fn orders(&self) -> Result<V> {
        let raw = read(&self.ps.join(ORDERS), json!([]))?;
        let mut orders = if raw.is_object() { json!([raw]) } else { raw };
        let cache = read(&self.ps.join("stock_cache_latest.json"), V::Null).unwrap_or(V::Null);
        for order in orders.as_array_mut().into_iter().flatten() {
            let sku = field(order, "ma_hang").trim();
            let product = field(order, "san_pham").trim();
            let cached = cache.as_object().and_then(|entries| {
                let key = format!("{sku}|{product}");
                entries.iter().find_map(|(k, v)| k.eq_ignore_ascii_case(&key).then_some(v))
            });
            let verified = !sku.is_empty() && !product.is_empty()
                && (field(order, "stock_matched_sku").eq_ignore_ascii_case(sku)
                    || cached.is_some_and(|entry| entry["stock_status"] == order["stock_status"]
                        && entry["stock_other_shops"] == order["stock_other_shops"]));
            order["stock_sku_verified"] = json!(verified);
        }
        Ok(orders)
    }

    fn draft_stock_request(&self, b: &V) -> Result<V> {
        let so = field(b, "so").trim();
        ensure!(!so.is_empty(), "Thiếu số SO.");
        let orders = self.orders()?;
        let order = orders.as_array().into_iter().flatten()
            .find(|order| field(order, "so").eq_ignore_ascii_case(so))
            .context("Phiếu không có trong dữ liệu PC hiện tại.")?;
        let status = self.calendar.evaluate(order, Local::now().date_naive(), false);
        ensure!(status["isShopExchange"] == true && order["da_tra_khach"] != true,
            "Phiếu này không còn yêu cầu shop đổi mới.");
        ensure!(order["stock_status"] == "OTHER_SHOPS" && order["stock_sku_verified"] == true,
            "Chỉ xin hàng khi kho shop khác có tồn khớp đúng mã hàng.");
        let sku = field(order, "ma_hang").trim();
        ensure!(sku.eq_ignore_ascii_case(field(b, "sku").trim()), "Mã hàng đã đổi. Hãy mở lại phiếu.");
        ensure!(!field(order, "stock_other_shops").trim().is_empty(), "Chưa có kho khác có hàng.");
        let name = field(order, "ten_khach").trim();
        let phone = field(order, "sdt");
        let mut digits: String = phone.chars().filter(char::is_ascii_digit).collect();
        if let Some(suffix) = digits.strip_prefix("84") && suffix.len() == 9 {
            digits = format!("0{suffix}");
        }
        ensure!(!name.is_empty() && digits.len() == 10 && digits.starts_with('0'),
            "Phiếu cần họ tên và SĐT đầy đủ để soạn tin xin hàng.");
        let first_line = |text: &str| -> String {
            text.split_whitespace().collect::<Vec<_>>().join(" ").chars().take(220).collect()
        };
        let fault = field(order, "mo_ta_tn")
            .split(['\r','\n']).next().unwrap_or("")
            .split("Nhận gửi").next().unwrap_or("");
        let fault = first_line(fault);
        let fault = if fault.is_empty() { "Lỗi sản phẩm theo phiếu tiếp nhận" } else { &fault };
        let repair = field(order, "ket_qua_sua").split('@').next().unwrap_or("");
        let repair = first_line(repair);
        let action = if repair.is_empty() { "PBH yêu cầu shop đổi mới".to_owned() }
            else { format!("{repair} · PBH yêu cầu shop đổi mới") };
        let message = format!("{name}\n{digits}\n{}\n-----\n{}\nMã hàng: {sku}\n- {fault} > {action}",
            field(order, "so"), field(order, "san_pham"));
        let mut request = tempfile::Builder::new().suffix(".json").tempfile_in(&self.ps)?;
        serde_json::to_writer(&mut request, &json!({"body": message}))?;
        request.flush()?;
        let request = request.into_temp_path();
        let mut script = tempfile::Builder::new().prefix("sep_lark_draft_").suffix(".ps1").tempfile_in(&self.ps)?;
        script.write_all(STOCK_DRAFT_SCRIPT)?;
        script.flush()?;
        let script = script.into_temp_path();
        let output = self.script(&script.to_string_lossy(), &["-RequestJsonPath", &request.to_string_lossy()])?;
        serde_json::from_str(&output).context("Không đọc được kết quả tạo bản nháp Lark.")
    }
    fn annotate(&self, response: &mut V) {
        if let Some(orders) = response.get_mut("orders").and_then(V::as_array_mut) {
            let today = Local::now().date_naive();
            for r in orders.iter_mut().filter(|v| v.is_object()) {
                let mut result = self.calendar.evaluate(r, today, false);
                result["date"] = json!(today.to_string());
                r["_sepRust"] = result;
            }
        }
    }
    fn note(&self, b: &V) -> Result<V> {
        let _lock = self.files.lock().map_err(|_| anyhow!("Lỗi khóa ghi chú"))?;
        let path = self.pc.join("pc_notes.json");
        let mut notes = read(&path, json!({}))?;
        let so = field(b, "so").to_uppercase();
        let n = &b["note"];
        ensure!(
            notes.is_object() && !so.is_empty() && n.is_object(),
            "Thiếu mã SO hoặc ghi chú"
        );
        notes[&so] = n.clone();
        save(&path, &notes)?;
        if !field(n, "stockRequestedAt").is_empty() {
            let p = self.ps.join("stock_request_state.json");
            let mut state = read(&p, json!({}))?;
            let old = &state[&so];
            let notified =
                old["requested_at"] == n["stockRequestedAt"] && old["notified_arrived"] == true;
            state[&so] = json!({"so":so,"requested_at":n["stockRequestedAt"],"requested_iso":field(n,"stockRequestedIso"),
 "eta_days":n["stockRequestEtaDays"].as_i64().unwrap_or(3),"region_label":field(n,"stockRequestRegionLabel"),"notified_arrived":notified});
            save(&p, &state)?;
        }
        Ok(json!({"ok":true,"notes":notes}))
    }
    fn presets(&self) -> Result<V> {
        read(
            &self.pc.join(PREFS),
            json!({"receiptTech":"","cashier":"","manager":"","defaultAddress":"TP. Hồ Chí Minh","history":[]}),
        )
    }
    fn set_presets(&self, b: &V) -> Result<V> {
        let _lock = self.files.lock().map_err(|_| anyhow!("Lỗi khóa lịch sử"))?;
        let mut p = self.presets()?;
        for k in ["receiptTech", "cashier", "manager", "defaultAddress"] {
            if let Some(v) = b[k].as_str() {
                p[k] = json!(v.trim())
            }
        }
        if let Some(a) = b["history"].as_array() {
            p["history"] = json!(&a[..a.len().min(20)])
        }
        save(&self.pc.join(PREFS), &p)?;
        Ok(json!({"ok":true,"presets":p}))
    }

    fn print_intake(&self, b: &V) -> Result<V> {
        let bill = field(b, "billCode").trim();
        let product = field(b, "productName").trim();
        ensure!(!bill.is_empty() && !product.is_empty(), "Thiếu số phiếu bán hoặc tên sản phẩm");
        ensure!(bill.len() <= 80 && product.len() <= 600, "Thông tin phiếu không hợp lệ");
        let mut args = vec!["-BillCode", bill, "-ProductName", product];
        for (key, flag) in [("buyerPhone", "-BuyerPhone"), ("serial", "-Serial")] {
            let value = field(b, key).trim();
            ensure!(value.len() <= 80, "Thông tin tra cứu không hợp lệ");
            if !value.is_empty() {
                args.extend([flag, value]);
            }
        }
        // Keep the print workflow with this release, next to the installed SEP intake helper at runtime.
        let mut script = tempfile::Builder::new()
            .prefix("sep_print_intake_")
            .suffix(".ps1")
            .tempfile_in(&self.ps)?;
        script.write_all(PRINT_SCRIPT)?;
        script.flush()?;
        let script = script.into_temp_path();
        let output = self.script(&script.to_string_lossy(), &args)?;
        serde_json::from_str(&output).context("Không nhận được trạng thái in từ SEP")
    }

    fn intake(&self, b: &V) -> Result<V> {
        let mode = field(b, "mode");
        ensure!(
            matches!(mode, "lookup_only" | "lookup_and_fill" | "fill_only"),
            "Chọn thao tác tiếp nhận"
        );
        if mode != "lookup_only" && b["reuseOpenForm"] != true {
            ensure!(
                [
                    "Bảo hành",
                    "Sửa chữa dịch vụ",
                    "Bảo hành hãng",
                    "Bảo hành 1 đổi 1",
                    "Bảo hành RV-RN",
                    "Bảo hành dịch vụ",
                    "Bảo hành RV-RN (chưa rơi)",
                    "Thẩm định"
                ]
                .contains(&field(b, "packageName")),
                "Chọn loại dịch vụ trước khi mở phiếu"
            );
        }
        let temp = |prefix: &str| {
            tempfile::Builder::new()
                .prefix(prefix)
                .suffix(".json")
                .tempfile_in(&self.ps)
        };
        let mut input = temp("intake_req_")?;
        serde_json::to_writer(&mut input, b)?;
        input.flush()?;
        let req = input.into_temp_path();
        let out = temp("intake_out_")?.into_temp_path();
        let log = self.script(
            "sep_intake_helper.ps1",
            &[
                "-RequestJsonPath",
                &req.to_string_lossy(),
                "-OutJsonPath",
                &out.to_string_lossy(),
            ],
        )?;
        let mut result = read(&out, V::Null)?;
        ensure!(result.is_object(), "Không nhận được kết quả từ SEP");
        let _lock = self.files.lock().map_err(|_| anyhow!("Lỗi khóa lịch sử"))?;
        let mut p = self.presets()?;
        let mut history = p["history"].as_array().cloned().unwrap_or_default();
        let purchase = &result["matchedPurchase"];
        let customer = &result["customer"];
        let pick = |a: &str, b: &str| {
            if a.is_empty() {
                b.to_owned()
            } else {
                a.to_owned()
            }
        };
        let entry = json!({"mode":mode,"at":pick(field(&result,"timestamp"),&Local::now().format("%H:%M:%S %d/%m/%Y").to_string()),
 "phone":pick(field(customer,"phone"),field(b,"phone")),"customerName":field(customer,"name"),
 "sn":pick(field(b,"sn"),field(purchase,"imei")),"product":pick(field(purchase,"productName"),field(b,"product")),
 "billCode":pick(field(purchase,"billCode"),field(b,"billCode"))});
        let keys = ["phone", "sn", "product", "billCode"];
        if keys.iter().any(|k| !field(&entry, k).is_empty()) {
            history.retain(|h| keys.iter().any(|k| h[*k] != entry[*k]));
            history.insert(0, entry);
            history.truncate(15);
            p["history"] = json!(history);
            save(&self.pc.join(PREFS), &p)?;
        }
        result["psOutput"] = json!(log);
        result["history"] = json!(history);
        Ok(result)
    }
    fn run(&self, mode: &str, remote: bool) -> Result<V> {
        let (output, label) = match mode {
            "RUN_COURSES_CHECK" => {
                self.progress.stage(0, 0, "Đang kiểm tra khóa học trong Lark");
                let log = self.script("run_manual_courses_check.ps1", &[])?;
                if !remote {
                    return Ok(json!({"ok":true,"output":log}));
                }
                (log, "REMOTE APP")
            }
            "RUN_WORK_CHECK" => {
                self.progress.stage(0, 0, "Đang kiểm tra và tổng hợp công việc");
                (
                self.script(
                    "run_manual_work_check.ps1",
                    &[
                        "-ShiftLabel",
                        if remote {
                            "REMOTE KT CV"
                        } else {
                            "KT CÔNG VIỆC"
                        },
                    ],
                )?,
                "KT CÔNG VIỆC (PC APP)",
                )
            }
            "CHECK_STOCK" | "SYNC_SEP" => {
                self.progress.stage(1, 2, "Đang làm mới danh sách tiếp nhận trên SEP");
                self.script(
                    "sep_refresh_warranty.ps1",
                    &["-MonthsBack", "12", "-ClearSoAndImei"],
                )?;
                self.progress.stage(
                    2, 2,
                    if mode == "CHECK_STOCK" { "Đang đối chiếu tồn kho và cập nhật phiếu" }
                    else { "Đang tổng hợp phiếu, kết quả Lark và đồng bộ" },
                );
                if mode == "CHECK_STOCK" {
                    (
                        self.script(
                            "sync_app_sep.ps1",
                            &[
                                "-ShiftLabel",
                                if remote { "REMOTE KHO" } else { "CHECK-KHO" },
                                "-CheckStock",
                            ],
                        )?,
                        "CHECK-KHO (PC APP)",
                    )
                } else {
                    (
                        self.script(
                            "sync_app_sep.ps1",
                            &["-ShiftLabel", if remote { "REMOTE APP" } else { "PC APP" }],
                        )?,
                        "PC APP (SEP+LARK)",
                    )
                }
            }
            _ => bail!("Lệnh không hợp lệ"),
        };
        let orders = self.orders()?;
        let mut meta = json!({"updatedAt":Local::now().format("%Y-%m-%d %H:%M").to_string(),"count":orders.as_array().map_or(0,Vec::len),
 "shiftLabel":if !remote{label}else if mode=="CHECK_STOCK"{"REMOTE KHO"}else{"REMOTE APP"}});
        save(&self.pc.join("pc_meta.json"), &meta)?;
        meta["orders"] = orders;
        meta["ok"] = json!(true);
        meta["output"] = json!(output);
        Ok(meta)
    }
    fn cloud(&self) -> Result<Cloud> {
        Cloud::new(&read(&self.ps.join("firebase_sync_config.json"), V::Null)?)
    }
    fn poll(&self, cloud: &Cloud, last: &mut i64) -> Result<()> {
        let doc = cloud.pending()?;
        let f = &doc["fields"];
        if field(&f["status"], "stringValue") != "PENDING" {
            return Ok(());
        }
        let at = field(&f["requestedAt"], "integerValue").parse::<i64>()?;
        let mode = field(&f["mode"], "stringValue");
        if at <= *last || !MODES.contains(&mode) {
            return Ok(());
        }
        let Ok(_guard) = self.job.try_lock() else {
            return Ok(());
        };
        let revision = doc["updateTime"].as_str().context("Thiếu phiên bản lệnh")?;
        let claim = cloud.set_status(at, mode, "RUNNING", Some(revision))?;
        *last = at;
        self.progress.start("Yêu cầu từ điện thoại", "Đang mở tác vụ trên máy tính");
        let ok = self.run(mode, true).is_ok();
        self.progress.finish(ok, if ok { "Đã hoàn tất tác vụ" } else { "Hãy kiểm tra tác vụ trên SEP" });
        let status = if ok {
            "DONE"
        } else {
            "ERROR"
        };
        cloud.set_status(
            at,
            mode,
            status,
            Some(
                claim["updateTime"]
                    .as_str()
                    .context("Thiếu phiên bản lệnh")?,
            ),
        )?;
        Ok(())
    }
    fn api(&self, method: &str, path: &str, b: &V) -> Result<V> {
        match (method, path) {
            ("GET", "/api/state") => Ok(
                json!({"orders":self.orders()?,"notes":read(&self.pc.join("pc_notes.json"),json!({}))?,"meta":read(&self.pc.join("pc_meta.json"),json!({"updatedAt":"","shiftLabel":"LOCAL"}))?}),
            ),
            ("GET", "/api/staff-schedule") | ("POST", "/api/sync-staff-schedule") => {
                if method == "POST" {
                    self.script(
                        "sync_staff_schedule_gemini.ps1",
                        &[
                            "-OutScheduleJson",
                            &self.pc.join(SCHEDULE).to_string_lossy(),
                            "-ForceAskGemini",
                        ],
                    )?;
                }
                let mut data = schedule(&read(&self.pc.join(SCHEDULE), V::Null)?);
                data["ok"] = json!(true);
                Ok(data)
            }
            ("GET", "/api/intake-presets") => Ok(json!({"ok":true,"presets":self.presets()?})),
            ("POST", "/api/intake-presets") => self.set_presets(b),
            ("POST", "/api/intake") => self.intake(b),
            ("POST", "/api/intake/print") => self.print_intake(b),
            ("POST", "/api/stock/request-draft") => self.draft_stock_request(b),
            ("POST", "/api/notes") => self.note(b),
            ("POST", "/api/sync-cloud") => {
                self.progress.stage(1, 2, "Đang lấy danh sách phiếu từ Cloud");
                let v = self.cloud()?.snapshot()?;
                self.progress.stage(2, 2, "Đang cập nhật danh sách phiếu trên máy");
                save(&self.ps.join(ORDERS), &v["orders"])?;
                save(
                    &self.pc.join("pc_meta.json"),
                    &json!({"updatedAt":v["updatedAt"],"shiftLabel":v["shiftLabel"],"count":v["count"]}),
                )?;
                Ok(v)
            }
            ("GET", "/api/update/check") => updater::check(),
            ("POST", "/api/update/apply") => updater::apply(&self.progress),
            ("POST", "/api/sync-sep") => self.run("SYNC_SEP", false),
            ("POST", "/api/check-stock") => self.run("CHECK_STOCK", false),
            ("POST", "/api/run-work-check") => self.run("RUN_WORK_CHECK", false),
            ("POST", "/api/run-courses-check") => self.run("RUN_COURSES_CHECK", false),
            _ => bail!("Không tìm thấy thao tác"),
        }
    }

    fn serve(&self, mut req: Request) {
        let path = req.url().split('?').next().unwrap_or("").to_owned();
        let method = req.method().as_str().to_owned();
        let header = |name: &'static str| {
            req.headers()
                .iter()
                .find(|h| h.field.equiv(name))
                .map(|h| h.value.as_str())
        };
        let address = listen_addr().unwrap_or_else(|_| ADDR.to_owned());
        let origin = format!("http://{address}");
        if header("Host") != Some(address.as_str())
            || header("Origin").is_some_and(|v| v != origin)
            || header("Sec-Fetch-Site") == Some("cross-site")
        {
            return send(req, 403, "text/plain", vec![]);
        }
        if method == "GET" {
            if path == "/" || path == "/index.html" {
                let html = HTML.replacen(
                    "return rawOrders.map(r => {",
                    r#"return rawOrders.map(r => {
    const cached = r._sepRust;
    if (cached && cached.date === toIso(today)) {
        return { ...cached, raw:r, note:getNote(r.so),
            expectedSla: cached.expectedSla ? new Date(cached.expectedSla + "T00:00:00") : null,
            ngayTnMs:parseVnDateTimeMs(r.ngay_tn) };
    }"#,
                    1,
                );
                return send(req, 200, "text/html; charset=utf-8", html.into_bytes());
            }
            if path == "/doggo.jpg" {
                return send(req, 200, "image/jpeg", ICON.to_vec());
            }
        }
        if !path.starts_with("/api/") {
            return send(req, 404, "text/plain", vec![]);
        }
        let mut body = vec![];
        if req
            .as_reader()
            .take(2097153)
            .read_to_end(&mut body)
            .is_err()
            || body.len() > 2097152
        {
            return send(req, 413, "text/plain", vec![]);
        }
        let b = if body.is_empty() {
            json!({})
        } else if let Ok(v) = serde_json::from_slice(&body) {
            v
        } else {
            return send(
                req,
                400,
                "application/json",
                br#"{"ok":false,"error":"JSON"}"#.to_vec(),
            );
        };
        let needs_job =
            method == "POST" && !matches!(path.as_str(), "/api/intake-presets" | "/api/notes");
        let guard = needs_job.then(|| self.job.try_lock());
        let (code, v) = if matches!(guard, Some(Err(_))) {
            (
                409,
                json!({"ok":false,"error":"Đang có thao tác SEP khác chạy, vui lòng đợi vài giây..."}),
            )
        } else {
            let tracked = method == "POST" && self.start_progress(&path, &b);
            let result = self.api(&method, &path, &b);
            if tracked {
                match &result {
                    Ok(data) if data["ok"] == false => {
                        let error = field(data, "error");
                        let hint = if error.is_empty() { "Hãy xem chi tiết trong SEP Bảo Hành" } else { error };
                        self.progress.finish(false, hint);
                    }
                    Ok(data) if data["requiresProductChoice"] == true => {
                        self.progress.finish(true, "Chọn sản phẩm trong kết quả để điền phiếu");
                    }
                    Ok(_) => self.progress.finish(
                        true,
                        match path.as_str() {
                            "/api/intake/print" => "Đã gửi phiếu giao hàng và hóa đơn VAT",
                            "/api/stock/request-draft" => "Đã soạn nháp. Chờ bạn gửi trong Lark.",
                            "/api/intake" if field(&b, "mode") == "lookup_only" => "Đã tra cứu xong",
                            "/api/update/apply" => "Đang khởi động lại phiên bản mới",
                            "/api/intake" => "Đã điền phiếu tiếp nhận",
                            _ => "Đã hoàn tất",
                        },
                    ),
                    Err(_) => self.progress.finish(false, "Hãy xem chi tiết trong SEP Bảo Hành"),
                }
            }
            match result {
                Ok(mut data) => {
                    self.annotate(&mut data);
                    (200, data)
                }
                Err(e) => (500, json!({"ok":false,"error":e.to_string()})),
            }
        };
        send(
            req,
            code,
            "application/json; charset=utf-8",
            v.to_string().into_bytes(),
        )
    }

    fn start_progress(&self, path: &str, body: &V) -> bool {
        let (title, step) = match path {
            "/api/intake/print" => ("In giấy tờ", "Đang xác minh số phiếu bán"),
            "/api/stock/request-draft" => ("Xin hàng", "Đang đối chiếu mã hàng với kết quả kho đã lưu"),
            "/api/intake" if field(body, "mode") == "lookup_only" => (
                "Tra cứu khách hàng", "Đang mở tra cứu trên SEP",
            ),
            "/api/intake" => ("Lên phiếu tiếp nhận", "Đang kết nối với SEP"),
            "/api/sync-sep" => ("Đồng bộ SEP", "Đang chuẩn bị đọc dữ liệu SEP"),
            "/api/sync-cloud" => ("Tải từ Cloud", "Đang kết nối với Cloud"),
            "/api/check-stock" => ("Kiểm tra tồn kho", "Đang chuẩn bị đọc tồn kho"),
            "/api/run-work-check" => ("Kiểm tra công việc", "Đang chuẩn bị"),
            "/api/run-courses-check" => ("Kiểm tra khóa học", "Đang chuẩn bị"),
            "/api/update/apply" => ("Cập nhật phần mềm", "Đang kiểm tra bản phát hành mới"),
            "/api/sync-staff-schedule" => ("Cập nhật lịch ca", "Đang đọc lịch ca từ Gemini"),
            _ => return false,
        };
        self.progress.start(title, step);
        true
    }
}
fn send(req: Request, code: u16, mime: &str, body: Vec<u8>) {
    let _ = req.respond(
        Response::from_data(body)
            .with_status_code(code)
            .with_header(Header::from_bytes("Content-Type", mime).unwrap())
            .with_header(Header::from_bytes("Cache-Control", "no-store").unwrap())
            .with_header(Header::from_bytes("X-Frame-Options", "DENY").unwrap())
            .with_header(Header::from_bytes("X-SEP-Engine", "rust").unwrap())
            .with_header(Header::from_bytes("X-SEP-Version", env!("CARGO_PKG_VERSION")).unwrap()),
    );
}
fn data_root() -> Result<PathBuf> {
    let repo = Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap();
    let mut roots = vec![env::current_exe()?.parent().unwrap().to_owned()];
    if let Some(dir) = env::var_os("SEP_ROOT") {
        return Ok(dir.into());
    }
    if let Some(user) = env::var_os("USERPROFILE") {
        roots.push(PathBuf::from(user).join(".gemini").join("antigravity").join("scratch"));
    }
    if let Some(p) = repo.parent() {
        roots.push(p.to_owned())
    }
    roots.push(repo.to_owned());
    roots
        .into_iter()
        .find(|p| {
            p.join("sep-analyzer/sep_intake_helper.ps1").is_file()
                && p.join("sep-warranty-pc").is_dir()
        })
        .context("Đặt SEP_ROOT trỏ đến thư mục chứa sep-analyzer và sep-warranty-pc")
}
#[link(name = "user32")]
unsafe extern "system" {
    fn MessageBoxW(
        parent: *mut std::ffi::c_void,
        text: *const u16,
        title: *const u16,
        kind: u32,
    ) -> i32;
}
fn message(s: &str, question: bool) -> bool {
    let wide = |v: &str| v.encode_utf16().chain([0]).collect::<Vec<_>>();
    let title = wide("SEP Bảo Hành • 125LVV (PC)");
    let body = wide(s);
    // Both UTF-16 buffers remain alive for the entire modal call.
    unsafe {
        MessageBoxW(
            std::ptr::null_mut(),
            body.as_ptr(),
            title.as_ptr(),
            if question { 0x124 } else { 0x10 },
        ) == 6
    }
}
fn switch_node(root: &Path, stop: bool) -> Result<bool> {
    // Only the dedicated local server launched with its exact path can be replaced.
    let script = r#"
$ErrorActionPreference='Stop'
$listener = @(Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort 8787 -State Listen)
if($listener.Count -ne 1){exit 2}
$serverId = $listener[0].OwningProcess
$server = Get-Process -Id $serverId
$handle = $server.Handle
$node = Get-CimInstance Win32_Process -Filter ('ProcessId=' + $serverId)
if (!$node -or $node.Name -ne 'node.exe') { exit 2 }
$expected = [regex]::Escape([IO.Path]::GetFullPath($env:SEP_SERVER_FILE))
if ($node.CommandLine.Replace('/','\') -notmatch ('^\s*(?:\x22[^\x22]*node\.exe\x22|[^\s\x22]*node(?:\.exe)?)\s+\x22?'+$expected+'\x22?\s*$')) { exit 2 }
if ($env:SEP_REPLACE_NODE -eq 'yes') {
 $scripts = Get-CimInstance Win32_Process | Where-Object {
   $_.Name -in @('powershell.exe','pwsh.exe') -and
   $_.ProcessId -ne $PID -and ($_.ParentProcessId -eq $serverId -or $_.CommandLine -match 'sep-analyzer[\\/]')
 }
 if ($scripts -or $server.HasExited) {exit 3}
 Stop-Process -InputObject $server -ErrorAction Stop
 if (!$server.WaitForExit(4500)){exit 4}
}
exit 0
"#;
    let status = Command::new("powershell.exe")
        .creation_flags(0x08000000)
        .env(
            "SEP_SERVER_FILE",
            root.join("sep-warranty-pc").join("server.js"),
        )
        .env("SEP_REPLACE_NODE", if stop { "yes" } else { "no" })
        .args(["-NoProfile", "-NonInteractive", "-Command", script])
        .status()?;
    Ok(status.success())
}
fn switch_older_pc(version: &str, stop: bool) -> Result<bool> {
    let script = r#"
$ErrorActionPreference='Stop'
$listeners = @(Get-NetTCPConnection -LocalAddress 127.0.0.1 -LocalPort 8787 -State Listen)
if ($listeners.Count -ne 1) {exit 2}
$serverId = $listeners[0].OwningProcess
$server = Get-Process -Id $serverId
$handle = $server.Handle
$name = [IO.Path]::GetFileName($server.Path)
if ($name -ne ('SEP-Bao-Hanh-PC-' + $env:SEP_OLD_PC_VERSION + '.exe') -and $name -ne 'sep-warranty-pc.exe') {exit 2}
$confirmation = Invoke-WebRequest -Uri 'http://127.0.0.1:8787/' -UseBasicParsing -TimeoutSec 3
if ($confirmation.Headers['X-SEP-Engine'] -ne 'rust' -or $confirmation.Headers['X-SEP-Version'] -ne $env:SEP_OLD_PC_VERSION -or $server.HasExited) {exit 2}
if ($env:SEP_REPLACE_PC -eq 'yes') {
  $scripts = Get-CimInstance Win32_Process | Where-Object {
    $_.Name -in @('powershell.exe','pwsh.exe') -and $_.ProcessId -ne $PID -and
    ($_.ParentProcessId -eq $serverId -or $_.CommandLine -match 'sep-analyzer[\\/]')
  }
  if ($scripts -or $server.HasExited) {exit 3}
  Stop-Process -InputObject $server -ErrorAction Stop
  if (!$server.WaitForExit(4500)) {exit 4}
}
exit 0
"#;
    let status = Command::new("powershell.exe")
        .creation_flags(0x08000000)
        .env("SEP_OLD_PC_VERSION", version)
        .env("SEP_REPLACE_PC", if stop { "yes" } else { "no" })
        .args(["-NoProfile", "-NonInteractive", "-Command", script])
        .status()?;
    Ok(status.success())
}

fn release_version(version: &str) -> Option<[u32; 3]> {
    let parts = version
        .split('.')
        .map(str::parse)
        .collect::<std::result::Result<Vec<u32>, _>>()
        .ok()?;
    parts.try_into().ok()
}

fn start() -> Result<()> {
    let root = data_root()?;
    let address = listen_addr()?;
    let bind = || Server::http(&address).map_err(|err| anyhow!("{err}"));
    let server = match bind() {
        Ok(server) => server,
        Err(_) => {
            let local = ureq::AgentBuilder::new().redirects(0).build();
            let running = local.get(&format!("http://{address}/"))
                .timeout(Duration::from_secs(2))
                .call()
                .ok();
            if let Some(running) = running.filter(|r| r.header("X-SEP-Engine") == Some("rust")) {
                let current = env!("CARGO_PKG_VERSION");
                let installed = running.header("X-SEP-Version").unwrap_or("");
                if installed == current || release_version(installed).zip(release_version(current))
                    .is_some_and(|(installed, current)| installed > current) {
                    ensure!(
                        env::var_os("SEP_NO_WINDOW").is_some() || desktop::raise_existing(),
                        "SEP PC đang chạy nền. Hãy chờ cửa sổ ứng dụng mở."
                    );
                    return Ok(());
                }
                ensure!(address == ADDR && release_version(installed).is_some() && switch_older_pc(installed, false)?,
                    "Cổng đang được dùng bởi một phiên bản SEP PC khác.");
                if !message(&format!("SEP PC {installed} đang chạy. Sau khi hoàn tất các thao tác đang mở, chọn Có để chuyển sang SEP PC {current}."), true) {
                    return Ok(());
                }
                ensure!(switch_older_pc(installed, true)?, "SEP PC cũ đang xử lý. Hãy đợi tác vụ hoàn tất rồi mở lại bản mới.");
                bind()?
            } else {
            ensure!(address == ADDR, "Cổng kiểm thử đang bận");
            ensure!(
                switch_node(&root, false)?,
                "Cổng 8787 đang bận. Không xác định được server SEP cũ."
            );
            if !message(
                "Server SEP bản Node đang chạy. Hãy đợi đồng bộ và thao tác trên phiếu kết thúc.\n\nDừng server Node và mở bản Rust với cùng dữ liệu ngay bây giờ?",
                true,
            ) {
                return Ok(());
            }
            ensure!(
                switch_node(&root, true)?,
                "Chưa thể chuyển server. Hãy đợi tác vụ SEP hoàn tất rồi mở lại."
            );
            bind()?
            }
        }
    };
    let dates = HTML
        .split_once("const VN_HOLIDAYS = new Set(")
        .context("Thiếu lịch PC")?
        .1
        .split_once(");")
        .context("Thiếu ngày nghỉ")?
        .0;
    let calendar = Calendar(
        serde_json::from_str::<Vec<String>>(dates)?
            .iter()
            .map(|s| s.parse())
            .collect::<Result<_, _>>()?,
    );
    let ps_dir = root.join("sep-analyzer");
    sync_bundled_scripts(&ps_dir);
    let app = Arc::new(App {
        pc: root.join("sep-warranty-pc"),
        ps: ps_dir,
        calendar,
        job: Mutex::new(()),
        files: Mutex::new(()),
        progress: Arc::new(Progress::default()),
    });
    println!(
        "SEP Bảo Hành • 125LVV (PC)    http://{ADDR}\n{}\nGiữ cửa sổ này mở trong lúc sử dụng.",
        root.display()
    );
    let worker = app.clone();
    thread::spawn(move || {
        let mut last = 0;
        let mut client: Option<Cloud> = None;
        loop {
            thread::sleep(Duration::from_secs(8));
            if worker.job.try_lock().is_err() {
                continue;
            }
            if client.as_ref().is_none_or(Cloud::expired) {
                client = worker.cloud().ok()
            }
            if let Some(c) = client.as_ref()
                && worker.poll(c, &mut last).is_err()
            {
                client = None
            }
        }
    });
    let progress = app.progress.clone();
    let serve = move || {
        for req in server.incoming_requests() {
            let app = app.clone();
            thread::spawn(move || app.serve(req));
        }
    };
    if env::var_os("SEP_NO_WINDOW").is_some() {
        serve();
        return Ok(());
    }
    thread::spawn(serve);
    desktop::run(format!("http://{address}"), progress)
}

fn main() {
    if let Err(err) = start() {
        message(&format!("{err:#}"), false);
    }
}
