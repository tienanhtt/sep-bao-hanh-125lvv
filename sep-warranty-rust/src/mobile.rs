use crate::{
    cloud::{Cloud, field},
    warranty::{Calendar, eta},
};
use anyhow::{Context, Result};
use jni::{
    JNIEnv,
    objects::{JObject, JString},
    sys::jstring,
};
use serde_json::{Value as V, json};

fn dispatch(s: &str) -> Result<V> {
    let req: V = serde_json::from_str(s)?;
    Ok(match field(&req, "op") {
        "evaluate" | "batch" => {
            let today = field(&req, "today").parse()?;
            let holidays = req["holidays"]
                .as_array()
                .context("Thiếu lịch")?
                .iter()
                .map(|h| h.as_str().unwrap_or("").parse())
                .collect::<Result<_, _>>()?;
            let calendar = Calendar(holidays);
            if field(&req, "op") == "batch" {
                let orders = req["orders"].as_array().context("Missing orders")?;
                let rows: Vec<_> = orders.iter().map(|v| calendar.evaluate(v, today, true)).collect();
                json!({"rows": rows})
            } else {
                calendar.evaluate(&req["order"], today, true)
            }
        }
        "eta" => eta(field(&req, "shops")),
        "sync" => {
            let cloud = Cloud::new(&req["config"])?;
            let mode = field(&req, "mode");
            let completed = if mode.is_empty() {
                false
            } else {
                cloud.remote(mode)?
            };
            let mut result = cloud.snapshot()?;
            result["completed"] = json!(completed);
            result
        }
        _ => anyhow::bail!("Thao tác không hợp lệ"),
    })
}

#[unsafe(no_mangle)]
pub extern "system" fn Java_com_cps_sepwarranty_domain_RustCore_call(
    mut env: JNIEnv,
    _this: JObject,
    input: JString,
) -> jstring {
    let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| -> Result<String> {
        let s: String = env.get_string(&input)?.into();
        Ok(serde_json::to_string(&dispatch(&s)?)?)
    }));
    let out = match result {
        Ok(Ok(v)) => v,
        Ok(Err(e)) => json!({"error":e.to_string()}).to_string(),
        Err(_) => json!({"error":"Lỗi xử lý dữ liệu bảo hành"}).to_string(),
    };
    env.new_string(out)
        .map(|s| s.into_raw())
        .unwrap_or(std::ptr::null_mut())
}