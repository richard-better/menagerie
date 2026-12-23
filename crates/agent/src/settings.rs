//! What a plugin lets its owner set, such as which host to look at. The plugin
//! says what there is in `plugin.json`, which is approved with its other files.
//! The values are kept apart, so that changing one asks nothing again: they fill
//! arguments in, and can never be the program or a flag.

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};

use crate::document::MAX_LABEL;
use crate::plugins::hides;

const MAX_SETTINGS: usize = 8;
pub const MAX_HELP: usize = 120;
const MAX_VALUE: usize = 200;
const MAX_OPTIONS: usize = 32;
const PREFIX: &str = "settings.";

pub type Values = BTreeMap<String, String>;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Setting {
    /// What an argument calls it: `{settings.host}`.
    pub name: String,
    pub label: String,
    #[serde(default)]
    pub help: Option<String>,
    /// Without one the plugin waits for a value.
    #[serde(default)]
    pub default: Option<String>,
    #[serde(default)]
    pub kind: Kind,
    /// What a `list` offers.
    #[serde(default)]
    pub options: Vec<Choice>,
}

/// How Settings asks for it.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum Kind {
    #[default]
    Text,
    /// `on` or `off`, and off unless `default` says otherwise.
    Switch,
    /// One of `options`.
    List,
    /// The full path of a folder on the machine that has the plugin.
    Folder,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Choice {
    pub value: String,
    pub label: String,
}

impl Setting {
    /// Whether `value` can be this setting's.
    pub fn allows(&self, value: &str) -> Result<(), String> {
        check_value(value)?;
        let there_is = |values: Vec<&str>| {
            if values.contains(&value) {
                return Ok(());
            }
            Err(format!("{} is one of {}", self.name, values.join(", ")))
        };
        match self.kind {
            Kind::Text => Ok(()),
            Kind::Folder if value.starts_with('/') => Ok(()),
            Kind::Folder => Err(format!("{} is a folder's full path, from /", self.name)),
            Kind::Switch => there_is(vec!["on", "off"]),
            Kind::List => there_is(self.options.iter().map(|o| o.value.as_str()).collect()),
        }
    }

    fn fallback(&self) -> Option<String> {
        let off = (self.kind == Kind::Switch).then(|| "off".to_owned());
        self.default.clone().or(off)
    }
}

/// Checks what `settings` of a manifest says.
pub fn check(settings: &[Setting]) -> Result<(), String> {
    let wrong = |why: String| Err(format!("plugin.json: settings: {why}"));
    if settings.len() > MAX_SETTINGS {
        return wrong(format!("more than {MAX_SETTINGS}"));
    }
    for (index, setting) in settings.iter().enumerate() {
        let name = &setting.name;
        if crate::document::check_id(name).is_err() {
            return wrong(format!(
                "a name must be 1 to {MAX_LABEL} of a-z, 0-9 and -, not {name:?}"
            ));
        }
        if settings[..index].iter().any(|other| other.name == *name) {
            return wrong(format!("{name} is there twice"));
        }
        // The approval sheet shows it in a command, between these marks.
        if setting.label.contains(['‹', '›', '{', '}']) {
            return wrong(format!("{name}: a label cannot have ‹, ›, {{ or }}"));
        }
        let texts = [
            (Some(&setting.label), MAX_LABEL),
            (setting.help.as_ref(), MAX_HELP),
        ];
        for (text, most) in texts {
            if text.is_some_and(|text| !is_line(text, most)) {
                return wrong(format!(
                    "{name}: label is 1 to {MAX_LABEL} characters on one line, and help up to {MAX_HELP}"
                ));
            }
        }
        if (setting.kind == Kind::List) == setting.options.is_empty()
            || setting.options.len() > MAX_OPTIONS
        {
            return wrong(format!(
                "{name}: options are for a list, which has 1 to {MAX_OPTIONS}"
            ));
        }
        for option in &setting.options {
            if check_value(&option.value).is_err() || !is_line(&option.label, MAX_LABEL) {
                return wrong(format!("{name}: an option has a value and a label"));
            }
        }
        if let Some(default) = &setting.default {
            setting
                .allows(default)
                .map_err(|why| format!("plugin.json: settings: {name}: {why}"))?;
        }
    }
    Ok(())
}

/// Whether `text` is something to read on one line, of at most `most` characters.
pub fn is_line(text: &str, most: usize) -> bool {
    !text.trim().is_empty() && text.chars().count() <= most && !hides(text)
}

/// Whether `value` can stand in an argument: something to read, not a flag.
pub fn check_value(value: &str) -> Result<(), String> {
    if !is_line(value, MAX_VALUE) {
        return Err(format!(
            "a value is 1 to {MAX_VALUE} characters on one line"
        ));
    }
    if value.starts_with('-') {
        return Err("a value cannot start with -, which programs take for an option".into());
    }
    Ok(())
}

