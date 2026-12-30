// ACPI platform profiles are provided by the firmware. Never synthesize unsupported choices.
use revelation_control::quote_json;
use std::{
    fs,
    io::{self, Write},
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

#[path = "maximum.rs"]
mod maximum;

const PROFILE: &str = "/sys/firmware/acpi/platform_profile";
const CHOICES: &str = "/sys/firmware/acpi/platform_profile_choices";

fn target<'a>(mode: &str, choices: &'a str) -> Option<&'a str> {
    let preferred: &[&str] = match mode {
        "maximum" | "ultra" | "eco" => &["low-power", "quiet", "cool"],
        "balanced" => &["balanced"],
        "performance" => &["performance", "balanced-performance"],
        _ => return None,
    };
    preferred
        .iter()
        .find_map(|value| choices.split_whitespace().find(|p| p == value))
}

const SUPPLIES: &str = "/sys/class/power_supply";
const END_THRESHOLD: &str = "charge_control_end_threshold";

fn battery_limits() -> Vec<(String, u8)> {
    let mut result = Vec::new();
    if let Ok(entries) = fs::read_dir(SUPPLIES) {
        for entry in entries.flatten() {
            let path = entry.path();
            if fs::read_to_string(path.join("type"))
                .unwrap_or_default()
                .trim()
                != "Battery"
            {
                continue;
            }
            if let Some(limit) = fs::read_to_string(path.join(END_THRESHOLD))
                .ok()
                .and_then(|s| s.trim().parse::<u8>().ok())
                .filter(|v| *v <= 100)
            {
                result.push((entry.file_name().to_string_lossy().into_owned(), limit));
            }
        }
    }
    result.sort();
    result
}

pub fn charge_set(name: &str, value: &str) -> io::Result<()> {
    if !matches!(value, "60" | "80" | "100") || !battery_limits().iter().any(|(id, _)| id == name) {
        return Err(io::Error::other(super::ui_text("Батарея или порог недоступны", "Battery or charge threshold unavailable")));
    }
    write_setting(&Path::new(SUPPLIES).join(name).join(END_THRESHOLD), value)
}

const CPUFREQ: &str = "/sys/devices/system/cpu/cpufreq";

fn boost_state_dir() -> io::Result<PathBuf> {
    let boot = fs::read_to_string("/proc/sys/kernel/random/boot_id")?;
    Ok(super::xdg("XDG_STATE_HOME", ".local/state")?
        .join("kiroshi")
        .join(format!("cpu-boost-{}", boot.trim())))
}

fn power_lock() -> io::Result<(PathBuf, fs::File)> {
    let dir = boost_state_dir()?;
    fs::create_dir_all(&dir)?;
    let lock = fs::OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(dir.join("lock"))?;
    lock.lock()?;
    Ok((dir, lock))
}

pub fn boost(action: &str) -> io::Result<()> {
    let (dir, _lock) = power_lock()?;
    change_boost(action, &Path::new(CPUFREQ).join("boost"), &dir.join("restore"))
}

// Only invoked by an explicit selection in Control, never on login or config reload.
pub fn select(mode: &str) -> io::Result<()> {
    let (dir, _lock) = power_lock()?;
    maximum::select(mode, &dir, Path::new(PROFILE), Path::new(CHOICES), Path::new(CPUFREQ))
}

fn change_boost(action: &str, path: &Path, marker: &Path) -> io::Result<()> {
    match action {
        "off" => {
            match fs::read_to_string(path)?.trim() {
                "0" => return Ok(()),
                "1" => (),
                _ => return Err(io::Error::other(super::ui_text("Неизвестное состояние CPU Boost", "Unknown CPU boost state"))),
            }
            // Record ownership before the privileged write so an interrupted request is recoverable.
            let owned = marker.try_exists()?;
            if !owned {
                fs::File::create_new(marker)?;
            }
            if let Err(err) = write_setting(path, "0") {
                if !owned && fs::read_to_string(path).is_ok_and(|v| v.trim() == "1") {
                    fs::remove_file(marker)?;
                }
                return Err(err);
            }
        }
        "restore" => {
            if marker.try_exists()? {
                write_setting(path, "1")?;
                fs::remove_file(marker)?;
            }
        }
        _ => return Err(io::Error::other(super::ui_text("Неизвестная операция CPU Boost", "Unknown CPU boost action"))),
    }
    Ok(())
}

