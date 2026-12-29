use anyhow::{Context, Result, bail, ensure};
use serde_json::{Value as V, json};
use std::time::{Duration, Instant};

pub const MODES: [&str; 4] = [
    "SYNC_SEP",
    "CHECK_STOCK",
    "RUN_WORK_CHECK",
    "RUN_COURSES_CHECK",
];
pub fn field<'a>(v: &'a V, k: &str) -> &'a str {
    v[k].as_str().unwrap_or("")
}
pub struct Cloud {
    agent: ureq::Agent,
    base: String,
    shop: String,
    token: String,
    created: Instant,
}
fn auth_error(err: ureq::Error) -> anyhow::Error {
    match err {
        ureq::Error::Status(code, response) => {
            let body = response.into_json::<V>().unwrap_or_default();
            let reason = field(&body["error"], "message");
            let hint = match reason.split([' ', ':']).next().unwrap_or("") {
                "INVALID_LOGIN_CREDENTIALS" | "INVALID_PASSWORD" | "EMAIL_NOT_FOUND" | "INVALID_EMAIL" =>
                    "Thông tin đăng nhập không khớp",
                "USER_DISABLED" => "Tài khoản bị khóa",
                "OPERATION_NOT_ALLOWED" => "Chưa bật đăng nhập bằng email",
                "TOO_MANY_ATTEMPTS_TRY_LATER" => "Quá nhiều yêu cầu, thử lại sau",
                "API_KEY_INVALID" => "API key không hợp lệ",
                _ if code == 403 => "Dự án từ chối yêu cầu đăng nhập",
                _ if code == 429 => "Quá nhiều yêu cầu, thử lại sau",
                _ => "Không thể xác thực",
            };
            anyhow::anyhow!("Firebase Auth {code} – {hint}")
        }
        ureq::Error::Transport(t) => anyhow::anyhow!("Firebase Auth – lỗi mạng ({:?})", t.kind()),
    }
}

impl Cloud {
    pub fn new(c: &V) -> Result<Self> {
        let project = field(c, "projectId");
        let key = field(c, "webApiKey");
        let shop = c["shopDocId"]
            .as_str()
            .filter(|s| !s.is_empty())
            .unwrap_or("CPS-HCM-Q09-125LVV");
        for part in [project, key, shop] {
            ensure!(
                !part.is_empty()
                    && part
                        .bytes()
                        .all(|b| b.is_ascii_alphanumeric() || b"-_.".contains(&b)),
                "Kiểm tra cấu hình Firebase."
            );
        }
        let agent = ureq::AgentBuilder::new()
            .timeout(Duration::from_secs(25))
            .redirects(0)
            .build();
        #[cfg(target_os = "android")]
        ensure!(!field(c, "syncEmail").trim().is_empty() && !field(c, "syncPassword").trim().is_empty(),
            "Thiếu email hoặc mật khẩu đồng bộ Firebase trong Cài đặt.");
        let mut token = String::new();
        if !field(c, "syncEmail").is_empty() && !field(c, "syncPassword").is_empty() {
            let response=agent.post(&format!("https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key={key}"))
            .send_json(json!({"email":c["syncEmail"],"password":c["syncPassword"],"returnSecureToken":true}))
            .map_err(auth_error)?;
            token = response.into_json::<V>()?["idToken"]
                .as_str()
                .context("Thiếu phản hồi xác thực Firebase")?
                .to_owned();
        }
        Ok(Self {
            agent,
            token,
            shop: shop.into(),
            created: Instant::now(),
            base: format!(
                "https://firestore.googleapis.com/v1/projects/{project}/databases/(default)/documents"
            ),
        })
    }
    pub fn expired(&self) -> bool {
        self.created.elapsed().as_secs() >= 2700
    }
    fn request(&self, collection: &str, body: Option<V>, revision: Option<&str>) -> Result<V> {
        let mut req = self.agent.request(
            if body.is_some() { "PATCH" } else { "GET" },
            &format!("{}/{}/{}", self.base, collection, self.shop),
        );
        if !self.token.is_empty() {
            req = req.set("Authorization", &format!("Bearer {}", self.token));
        }
        if let Some(r) = revision {
            req = req.query("currentDocument.updateTime", r);
        }
        let action = match (collection, body.is_some()) {
            ("shops", _) => "đọc phiếu",
            (_, true) => "gửi lệnh đến PC",
            _ => "đọc trạng thái PC",
        };
        let result = match body {
            Some(v) => req.send_json(v),
            None => req.call(),
        };
        match result {
            Ok(r) => Ok(r.into_json()?),
            Err(ureq::Error::Status(403, _)) => bail!("Firestore 403 khi {action}. Kiểm tra quyền tài khoản và mã shop trong Cài đặt."),
            Err(ureq::Error::Status(401, _)) => bail!("Firestore 401 khi {action}. Kiểm tra đăng nhập Firebase."),
            Err(ureq::Error::Status(n, _)) => bail!("Firestore {collection} ({n})"),
            Err(_) => bail!("Không kết nối được Firestore"),
        }
    }
    pub fn snapshot(&self) -> Result<V> {
        let doc = self.request("shops", None, None)?;
        let f = &doc["fields"];
        let raw = f["ordersJson"]["stringValue"]
            .as_str()
            .context("Thiếu danh sách phiếu")?;
        let orders: Vec<V> = serde_json::from_str(if raw.trim().is_empty() { "[]" } else { raw })?;
        Ok(
            json!({"ok":true,"updatedAt":field(&f["updatedAt"],"stringValue"),"shiftLabel":f["shiftLabel"]["stringValue"].as_str().unwrap_or("CLOUD"),"count":orders.len(),"orders":orders}),
        )
    }
    pub fn pending(&self) -> Result<V> {
        self.request("sync_requests", None, None)
    }
    pub fn set_status(&self, time: i64, mode: &str, status: &str, rev: Option<&str>) -> Result<V> {
        ensure!(MODES.contains(&mode), "Lệnh không hợp lệ");
        let done = if matches!(status, "DONE" | "ERROR") {
            chrono::Utc::now().timestamp_millis()
        } else {
            0
        };
        self.request(
            "sync_requests",
            Some(json!({"fields":{
                "requestedAt":{"integerValue":time.to_string()},"mode":{"stringValue":mode},
                "status":{"stringValue":status},"handledAt":{"integerValue":done.to_string()}
            }})),
            rev,
        )
    }
    #[cfg(target_os = "android")]
    pub fn remote(&self, mode: &str) -> Result<bool> {
        let now = chrono::Utc::now().timestamp_millis();
        self.set_status(now, mode, "PENDING", None)?;
        let start = Instant::now();
        while start.elapsed().as_secs() < if mode == "SYNC_SEP" { 60 } else { 95 } {
            std::thread::sleep(Duration::from_millis(2500));
            let doc = self.pending()?;
            let f = &doc["fields"];
            if field(&f["requestedAt"], "integerValue") != now.to_string() || field(&f["mode"], "stringValue") != mode {
                bail!("Lệnh đã bị thay thế. Kiểm tra trạng thái trên PC.");
            }
            match field(&f["status"], "stringValue") {
                "DONE" => return Ok(true),
                "ERROR" => bail!("PC báo lỗi khi chạy {mode}. Kiểm tra tác vụ trên PC."),
                "PENDING" if start.elapsed().as_secs() >= 18 => break,
                _ => {}
            }
        }
        Ok(false)
    }
}