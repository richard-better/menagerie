//! `GET /readings`: rows the owner's own scripts leave for the apps to show.
//!
//! A script writes a small JSON file into the readings folder on its own
//! schedule. The agent only reads the files: it runs nothing, and a file it
//! cannot use says why instead of failing the rest. `docs/extending.md` is the
//! format's description for whoever, or whatever, writes such a script.

use std::io::Read;
use std::path::{Path, PathBuf};
use std::time::SystemTime;

use axum::extract::State;
use axum::response::Json;
use menagerie_protocol::{CustomReading, CustomReadings, ReadingState};

use crate::document::{self, Document, MAX_LABEL};
use crate::plugins::Plugins;

/// The version of the answer.
const VERSION: u32 = 1;
const MAX_FILES: usize = 32;
const MAX_BYTES: u64 = 16 * 1024;

pub fn folder() -> PathBuf {
    crate::state::folder().join("readings")
}

pub async fn answer(State((folder, plugins)): State<(PathBuf, Plugins)>) -> Json<CustomReadings> {
    let mut files = files(&folder).unwrap_or_default();
    files.truncate(MAX_FILES);
    let mut readings: Vec<_> = files.iter().map(|path| read(path)).collect();
    readings.extend(plugins.readings());
    Json(CustomReadings {
        version: VERSION,
        readings,
        plugins: plugins.list(),
    })
}

/// The folder's `.json` files by name. Others, such as a script's temporary
/// file, are left alone.
fn files(folder: &Path) -> std::io::Result<Vec<PathBuf>> {
    let mut files: Vec<PathBuf> = std::fs::read_dir(folder)?
        .flatten()
        .map(|entry| entry.path())
        .filter(|path| path.extension().is_some_and(|e| e == "json"))
        .filter(|path| !name(path).starts_with('.'))
        .collect();
    files.sort();
    Ok(files)
}

fn name(path: &Path) -> String {
    path.file_stem()
        .unwrap_or_default()
        .to_string_lossy()
        .into_owned()
}

fn read(path: &Path) -> CustomReading {
    let mut reading = CustomReading {
        id: name(path).chars().take(MAX_LABEL).collect(),
        age_ms: 0,
        max_age_s: 0,
        rows: Vec::new(),
        problem: None,
    };
    match load(path) {
        Ok((document, age_ms)) => {
            reading.age_ms = age_ms;
            reading.max_age_s = document.max_age_s;
            reading.rows = document.rows;
        }
        Err(problem) => reading.problem = Some(problem),
    }
    reading
}

fn load(path: &Path) -> Result<(Document, u64), String> {
    document::check_id(&name(path))?;
    let failed = |e: std::io::Error| format!("could not read the file: {e}");
    // Not a link, which could name any file, nor a pipe, which would wait.
    let found = std::fs::symlink_metadata(path).map_err(failed)?;
    if !found.is_file() {
        return Err("not a regular file".into());
    }
    let mut text = Vec::new();
    std::fs::File::open(path)
        .and_then(|file| file.take(MAX_BYTES + 1).read_to_end(&mut text))
        .map_err(failed)?;
    if text.len() as u64 > MAX_BYTES {
        return Err(format!("larger than {MAX_BYTES} bytes"));
    }
    let written = found.modified().map_err(failed)?;
    // A time in the future, after the clock was set back, counts as now.
    let age = SystemTime::now()
        .duration_since(written)
        .unwrap_or_default();
    let document = document::parse(&text)?;
    if document.rows.is_empty() || document.revision.is_some() {
        return Err("a file needs rows, and only a plugin gives a revision".into());
    }
    Ok((document, age.as_millis() as u64))
}

/// `--check-readings`: what the apps would show of `path`, a file or a folder
/// of them. Fails if a file cannot be used or is out of date.
pub fn check(path: &Path) -> anyhow::Result<()> {
    let files = if path.is_dir() {
        files(path)?
    } else {
        anyhow::ensure!(
            path.extension().is_some_and(|e| e == "json"),
            "{}: no such folder, and not a .json file",
            path.display()
        );
        vec![path.to_owned()]
    };
    anyhow::ensure!(!files.is_empty(), "no .json files in {}", path.display());
    let mut bad = 0;
    for file in &files {
        let reading = read(file);
        let age = reading.age_ms / 1000;
        println!("{}", file.display());
        if let Some(problem) = &reading.problem {
            println!("  error: {problem}");
        } else if age > reading.max_age_s {
            println!(
                "  error: out of date: written {age} s ago, max_age_s is {}",
                reading.max_age_s
            );
        } else {
            println!(
                "  ok: written {age} s ago, max_age_s is {}",
                reading.max_age_s
            );
            for row in &reading.rows {
                let mark = match row.state {
                    ReadingState::Ok => "ok",
                    ReadingState::Attention => "attention",
                };
                println!("  {}: {} [{mark}]", row.label, row.value);
            }
            continue;
        }
        bad += 1;
    }
    anyhow::ensure!(
        files.len() <= MAX_FILES,
        "{} files, but only the first {MAX_FILES} are shown",
        files.len()
    );
    anyhow::ensure!(bad == 0, "{bad} of {} files need fixing", files.len());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    const GOOD: &str = r#"{"version":1,"max_age_s":3600,"rows":[
        {"label":"Last backup","value":"412 GB"},
        {"label":"Certificate","value":"4 days left","state":"attention"}]}"#;

    #[tokio::test]
    async fn one_bad_file_leaves_the_others() {
        let dir = tempfile::tempdir().unwrap();
        let write = |name: &str, text: &str| std::fs::write(dir.path().join(name), text).unwrap();
        write("backup.json", GOOD);
        write("broken.json", "{");
        write(".backup.json", "half written");
        write("backup.json.tmp", "half written");
        std::os::unix::fs::symlink("backup.json", dir.path().join("link.json")).unwrap();

        let Json(answer) = answer(State((dir.path().to_owned(), Plugins::default()))).await;
        let ids: Vec<_> = answer.readings.iter().map(|r| r.id.as_str()).collect();
        assert_eq!(ids, ["backup", "broken", "link"]);
        assert_eq!(answer.readings[0].problem, None);
        assert_eq!(answer.readings[0].rows[0].state, ReadingState::Ok);
        assert_eq!(answer.readings[0].rows[1].state, ReadingState::Attention);
        for bad in &answer.readings[1..] {
            assert!(bad.problem.is_some() && bad.rows.is_empty(), "{bad:?}");
        }
        assert!(check(dir.path()).is_err());
        assert!(check(&dir.path().join("backup.json")).is_ok());
    }

    #[tokio::test]
    async fn no_folder_is_no_readings() {
        let dir = tempfile::tempdir().unwrap();
        let Json(answer) = answer(State((dir.path().join("none"), Plugins::default()))).await;
        assert!(answer.readings.is_empty());
    }

    #[test]
    fn an_old_file_says_how_old_and_fails_the_check() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("backup.json");
        std::fs::write(&path, GOOD).unwrap();
        let then = SystemTime::now() - std::time::Duration::from_secs(7200);
        std::fs::File::open(&path)
            .unwrap()
            .set_modified(then)
            .unwrap();
        let reading = read(&path);
        assert!(reading.age_ms >= 7_200_000, "{reading:?}");
        assert!(check(&path).is_err());
    }
}
