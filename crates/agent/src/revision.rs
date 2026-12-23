//! Which commit of the configuration repo built what this machine runs.
//!
//! nix-darwin and NixOS record it as `system.configurationRevision`. Home
//! Manager has no equivalent, so a Home Manager configuration has to write
//! the revision to `configuration-revision` inside its generation itself
//! (for example with `home.extraBuilderCommands`). The system's answer wins
//! when both exist, since it is what a sync rebuilds.
//!
//! On a machine Nix does not configure, a sync writes the commit it deployed to
//! a file of Menagerie's (`RebuildScript`). That is what was last deployed from
//! here, not proof of what runs.

use std::collections::HashMap;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::sync::Mutex;
use std::time::Duration;

use menagerie_protocol::{Generation, Probe, Revision, RevisionSource};

use crate::document::{self, Document};

/// Where to look. Real paths in production, a temporary tree in tests.
#[derive(Debug, Clone)]
pub struct Roots {
    pub current_system: PathBuf,
    pub system_profile: PathBuf,
    pub home: Option<PathBuf>,
    /// What the last sync without Nix deployed.
    pub deployed: PathBuf,
    /// The Nix store. What is inside never changes, so it is read once.
    pub store: PathBuf,
}

impl Roots {
    pub fn system() -> Self {
        Self {
            current_system: PathBuf::from("/run/current-system"),
            system_profile: PathBuf::from("/nix/var/nix/profiles/system"),
            home: std::env::var_os("HOME").map(PathBuf::from),
            deployed: crate::state::folder().join("deployed"),
            store: PathBuf::from("/nix/store"),
        }
    }
}

/// How often to look: reading two small files, cheap enough to catch a switch
/// within seconds.
const EVERY: Duration = Duration::from_secs(10);

/// `--plugin commit`: says what the machine runs until nobody listens. It stays
/// running to remember the generations it has read.
pub fn run_as_plugin() -> anyhow::Result<()> {
    let roots = Roots::system();
    loop {
        let revision = read(&roots).map_err(anyhow::Error::msg)?;
        let document = Document {
            version: document::VERSION,
            max_age_s: 3 * EVERY.as_secs(),
            rows: Vec::new(),
            revision: revision.map(Into::into),
        };
        let mut line = serde_json::to_vec(&document)?;
        line.push(b'\n');
        let mut stdout = std::io::stdout().lock();
        if stdout
            .write_all(&line)
            .and_then(|()| stdout.flush())
            .is_err()
        {
            return Ok(());
        }
        drop(stdout);
        std::thread::sleep(EVERY);
    }
}

/// What the machine runs, looked at once.
pub fn probe() -> Probe<Revision> {
    let (value, error) = match read(&Roots::system()) {
        Ok(value) => (value, None),
        Err(error) => (None, Some(error)),
    };
    Probe {
        value,
        at: Some(crate::snapshot::now_ms()),
        every_s: EVERY.as_secs() as u32,
        error,
    }
}

pub fn read(roots: &Roots) -> Result<Option<Revision>, String> {
    let system = |source, stamp| {
        stamped(
            &roots.system_profile,
            &roots.current_system,
            &roots.store,
            source,
            stamp,
        )
    };
    if let Some(rev) = system(RevisionSource::NixDarwin, nix_darwin)? {
        return Ok(Some(rev));
    }
    if let Some(rev) = system(RevisionSource::Nixos, nixos)? {
        return Ok(Some(rev));
    }
    if let Some(home) = &roots.home
        && let Some(rev) = home_revision(roots, home)?
    {
        return Ok(Some(rev));
    }
    let deployed = std::fs::read_to_string(&roots.deployed).unwrap_or_default();
    Ok(Revision::parse(&deployed, None, RevisionSource::Deployed))
}

fn home_revision(roots: &Roots, home: &Path) -> Result<Option<Revision>, String> {
    stamped(
        &home.join(".local/state/nix/profiles/home-manager"),
        &home.join(".local/state/home-manager/gcroots/current-home"),
        &roots.store,
        RevisionSource::HomeManager,
        home_manager,
    )
}

/// The most generations reported; profiles are rarely kept longer.
const MAX_GENERATIONS: usize = 100;

