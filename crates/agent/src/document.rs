//! What a script or a plugin says: rows for the apps to show and, from a
//! plugin, the commit the machine runs. `docs/extending.md` describes it.

use menagerie_protocol::{Generation, ReadingRow, Revision, RevisionSource};
use serde::{Deserialize, Serialize};

/// The version of the format.
pub const VERSION: u32 = 1;
pub const MAX_ROWS: usize = 8;
pub const MAX_LABEL: usize = 40;
const MAX_VALUE: usize = 80;
const MAX_GENERATIONS: usize = 100;
/// A year: longer than anything worth watching goes without an update.
const MAX_AGE_S: u64 = 366 * 24 * 60 * 60;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Document {
    pub version: u32,
    pub max_age_s: u64,
    #[serde(default)]
    pub rows: Vec<ReadingRow>,
    #[serde(default)]
    pub revision: Option<Stamp>,
}

/// The commit a machine's configuration was built from. Only `rev` is needed.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Stamp {
    pub rev: String,
    #[serde(default)]
    pub dirty: bool,
    #[serde(default)]
    pub generation: Option<u64>,
    #[serde(default = "plugin")]
    pub source: RevisionSource,
    #[serde(default)]
    pub generations: Vec<Generation>,
}

fn plugin() -> RevisionSource {
    RevisionSource::Plugin
}

impl From<Revision> for Stamp {
    fn from(r: Revision) -> Self {
        Self {
            rev: r.rev,
            dirty: r.dirty,
            generation: r.generation,
            source: r.source,
            generations: r.generations,
        }
    }
}

impl From<Stamp> for Revision {
    fn from(s: Stamp) -> Self {
        Self {
            rev: s.rev,
            dirty: s.dirty,
            generation: s.generation,
            source: s.source,
            generations: s.generations,
        }
    }
}

/// Whether `id` can name a readings file or a plugin.
pub fn check_id(id: &str) -> Result<(), String> {
    let allowed = |b: u8| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-';
    if (1..=MAX_LABEL).contains(&id.len()) && id.bytes().all(allowed) {
        return Ok(());
    }
    Err(format!(
        "its name must be 1 to {MAX_LABEL} of a-z, 0-9 and -"
    ))
}

/// Checks the version before the fields, so a newer file is not called a
/// misspelt one.
pub fn versioned<T: serde::de::DeserializeOwned>(text: &[u8]) -> Result<T, String> {
    let invalid = |e: serde_json::Error| {
        let message: String = e.to_string().chars().take(200).collect();
        format!("invalid JSON or fields: {message}")
    };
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
    serde_json::from_slice(text).map_err(invalid)
}

pub fn parse(text: &[u8]) -> Result<Document, String> {
    let document: Document = versioned(text)?;
    if !(1..=MAX_AGE_S).contains(&document.max_age_s) {
        return Err(format!("max_age_s must be from 1 to {MAX_AGE_S}"));
    }
    if document.rows.len() > MAX_ROWS {
        return Err(format!("has more than {MAX_ROWS} rows"));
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
    if let Some(stamp) = &document.revision {
        let hash =
            |rev: &str| (7..=64).contains(&rev.len()) && rev.bytes().all(|b| b.is_ascii_hexdigit());
        if !hash(&stamp.rev) || !stamp.generations.iter().all(|g| hash(&g.rev)) {
            return Err("revision: rev must be a commit hash of 7 to 64 hex digits".into());
        }
        if stamp.generations.len() > MAX_GENERATIONS {
            return Err(format!("revision: more than {MAX_GENERATIONS} generations"));
        }
    }
    Ok(document)
}

#[cfg(test)]
mod tests {
    use super::*;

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
            (
                r#"{"version":1,"max_age_s":1,"rows":[{"label":"a","valeu":"b"}]}"#.into(),
                "valeu",
            ),
            (
                r#"{"version":1,"max_age_s":1,"rows":[{"label":"a","value":"b\nc"}]}"#.into(),
                "row 1: value",
            ),
            (
                r#"{"version":1,"max_age_s":1,"revision":{"rev":"--output=x"}}"#.into(),
                "commit hash",
            ),
        ] {
            let problem = parse(text.as_bytes()).err().unwrap();
            assert!(problem.contains(says), "{text}: {problem}");
        }
    }

    #[test]
    fn a_revision_needs_only_its_commit() {
        let text = r#"{"version":1,"max_age_s":60,"revision":{"rev":"abcdef1"}}"#;
        let stamp = parse(text.as_bytes()).unwrap().revision.unwrap();
        assert_eq!(stamp.source, RevisionSource::Plugin);
        assert!(!stamp.dirty && stamp.generations.is_empty());
    }
}