/// Checks that a command uses only settings there are, and none for its program.
pub fn check_command(words: &[String], settings: &[Setting]) -> Result<(), String> {
    for (index, word) in words.iter().enumerate() {
        for part in word.split(&format!("{{{PREFIX}")).skip(1) {
            let name = part.split('}').next().unwrap_or_default();
            if !settings.iter().any(|setting| setting.name == name) {
                return Err(format!("plugin.json: there is no setting {name:?}"));
            }
            if index == 0 {
                return Err("plugin.json: a setting cannot be the program to run".into());
            }
        }
    }
    Ok(())
}

/// The values to use: what is set, and otherwise the defaults. A stored value
/// that would not be let in now counts as not set.
pub fn values(settings: &[Setting], set: &Values) -> Values {
    settings
        .iter()
        .filter_map(|setting| {
            let value = set
                .get(&setting.name)
                .filter(|value| setting.allows(value).is_ok())
                .cloned()
                .or_else(|| setting.fallback())?;
            Some((setting.name.clone(), value))
        })
        .collect()
}

/// The labels of the settings with no value.
pub fn missing(settings: &[Setting], values: &Values) -> Vec<String> {
    settings
        .iter()
        .filter(|setting| !values.contains_key(&setting.name))
        .map(|setting| setting.label.clone())
        .collect()
}

/// `word` with its settings filled in, once: a value is not looked into.
pub fn fill(word: &str, values: &Values) -> String {
    let mut filled = String::new();
    let mut rest = word;
    while let Some(start) = rest.find('{') {
        let (before, from) = rest.split_at(start);
        filled.push_str(before);
        let value = from.find('}').and_then(|end| {
            let value = values.get(from[1..end].strip_prefix(PREFIX)?)?;
            Some((value, &from[end + 1..]))
        });
        match value {
            Some((value, after)) => {
                filled.push_str(value);
                rest = after;
            }
            None => {
                filled.push('{');
                rest = &from[1..];
            }
        }
    }
    filled + rest
}

#[cfg(test)]
mod tests {
    use super::*;

    fn settings(text: &str) -> Vec<Setting> {
        serde_json::from_str(text).unwrap()
    }

    #[test]
    fn a_value_fills_an_argument_once_and_is_never_the_program() {
        let set = settings(
            r#"[{"name":"host","label":"Host"},{"name":"port","label":"Port","default":"443"}]"#,
        );
        check(&set).unwrap();
        let given = Values::from([("host".into(), "a {settings.port} b".into())]);
        let values = values(&set, &given);
        assert_eq!(
            fill("x{settings.host}:{settings.port}{y}{", &values),
            "xa {settings.port} b:443{y}{"
        );
        let words = |words: &[&str]| words.iter().map(|w| w.to_string()).collect::<Vec<_>>();
        assert!(check_command(&words(&["./run", "{settings.host}"]), &set).is_ok());
        assert!(check_command(&words(&["{settings.host}"]), &set).is_err());
        assert!(check_command(&words(&["./run", "{settings.hots}"]), &set).is_err());
    }

    #[test]
    fn a_switch_and_a_list_take_only_their_own_values() {
        let set = settings(
            r#"[{"name":"loud","label":"Loud","kind":"switch"},
                {"name":"size","label":"Size","kind":"list","options":[
                    {"value":"s","label":"Small"},{"value":"l","label":"Large"}]}]"#,
        );
        check(&set).unwrap();
        assert_eq!(values(&set, &Values::new())["loud"], "off");
        assert_eq!(missing(&set, &values(&set, &Values::new())), ["Size"]);
        assert!(set[0].allows("yes").is_err() && set[0].allows("on").is_ok());
        assert!(set[1].allows("m").unwrap_err().contains("s, l"));
        let folder = settings(r#"[{"name":"a","label":"a","kind":"folder"}]"#);
        check(&folder).unwrap();
        assert!(folder[0].allows("/srv/a b").is_ok() && folder[0].allows("~/a").is_err());
        let bare = settings(r#"[{"name":"a","label":"a","kind":"list"}]"#);
        assert!(check(&bare).is_err());
    }

    #[test]
    fn what_has_no_value_is_named() {
        let set = settings(r#"[{"name":"host","label":"Host"}]"#);
        assert_eq!(missing(&set, &values(&set, &Values::new())), ["Host"]);
        let flag = Values::from([("host".into(), "-oProxyCommand=x".into())]);
        assert_eq!(missing(&set, &values(&set, &flag)), ["Host"]);
    }

    #[test]
    fn mistakes_are_named() {
        for (text, says) in [
            (r#"[{"name":"Host","label":"a"}]"#, "a-z"),
            (
                r#"[{"name":"a","label":"a"},{"name":"a","label":"b"}]"#,
                "twice",
            ),
            (r#"[{"name":"a","label":""}]"#, "label"),
            (r#"[{"name":"a","label":"b› --safe ‹c"}]"#, "cannot have"),
            (r#"[{"name":"a","label":"{settings.a}"}]"#, "cannot have"),
            (
                r#"[{"name":"a","label":"a","default":"-x"}]"#,
                "start with -",
            ),
        ] {
            assert!(check(&settings(text)).unwrap_err().contains(says), "{text}");
        }
    }
}
