//! The `choice` part of a plugin: something to pick on a machine, such as the
//! country each device leaves from. Like `sync`, the agent never runs it. The
//! Mac app does, on the machine the owner says, and draws the picker.

use std::collections::BTreeMap;
use std::io::Read;
use std::path::Path;

use serde::{Deserialize, Serialize};

use crate::document::{MAX_LABEL, VERSION, versioned};
use crate::settings::{self, Setting, is_line};
use crate::sync_part;

/// What the app fills in. `ChoicePlugin` has the same lists.
const LIST_VALUES: [&str; 2] = ["home", "machine"];
const SET_VALUES: [&str; 4] = ["home", "machine", "option", "subject"];
const MAX_ENTRIES: usize = 64;
const MAX_ID: usize = 100;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Choice {
    /// What is chosen: "Country".
    pub title: String,
    /// Prints what there is to choose, as `Listing`.
    pub list: Vec<String>,
    /// Sets `{option}` for `{subject}`.
    pub set: Vec<String>,
}

impl Choice {
    /// Checks the commands and reads the scripts they name.
    pub fn scripts(
        &self,
        folder: &Path,
        settings: &[Setting],
    ) -> Result<BTreeMap<String, String>, String> {
        if !is_line(&self.title, MAX_LABEL) {
            return Err(format!(
                "plugin.json: choice: title is one line of up to {MAX_LABEL} characters"
            ));
        }
        for value in ["{subject}", "{option}"] {
            if !self.set.iter().skip(1).any(|word| word.contains(value)) {
                return Err(format!("plugin.json: choice: set does not use {value}"));
            }
        }
        let list = std::slice::from_ref(&self.list);
        let set = std::slice::from_ref(&self.set);
        let mut scripts = sync_part::scripts("choice: list", list, &LIST_VALUES, folder, settings)?;
        scripts.extend(sync_part::scripts(
            "choice: set",
            set,
            &SET_VALUES,
            folder,
            settings,
        )?);
        Ok(scripts)
    }
}

/// What `list` prints.
#[derive(Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Listing {
    version: u32,
    options: Vec<Entry>,
    subjects: Vec<Subject>,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Entry {
    id: String,
    label: String,
}

#[derive(Debug, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Subject {
    id: String,
    label: String,
    /// The option it has now.
    #[serde(default)]
    option: Option<String>,
}

fn check(text: &[u8]) -> Result<Listing, String> {
    let listing: Listing = versioned(text)?;
    debug_assert_eq!(listing.version, VERSION);
    let subjects = listing.subjects.iter().map(|s| (&s.id, &s.label));
    let options = listing.options.iter().map(|o| (&o.id, &o.label));
    for (field, entries) in [
        ("options", options.collect::<Vec<_>>()),
        ("subjects", subjects.collect()),
    ] {
        if entries.len() > MAX_ENTRIES {
            return Err(format!("{field}: more than {MAX_ENTRIES}"));
        }
        for (index, (id, label)) in entries.iter().enumerate() {
            if !is_line(id, MAX_ID) || settings::check_value(id).is_err() {
                return Err(format!(
                    "{field}: an id is 1 to {MAX_ID} characters on one line that do not start with -"
                ));
            }
            if !is_line(label, MAX_LABEL) {
                return Err(format!(
                    "{field}: {id}: label is 1 to {MAX_LABEL} characters on one line"
                ));
            }
            if entries[..index].iter().any(|(other, _)| other == id) {
                return Err(format!("{field}: {id} is there twice"));
            }
        }
    }
    for subject in &listing.subjects {
        if let Some(option) = &subject.option
            && !listing.options.iter().any(|o| o.id == *option)
        {
            return Err(format!(
                "subjects: {}: there is no option {option}",
                subject.id
            ));
        }
    }
    Ok(listing)
}

/// `--check-choices`: checks what a plugin's `list` printed, given on stdin.
pub fn check_stdin() -> anyhow::Result<()> {
    let mut text = Vec::new();
    std::io::stdin().take(1024 * 1024).read_to_end(&mut text)?;
    let listing = check(&text).map_err(anyhow::Error::msg)?;
    println!(
        "ok: {} options for {} subjects",
        listing.options.len(),
        listing.subjects.len()
    );
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_choice_sets_an_option_for_a_subject() {
        let folder = Path::new("/nonexistent");
        for (text, says) in [
            (
                r#"{"title":"a","list":["l"],"set":["s","{subject}","{option}"]}"#,
                "",
            ),
            (
                r#"{"title":"a","list":["l"],"set":["s","{subject}"]}"#,
                "{option}",
            ),
            (
                r#"{"title":"a","list":["l","{subject}"],"set":["s","{subject}{option}"]}"#,
                "{subject}",
            ),
            (
                r#"{"title":"","list":["l"],"set":["s","{subject}{option}"]}"#,
                "title",
            ),
            (
                r#"{"title":"a","list":[],"set":["s","{subject}{option}"]}"#,
                "no program",
            ),
            (
                r#"{"title":"a","list":["./l"],"set":["s","{subject}{option}"]}"#,
                "nonexistent",
            ),
        ] {
            let choice: Choice = serde_json::from_str(text).unwrap();
            let problem = choice.scripts(folder, &[]).err().unwrap_or_default();
            assert!(
                problem.contains(says) && problem.is_empty() == says.is_empty(),
                "{problem}"
            );
        }
    }

    #[test]
    fn a_listing_is_checked() {
        let list = |options: &str, subjects: &str| {
            let text = format!(r#"{{"version":1,"options":[{options}],"subjects":[{subjects}]}}"#);
            check(text.as_bytes()).err().unwrap_or_default()
        };
        let de = r#"{"id":"de","label":"Germany"}"#;
        assert_eq!(
            list(
                de,
                r#"{"id":"1","label":"a","option":"de"},{"id":"2","label":"b"}"#
            ),
            ""
        );
        assert!(list(de, r#"{"id":"1","label":"a","option":"jp"}"#).contains("no option jp"));
        assert!(list(&format!("{de},{de}"), "").contains("twice"));
        assert!(list(r#"{"id":"-x","label":"a"}"#, "").contains("start with -"));
    }
}