/// The running revision from `current`, with every generation of `profile`
/// that records its commit. Old generations that predate stamping, or whose
/// stamp can't be read, are left out rather than failing the probe.
type Stamp = fn(&Path) -> Result<Option<String>, String>;

/// Stamps already read from the store, by what read them and where. Reading
/// one can mean running a program, and a profile keeps many generations.
static STAMPS: Mutex<Option<Stamps>> = Mutex::new(None);
type Stamps = HashMap<(RevisionSource, PathBuf), Option<String>>;

/// The stamp of `link`, read once if it resolves into `store`.
fn remembered(
    link: &Path,
    store: &Path,
    source: RevisionSource,
    stamp: Stamp,
) -> Result<Option<String>, String> {
    let Some(path) = std::fs::canonicalize(link)
        .ok()
        .filter(|path| path.starts_with(store))
    else {
        return stamp(link);
    };
    let key = (source, path);
    if let Some(known) = STAMPS.lock().unwrap().get_or_insert_default().get(&key) {
        return Ok(known.clone());
    }
    let value = stamp(link)?;
    let mut stamps = STAMPS.lock().unwrap();
    let stamps = stamps.get_or_insert_default();
    // Generations come and go; start over rather than grow without end.
    if stamps.len() >= 8 * MAX_GENERATIONS {
        stamps.clear();
    }
    stamps.insert(key, value.clone());
    Ok(value)
}

fn stamped(
    profile: &Path,
    current: &Path,
    store: &Path,
    source: RevisionSource,
    stamp: Stamp,
) -> Result<Option<Revision>, String> {
    let Some(running) = remembered(current, store, source, stamp)? else {
        return Ok(None);
    };
    let Some(mut revision) = Revision::parse(&running, generation(profile, current), source) else {
        return Ok(None);
    };
    let mut links = numbered(profile);
    links.sort_by_key(|(number, _)| *number);
    let skip = links.len().saturating_sub(MAX_GENERATIONS);
    revision.generations = links
        .split_off(skip)
        .into_iter()
        .filter_map(|(number, link)| {
            let stamp = remembered(&link, store, source, stamp).ok()??;
            let parsed = Revision::parse(&stamp, None, source)?;
            Some(Generation {
                number,
                rev: parsed.rev,
                dirty: parsed.dirty,
            })
        })
        .collect();
    Ok(Some(revision))
}

fn nix_darwin(system: &Path) -> Result<Option<String>, String> {
    let path = system.join("darwin-version.json");
    let Ok(text) = std::fs::read_to_string(&path) else {
        return Ok(None);
    };
    let json: serde_json::Value =
        serde_json::from_str(&text).map_err(|e| format!("{}: {e}", path.display()))?;
    Ok(configuration_revision(&json))
}

fn nixos(system: &Path) -> Result<Option<String>, String> {
    let tool = system.join("sw/bin/nixos-version");
    if !tool.exists() {
        return Ok(None);
    }
    let output = Command::new(&tool)
        .arg("--json")
        .output()
        .map_err(|e| format!("{}: {e}", tool.display()))?;
    let json: serde_json::Value =
        serde_json::from_slice(&output.stdout).map_err(|e| format!("nixos-version --json: {e}"))?;
    Ok(configuration_revision(&json))
}

fn home_manager(generation: &Path) -> Result<Option<String>, String> {
    Ok(std::fs::read_to_string(generation.join("configuration-revision")).ok())
}

fn configuration_revision(json: &serde_json::Value) -> Option<String> {
    Some(json.get("configurationRevision")?.as_str()?.to_owned())
}

/// The `<profile>-N-link` generations beside `profile`, by number.
fn numbered(profile: &Path) -> Vec<(u64, PathBuf)> {
    let (Some(dir), Some(name)) = (
        profile.parent(),
        profile.file_name().and_then(|n| n.to_str()),
    ) else {
        return Vec::new();
    };
    let Ok(entries) = std::fs::read_dir(dir) else {
        return Vec::new();
    };
    entries
        .flatten()
        .filter_map(|entry| Some((link_number(name, &entry.file_name())?, entry.path())))
        .collect()
}

fn link_number(name: &str, link: &std::ffi::OsStr) -> Option<u64> {
    link.to_str()?
        .strip_prefix(name)?
        .strip_prefix('-')?
        .strip_suffix("-link")?
        .parse()
        .ok()
}

