use crate::progress::Progress;
use anyhow::{Context, Result, anyhow, bail, ensure};
use serde_json::{Value as V, json};
use std::{
    env, fs,
    io::{Read, Write},
    os::windows::process::CommandExt,
    path::PathBuf,
    process::Command,
    thread,
    time::Duration,
};

const REPO: &str = "tienanhtt/sep-bao-hanh-125lvv";
const MAX_ASSET_BYTES: u64 = 100 * 1024 * 1024;
const CREATE_NO_WINDOW: u32 = 0x0800_0000;
const DETACHED_PROCESS: u32 = 0x0000_0008;

pub fn parse_semver(raw: &str) -> Option<[u32; 3]> {
    let trimmed = raw.trim().trim_start_matches(['v', 'V']);
    let core = trimmed.split(['-', '+']).next()?;
    let parts: Vec<u32> = core
        .split('.')
        .map(str::parse)
        .collect::<std::result::Result<_, _>>()
        .ok()?;
    match parts.as_slice() {
        [a, b, c] => Some([*a, *b, *c]),
        [a, b] => Some([*a, *b, 0]),
        _ => None,
    }
}

pub fn is_newer(current: &str, latest: &str) -> bool {
    match (parse_semver(current), parse_semver(latest)) {
        (Some(c), Some(l)) => l > c,
        _ => false,
    }
}

fn is_allowed_download_url(url: &str) -> bool {
    url.starts_with(&format!("https://github.com/{REPO}/"))
        || url.starts_with("https://objects.githubusercontent.com/")
        || url.starts_with("https://release-assets.githubusercontent.com/")
}

fn pick_pc_asset(assets: &[V]) -> Option<(&str, &str, u64)> {
    let mut best_zip: Option<(&str, &str, u64)> = None;
    for asset in assets {
        let name = asset["name"].as_str().unwrap_or("");
        let url = asset["browser_download_url"].as_str().unwrap_or("");
        let size = asset["size"].as_u64().unwrap_or(0);
        if name.is_empty() || !is_allowed_download_url(url) {
            continue;
        }
        let lower = name.to_ascii_lowercase();
        let is_pc = lower.contains("pc") || lower.contains("sep-bao-hanh");
        if lower.ends_with(".exe") && is_pc {
            return Some((name, url, size));
        }
        if lower.ends_with(".zip") && is_pc && best_zip.is_none() {
            best_zip = Some((name, url, size));
        }
    }
    best_zip
}

pub fn check() -> Result<V> {
    let current = env!("CARGO_PKG_VERSION");
    let url = format!("https://api.github.com/repos/{REPO}/releases/latest");
    let agent = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(12))
        .build();
    let resp = agent
        .get(&url)
        .set("User-Agent", &format!("SEP-BaoHanh-PC/{current}"))
        .set("Accept", "application/vnd.github+json")
        .call();

    let release: V = match resp {
        Ok(r) => r.into_json().context("GitHub trả dữ liệu không hợp lệ")?,
        Err(ureq::Error::Status(404, _)) => {
            return Ok(json!({
                "ok": true,
                "currentVersion": current,
                "latestVersion": current,
                "hasUpdate": false,
                "noReleaseYet": true,
                "releaseUrl": format!("https://github.com/{REPO}/releases"),
                "message": "Chưa có bản phát hành nào trên GitHub Releases"
            }));
        }
        Err(ureq::Error::Status(code, _)) => {
            bail!("GitHub Releases trả lỗi HTTP {code}. Thử lại sau ít phút.")
        }
        Err(e) => bail!("Không kết nối được GitHub để kiểm tra cập nhật: {e}"),
    };

    let tag = release["tag_name"].as_str().unwrap_or("").trim();
    let latest = tag.trim_start_matches(['v', 'V']);
    let has_update = !latest.is_empty() && is_newer(current, latest);
    let assets = release["assets"].as_array().map(Vec::as_slice).unwrap_or(&[]);
    let picked = pick_pc_asset(assets);

    Ok(json!({
        "ok": true,
        "currentVersion": current,
        "latestVersion": if latest.is_empty() { current } else { latest },
        "tagName": tag,
        "hasUpdate": has_update && picked.is_some(),
        "releaseFound": has_update,
        "releaseName": release["name"].as_str().unwrap_or(tag),
        "notes": release["body"].as_str().unwrap_or(""),
        "publishedAt": release["published_at"].as_str().unwrap_or(""),
        "releaseUrl": release["html_url"].as_str().unwrap_or(&format!("https://github.com/{REPO}/releases")),
        "assetName": picked.map(|x| x.0).unwrap_or(""),
        "assetUrl": picked.map(|x| x.1).unwrap_or(""),
        "assetSize": picked.map(|x| x.2).unwrap_or(0),
    }))
}

