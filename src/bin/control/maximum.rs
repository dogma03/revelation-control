//! Reversible, boot-scoped changes for the maximum saving profile.
use super::{change_boost, target, write_settings};
use crate::ui_text;
use std::collections::BTreeMap;
use std::fs;
use std::io::{self, Write};
use std::path::{Path, PathBuf};

struct Setting {
    id: String,
    path: PathBuf,
    choices: String,
    current: String,
    saving: String,
}

fn read(path: &Path) -> String {
    fs::read_to_string(path)
        .unwrap_or_default()
        .trim()
        .to_owned()
}

fn supported(options: &str, key: &str) -> bool {
    options.split_whitespace().any(|choice| choice == key)
}

fn restorable_epp(key: &str) -> bool {
    matches!(
        key,
        "performance" | "balance_performance" | "balance_power" | "power"
    )
}

fn processors(root: &Path) -> Vec<Setting> {
    let mut settings = Vec::new();
    let Ok(entries) = fs::read_dir(root) else {
        return settings;
    };
    for entry in entries.flatten() {
        let id = entry.file_name().to_string_lossy().into_owned();
        let dir = entry.path();
        if !id
            .strip_prefix("policy")
            .is_some_and(|n| n.parse::<u32>().is_ok())
            || read(&dir.join("scaling_governor")) != "powersave"
        {
            continue;
        }
        let path = dir.join("energy_performance_preference");
        let current = read(&path);
        let choices = read(&dir.join("energy_performance_available_preferences"));
        // Do not replace dynamic policy, numeric tuning or a preference we
        // cannot restore. Leave the driver, governor and frequency limits alone.
        if restorable_epp(&current) && supported(&choices, &current) && supported(&choices, "power")
        {
            settings.push(Setting {
                id,
                path,
                choices,
                current,
                saving: "power".into(),
            });
        }
    }
    settings
}

pub(super) fn epp_status(root: &Path) -> (usize, usize) {
    let policies = processors(root);
    (
        policies.len(),
        policies.iter().filter(|s| s.current == s.saving).count(),
    )
}

// Store only identifiers and values. Paths are always rediscovered from sysfs.
type Snapshot = BTreeMap<String, (String, String)>;

fn load(path: &Path) -> io::Result<Snapshot> {
    let mut saved = Snapshot::new();
    if path.try_exists()? {
        for line in fs::read_to_string(path)?.lines() {
            let mut fields = line.split_whitespace();
            if let (Some(id), Some(old), Some(applied), None) =
                (fields.next(), fields.next(), fields.next(), fields.next())
            {
                saved.insert(id.to_owned(), (old.to_owned(), applied.to_owned()));
            }
        }
    }
    Ok(saved)
}

fn save(path: &Path, saved: &Snapshot) -> io::Result<()> {
    if saved.is_empty() {
        if path.try_exists()? {
            fs::remove_file(path)?;
        }
        return Ok(());
    }
    let temp = path.with_extension("new");
    let mut file = fs::File::create(&temp)?;
    for (id, (old, applied)) in saved {
        writeln!(file, "{id} {old} {applied}")?;
    }
    fs::rename(temp, path)
}

fn tune(path: &Path, controls: &[Setting], enable: bool) -> io::Result<()> {
    let mut saved = load(path)?;
    saved.retain(|id, (old, applied)| {
        controls.iter().any(|setting| {
            setting.id == *id
                && applied == &setting.saving
                && old != applied
                && (id == "acpi" || restorable_epp(old))
                && supported(&setting.choices, old)
        })
    });
    let mut groups: BTreeMap<(bool, &str), Vec<&Path>> = BTreeMap::new();
    for setting in controls {
        let key = &setting.id;
        if enable {
            if setting.current != setting.saving {
                saved.insert(
                    key.clone(),
                    (setting.current.clone(), setting.saving.clone()),
                );
            }
        } else if let Some((_, applied)) = saved.get(key) {
            // A user or another power manager has taken control since entry.
            if setting.current != *applied {
                saved.remove(key);
            }
        }
    }
    if enable {
        // This survives a cancelled prompt, partial batch write or Control exiting.
        save(path, &saved)?;
    }
    for setting in controls {
        if let Some((old, _)) = saved.get(&setting.id) {
            let value = if enable { &setting.saving } else { old };
            if &setting.current != value {
                // Apply firmware first. A firmware change can influence CPU policy.
                groups
                    .entry((setting.id != "acpi", value))
                    .or_default()
                    .push(&setting.path);
            }
        }
    }
    let result = groups
        .into_iter()
        .try_for_each(|((_, value), paths)| write_settings(&paths, value));
    // Keep retry information for the changes that actually reached the device.
    saved.retain(|id, (_, applied)| {
        controls
            .iter()
            .find(|s| s.id == *id)
            .is_some_and(|s| fs::read_to_string(&s.path).map_or(true, |v| v.trim() == applied))
    });
    save(path, &saved)?;
    result
}