pub fn status() {
    let batteries = battery_limits()
        .into_iter()
        .map(|(name, limit)| format!("{{\"name\":{},\"limit\":{limit}}}", quote_json(&name)))
        .collect::<Vec<_>>()
        .join(",");
    let choices = fs::read_to_string(CHOICES).unwrap_or_default();
    let current = fs::read_to_string(PROFILE).unwrap_or_default();
    let mappings = ["maximum", "ultra", "eco", "balanced", "performance"]
        .iter()
        .filter_map(|key| {
            target(key, &choices).map(|v| format!("{}:{}", quote_json(key), quote_json(v)))
        })
        .collect::<Vec<_>>()
        .join(",");
    let boost_enabled = match fs::read_to_string(Path::new(CPUFREQ).join("boost")).as_deref().map(str::trim) {
        Ok("0") => "false",
        Ok("1") => "true",
        _ => "null",
    };
    let boost_managed = boost_state_dir().is_ok_and(|dir| dir.join("restore").is_file());
    let maximum_managed = boost_state_dir().is_ok_and(|dir| dir.join("maximum").is_file());
    let (epp_total, epp_saving) = maximum::epp_status(Path::new(CPUFREQ));
    println!(
        concat!(
            "{{\"active\":{},\"targets\":{{{}}},\"batteries\":[{}],",
            "\"boostEnabled\":{},\"boostManaged\":{},\"maximumManaged\":{},",
            "\"eppTotal\":{},\"eppSaving\":{}}}"
        ),
        quote_json(current.trim()), mappings, batteries, boost_enabled, boost_managed,
        maximum_managed, epp_total, epp_saving
    );
}

pub fn apply(mode: &str) -> io::Result<()> {
    if mode == "maximum" {
        return select(mode);
    }
    let choices = fs::read_to_string(CHOICES)?;
    let value = target(mode, &choices)
        .ok_or_else(|| io::Error::other(super::ui_text("Этот режим недоступен на устройстве", "This profile is unavailable on this device")))?;
    write_setting(Path::new(PROFILE), value)
}

fn write_setting(path: &Path, value: &str) -> io::Result<()> {
    write_settings(&[path], value)
}

fn write_settings(paths: &[&Path], value: &str) -> io::Result<()> {
    let data = format!("{value}\n");
    let mut privileged = Vec::new();
    for path in paths {
        if fs::read_to_string(path)?.trim() == value {
            continue;
        }
        match fs::write(path, &data) {
            Err(e) if e.kind() == io::ErrorKind::PermissionDenied => privileged.push(path),
            result => result?,
        }
    }
    if !privileged.is_empty() {
        // One authorization per distinct value, not one dialog per CPU. Only
        // system tee is elevated. All paths come from kernel device discovery.
        let mut child = Command::new("/usr/bin/pkexec")
            .arg("/usr/bin/tee")
            .args(privileged)
            .stdin(Stdio::piped())
            .stdout(Stdio::null())
            .spawn()?;
        let write_result = child.stdin.take().unwrap().write_all(data.as_bytes());
        if !child.wait()?.success() {
            return Err(io::Error::other(super::ui_text(
                "Настройка не применена. Проверьте авторизацию polkit.",
                "Setting not applied. Check polkit authorization.",
            )));
        }
        write_result?;
    }
    for path in paths {
        if fs::read_to_string(path)?.trim() != value {
            return Err(io::Error::other(super::ui_text("Устройство не подтвердило новое значение", "The device did not confirm the new value")));
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn boost_restores_only_changes_made_by_kiroshi() {
        let dir = std::env::temp_dir().join(format!("kiroshi-boost-test-{}", std::process::id()));
        fs::create_dir(&dir).unwrap();
        let path = dir.join("boost");
        let marker = dir.join("restore");
        for original in ["0", "1"] {
            fs::write(&path, original).unwrap();
            for _ in 0..2 {
                change_boost("off", &path, &marker).unwrap();
                assert_eq!(fs::read_to_string(&path).unwrap().trim(), "0");
                assert_eq!(marker.exists(), original == "1");
            }
            change_boost("restore", &path, &marker).unwrap();
            assert_eq!(fs::read_to_string(&path).unwrap().trim(), original);
            assert!(!marker.exists());
        }
        fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn supported_firmware_modes_only() {
        assert_eq!(target("eco", "quiet balanced performance"), Some("quiet"));
        assert_eq!(target("eco", "quiet low-power balanced"), Some("low-power"));
        assert_eq!(target("performance", "quiet balanced"), None);
        assert_eq!(target("custom", "custom performance"), None);
    }
}