pub fn apply(progress: &Progress) -> Result<V> {
    progress.stage(1, 3, "Đang kiểm tra bản phát hành mới trên GitHub");
    let info = check()?;
    ensure!(
        info["hasUpdate"].as_bool() == Some(true),
        "Bạn đang dùng phiên bản mới nhất ({}).",
        info["currentVersion"].as_str().unwrap_or(env!("CARGO_PKG_VERSION"))
    );

    let latest = info["latestVersion"].as_str().unwrap_or("").to_owned();
    let asset_name = info["assetName"].as_str().unwrap_or("").to_owned();
    let asset_url = info["assetUrl"].as_str().unwrap_or("").to_owned();
    ensure!(
        !asset_name.is_empty() && is_allowed_download_url(&asset_url),
        "Bản phát hành mới chưa có tệp cài đặt PC hợp lệ."
    );

    progress.stage(2, 3, &format!("Đang tải {asset_name}"));
    let work_dir = env::temp_dir().join(format!("sep-update-{latest}-{}", std::process::id()));
    let _ = fs::remove_dir_all(&work_dir);
    fs::create_dir_all(&work_dir).context("Không tạo được thư mục tạm cập nhật")?;

    let download_path = work_dir.join(&asset_name);
    let agent = ureq::AgentBuilder::new()
        .timeout(Duration::from_secs(90))
        .build();
    let resp = agent
        .get(&asset_url)
        .set("User-Agent", &format!("SEP-BaoHanh-PC/{}", env!("CARGO_PKG_VERSION")))
        .call()
        .map_err(|e| anyhow!("Tải bản cập nhật thất bại: {e}"))?;

    let mut reader = resp.into_reader().take(MAX_ASSET_BYTES + 1);
    let mut out = fs::File::create(&download_path).context("Không ghi được tệp tải về")?;
    let written = std::io::copy(&mut reader, &mut out).context("Lỗi khi lưu tệp tải về")?;
    out.flush()?;
    drop(out);
    ensure!(written > 200_000 && written <= MAX_ASSET_BYTES, "Kích thước tệp cập nhật bất thường ({written} bytes).");

    let new_exe_path: PathBuf = if asset_name.to_ascii_lowercase().ends_with(".zip") {
        let extract_dir = work_dir.join("extracted");
        fs::create_dir_all(&extract_dir)?;
        let status = Command::new("powershell.exe")
            .creation_flags(CREATE_NO_WINDOW)
            .args([
                "-NoProfile",
                "-NonInteractive",
                "-Command",
                "Expand-Archive -LiteralPath $env:SEP_UPD_ZIP -DestinationPath $env:SEP_UPD_DIR -Force",
            ])
            .env("SEP_UPD_ZIP", &download_path)
            .env("SEP_UPD_DIR", &extract_dir)
            .status()
            .context("Không giải nén được tệp cập nhật .zip")?;
        ensure!(status.success(), "Giải nén bản cập nhật thất bại.");
        fs::read_dir(&extract_dir)?
            .filter_map(|e| e.ok().map(|x| x.path()))
            .find(|p| p.extension().and_then(|e| e.to_str()).is_some_and(|e| e.eq_ignore_ascii_case("exe")))
            .context("Không tìm thấy tệp .exe bên trong gói cập nhật .zip")?
    } else {
        download_path.clone()
    };

    progress.stage(3, 3, &format!("Đang cài đặt v{latest} và khởi động lại"));
    let current_exe = env::current_exe().context("Không xác định được đường dẫn ứng dụng hiện tại")?;
    let current_dir = current_exe.parent().context("Không xác định được thư mục chứa ứng dụng")?;
    let current_name = current_exe
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("SEP-Bao-Hanh-PC.exe");
    let target_exe = if current_name.to_ascii_lowercase().starts_with("sep-bao-hanh-pc-") {
        current_dir.join(format!("SEP-Bao-Hanh-PC-{latest}.exe"))
    } else {
        current_exe.clone()
    };

    let helper_ps1 = work_dir.join("apply_update.ps1");
    let script = r#"
$ErrorActionPreference = 'Stop'
$pidToWait = [int]$env:SEP_UPD_PID
$newExe = $env:SEP_UPD_NEW
$oldExe = $env:SEP_UPD_OLD
$targetExe = $env:SEP_UPD_TARGET
$workDir = $env:SEP_UPD_WORK

try {
  Wait-Process -Id $pidToWait -Timeout 15 -ErrorAction SilentlyContinue
} catch {}
Start-Sleep -Milliseconds 600

$copied = $false
for ($i = 0; $i -lt 10; $i++) {
  try {
    Copy-Item -LiteralPath $newExe -Destination $targetExe -Force
    $copied = $true
    break
  } catch {
    Start-Sleep -Milliseconds 500
  }
}
if (-not $copied) { exit 1 }

# Update Desktop shortcut if it points to the old exe
try {
  $deskLnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'SEP Bao Hanh PC.lnk'
  if (Test-Path -LiteralPath $deskLnk) {
    $sh = New-Object -ComObject WScript.Shell
    $lnk = $sh.CreateShortcut($deskLnk)
    if ($lnk.TargetPath -and ($lnk.TargetPath.Trim().Equals($oldExe, [StringComparison]::OrdinalIgnoreCase) -or $lnk.TargetPath -like '*SEP-Bao-Hanh-PC-*.exe')) {
      $lnk.TargetPath = $targetExe
      $lnk.WorkingDirectory = Split-Path -Parent $targetExe
      $lnk.Save()
    }
  }
} catch {}

Start-Process -FilePath $targetExe -WorkingDirectory (Split-Path -Parent $targetExe)
Start-Sleep -Seconds 2
Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
"#;
    fs::write(&helper_ps1, script)?;

    Command::new("powershell.exe")
        .creation_flags(CREATE_NO_WINDOW | DETACHED_PROCESS)
        .args([
            "-NoProfile",
            "-ExecutionPolicy",
            "Bypass",
            "-WindowStyle",
            "Hidden",
            "-File",
            &helper_ps1.to_string_lossy(),
        ])
        .env("SEP_UPD_PID", std::process::id().to_string())
        .env("SEP_UPD_NEW", &new_exe_path)
        .env("SEP_UPD_OLD", &current_exe)
        .env("SEP_UPD_TARGET", &target_exe)
        .env("SEP_UPD_WORK", &work_dir)
        .spawn()
        .context("Không khởi chạy được trình cập nhật tự động")?;

    thread::spawn(|| {
        thread::sleep(Duration::from_millis(500));
        std::process::exit(0);
    });

    Ok(json!({
        "ok": true,
        "version": latest,
        "restarting": true,
        "message": format!("Đang cập nhật lên v{latest} và khởi động lại...")
    }))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn semver_comparison_works() {
        assert!(is_newer("1.7.5", "1.7.6"));
        assert!(is_newer("1.7.5", "v1.8.0"));
        assert!(is_newer("1.7.5", "2.0.0"));
        assert!(!is_newer("1.7.5", "1.7.5"));
        assert!(!is_newer("1.7.5", "1.7.4"));
    }

    #[test]
    fn download_url_allowlist_blocks_untrusted_hosts() {
        assert!(is_allowed_download_url(
            "https://github.com/tienanhtt/sep-bao-hanh-125lvv/releases/download/v1.7.6/SEP-Bao-Hanh-PC-1.7.6.exe"
        ));
        assert!(!is_allowed_download_url("https://evil.example.com/app.exe"));
    }
}
