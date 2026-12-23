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
use menagerie_protocol::{CustomReading, CustomReadings, ReadingRow, ReadingState};
use serde::Deserialize;

/// The version of the file format, and of the answer.
const VERSION: u32 = 1;
const MAX_FILES: usize = 32;
const MAX_BYTES: u64 = 16 * 1024;
const MAX_ROWS: usize = 8;
const MAX_LABEL: usize = 40;
const MAX_VALUE: usize = 80;
/// A year: longer than anything worth watching goes without an update.
const MAX_AGE_S: u64 = 366 * 24 * 60 * 60;

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Document {
    #[serde(rename = "version")]
    _version: u32,
    max_age_s: u64,
    rows: Vec<ReadingRow>,
}

pub fn folder() -> PathBuf {
    crate::state::folder().join("readings")
}

pub async fn answer(State(folder): State<PathBuf>) -> Json<CustomReadings> {
    let mut files = files(&folder).unwrap_or_default();
    files.truncate(MAX_FILES);
    Json(CustomReadings {
        version: VERSION,
        readings: files.iter().map(|path| read(path)).collect(),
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
    let id = name(path);
    if id.len() > MAX_LABEL
        || !id
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
    {
        return Err(format!(
            "the file's name must be at most {MAX_LABEL} of a-z, 0-9 and -"
        ));
    }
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
    Ok((parse(&text)?, age.as_millis() as u64))
}

fn parse(text: &[u8]) -> Result<Document, String> {
    let invalid = |e: serde_json::Error| {
        let message: String = e.to_string().chars().take(200).collect();
        format!("invalid JSON or fields: {message}")
    };
    // The version first, so a newer file is not called a misspelt one.
    let value: serde_json::Value = serde_json::from_slice(text).map_err(invalid)?;
    match value.get("version").and_then(serde_json::Value::as_u64) {
        Some(version) if version == u64::from(VERSION) => {}
        Some(version) => {
            return Err(format!(
                "version {version} is not supported; this agent reads version {VERSION}"
            ));
        }
        None => return Err(format!("\"version\": {VERSION} is missing")),
    }
    let document: Document = serde_json::from_slice(text).map_err(invalid)?;
    if !(1..=MAX_AGE_S).contains(&document.max_age_s) {
        return Err(format!("max_age_s must be from 1 to {MAX_AGE_S}"));
    }
    if !(1..=MAX_ROWS).contains(&document.rows.len()) {
        return Err(format!("needs from 1 to {MAX_ROWS} rows"));
    }
    for (index, row) in document.rows.iter().enumerate() {
        for (field, text, most) in [
            ("label", &row.label, MAX_LABEL),
            ("value", &row.value, MAX_VALUE),
        ] {
            if text.trim().is_empty()
                || text.chars().count() > most
                || text.chars().any(char::is_control)
            {
                return Err(format!(
                    "row {}: {field} must be one line of 1 to {most} characters",
                    index + 1
                ));
            }
        }
    }
    Ok(document)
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

        let Json(answer) = answer(State(dir.path().to_owned())).await;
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
        let Json(answer) = answer(State(dir.path().join("none"))).await;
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

    #[test]
    fn problems_name_what_to_fix() {
        let row = r#"{"label":"a","value":"b"}"#;
        for (text, says) in [
            (
                format!(r#"{{"max_age_s":1,"rows":[{row}]}}"#),
                "\"version\": 1",
            ),
            (r#"{"version":2,"pages":[]}"#.into(), "version 2"),
            (
                format!(r#"{{"version":1,"max_age_s":0,"rows":[{row}]}}"#),
                "max_age_s",
            ),
            (r#"{"version":1,"max_age_s":1,"rows":[]}"#.into(), "rows"),
            (
                r#"{"version":1,"max_age_s":1,"rows":[{"label":"a","valeu":"b"}]}"#.into(),
                "valeu",
            ),
            (
                r#"{"version":1,"max_age_s":1,"rows":[{"label":"a","value":"b\nc"}]}"#.into(),
                "row 1: value",
            ),
        ] {
            let problem = parse(text.as_bytes()).err().unwrap();
            assert!(problem.contains(says), "{text}: {problem}");
        }
    }
}