pub(super) fn select(
    mode: &str,
    state: &Path,
    profile: &Path,
    choices: &Path,
    cpus: &Path,
) -> io::Result<()> {
    if !matches!(
        mode,
        "maximum" | "ultra" | "eco" | "balanced" | "performance"
    ) {
        return Err(io::Error::other(ui_text(
            "Неизвестный режим питания",
            "Unknown power mode",
        )));
    }
    let enable = mode == "maximum";
    let marker = state.join("maximum");
    if enable || marker.try_exists()? {
        let mut settings = processors(cpus);
        let choices = read(choices);
        let current = read(profile);
        if let Some(saving) = target("maximum", &choices).filter(|_| supported(&choices, &current))
        {
            settings.push(Setting {
                id: "acpi".into(),
                path: profile.to_owned(),
                current,
                saving: saving.to_owned(),
                choices,
            });
        }
        tune(&marker, &settings, enable)?;
    }
    let boost = cpus.join("boost");
    let marker = state.join("restore");
    if enable || mode == "ultra" {
        if boost.is_file() {
            change_boost("off", &boost, &marker)?;
        }
    } else {
        change_boost("restore", &boost, &marker)?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Laptop(PathBuf);
    impl Laptop {
        fn new(name: &str) -> Self {
            let root =
                std::env::temp_dir().join(format!("revelation-{name}-{}", std::process::id()));
            fs::create_dir(&root).unwrap();
            for (file, value) in [
                ("profile", "performance"),
                ("choices", "performance balanced quiet"),
                ("boost", "1"),
            ] {
                fs::write(root.join(file), value).unwrap();
            }
            Self(root)
        }
        fn cpu(&self, index: usize, value: &str) -> PathBuf {
            let dir = self.0.join(format!("policy{index}"));
            fs::create_dir(&dir).unwrap();
            fs::write(dir.join("scaling_governor"), "powersave").unwrap();
            fs::write(
                dir.join("energy_performance_available_preferences"),
                "performance balance_performance balance_power power custom dynamic",
            )
            .unwrap();
            let path = dir.join("energy_performance_preference");
            fs::write(&path, value).unwrap();
            path
        }
        fn set(&self, mode: &str) {
            select(
                mode,
                &self.0,
                &self.0.join("profile"),
                &self.0.join("choices"),
                &self.0,
            )
            .unwrap()
        }
        fn check(&self, profile: &str, boost: &str) {
            assert_eq!(read(&self.0.join("profile")), profile);
            assert_eq!(read(&self.0.join("boost")), boost);
        }
    }

    impl Drop for Laptop {
        fn drop(&mut self) {
            fs::remove_dir_all(&self.0).unwrap();
        }
    }

    #[test]
    fn maximum_round_trip_preserves_individual_cpu_choices_and_boost_ownership() {
        let laptop = Laptop::new("roundtrip");
        let paths: Vec<_> = (0..16)
            .map(|i| {
                laptop.cpu(
                    i,
                    if i % 2 == 0 {
                        "performance"
                    } else {
                        "balance_power"
                    },
                )
            })
            .collect();
        laptop.set("ultra");
        laptop.check("performance", "0");
        laptop.set("maximum");
        laptop.set("maximum");
        laptop.check("quiet", "0");
        assert_eq!(epp_status(&laptop.0), (16, 16));
        laptop.set("ultra");
        laptop.check("performance", "0");
        assert!(!laptop.0.join("maximum").exists());
        for (i, path) in paths.iter().enumerate() {
            assert_eq!(
                read(path),
                if i % 2 == 0 {
                    "performance"
                } else {
                    "balance_power"
                }
            );
        }
        laptop.set("balanced");
        laptop.check("performance", "1");
        assert!(!laptop.0.join("restore").exists());
    }

    #[test]
    fn entering_from_quiet_ultra_does_not_claim_existing_power_preferences() {
        let laptop = Laptop::new("quiet-ultra");
        fs::write(laptop.0.join("profile"), "quiet").unwrap();
        for index in 0..16 {
            laptop.cpu(index, "power");
        }
        laptop.set("ultra");
        laptop.set("maximum");
        assert!(!laptop.0.join("maximum").exists());
        laptop.set("ultra");
        laptop.check("quiet", "0");
        assert!(laptop.0.join("restore").exists());
        laptop.set("balanced");
        laptop.check("quiet", "1");
        assert_eq!(epp_status(&laptop.0), (16, 16));
    }

    #[test]
    fn manual_changes_and_preexisting_limits_win_on_restore() {
        let laptop = Laptop::new("override");
        let a = laptop.cpu(0, "performance");
        let b = laptop.cpu(2, "power");
        let c = laptop.cpu(5, "balance_performance");
        fs::write(laptop.0.join("boost"), "0").unwrap();
        laptop.set("maximum");
        laptop.check("quiet", "0");
        assert_eq!(read(&a), "power");
        fs::write(&a, "balance_power").unwrap();
        fs::write(laptop.0.join("profile"), "balanced").unwrap();
        laptop.set("eco");
        laptop.check("balanced", "0");
        assert_eq!(read(&a), "balance_power");
        assert_eq!(read(&b), "power");
        assert_eq!(read(&c), "balance_performance");
        assert!(!laptop.0.join("maximum").exists());
    }

    #[test]
    fn skip_unsupported_firmware_governors_and_dynamic_policies() {
        let laptop = Laptop::new("unsupported");
        let dynamic = laptop.cpu(1, "dynamic");
        let fixed = laptop.cpu(2, "performance");
        let unsupported = laptop.cpu(3, "balance_power");
        fs::write(laptop.0.join("choices"), "performance balanced").unwrap();
        fs::remove_file(laptop.0.join("boost")).unwrap();
        fs::write(laptop.0.join("policy2/scaling_governor"), "performance").unwrap();
        fs::write(
            laptop
                .0
                .join("policy3/energy_performance_available_preferences"),
            "performance balance_power",
        )
        .unwrap();
        laptop.set("maximum");
        assert_eq!(epp_status(&laptop.0), (0, 0));
        assert_eq!(read(&laptop.0.join("profile")), "performance");
        assert_eq!(read(&dynamic), "dynamic");
        assert_eq!(read(&fixed), "performance");
        assert_eq!(read(&unsupported), "balance_power");
        assert!(!laptop.0.join("maximum").exists());
        assert!(!laptop.0.join("restore").exists());
        laptop.set("balanced");
    }

    #[test]
    fn interrupted_changes_can_be_retried_and_markers_never_supply_paths() {
        let laptop = Laptop::new("recovery");
        let a = laptop.cpu(1, "power");
        let b = laptop.cpu(2, "power");
        let c = laptop.cpu(3, "performance");
        fs::write(laptop.0.join("maximum"),
            "policy1 balance_performance power\npolicy2 custom power\npolicy3 balance_power power\n../boost 0 1\nacpi unknown quiet\n").unwrap();
        laptop.set("performance");
        assert_eq!(read(&a), "balance_performance");
        assert_eq!(read(&b), "power");
        assert_eq!(read(&c), "performance");
        laptop.check("performance", "1");
        assert!(!laptop.0.join("maximum").exists());
    }
}
