//! Windows resources for `furiten-desktop.exe`: the icon Explorer, the taskbar and Alt+Tab show, the version metadata
//! in the file's properties, and the manifest that makes the process per-monitor DPI aware and long-path aware.
//!
//! Only a Windows host embeds them: `rc.exe` comes from the Windows SDK, so a cross `cargo check` from macOS or Linux
//! skips that step rather than failing. `FURITEN_CHANNEL=dev` picks Furiten Dev's name and icon, as bundle.sh does.

fn main() {
    println!("cargo:rerun-if-changed=assets/AppIcon.ico");
    println!("cargo:rerun-if-changed=assets/AppIcon-dev.ico");
    println!("cargo:rerun-if-changed=windows/app.manifest");
    println!("cargo:rerun-if-env-changed=FURITEN_CHANNEL");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("windows") {
        return;
    }
    // A shipped build is a windowed program: no console opens beside it from Explorer or the Start menu. Debug builds
    // keep theirs for logs. `/ENTRY:mainCRTStartup` lets a `main`-based program link under the WINDOWS subsystem.
    if std::env::var("DEBUG").as_deref() != Ok("true") {
        println!("cargo:rustc-link-arg-bin=furiten-desktop=/SUBSYSTEM:WINDOWS");
        println!("cargo:rustc-link-arg-bin=furiten-desktop=/ENTRY:mainCRTStartup");
    }
    #[cfg(windows)]
    embed();
}

#[cfg(windows)]
fn embed() {
    let dev = std::env::var("FURITEN_CHANNEL").is_ok_and(|channel| channel == "dev");
    let (name, icon) = if dev { ("Furiten Dev", "assets/AppIcon-dev.ico") } else { ("Furiten", "assets/AppIcon.ico") };
    let mut resources = winresource::WindowsResource::new();
    resources
        .set_icon(icon)
        .set_manifest_file("windows/app.manifest")
        .set_language(0x0409)
        .set("FileDescription", name)
        .set("ProductName", name)
        .set("OriginalFilename", "furiten-desktop.exe")
        .set("InternalName", "furiten-desktop")
        .set("CompanyName", "Anomaly")
        .set("LegalCopyright", "Copyright (c) Anomaly")
        .set("FileVersion", env!("CARGO_PKG_VERSION"))
        .set("ProductVersion", env!("CARGO_PKG_VERSION"));
    if let Err(error) = resources.compile() {
        panic!("could not embed Windows resources: {error}");
    }
}
