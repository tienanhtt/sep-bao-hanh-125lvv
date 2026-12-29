use sep_warranty::cloud::Cloud;
fn main() -> anyhow::Result<()> {
    let file = std::fs::read_to_string("../../sep-analyzer/firebase_sync_config.json")?;
    let config: serde_json::Value = serde_json::from_str(file.trim_start_matches('\u{feff}'))?;
    let cloud = Cloud::new(&config)?;
    println!("Firebase Auth OK");
    cloud.pending()?;
    println!("Firestore sync_requests GET OK");
    cloud.snapshot()?;
    println!("Firestore shops GET OK");
    Ok(())
}