fn main() {
    println!("cargo:rerun-if-changed=assets/sep-app.ico");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("windows") {
        winresource::WindowsResource::new()
            .set_icon("assets/sep-app.ico")
            .set("ProductName", "SEP Bảo Hành")
            .set("FileDescription", "SEP Bảo Hành PC")
            .compile()
            .expect("Không thể nhúng biểu tượng ứng dụng Windows");
    }
}
