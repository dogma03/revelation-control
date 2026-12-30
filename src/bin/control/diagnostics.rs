use super::ui_text;
use std::{io, process::Command};

fn qs(args: &[&str]) -> io::Result<String> {
    let out = Command::new("qs")
        .env("NO_COLOR", "1")
        .args(args)
        .output()
        .map_err(|e| io::Error::other(format!("{}: {e}", ui_text("Не удалось запустить qs", "Could not start qs"))))?;
    if !out.status.success() {
        let detail = String::from_utf8_lossy(&out.stderr);
        return Err(io::Error::other(format!(
            "qs {}: {} ({})",
            args[0],
            detail.trim(),
            out.status
        )));
    }
    Ok(String::from_utf8_lossy(&out.stdout).into_owned())
}

fn load_status(log: &str) -> String {
    let mut status = ui_text("В журнале нет результата загрузки.", "No load result in the log.");
    let mut causes = Vec::new();
    let mut failed = false;
    for line in log.lines().map(str::trim) {
        match line {
            "INFO: Configuration Loaded" => {
                status = ui_text("Последняя загрузка завершилась успешно.", "The last configuration load succeeded.");
                failed = false;
                causes.clear();
            }
            "ERROR: Failed to load configuration" => {
                status = ui_text("Последняя загрузка завершилась ошибкой.", "The last configuration load failed.");
                failed = true;
                causes.clear();
            }
            "INFO: Reloading configuration..." => {
                status = ui_text("Перезагрузка началась, результата пока нет.", "Reload started. No result yet.");
                failed = false;
                causes.clear();
            }
            _ if failed => {
                if let Some(cause) = line
                    .strip_prefix("ERROR:")
                    .and_then(|s| s.trim().strip_prefix("caused by "))
                {
                    causes.push(cause);
                }
            }
            _ => {}
        }
    }
    std::iter::once(status)
        .chain(causes)
        .collect::<Vec<_>>()
        .join("\n")
}

pub fn report() -> io::Result<()> {
    let instances = qs(&["list", "-c", "kiroshi", "--show-dead"])?;
    let blocks = instances
        .split("\n\n")
        .filter(|s| s.trim_start().starts_with("Instance "))
        .collect::<Vec<_>>();
    let selected = blocks
        .iter()
        .rev()
        .find(|b| !b.lines().next().unwrap_or("").contains("(dead)"))
        .or_else(|| blocks.last());
    let Some(block) = selected else {
        println!("{}", ui_text("Профиль Revelation не запущен. Сохранённых запусков не найдено.", "Revelation is not running. No recorded sessions found."));
        return Ok(());
    };
    let header = block.trim_start().lines().next().unwrap_or("");
    let id = header
        .split_whitespace()
        .nth(1)
        .unwrap_or("")
        .trim_end_matches(':');
    let path = block
        .lines()
        .find_map(|l| l.trim().strip_prefix("Config path: "))
        .unwrap_or(ui_text("неизвестен", "unknown"));
    println!(
        "{}: {path}\n{}: {id} ({})", ui_text("Профиль", "Profile"), ui_text("Экземпляр", "Instance"),
        if header.contains("(dead)") {
            ui_text("завершён", "stopped")
        } else {
            ui_text("запущен", "running")
        }
    );
    match qs(&["log", "-i", id, "--rules", "*.warning=false;*.debug=false"]) {
        Ok(log) => println!("{}", load_status(&log)),
        Err(e) => println!("{}: {e}", ui_text("Не удалось прочитать журнал", "Could not read log")),
    }
    Ok(())
}
