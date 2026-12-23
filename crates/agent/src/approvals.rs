//! Which plugins may run on this machine. One of the owner's stays off until
//! it is turned on here, for exactly the files it had then: a change to any of
//! them turns it off until it is looked at again.

use std::collections::{BTreeMap, BTreeSet};
use std::io::Read;
use std::os::unix::fs::{MetadataExt, PermissionsExt};
use std::path::{Path, PathBuf};

use anyhow::Context;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use crate::settings::Values;

const MAX_FILES: usize = 1000;
const MAX_BYTES: u64 = 64 * 1024 * 1024;
const MAX_DEPTH: usize = 8;

#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct Approvals {
    /// The owner's plugins turned on, with the fingerprint of their files.
    pub approved: BTreeMap<String, String>,
    /// The agent's own plugins turned off.
    pub off: BTreeSet<String>,
    /// What the owner has set for each plugin.
    pub settings: BTreeMap<String, Values>,
}

pub fn file() -> PathBuf {
    crate::state::folder().join("plugins.json")
}

impl Approvals {
    /// A file that cannot be read approves nothing.
    pub fn read(file: &Path) -> Self {
        std::fs::read(file)
            .ok()
            .and_then(|text| serde_json::from_slice(&text).ok())
            .unwrap_or_default()
    }

    pub fn write(&self, file: &Path) -> anyhow::Result<()> {
        let folder = file.parent().context("no folder for the approvals")?;
        std::fs::create_dir_all(folder)?;
        let draft = folder.join(format!(".plugins-{}", std::process::id()));
        std::fs::write(&draft, serde_json::to_vec_pretty(self)?)?;
        std::fs::set_permissions(&draft, PermissionsExt::from_mode(0o600))?;
        std::fs::rename(&draft, file).with_context(|| format!("could not write {}", file.display()))
    }
}

/// Held while the approvals are read, changed and written, so that two changes
/// at once cannot undo each other.
pub fn lock(file: &Path) -> anyhow::Result<std::fs::File> {
    let folder = file.parent().context("no folder for the approvals")?;
    std::fs::create_dir_all(folder)?;
    let lock = std::fs::File::create(folder.join(".plugins.lock"))?;
    lock.lock()?;
    Ok(lock)
}

/// What the files look like without reading them. The time of the last change
/// to a file's entry is the system's, so an edit cannot hide from it.
pub type Marks = Vec<(PathBuf, u64, u64, i64, i64)>;

pub fn marks(folder: &Path) -> Result<Marks, String> {
    let mut files = Vec::new();
    list(folder, folder, 0, &mut files)?;
    files.sort();
    files
        .into_iter()
        .map(|name| {
            let found = std::fs::metadata(folder.join(&name)).map_err(|e| e.to_string())?;
            Ok((
                name,
                found.ino(),
                found.len(),
                found.ctime(),
                found.ctime_nsec(),
            ))
        })
        .collect()
}

/// A fingerprint of every file in a plugin's folder: names, contents and
/// whether each can run.
pub fn fingerprint(folder: &Path) -> Result<String, String> {
    let mut files = Vec::new();
    list(folder, folder, 0, &mut files)?;
    files.sort();
    let mut all = Sha256::new();
    let mut left = MAX_BYTES;
    for name in files {
        let path = folder.join(&name);
        let failed = |e: std::io::Error| format!("{}: {e}", path.display());
        let mut file = std::fs::File::open(&path).map_err(failed)?;
        let runs = file.metadata().map_err(failed)?.permissions().mode() & 0o111 != 0;
        let mut content = Sha256::new();
        let mut buffer = vec![0; 64 * 1024];
        loop {
            let read = file.read(&mut buffer).map_err(failed)?;
            if read == 0 {
                break;
            }
            left = left
                .checked_sub(read as u64)
                .ok_or("its files are larger than 64 MB")?;
            content.update(&buffer[..read]);
        }
        // Each part has a known length or an end of its own, so that no two
        // folders come out the same.
        let name = name.as_os_str().as_encoded_bytes();
        all.update((name.len() as u64).to_le_bytes());
        all.update(name);
        all.update([u8::from(runs)]);
        all.update(content.finalize());
    }
    Ok(all.finalize().iter().map(|b| format!("{b:02x}")).collect())
}

/// Whether this is what Finder leaves when someone looks at the folder, by how
/// such a file starts. No script does.
fn finders(path: &Path) -> bool {
    let mut start = [0; 8];
    std::fs::symlink_metadata(path).is_ok_and(|found| found.is_file())
        && std::fs::File::open(path)
            .and_then(|mut file| file.read_exact(&mut start))
            .is_ok()
        && start == *b"\0\0\0\x01Bud1"
}

/// Whether a relative `path` stays in the folder it is relative to, whose files
/// the fingerprint covers.
pub fn stays_inside(path: &Path) -> bool {
    use std::path::Component;
    path.components()
        .all(|part| matches!(part, Component::CurDir | Component::Normal(_)))
}

fn list(root: &Path, folder: &Path, depth: usize, files: &mut Vec<PathBuf>) -> Result<(), String> {
    let failed = |e: std::io::Error| format!("{}: {e}", folder.display());
    if depth > MAX_DEPTH {
        return Err(format!("its folders are more than {MAX_DEPTH} deep"));
    }
    for entry in std::fs::read_dir(folder).map_err(failed)? {
        let path = entry.map_err(failed)?.path();
        if path.file_name().is_some_and(|name| name == ".DS_Store") && finders(&path) {
            continue;
        }
        // Through links, which is how Home Manager puts files there.
        let found = std::fs::metadata(&path).map_err(|e| format!("{}: {e}", path.display()))?;
        if found.is_dir() {
            list(root, &path, depth + 1, files)?;
        } else if found.is_file() {
            files.push(path.strip_prefix(root).unwrap_or(&path).to_owned());
        } else {
            return Err(format!("{} is not a file or a folder", path.display()));
        }
        if files.len() > MAX_FILES {
            return Err(format!("it has more than {MAX_FILES} files"));
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn any_change_to_the_files_shows() {
        let dir = tempfile::tempdir().unwrap();
        let path = |name: &str| dir.path().join(name);
        std::fs::create_dir(path("lib")).unwrap();
        std::fs::write(path("run"), "one").unwrap();
        std::fs::write(path("lib/more"), "two").unwrap();
        let print = || fingerprint(dir.path()).unwrap();
        let first = print();
        std::fs::write(path(".DS_Store"), b"\0\0\0\x01Bud1\0").unwrap();
        assert_eq!(print(), first);
        std::fs::write(path(".DS_Store"), "echo not Finder's").unwrap();
        assert_ne!(print(), first);
        std::fs::remove_file(path(".DS_Store")).unwrap();

        std::fs::write(path("lib/more"), "three").unwrap();
        let edited = print();
        assert_ne!(edited, first);
        std::fs::write(path("lib/more"), "two").unwrap();
        assert_eq!(print(), first);

        std::fs::rename(path("lib/more"), path("lib/other")).unwrap();
        assert_ne!(print(), first);
        std::fs::rename(path("lib/other"), path("lib/more")).unwrap();
        std::fs::set_permissions(path("run"), PermissionsExt::from_mode(0o755)).unwrap();
        assert_ne!(print(), first);
    }

    #[test]
    fn a_broken_file_approves_nothing() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("state/plugins.json");
        let mut some = Approvals::default();
        some.approved.insert("a".into(), "b".into());
        some.write(&file).unwrap();
        assert_eq!(Approvals::read(&file), some);
        std::fs::write(&file, "{").unwrap();
        assert_eq!(Approvals::read(&file), Approvals::default());
    }
}
