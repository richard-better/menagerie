//! The `sync` part of a plugin: the commands that bring a machine up to date.
//! The agent never runs them. The Mac app does, on this Mac or over SSH, and
//! asks for them here so that one place decides what is approved.

use std::collections::BTreeMap;
use std::path::Path;

use serde::{Deserialize, Serialize};

const MAX_STEPS: usize = 16;
const MAX_SCRIPT: u64 = 64 * 1024;
/// What the app fills in. `RebuildScript` has the same list.
const VALUES: [&str; 7] = [
    "branch",
    "flake",
    "generation",
    "home",
    "machine",
    "repo",
    "rev",
];

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Sync {
    /// Commands, one after another, each a program and its arguments.
    pub apply: Vec<Vec<String>>,
    #[serde(default)]
    pub rollback: Option<Vec<Vec<String>>>,
    /// Whether they run as root.
    #[serde(default)]
    pub root: bool,
    /// Where root finds the programs on this Mac.
    #[serde(default)]
    pub path: Option<String>,
    /// Whether `apply` deploys `{rev}` or `{flake}`, whichever commit it is.
    #[serde(default)]
    pub any_commit: bool,
}

impl Sync {
    /// Checks the commands and reads the scripts they name.
    pub fn scripts(&self, folder: &Path) -> Result<BTreeMap<String, String>, String> {
        let mut scripts = BTreeMap::new();
        check("apply", &self.apply)?;
        check("rollback", self.rollback.as_deref().unwrap_or(&[]))?;
        if self.rollback.as_ref().is_some_and(Vec::is_empty) || self.apply.is_empty() {
            return Err("plugin.json: sync: a list of commands is empty".into());
        }
        if self
            .apply
            .iter()
            .flatten()
            .any(|w| w.contains("{generation}"))
        {
            return Err("plugin.json: sync: only rollback has a {generation}".into());
        }
        if self.path.as_ref().is_some_and(|p| !p.starts_with('/')) {
            return Err("plugin.json: sync: path must be absolute".into());
        }
        for step in self.apply.iter().chain(self.rollback.iter().flatten()) {
            let name = &step[0];
            if !name.starts_with("./") || scripts.contains_key(name) {
                continue;
            }
            if !crate::approvals::stays_inside(Path::new(name)) {
                return Err(format!("{name} is outside the plugin's folder"));
            }
            let (path, found) = super::plugins::trusted(&folder.join(name))?;
            if !found.is_file() || found.len() > MAX_SCRIPT {
                return Err(format!("{name} must be a script of at most 64 KB"));
            }
            let text = std::fs::read_to_string(&path).map_err(|e| format!("{name}: {e}"))?;
            if text.contains('\0') {
                return Err(format!("{name} is not a shell script"));
            }
            scripts.insert(name.clone(), text);
        }
        Ok(scripts)
    }
}

fn check(field: &str, steps: &[Vec<String>]) -> Result<(), String> {
    let wrong = |why: String| Err(format!("plugin.json: sync: {field}: {why}"));
    if steps.len() > MAX_STEPS {
        return wrong(format!("more than {MAX_STEPS} commands"));
    }
    for step in steps {
        if step.first().is_none_or(String::is_empty) {
            return wrong("a command names no program".into());
        }
        for word in step {
            if word.chars().any(char::is_control) {
                return wrong("a line break or control character; use a script".into());
            }
            for part in word.split('{').skip(1) {
                let Some((name, _)) = part.split_once('}') else {
                    continue;
                };
                let value = !name.is_empty() && name.bytes().all(|b| b.is_ascii_lowercase());
                if value && !VALUES.contains(&name) {
                    return wrong(format!("there is no {{{name}}}; there are {VALUES:?}"));
                }
            }
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sync(text: &str) -> Sync {
        serde_json::from_str(text).unwrap()
    }

    #[test]
    fn mistakes_are_named() {
        let folder = Path::new("/nonexistent");
        for (text, says) in [
            (r#"{"apply":[]}"#, "empty"),
            (r#"{"apply":[[]]}"#, "no program"),
            (r#"{"apply":[["a","{rve}"]]}"#, "{rve}"),
            (r#"{"apply":[["a","{generation}"]]}"#, "only rollback"),
            (r#"{"apply":[["a","b\nc"]]}"#, "line break"),
            (r#"{"apply":[["./a"]]}"#, "nonexistent"),
            (r#"{"apply":[["./../a"]]}"#, "outside"),
        ] {
            let problem = sync(text).scripts(folder).unwrap_err();
            assert!(problem.contains(says), "{text}: {problem}");
        }
        let fine = r#"{"apply":[["jq","{a: .b}","{rev}"]],"rollback":[["x","{generation}"]]}"#;
        assert!(sync(fine).scripts(folder).unwrap().is_empty());
    }
}
