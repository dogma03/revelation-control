// Life Vision Revelation Control. Installation is handled by the separate CLI.
#[path = "control/power.rs"]
mod power;
#[path = "control/diagnostics.rs"]
mod diagnostics;

use std::{
    env, fs, io,
    os::unix::process::CommandExt,
    path::PathBuf,
    process::{Command, Stdio},
};

fn xdg(key: &str, fallback: &str) -> io::Result<PathBuf> {
    env::var_os(key)
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .or_else(|| env::var_os("HOME").map(|p| PathBuf::from(p).join(fallback)))
        .ok_or_else(|| io::Error::other("HOME не задан"))
}

fn main() -> io::Result<()> {
    let root = PathBuf::from(
        env::var_os("KIROSHI_PROJECT")
            .ok_or_else(|| io::Error::other("Запустите kiroshi-control из каталога проекта"))?,
    );
    match env::args().nth(1).as_deref() {
        Some("diagnostics") => diagnostics::report(),
        Some("charge-set") => power::charge_set(
            &env::args().nth(2).unwrap_or_default(), &env::args().nth(3).unwrap_or_default()),
        Some("power-status") => {
            power::status();
            Ok(())
        }
        Some("power-boost") => power::boost(&env::args().nth(2).unwrap_or_default()),
        Some("power-mode") => power::select(&env::args().nth(2).unwrap_or_default()),
        Some("power-set") => power::apply(&env::args().nth(2).unwrap_or_default()),
        None | Some("--section") => {
            let section = env::args().nth(2).unwrap_or_default();
            if section.len() > 48 || !section.bytes().all(|b| b.is_ascii_lowercase()) {
                return Err(io::Error::other("Invalid settings section"));
            }
            let request = if section.is_empty() {
                vec!["show"]
            } else {
                vec!["openSection", section.as_str()]
            };
            fs::create_dir_all(xdg("XDG_CONFIG_HOME", ".config")?)?;
            let qml = root.join("control/shell.qml");
            if Command::new("qs")
                .args(["ipc", "--path"])
                .arg(&qml)
                .args(["call", "kiroshi-control"])
                .args(request)
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status()
                .is_ok_and(|status| status.success())
            {
                return Ok(());
            }
            Err(Command::new("qs")
                .arg("--path")
                .arg(qml)
                .env("KIROSHI_CONTROL_BIN", env::current_exe()?)
                .env("KIROSHI_SECTION", section)
                .exec())
        }
        _ => Err(io::Error::other("Неизвестная команда")),
    }
}


fn ui_text<'a>(ru: &'a str, en: &'a str) -> &'a str {
    if std::env::var("KIROSHI_LANGUAGE").as_deref() == Ok("en") { en } else { ru }
}
