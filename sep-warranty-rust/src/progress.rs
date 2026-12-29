use serde_json::{Value, json};
use std::sync::Mutex;
use std::time::{Duration, Instant};

#[derive(Default)]
pub struct Progress(Mutex<Option<State>>);

struct State {
    title: String,
    detail: String,
    previous: String,
    step: u8,
    total: u8,
    status: &'static str,
    started: Instant,
    finished_after: Option<u64>,
    expires: Option<Instant>,
}

impl Progress {
    pub fn start(&self, title: &str, detail: &str) {
        if let Ok(mut state) = self.0.lock() {
            *state = Some(State {
                title: title.to_owned(),
                detail: detail.to_owned(),
                previous: String::new(),
                step: 0,
                total: 0,
                status: "running",
                started: Instant::now(),
                finished_after: None,
                expires: None,
            });
        }
    }

    pub fn stage(&self, step: u8, total: u8, detail: &str) {
        if let Ok(mut state) = self.0.lock()
            && let Some(state) = state.as_mut()
            && state.expires.is_none()
        {
            if state.step > 0 && step > state.step && detail != state.detail {
                state.previous.clone_from(&state.detail);
            }
            state.step = step;
            state.total = total;
            detail.clone_into(&mut state.detail);
        }
    }

    pub fn read_stage(&self, line: &str) {
        let mut parts = line.trim().splitn(3, '|');
        let (Some(step), Some(total), Some(detail)) = (parts.next(), parts.next(), parts.next())
        else {
            return;
        };
        if let (Ok(step), Ok(total)) = (step.parse::<u8>(), total.parse::<u8>())
            && step > 0
            && step <= total
            && total <= 30
            && !detail.is_empty()
            && detail.chars().count() <= 120
            && !detail.chars().any(char::is_control)
        {
            self.stage(step, total, detail);
        }
    }

    pub fn finish(&self, ok: bool, detail: &str) {
        if let Ok(mut state) = self.0.lock()
            && let Some(state) = state.as_mut()
        {
            if state.step > 0 && detail != state.detail {
                state.previous.clone_from(&state.detail);
            }
            state.status = if ok { "done" } else { "error" };
            detail.clone_into(&mut state.detail);
            state.finished_after = Some(state.started.elapsed().as_secs());
            state.expires = Some(Instant::now() + Duration::from_secs(if ok { 4 } else { 8 }));
        }
    }

    pub fn snapshot(&self) -> Option<Value> {
        let mut guard = self.0.lock().ok()?;
        let state = guard.as_ref()?;
        if state.expires.is_some_and(|end| Instant::now() >= end) {
            *guard = None;
            return None;
        }
        Some(json!({
            "title": state.title, "detail": state.detail, "step": state.step,
            "total": state.total, "status": state.status, "previous": state.previous,
            "elapsed": state.finished_after.unwrap_or_else(|| state.started.elapsed().as_secs())
        }))
    }
}