/// The number of the generation that is running: the `<profile>-N-link`
/// beside `profile` that resolves to the same store path as `current`. The
/// profile's own link is preferred, but it can point at a newer generation
/// that was built and not activated. Several old links can share a store
/// path; with no single answer, none is given.
fn generation(profile: &Path, current: &Path) -> Option<u64> {
    let running = std::fs::canonicalize(current).ok()?;
    let name = profile.file_name()?.to_str()?;
    let number = |link: &std::ffi::OsStr| link_number(name, link);
    let head = std::fs::canonicalize(profile).ok();
    if head.as_ref() == Some(&running)
        && let Some(n) = std::fs::read_link(profile)
            .ok()
            .and_then(|link| number(link.file_name()?))
    {
        return Some(n);
    }
    let mut matches = std::fs::read_dir(profile.parent()?)
        .ok()?
        .flatten()
        .filter(|entry| std::fs::canonicalize(entry.path()).ok().as_ref() == Some(&running))
        .filter_map(|entry| number(&entry.file_name()));
    let only = matches.next()?;
    matches.next().is_none().then_some(only)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn roots(dir: &Path) -> Roots {
        Roots {
            current_system: dir.join("current-system"),
            system_profile: dir.join("profiles/system"),
            home: Some(dir.join("home")),
            deployed: dir.join("deployed"),
            // Outside the temporary tree, so tests read every stamp afresh.
            store: PathBuf::from("/nix/store"),
        }
    }

    /// Profile generations `numbers` beside `profile`, each a link to its own
    /// directory, with the running one (`current`) pointing at `running`.
    fn generations(profile: &Path, current: &Path, numbers: &[u64], running: u64) -> PathBuf {
        let dir = profile.parent().unwrap();
        let name = profile.file_name().unwrap().to_str().unwrap();
        std::fs::create_dir_all(dir).unwrap();
        let store = dir.join("store");
        for n in numbers {
            std::fs::create_dir_all(store.join(n.to_string())).unwrap();
            std::os::unix::fs::symlink(
                store.join(n.to_string()),
                dir.join(format!("{name}-{n}-link")),
            )
            .unwrap();
        }
        let newest = numbers.iter().max().unwrap();
        std::os::unix::fs::symlink(format!("{name}-{newest}-link"), profile).unwrap();
        std::fs::create_dir_all(current.parent().unwrap()).unwrap();
        std::os::unix::fs::symlink(store.join(running.to_string()), current).unwrap();
        store.join(running.to_string())
    }

    #[test]
    fn reads_nix_darwin_with_the_running_generation() {
        let dir = tempfile::tempdir().unwrap();
        let r = roots(dir.path());
        // 413 was built but never activated; 412 is running.
        let running = generations(&r.system_profile, &r.current_system, &[411, 412, 413], 412);
        std::fs::write(
            running.join("darwin-version.json"),
            r#"{"configurationRevision":"9b06a19abcdef-dirty","darwinLabel":"26.05"}"#,
        )
        .unwrap();

        let rev = read(&r).unwrap().unwrap();
        assert_eq!(rev.rev, "9b06a19abcdef");
        assert!(rev.dirty);
        assert_eq!(rev.generation, Some(412));
        assert_eq!(rev.source, RevisionSource::NixDarwin);
    }

    #[test]
    fn prefers_the_profile_when_old_links_share_its_path() {
        let dir = tempfile::tempdir().unwrap();
        let r = roots(dir.path());
        let running = generations(&r.system_profile, &r.current_system, &[5, 6], 6);
        // Generation 7 was switched back to the same store path as 6.
        let profiles = r.system_profile.parent().unwrap();
        std::os::unix::fs::symlink(&running, profiles.join("system-7-link")).unwrap();
        std::fs::remove_file(&r.system_profile).unwrap();
        std::os::unix::fs::symlink("system-7-link", &r.system_profile).unwrap();
        assert_eq!(generation(&r.system_profile, &r.current_system), Some(7));

        // Running an older path that two links share: no single answer.
        let profile5 = profiles.join("store/5");
        std::os::unix::fs::symlink(&profile5, profiles.join("system-8-link")).unwrap();
        std::fs::remove_file(&r.current_system).unwrap();
        std::os::unix::fs::symlink(&profile5, &r.current_system).unwrap();
        assert_eq!(generation(&r.system_profile, &r.current_system), None);
    }

    #[test]
    fn falls_back_to_home_manager() {
        let dir = tempfile::tempdir().unwrap();
        let r = roots(dir.path());
        let home = r.home.clone().unwrap();
        let running = generations(
            &home.join(".local/state/nix/profiles/home-manager"),
            &home.join(".local/state/home-manager/gcroots/current-home"),
            &[36, 37],
            37,
        );
        std::fs::write(running.join("configuration-revision"), "f460dc1f0aaf").unwrap();

        let rev = read(&r).unwrap().unwrap();
        assert_eq!(rev.rev, "f460dc1f0aaf");
        assert_eq!(rev.generation, Some(37));
        assert_eq!(rev.source, RevisionSource::HomeManager);
    }

    #[test]
    fn lists_the_generations_that_record_their_commit() {
        let dir = tempfile::tempdir().unwrap();
        let r = roots(dir.path());
        generations(&r.system_profile, &r.current_system, &[3, 4, 5, 6], 5);
        let store = r.system_profile.parent().unwrap().join("store");
        // 3 predates stamping; 6 is newer than the running one.
        for (n, stamp) in [(4, "aaaaaaa1"), (5, "bbbbbbb2-dirty"), (6, "ccccccc3")] {
            std::fs::write(
                store.join(n.to_string()).join("darwin-version.json"),
                format!(r#"{{"configurationRevision":"{stamp}"}}"#),
            )
            .unwrap();
        }

        let rev = read(&r).unwrap().unwrap();
        assert_eq!((rev.rev.as_str(), rev.generation), ("bbbbbbb2", Some(5)));
        let listed: Vec<_> = rev
            .generations
            .iter()
            .map(|g| (g.number, g.rev.as_str(), g.dirty))
            .collect();
        assert_eq!(
            listed,
            [
                (4, "aaaaaaa1", false),
                (5, "bbbbbbb2", true),
                (6, "ccccccc3", false)
            ]
        );
    }

    #[test]
    fn reads_each_store_generation_once_and_only_the_newest() {
        use std::sync::atomic::{AtomicUsize, Ordering};
        static READS: AtomicUsize = AtomicUsize::new(0);
        fn counted(link: &Path) -> Result<Option<String>, String> {
            READS.fetch_add(1, Ordering::SeqCst);
            Ok(std::fs::read_to_string(link.join("stamp")).ok())
        }
        let dir = tempfile::tempdir().unwrap();
        let r = roots(dir.path());
        let numbers: Vec<u64> = (1..=(MAX_GENERATIONS as u64 + 20)).collect();
        let newest = *numbers.last().unwrap();
        generations(&r.system_profile, &r.current_system, &numbers, newest);
        let store =
            std::fs::canonicalize(r.system_profile.parent().unwrap().join("store")).unwrap();
        for n in &numbers {
            std::fs::write(store.join(n.to_string()).join("stamp"), format!("{n:07x}")).unwrap();
        }
        let read = || {
            stamped(
                &r.system_profile,
                &r.current_system,
                &store,
                RevisionSource::Nixos,
                counted,
            )
            .unwrap()
            .unwrap()
        };
        let first = read();
        assert_eq!(first.generations.len(), MAX_GENERATIONS);
        assert_eq!(first.generations[0].number, 21);
        assert_eq!(first.generation, Some(newest));
        // The running generation is one of the hundred, so it is read with them.
        assert_eq!(READS.load(Ordering::SeqCst), MAX_GENERATIONS);
        assert_eq!(read(), first);
        assert_eq!(READS.load(Ordering::SeqCst), MAX_GENERATIONS);
    }

    #[test]
    fn nothing_stamped_is_not_an_error() {
        let dir = tempfile::tempdir().unwrap();
        assert_eq!(read(&roots(dir.path())).unwrap(), None);
    }

    #[test]
    fn a_sync_without_nix_leaves_its_commit() {
        let dir = tempfile::tempdir().unwrap();
        std::fs::write(dir.path().join("deployed"), "f460dc1f0aaf\n").unwrap();
        let rev = read(&roots(dir.path())).unwrap().unwrap();
        assert_eq!(rev.rev, "f460dc1f0aaf");
        assert_eq!(rev.source, RevisionSource::Deployed);
    }
}
