//! Plugins: programs the agent runs, each in a process of its own, for rows to
//! show and for the commit the machine runs. How the agent itself finds that
//! commit is one too (`--plugin commit`), under the same rules as the owner's.
//!
//! The owner's are folders in `~/.config/menagerie/plugins`, each with a
//! `plugin.json`, and off until turned on here (`approvals`). One with
//! `every_s` runs on that schedule, prints a document and exits. One without
//! stays running and prints a document a line whenever it has news. Nothing a
//! request says starts or changes a plugin, or turns one on.

use std::collections::BTreeMap;
use std::io::{BufRead, BufReader, Read};
use std::os::unix::fs::MetadataExt;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, RecvTimeoutError};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;
use std::time::{Duration, Instant, SystemTime};

use anyhow::Context;
use menagerie_protocol::{CustomReading, PluginInfo, Probe, Revision, RevisionSource};
use serde::{Deserialize, Serialize};

use crate::approvals::{self, Approvals, Marks, fingerprint, marks, stays_inside};
use crate::choice_part::Choice;
use crate::document::{self, Document};
use crate::settings::{self, Setting, Values};
use crate::snapshot::{Shared, now_ms};
use crate::sync_part::Sync;

/// The agent's own plugin, for the commit the machine runs.
const COMMIT: &str = "commit";
/// Names the owner's plugins cannot take: the agent's own, and the apps'.
const TAKEN: [&str; 5] = [COMMIT, "custom", "home-manager", "nix-darwin", "nixos"];
const MAX_PLUGINS: usize = 32;
/// The setting every choice has: where it is made. Menagerie knows the fleet, so
/// the plugin does not declare it.
const MACHINE: &str = "machine";
const MAX_BYTES: usize = 64 * 1024;
const DEFAULT_TIMEOUT: Duration = Duration::from_secs(30);
const RESCAN: Duration = Duration::from_secs(5);
const POLL: Duration = Duration::from_millis(50);
/// How long a plugin that stopped waits to run again, doubling to the longest.
const RESTART: Duration = Duration::from_secs(5);
const LONGEST_RESTART: Duration = Duration::from_secs(300);

/// Fields it does not know are kept, and named: a plugin made for a later
/// agent still does here what this one understands. `sync` is strict, since
/// those are instructions to change a machine.
#[derive(Debug, Clone, PartialEq, Deserialize)]
struct Manifest {
    #[serde(rename = "version")]
    _version: u32,
    /// The program and its arguments. `./x` is in the plugin's folder.
    run: Option<Vec<String>>,
    every_s: Option<u64>,
    timeout_s: Option<u64>,
    sync: Option<Sync>,
    choice: Option<Choice>,
    #[serde(default)]
    settings: Vec<Setting>,
    title: Option<String>,
    description: Option<String>,
    icon: Option<String>,
    #[serde(flatten)]
    unknown: BTreeMap<String, serde_json::Value>,
}

/// How a plugin presents itself in Settings. Its folder's name stays what it
/// goes by everywhere else.
#[derive(Debug, Clone, Default, PartialEq, Serialize)]
struct About {
    /// `PluginInfo` says it.
    #[serde(skip)]
    title: Option<String>,
    description: Option<String>,
    /// The name of an SF Symbol.
    icon: Option<String>,
}

impl About {
    fn check(&self) -> Result<(), String> {
        for (field, text, most) in [
            ("title", &self.title, document::MAX_LABEL),
            ("description", &self.description, settings::MAX_HELP),
            ("icon", &self.icon, settings::MAX_HELP),
        ] {
            if text
                .as_ref()
                .is_some_and(|text| !settings::is_line(text, most))
            {
                return Err(format!(
                    "plugin.json: {field} is one line of up to {most} characters"
                ));
            }
        }
        Ok(())
    }
}

/// A plugin there is on this machine.
#[derive(Debug, Clone, PartialEq)]
struct Found {
    built_in: bool,
    on: bool,
    /// It was turned on, and its files have changed since.
    changed: bool,
    digest: Option<String>,
    parts: Result<Parts, String>,
}

/// What a plugin does: say something, sync, or offer a choice. One of them:
/// what it says is about the machine that has it, and the others change others.
#[derive(Debug, Clone, PartialEq)]
struct Parts {
    says: Option<Plugin>,
    /// `run` as the manifest has it, to show whoever turns it on.
    run: Option<Vec<String>>,
    /// Fields of the manifest this agent does not know.
    unknown: Vec<String>,
    about: About,
    settings: Vec<Setting>,
    /// What they are, with the defaults for those not set.
    values: Values,
    sync: Option<Sync>,
    choice: Option<Choice>,
    /// The machine the choice is made on, once the owner has said.
    machine: Option<String>,
    /// The scripts `sync` or `choice` names, by those names.
    scripts: BTreeMap<String, String>,
}

/// A plugin ready to run, and what tells an edited one from the one running.
#[derive(Debug, Clone, PartialEq)]
struct Plugin {
    run: Vec<PathBuf>,
    /// The program as the manifest has it, before its links are followed.
    name: Option<PathBuf>,
    folder: Option<PathBuf>,
    every: Option<Duration>,
    timeout: Duration,
    /// The fingerprint its files had when it was turned on.
    digest: Option<String>,
}

/// The last a plugin said. A failure keeps the document before it.
#[derive(Default)]
struct Output {
    document: Option<Document>,
    at: Option<(SystemTime, i64)>,
    error: Option<String>,
}

#[derive(Clone, Default)]
pub struct Plugins(Arc<Mutex<State>>, Arc<AtomicBool>);

/// Tells a plugin's thread to end it: it was turned off, or the agent ends.
#[derive(Clone, Default)]
struct Stop {
    this: Arc<AtomicBool>,
    all: Arc<AtomicBool>,
}

impl Stop {
    fn set(&self) {
        self.this.store(true, Ordering::Relaxed);
    }

    fn is_set(&self) -> bool {
        self.this.load(Ordering::Relaxed) || self.all.load(Ordering::Relaxed)
    }

    /// Waits for `wait` by the wall clock, which goes on while the machine
    /// sleeps, or until told to stop.
    fn sleep(&self, wait: Duration) {
        let then = SystemTime::now();
        while !self.is_set() && then.elapsed().is_ok_and(|e| e < wait) {
            std::thread::sleep(POLL);
        }
    }
}

/// A plugin the agent keeps running, or why it cannot.
struct Kept {
    plugin: Result<Plugin, String>,
    stop: Stop,
    thread: Option<JoinHandle<()>>,
}

#[derive(Default)]
struct State {
    outputs: BTreeMap<String, Output>,
    found: BTreeMap<String, Found>,
}

pub fn folder() -> PathBuf {
    let set = |name| std::env::var_os(name).filter(|v| !v.is_empty());
    set("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(set("HOME").unwrap_or_default()).join(".config"))
        .join("menagerie/plugins")
}

/// The plugins at work. Ending it ends every plugin's process.
pub struct Running {
    pub plugins: Plugins,
    supervisor: JoinHandle<()>,
}

impl Running {
    pub fn end(self) {
        self.plugins.1.store(true, Ordering::Relaxed);
        let _ = self.supervisor.join();
    }
}

impl Plugins {
    /// Starts the plugins and keeps up with their folder.
    pub fn start(folder: PathBuf, approvals: PathBuf, shared: Shared) -> std::io::Result<Running> {
        let plugins = Self::default();
        let kept = plugins.clone();
        let supervisor = std::thread::Builder::new()
            .name("plugins".into())
            .spawn(move || kept.supervise(&folder, &approvals, &shared))?;
        Ok(Running {
            plugins,
            supervisor,
        })
    }

    /// Waits for the machine's commit, so that the first request has it.
    pub fn settle(&self, longest: Duration) {
        let deadline = Instant::now() + longest;
        while Instant::now() < deadline {
            {
                let state = self.0.lock().unwrap();
                if state.outputs.contains_key(COMMIT)
                    || state.found.get(COMMIT).is_some_and(|commit| !commit.on)
                {
                    return;
                }
            }
            std::thread::sleep(POLL);
        }
    }

    fn supervise(&self, folder: &Path, approvals: &Path, shared: &Shared) {
        let ending = Stop {
            all: self.1.clone(),
            ..Stop::default()
        };
        let mut running: BTreeMap<String, Kept> = BTreeMap::new();
        let mut seen = Seen::default();
        while !ending.is_set() {
            let all = find(folder, &Approvals::read(approvals), &mut seen);
            self.0.lock().unwrap().found = all.clone();
            let found: BTreeMap<_, _> = all
                .into_iter()
                .filter(|(_, plugin)| plugin.on)
                .filter_map(|(id, plugin)| {
                    let waits = plugin.waits();
                    let says = plugin.parts.map(|parts| parts.says).transpose()?;
                    Some((id, waits.map_or(says, Err)))
                })
                .collect();
            let gone: Vec<_> = running
                .extract_if(.., |id, kept| found.get(id) != Some(&kept.plugin))
                .collect();
            for (id, kept) in gone {
                kept.stop.set();
                // Ended before another of its name starts.
                if let Some(thread) = kept.thread {
                    let _ = thread.join();
                }
                self.0.lock().unwrap().outputs.remove(&id);
                shared.set_revision(self.revision());
            }
            for (id, plugin) in found {
                if running.contains_key(&id) {
                    continue;
                }
                let stop = Stop {
                    all: self.1.clone(),
                    ..Stop::default()
                };
                let thread = match &plugin {
                    Err(problem) => {
                        self.record(&id, Err(problem.clone()), shared);
                        None
                    }
                    Ok(plugin) => {
                        let (all, plugin, stop) = (self.clone(), plugin.clone(), stop.clone());
                        let (name, shared) = (id.clone(), shared.clone());
                        Some(std::thread::spawn(move || {
                            plugin.keep_running(&stop, |said| all.record(&name, said, &shared));
                        }))
                    }
                };
                let kept = Kept {
                    plugin,
                    stop,
                    thread,
                };
                running.insert(id, kept);
            }
            ending.sleep(RESCAN);
        }
        for thread in running.into_values().filter_map(|kept| kept.thread) {
            let _ = thread.join();
        }
    }

    fn record(&self, id: &str, said: Result<Document, String>, shared: &Shared) {
        {
            let mut state = self.0.lock().unwrap();
            let output = state.outputs.entry(id.to_owned()).or_default();
            match said {
                Ok(document) => {
                    output.document = Some(document);
                    output.at = Some((SystemTime::now(), now_ms()));
                    output.error = None;
                }
                Err(error) => output.error = Some(error),
            }
        }
        shared.set_revision(self.revision());
    }

    /// The commit the machine runs: what Nix says is what a sync there rebuilds,
    /// then what a plugin of the owner's found, then what a sync last left.
    fn revision(&self) -> Probe<Revision> {
        let state = self.0.lock().unwrap();
        let outputs = &state.outputs;
        let rank = |(id, output): &(&String, &Output)| {
            let stamp = output.document.as_ref()?.revision.as_ref()?;
            Some(match stamp.source {
                RevisionSource::Deployed => 2,
                _ if *id == COMMIT => 0,
                _ => 1,
            })
        };
        let best = outputs
            .iter()
            .filter(|said| rank(said).is_some())
            .min_by_key(rank)
            .map(|(_, output)| output);
        let Some(output) = best.or(outputs.get(COMMIT)) else {
            return Probe::default();
        };
        let document = output.document.as_ref();
        Probe {
            value: document.and_then(|d| d.revision.clone()).map(Into::into),
            at: output.at.map(|(_, ms)| ms),
            // Readers call a value fresh for three of these.
            every_s: document.map_or(0, |d| d.max_age_s.div_ceil(3) as u32),
            // More devices read this than `/readings`, which says what is wrong.
            error: output
                .error
                .as_ref()
                .map(|_| "the plugin that reads the commit failed".into()),
        }
    }

    /// The rows for `/readings`. A run that fails leaves the rows of the last
    /// that worked, which say themselves when they are out of date, and Settings
    /// says why. One that never worked has only its problem.
    pub fn readings(&self) -> Vec<CustomReading> {
        let state = self.0.lock().unwrap();
        let outputs = &state.outputs;
        let shown = outputs.iter().filter_map(|(id, output)| {
            let document = output.document.as_ref();
            let rows = document.map(|d| d.rows.clone()).unwrap_or_default();
            let problem = output.error.clone().filter(|_| rows.is_empty());
            if rows.is_empty() && problem.is_none() {
                return None;
            }
            let age = output.at.and_then(|(at, _)| at.elapsed().ok());
            Some(CustomReading {
                id: id.clone(),
                age_ms: age.unwrap_or_default().as_millis() as u64,
                max_age_s: document.map_or(0, |d| d.max_age_s),
                rows,
                problem,
            })
        });
        shown.collect()
    }
}

impl Plugins {
    /// Every plugin and how it is doing.
    pub fn list(&self) -> Vec<PluginInfo> {
        let state = self.0.lock().unwrap();
        let info = |(id, found): (&String, &Found)| {
            let output = state.outputs.get(id);
            let age = output.and_then(|o| o.at?.0.elapsed().ok());
            PluginInfo {
                age_ms: age.map(|age| age.as_millis() as u64),
                problem: output
                    .and_then(|o| o.error.clone())
                    .or_else(|| found.parts.as_ref().err().cloned()),
                ..found.info(id)
            }
        };
        state.found.iter().map(info).collect()
    }
}

impl Found {
    fn info(&self, id: &str) -> PluginInfo {
        let parts = self.parts.as_ref();
        let says = parts.ok().and_then(|parts| parts.says.as_ref());
        PluginInfo {
            id: id.to_owned(),
            title: parts.ok().and_then(|parts| parts.about.title.clone()),
            built_in: self.built_in,
            on: self.on,
            changed: self.changed,
            syncs: parts.is_ok_and(|parts| parts.sync.is_some()),
            chooses: parts.is_ok_and(|parts| parts.choice.is_some()),
            stays: says.is_some_and(|says| says.every.is_none()),
            every_s: says.and_then(|says| says.every).map(|e| e.as_secs()),
            age_ms: None,
            problem: match parts {
                Err(problem) => Some(problem.clone()),
                Ok(parts) if !parts.unknown.is_empty() => Some(format!(
                    "This agent does not know {}, and leaves it out. A newer one may.",
                    parts.unknown.join(", ")
                )),
                Ok(_) => self.waits(),
            },
        }
    }

    /// What it needs from its owner before it can do anything.
    fn waits(&self) -> Option<String> {
        let parts = self.parts.as_ref().ok()?;
        let mut missing = settings::missing(&parts.settings, &parts.values);
        if parts.choice.is_some() && parts.machine.is_none() {
            missing.insert(0, "Machine".into());
        }
        (!missing.is_empty()).then(|| format!("Needs a value for {}.", missing.join(", ")))
    }

    fn of_the_owner(
        folder: &Path,
        approved: Option<&String>,
        set: &Values,
        seen: &mut Seen,
    ) -> Self {
        // Reading every byte every few seconds would never let a laptop rest,
        // so files that look untouched are not read again until they run.
        let now = marks(folder).ok();
        if let Some((then, with, plugin)) = seen.0.get(folder)
            && now.as_ref() == Some(then)
            && with == set
        {
            return plugin.clone().approved(approved);
        }
        let plugin = Self::read(folder, set);
        match now {
            // What is wrong can lie outside the folder, so it is looked at again.
            Some(now) if plugin.parts.is_ok() => {
                seen.0
                    .insert(folder.to_owned(), (now, set.clone(), plugin.clone()));
            }
            _ => _ = seen.0.remove(folder),
        }
        plugin.approved(approved)
    }

    fn approved(mut self, approved: Option<&String>) -> Self {
        self.on = self.digest.is_some() && self.digest.as_ref() == approved;
        self.changed = approved.is_some() && !self.on;
        self
    }

    /// The plugin in `folder`, off.
    fn read(folder: &Path, set: &Values) -> Self {
        // Read between two looks at the files, so that what was read is what
        // has the fingerprint.
        let digest = fingerprint(folder);
        let parts = digest.clone().and_then(|digest| {
            let parts = Plugin::load(folder, &digest, set)?;
            if fingerprint(folder)? != digest {
                return Err("its files are changing".into());
            }
            Ok(parts)
        });
        Self {
            digest: digest.ok(),
            parts,
            ..Self::broken(String::new())
        }
    }

    fn broken(problem: String) -> Self {
        Self {
            built_in: false,
            on: false,
            changed: false,
            digest: None,
            parts: Err(problem),
        }
    }
}

/// The owner's plugins as last read, with what their files looked like then and
/// what was set.
#[derive(Default)]
struct Seen(BTreeMap<PathBuf, (Marks, Values, Found)>);

/// The plugins there are: the agent's own, and the folder's.
fn find(folder: &Path, approvals: &Approvals, seen: &mut Seen) -> BTreeMap<String, Found> {
    let none = Values::new();
    let mut found = BTreeMap::new();
    let mut ids: Vec<String> = std::fs::read_dir(folder)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|entry| entry.path().is_dir())
        .map(|entry| entry.file_name().to_string_lossy().into_owned())
        .filter(|id| !id.starts_with('.') && id != COMMIT)
        .collect();
    ids.sort();
    ids.truncate(3 * MAX_PLUGINS);
    for (index, id) in ids.into_iter().enumerate() {
        let plugin = match check_name(&id) {
            _ if index >= MAX_PLUGINS => {
                Found::broken(format!("only the first {MAX_PLUGINS} plugins are used"))
            }
            Ok(()) => Found::of_the_owner(
                &folder.join(&id),
                approvals.approved.get(&id),
                approvals.settings.get(&id).unwrap_or(&none),
                seen,
            ),
            Err(problem) => Found::broken(problem),
        };
        found.insert(id.chars().take(document::MAX_LABEL).collect(), plugin);
    }
    let commit = Found {
        built_in: true,
        on: !approvals.off.contains(COMMIT),
        changed: false,
        digest: None,
        parts: Plugin::own(COMMIT).map(|says| Parts {
            says: Some(says),
            run: None,
            unknown: Vec::new(),
            about: About::default(),
            settings: Vec::new(),
            values: Values::new(),
            sync: None,
            choice: None,
            machine: None,
            scripts: BTreeMap::new(),
        }),
    };
    found.insert(COMMIT.to_owned(), commit);
    found
}

fn manifest_words(run: &Option<Vec<String>>) -> impl Iterator<Item = &String> {
    run.iter().flatten()
}

/// Whether `word` holds anything that whoever approves it would not see as it
/// is: a control character, an invisible one, a space that is not a plain one,
/// or one that turns the text around it. What prints is let through, rather
/// than what is known to deceive kept out.
pub fn hides(word: &str) -> bool {
    word.chars().any(|c| {
        // Letters by their category, but blank.
        let blank = matches!(
            c,
            '\u{115f}' | '\u{1160}' | '\u{3164}' | '\u{ffa0}' | '\u{2800}'
        );
        let escaped = !matches!(c, '"' | '\'' | '\\') && c.escape_debug().count() > 1;
        blank || escaped
    })
}

/// A command with its words told apart.
fn shown(words: &[String]) -> String {
    let word = |word: &String| {
        let plain = |c: char| c.is_ascii_alphanumeric() || "_./:@%+,=-{}".contains(c);
        if !word.is_empty() && word.chars().all(plain) {
            word.clone()
        } else {
            format!("{word:?}")
        }
    };
    words.iter().map(word).collect::<Vec<_>>().join(" ")
}

fn check_name(id: &str) -> Result<(), String> {
    document::check_id(id)?;
    if TAKEN.contains(&id) {
        return Err(format!("{id} is the name of a plugin of Menagerie's own"));
    }
    Ok(())
}

/// A plugin as `--plugins` prints it for the Mac app: more than other devices
/// may know, and enough to sync with one that is on.
#[derive(Serialize)]
struct Listed {
    #[serde(flatten)]
    info: PluginInfo,
    digest: Option<String>,
    run: Option<Vec<String>>,
    sync: Option<Sync>,
    choice: Option<Choice>,
    machine: Option<String>,
    scripts: BTreeMap<String, String>,
    settings: Vec<Setting>,
    values: Values,
    #[serde(flatten)]
    about: About,
}

/// `--plugins`: the plugins on this machine, as JSON.
pub fn print_list(folder: &Path, approvals: &Path) -> anyhow::Result<()> {
    println!(
        "{}",
        serde_json::to_string_pretty(&listed(folder, approvals))?
    );
    Ok(())
}

/// The choices that are turned on here, as `--plugins` prints them, for a
/// paired iPhone to make them itself.
pub fn choices(folder: &Path, approvals: &Path) -> serde_json::Result<Vec<u8>> {
    let mut listed = listed(folder, approvals);
    listed.retain(|plugin| plugin.info.on && plugin.choice.is_some());
    serde_json::to_vec(&listed)
}

fn listed(folder: &Path, approvals: &Path) -> Vec<Listed> {
    find(folder, &Approvals::read(approvals), &mut Seen::default())
        .into_iter()
        .map(|(id, found)| {
            let info = found.info(&id);
            let parts = found.parts.ok();
            let (settings, values, about) = parts
                .as_ref()
                .map(|p| (p.settings.clone(), p.values.clone(), p.about.clone()))
                .unwrap_or_default();
            Listed {
                info,
                digest: found.digest,
                run: parts.as_ref().and_then(|parts| parts.run.clone()),
                sync: parts.as_ref().and_then(|parts| parts.sync.clone()),
                choice: parts.as_ref().and_then(|parts| parts.choice.clone()),
                machine: parts.as_ref().and_then(|parts| parts.machine.clone()),
                scripts: parts.map(|parts| parts.scripts).unwrap_or_default(),
                settings,
                values,
                about,
            }
        })
        .collect()
}

/// `--turn-on-plugin`: lets the plugin run while its files have the fingerprint
/// `seen`. Without one it says what the plugin does and how to turn it on.
pub fn turn_on(id: &str, seen: Option<&str>, folder: &Path, file: &Path) -> anyhow::Result<()> {
    let _lock = approvals::lock(file)?;
    let mut approvals = Approvals::read(file);
    let plugin = find(folder, &approvals, &mut Seen::default())
        .remove(id)
        .with_context(|| format!("no plugin {id} in {}", folder.display()))?;
    let parts = plugin.parts.map_err(anyhow::Error::msg)?;
    match plugin.digest {
        Some(digest) => {
            let Some(seen) = seen else {
                println!("{id} is in {}", folder.join(id).display());
                if let Some(run) = &parts.run {
                    println!("The agent runs: {}", shown(run));
                }
                for step in parts.sync.iter().flat_map(|sync| &sync.apply) {
                    println!("A sync runs: {}", shown(step));
                }
                for step in parts
                    .choice
                    .iter()
                    .flat_map(|choice| [&choice.list, &choice.set])
                {
                    println!("A choice runs: {}", shown(step));
                }
                for setting in &parts.settings {
                    println!(
                        "You can change without turning it on again: {}",
                        setting.label
                    );
                }
                anyhow::bail!(
                    "look at its files, then turn it on with: menagerie-agent --turn-on-plugin {id} {digest}"
                );
            };
            anyhow::ensure!(seen == digest, "{id} has changed since you looked at it");
            approvals.approved.insert(id.to_owned(), digest);
        }
        None => _ = approvals.off.remove(id),
    }
    approvals.write(file)?;
    println!("{id} is on, until its files change");
    Ok(())
}

/// `--set-plugin`: gives a setting a value, or with none its default again.
pub fn set(
    id: &str,
    name: &str,
    value: Option<&str>,
    folder: &Path,
    file: &Path,
) -> anyhow::Result<()> {
    let _lock = approvals::lock(file)?;
    let mut approvals = Approvals::read(file);
    let plugin = find(folder, &approvals, &mut Seen::default())
        .remove(id)
        .with_context(|| format!("no plugin {id} in {}", folder.display()))?;
    // One whose value is what is wrong with it can still be given another.
    let known = match &plugin.parts {
        Ok(parts) => {
            let setting = parts.settings.iter().find(|setting| setting.name == name);
            if let (Some(setting), Some(value)) = (setting, value) {
                setting.allows(value).map_err(anyhow::Error::msg)?;
            }
            setting.is_some() || parts.choice.is_some() && name == MACHINE
        }
        Err(_) => approvals
            .settings
            .get(id)
            .is_some_and(|set| set.contains_key(name)),
    };
    anyhow::ensure!(known, "{id} has no setting {name}");
    let set = approvals.settings.entry(id.to_owned()).or_default();
    match value {
        Some(value) => {
            settings::check_value(value).map_err(anyhow::Error::msg)?;
            set.insert(name.to_owned(), value.to_owned());
        }
        None => _ = set.remove(name),
    }
    approvals.write(file)
}

/// `--turn-off-plugin`.
pub fn turn_off(id: &str, file: &Path) -> anyhow::Result<()> {
    let _lock = approvals::lock(file)?;
    let mut approvals = Approvals::read(file);
    if id == COMMIT {
        approvals.off.insert(id.to_owned());
    } else {
        approvals.approved.remove(id);
    }
    approvals.write(file)?;
    println!("{id} is off");
    Ok(())
}

/// Refuses a file that someone else on the machine could have written or put
/// in its place: it would run as the agent's user. Gives the file itself, past
/// any links, so that what runs is what was checked.
pub fn trusted(path: &Path) -> Result<(PathBuf, std::fs::Metadata), String> {
    let failed = |e: std::io::Error| format!("{}: {e}", path.display());
    let path = std::fs::canonicalize(path).map_err(failed)?;
    let mine = rustix::process::geteuid().as_raw();
    for (depth, part) in path.ancestors().enumerate() {
        let found = std::fs::metadata(part).map_err(failed)?;
        let name = part.display();
        if found.uid() != 0 && found.uid() != mine {
            return Err(format!("{name} belongs to another user"));
        }
        // In a sticky folder, such as /tmp, others cannot replace what is not
        // theirs. Homebrew's folders are open to macOS's administrators, who
        // can become root anyway.
        let sticky = depth > 0 && found.mode() & 0o1000 != 0;
        let administrators = found.gid() == 0 || cfg!(target_os = "macos") && found.gid() == 80;
        let open = if depth > 0 && administrators {
            0o002
        } else {
            0o022
        };
        if found.mode() & open != 0 && !sticky {
            return Err(format!(
                "{name} can be changed by other users; chmod go-w it"
            ));
        }
    }
    let found = std::fs::metadata(&path).map_err(failed)?;
    Ok((path, found))
}

impl Plugin {
    /// One the agent has built in, run as a process like any other.
    fn own(name: &str) -> Result<Self, String> {
        let exe = std::env::current_exe().map_err(|e| format!("could not find the agent: {e}"))?;
        Ok(Self {
            run: vec![exe, "--plugin".into(), name.into()],
            name: None,
            folder: None,
            every: None,
            timeout: DEFAULT_TIMEOUT,
            digest: None,
        })
    }

    fn load(folder: &Path, digest: &str, set: &Values) -> Result<Parts, String> {
        let (folder, _) = trusted(folder)?;
        let (path, _) = trusted(&folder.join("plugin.json"))?;
        let text = std::fs::read(&path).map_err(|e| format!("plugin.json: {e}"))?;
        let manifest: Manifest =
            document::versioned(&text).map_err(|e| format!("plugin.json: {e}"))?;
        let does = [
            manifest.run.is_some(),
            manifest.sync.is_some(),
            manifest.choice.is_some(),
        ];
        match does.iter().filter(|does| **does).count() {
            0 => return Err("plugin.json: needs run, sync or choice".into()),
            1 => {}
            _ => return Err("plugin.json: run, sync and choice belong in two plugins or more: the first is about the machine that has it, the others change machines".into()),
        }
        let unknown = manifest.unknown.into_keys().collect();
        let about = About {
            title: manifest.title,
            description: manifest.description,
            icon: manifest.icon,
        };
        about.check()?;
        let settings = manifest.settings;
        settings::check(&settings)?;
        if manifest.run.is_none() && settings.iter().any(|s| s.kind == settings::Kind::Folder) {
            return Err("plugin.json: settings: a folder is one on the machine that has the plugin, so only run can use it".into());
        }
        let values = settings::values(&settings, set);
        let command = manifest.run.clone();
        if manifest.choice.is_some() && settings.iter().any(|s| s.name == MACHINE) {
            return Err(format!(
                "plugin.json: settings: every choice has a {MACHINE} already"
            ));
        }
        let machine = manifest
            .choice
            .as_ref()
            .and_then(|_| set.get(MACHINE).cloned());
        let scripts = match (&manifest.sync, &manifest.choice) {
            (Some(sync), _) => sync.scripts(&folder, &settings)?,
            (_, Some(choice)) => choice.scripts(&folder, &settings)?,
            _ => BTreeMap::new(),
        };
        let Some(run) = manifest.run else {
            if manifest.every_s.or(manifest.timeout_s).is_some() {
                return Err("plugin.json: every_s and timeout_s are for run".into());
            }
            return Ok(Parts {
                says: None,
                run: None,
                unknown,
                about,
                settings,
                values,
                sync: manifest.sync,
                choice: manifest.choice,
                machine,
                scripts,
            });
        };
        settings::check_command(&run, &settings)?;
        // Before the checks below, which a value must pass like any argument.
        let mut run: Vec<PathBuf> = run
            .iter()
            .map(|word| settings::fill(word, &values).into())
            .collect();
        let mut name = None;
        let Some(program) = run.first_mut() else {
            return Err("plugin.json: run names no program".into());
        };
        // What is approved is the plugin's folder and the names of programs
        // elsewhere, which are updated on their own.
        if let Some(word) = manifest_words(&command).find(|word| hides(word)) {
            return Err(format!(
                "plugin.json: run: {word:?} holds a line break or another character that does not show"
            ));
        }
        if program.is_relative() && !stays_inside(program) {
            return Err(format!(
                "{} is outside the plugin's folder",
                program.display()
            ));
        }
        // A bare name is looked up in the agent's own PATH.
        if program.components().count() > 1 {
            let (file, found) = trusted(&folder.join(&*program))?;
            if found.mode() & 0o111 == 0 {
                return Err(format!("{} is not executable", program.display()));
            }
            if program.is_absolute() && found.uid() != 0 {
                return Err(format!(
                    "{} is outside the plugin's folder, so a change to it would go unseen: name a tool without its folder, or run it from a script in the plugin",
                    program.display()
                ));
            }
            // Some programs, such as BusyBox, go by the name of the link.
            name = Some(std::mem::replace(program, file));
        }
        // Where it leads, not what it is called: a link to a shell is a shell.
        let own = program.starts_with(&folder);
        // A script given to an interpreter runs just the same.
        for argument in &mut run[1..] {
            let covered = argument.is_relative() && stays_inside(argument);
            // To the plugin's own program a file elsewhere is something to read.
            if !folder.join(&*argument).is_file() || own && !covered {
                continue;
            }
            let (file, found) = trusted(&folder.join(&*argument))?;
            if !covered && found.uid() != 0 {
                return Err(format!(
                    "{} is outside the plugin's folder, so a change to it would go unseen",
                    argument.display()
                ));
            }
            *argument = file;
        }
        if manifest
            .every_s
            .is_some_and(|s| !(10..=31_536_000).contains(&s))
        {
            return Err("plugin.json: every_s must be 10 or more, up to a year".into());
        }
        if manifest.timeout_s.is_some_and(|s| !(1..=600).contains(&s)) {
            return Err("plugin.json: timeout_s must be from 1 to 600".into());
        }
        let timeout = manifest.timeout_s.map(Duration::from_secs);
        let says = Self {
            run,
            name,
            folder: Some(folder),
            every: manifest.every_s.map(Duration::from_secs),
            timeout: timeout.unwrap_or(DEFAULT_TIMEOUT),
            digest: Some(digest.to_owned()),
        };
        Ok(Parts {
            says: Some(says),
            run: command,
            unknown,
            about,
            settings,
            values,
            sync: None,
            choice: None,
            machine: None,
            scripts,
        })
    }

    fn keep_running(&self, stop: &Stop, mut say: impl FnMut(Result<Document, String>)) {
        let mut wait = RESTART;
        while !stop.is_set() {
            let next = match self.every {
                Some(every) => {
                    let said = Process::start(self).and_then(|p| p.finish(self.timeout, stop));
                    say(said.and_then(|text| document::parse(&text)));
                    every
                }
                None => {
                    let ended = Process::start(self).and_then(|process| {
                        process.follow(stop, |said| {
                            if said.is_ok() {
                                wait = RESTART;
                            }
                            say(said);
                        })
                    });
                    say(Err(ended.err().unwrap_or_else(|| "it stopped".into())));
                    let next = wait;
                    wait = (wait * 2).min(LONGEST_RESTART);
                    next
                }
            };
            stop.sleep(next);
        }
    }
}

/// A plugin's process, at the head of a group that ends with it.
struct Process {
    child: Child,
    messages: JoinHandle<String>,
}

impl Process {
    fn start(plugin: &Plugin) -> Result<Self, String> {
        // Looked at again each time: the folder is only followed every few
        // seconds, and a plugin can wait a day between runs.
        if let (Some(folder), Some(digest)) = (&plugin.folder, &plugin.digest) {
            trusted(folder)?;
            if fingerprint(folder)? != *digest {
                return Err("its files have changed".into());
            }
        }
        let mut command = Command::new(&plugin.run[0]);
        command
            .args(&plugin.run[1..])
            .stdin(Stdio::null())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .process_group(0);
        if let Some(name) = &plugin.name {
            command.arg0(name);
        }
        if let Some(folder) = &plugin.folder {
            command.current_dir(folder);
        }
        let mut child = command
            .spawn()
            .map_err(|e| format!("could not run {}: {e}", plugin.run[0].display()))?;
        let stderr = child.stderr.take().expect("piped");
        let messages = std::thread::spawn(move || {
            // Read to the end, so a talkative plugin never waits on the pipe.
            let mut last = String::new();
            let mut reader = BufReader::new(stderr);
            let mut line = Vec::new();
            while matches!(reader.by_ref().take(4096).read_until(b'\n', &mut line), Ok(n) if n > 0)
            {
                let text = String::from_utf8_lossy(&line);
                if !text.trim().is_empty() {
                    last = text.trim().chars().take(200).collect();
                }
                line.clear();
            }
            last
        });
        Ok(Self { child, messages })
    }

    /// Ends the plugin and what it started.
    fn kill(&mut self) {
        if let Some(group) = rustix::process::Pid::from_raw(self.child.id() as i32) {
            let _ = rustix::process::kill_process_group(group, rustix::process::Signal::KILL);
        }
        let _ = self.child.wait();
    }

    /// Why it ended, with the last it wrote to stderr.
    fn ending(self, status: std::process::ExitStatus) -> String {
        // What it started may have left its group and still hold the pipe.
        for _ in 0..20 {
            if self.messages.is_finished() {
                break;
            }
            std::thread::sleep(POLL);
        }
        let last = if self.messages.is_finished() {
            self.messages.join().unwrap_or_default()
        } else {
            String::new()
        };
        // What it said tells its owner more than the number it ended with.
        if last.is_empty() {
            status.to_string()
        } else {
            last
        }
    }

    /// All it prints, once it exits.
    fn finish(mut self, timeout: Duration, stop: &Stop) -> Result<Vec<u8>, String> {
        let stdout = self.child.stdout.take().expect("piped");
        let (send, output) = mpsc::channel();
        std::thread::spawn(move || {
            let mut text = Vec::new();
            let read = stdout.take(MAX_BYTES as u64 + 1).read_to_end(&mut text);
            let _ = send.send(read.map(|_| text));
        });
        let deadline = Instant::now() + timeout;
        let status = loop {
            match self.child.try_wait() {
                Ok(Some(status)) => break status,
                Ok(None) if stop.is_set() => {
                    self.kill();
                    return Err("stopped".into());
                }
                Ok(None) if Instant::now() < deadline => std::thread::sleep(POLL),
                Ok(None) => {
                    self.kill();
                    return Err(format!("still running after {} s", timeout.as_secs()));
                }
                Err(e) => return Err(format!("lost it: {e}")),
            }
        };
        // Something it left running could hold the pipes open.
        let text = output.recv_timeout(Duration::from_secs(1));
        self.kill();
        if !status.success() {
            return Err(self.ending(status));
        }
        match text {
            Ok(Ok(text)) if text.len() <= MAX_BYTES => Ok(text),
            Ok(Ok(_)) => Err(format!("printed more than {MAX_BYTES} bytes")),
            Ok(Err(e)) => Err(format!("could not read what it printed: {e}")),
            Err(_) => Err("left something running that holds its output open".into()),
        }
    }

    /// Each line it prints, until it ends.
    fn follow(
        self,
        stop: &Stop,
        mut say: impl FnMut(Result<Document, String>),
    ) -> Result<(), String> {
        self.lines(stop, |line| say(document::parse(&line)))
    }

    fn lines(mut self, stop: &Stop, mut say: impl FnMut(Vec<u8>)) -> Result<(), String> {
        let mut stdout = BufReader::new(self.child.stdout.take().expect("piped"));
        // A plugin that prints faster than it is read waits, rather than filling
        // the agent's memory.
        let (send, lines) = mpsc::sync_channel(16);
        std::thread::spawn(move || {
            loop {
                let mut line = Vec::new();
                let most = MAX_BYTES as u64 + 1;
                match stdout.by_ref().take(most).read_until(b'\n', &mut line) {
                    Ok(n) if n > 0 && send.send(line).is_ok() => {}
                    _ => return,
                }
            }
        });
        loop {
            if stop.is_set() {
                self.kill();
                return Err("stopped".into());
            }
            match lines.recv_timeout(POLL * 5) {
                Ok(line) if line.len() > MAX_BYTES => {
                    self.kill();
                    return Err(format!("printed a line of more than {MAX_BYTES} bytes"));
                }
                Ok(line) => say(line),
                Err(RecvTimeoutError::Timeout) => {}
                Err(RecvTimeoutError::Disconnected) => break,
            }
        }
        // Its output is closed, so it has nothing more to say.
        std::thread::sleep(POLL);
        let status = self.child.try_wait().ok().flatten();
        self.kill();
        Err(match status {
            Some(status) => self.ending(status),
            None => "closed its output".into(),
        })
    }
}

fn first_said(plugin: &Plugin) -> Result<Vec<u8>, String> {
    let stop = Stop::default();
    if plugin.every.is_some() {
        return Process::start(plugin)?.finish(plugin.timeout, &stop);
    }
    let (send, first) = mpsc::channel();
    std::thread::scope(|scope| {
        let (stop, timeout) = (&stop, plugin.timeout);
        let process = Process::start(plugin)?;
        let following = scope.spawn(move || process.lines(stop, |line| drop(send.send(line))));
        let said = first.recv_timeout(timeout);
        stop.set();
        let ended = following.join().unwrap_or(Ok(()));
        said.map_err(|_| ended.err().unwrap_or_default())
    })
}

/// `--check-plugin`: runs the plugin in `folder` as the agent would, and
/// prints the first it says.
pub fn check(folder: &Path, given: &[String]) -> anyhow::Result<()> {
    let folder = std::fs::canonicalize(folder)?;
    let id = folder.file_name().unwrap_or_default().to_string_lossy();
    let mut set = Values::new();
    for given in given {
        let (name, value) = given
            .split_once('=')
            .with_context(|| format!("{given}: a setting is given as name=value"))?;
        settings::check_value(value).map_err(anyhow::Error::msg)?;
        set.insert(name.to_owned(), value.to_owned());
    }
    let parts = check_name(&id)
        .and_then(|()| fingerprint(&folder))
        .and_then(|digest| Plugin::load(&folder, &digest, &set))
        .map_err(|problem| anyhow::anyhow!("{id}: {problem}"))?;
    anyhow::ensure!(
        parts.unknown.is_empty(),
        "{id}: plugin.json: unknown fields {}",
        parts.unknown.join(", ")
    );
    for name in set.keys() {
        let setting = parts.settings.iter().find(|setting| setting.name == *name);
        let setting = setting.with_context(|| format!("{id} has no setting {name}"))?;
        setting.allows(&set[name]).map_err(anyhow::Error::msg)?;
    }
    let missing = settings::missing(&parts.settings, &parts.values);
    anyhow::ensure!(
        missing.is_empty(),
        "{id}: needs a value for {}: give it after the folder, as name=value",
        missing.join(", ")
    );
    if let Some(sync) = &parts.sync {
        println!("ok: {id}: sync is well formed; it was not run");
        println!("{}", serde_json::to_string_pretty(sync)?);
    }
    if let Some(choice) = &parts.choice {
        println!("ok: {id}: choice is well formed; it was not run");
        println!("{}", serde_json::to_string_pretty(choice)?);
    }
    let Some(plugin) = parts.says else {
        return Ok(());
    };
    let said = first_said(&plugin).and_then(|text| document::parse_strictly(&text));
    match said {
        Ok(document) => {
            println!("ok: {id}");
            println!("{}", serde_json::to_string_pretty(&document)?);
            Ok(())
        }
        Err(problem) => anyhow::bail!("{id}: {problem}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    /// A plugin of a shell script, in a folder of its own under `dir`.
    fn plugin(dir: &Path, id: &str, manifest: &str, script: &str) -> PathBuf {
        let folder = dir.join(id);
        std::fs::create_dir(&folder).unwrap();
        std::fs::set_permissions(&folder, PermissionsExt::from_mode(0o755)).unwrap();
        for (name, text, mode) in [("plugin.json", manifest, 0o644), ("run", script, 0o755)] {
            std::fs::write(folder.join(name), text).unwrap();
            std::fs::set_permissions(folder.join(name), PermissionsExt::from_mode(mode)).unwrap();
        }
        folder
    }

    const ONCE: &str = r#"{"version":1,"run":["./run"],"every_s":60,"timeout_s":1}"#;
    const STAYS: &str = r#"{"version":1,"run":["./run"]}"#;

    fn load(folder: &Path) -> Result<Plugin, String> {
        Ok(Plugin::load(folder, &fingerprint(folder)?, &Values::new())?
            .says
            .unwrap())
    }

    fn finish(folder: &Path) -> Result<Vec<u8>, String> {
        let plugin = load(folder)?;
        Process::start(&plugin)?.finish(plugin.timeout, &Stop::default())
    }

    #[test]
    fn a_scheduled_plugin_says_why_it_failed() {
        let dir = tempfile::tempdir().unwrap();
        let ok = plugin(dir.path(), "ok", ONCE, "#!/bin/sh\npwd\n");
        let printed = String::from_utf8(finish(&ok).unwrap()).unwrap();
        assert!(printed.trim().ends_with("/ok"), "{printed}");
        let fails = plugin(
            dir.path(),
            "fails",
            ONCE,
            "#!/bin/sh\necho no disk >&2\nexit 3\n",
        );
        let problem = finish(&fails).unwrap_err();
        assert_eq!(problem, "no disk");
    }

    #[test]
    fn a_phone_gets_only_the_choices_turned_on() {
        let dir = tempfile::tempdir().unwrap();
        let (folder, approvals) = (dir.path().join("plugins"), dir.path().join("on.json"));
        std::fs::create_dir(&folder).unwrap();
        let country = r#"{"version":1,"choice":{"title":"Country","list":["l"],
            "set":["s","{subject}","{option}"]}}"#;
        let edited = plugin(&folder, "country", country, "");
        plugin(&folder, "waits", country, "");
        plugin(&folder, "says", ONCE, "#!/bin/sh\n");
        let sent = || {
            let sent = choices(&folder, &approvals).unwrap();
            let sent: Vec<serde_json::Value> = serde_json::from_slice(&sent).unwrap();
            sent.iter().map(|p| p["id"].to_string()).collect::<Vec<_>>()
        };
        assert!(sent().is_empty());
        for id in ["country", "says"] {
            let digest = fingerprint(&folder.join(id)).unwrap();
            turn_on(id, Some(&digest), &folder, &approvals).unwrap();
        }
        assert_eq!(sent(), ["\"country\""]);
        std::fs::write(edited.join("run"), "echo edited").unwrap();
        assert!(sent().is_empty());
    }

    #[test]
    fn a_slow_plugin_ends_with_what_it_started() {
        let dir = tempfile::tempdir().unwrap();
        let script = "#!/bin/sh\nsleep 30 &\necho $! > child\nwait\n";
        let slow = plugin(dir.path(), "slow", ONCE, script);
        assert!(finish(&slow).unwrap_err().contains("after 1 s"));
        let child = std::fs::read_to_string(slow.join("child")).unwrap();
        let child = rustix::process::Pid::from_raw(child.trim().parse().unwrap()).unwrap();
        let gone = (0..40).any(|_| {
            std::thread::sleep(POLL);
            rustix::process::test_kill_process(child).is_err()
        });
        assert!(gone);
    }

    #[test]
    fn a_plugin_that_stays_says_each_line_and_its_end() {
        let dir = tempfile::tempdir().unwrap();
        let line = r#"{"version":1,"max_age_s":9,"revision":{"rev":"abcdef1"}}"#;
        let script = format!("#!/bin/sh\necho '{line}'\necho nonsense\necho bye >&2\n");
        let folder = plugin(dir.path(), "stays", STAYS, &script);
        let mut said = Vec::new();
        let process = Process::start(&load(&folder).unwrap()).unwrap();
        let ended = process.follow(&Stop::default(), |s| said.push(s.is_ok()));
        assert_eq!(said, [true, false]);
        assert!(ended.unwrap_err().starts_with("bye"));
    }

    #[test]
    fn a_plugin_others_can_change_does_not_run() {
        let dir = tempfile::tempdir().unwrap();
        let folder = plugin(dir.path(), "open", ONCE, "#!/bin/sh\n");
        std::fs::set_permissions(folder.join("run"), PermissionsExt::from_mode(0o777)).unwrap();
        assert!(finish(&folder).unwrap_err().contains("other users"));

        let script = r#"{"version":1,"run":["/bin/sh","run"],"every_s":60}"#;
        std::fs::write(folder.join("plugin.json"), script).unwrap();
        assert!(finish(&folder).unwrap_err().contains("other users"));

        let parent = dir.path().join("shared");
        std::fs::create_dir(&parent).unwrap();
        let inside = plugin(&parent, "inside", ONCE, "#!/bin/sh\n");
        assert!(finish(&inside).is_ok());
        let link = dir.path().join("link");
        std::os::unix::fs::symlink(&inside, &link).unwrap();
        assert_eq!(
            load(&link).unwrap().run[0],
            std::fs::canonicalize(inside.join("run")).unwrap()
        );
        std::fs::set_permissions(&parent, PermissionsExt::from_mode(0o777)).unwrap();
        assert!(finish(&link).is_err());
        assert!(finish(&inside).unwrap_err().contains("other users"));
    }

    #[test]
    fn nix_answers_first_and_a_failure_keeps_the_commit() {
        let (plugins, shared) = (Plugins::default(), Shared::new());
        let commit = |rev: &str| {
            let text = format!(r#"{{"version":1,"max_age_s":30,"revision":{{"rev":"{rev}"}}}}"#);
            document::parse(text.as_bytes())
        };
        let runs = || shared.status().probes.revision;
        plugins.record("ansible", commit("aaaaaaa"), &shared);
        assert_eq!(runs().value.unwrap().rev, "aaaaaaa");
        plugins.record(COMMIT, commit("bbbbbbb"), &shared);
        plugins.record(COMMIT, Err("boom".into()), &shared);
        assert_eq!(runs().value.unwrap().rev, "bbbbbbb");
        assert_eq!(
            (runs().every_s, runs().error),
            (10, Some("the plugin that reads the commit failed".into()))
        );
        assert_eq!(plugins.readings()[0].problem.as_deref(), Some("boom"));
        // What a sync left says less than a plugin that looked.
        let left =
            r#"{"version":1,"max_age_s":30,"revision":{"rev":"ccccccc","source":"deployed"}}"#;
        plugins.record(COMMIT, document::parse(left.as_bytes()), &shared);
        assert_eq!(runs().value.unwrap().rev, "aaaaaaa");
        plugins.record("ansible", Err("lost".into()), &shared);
        assert_eq!(plugins.readings()[0].problem.as_deref(), Some("lost"));
    }

    #[test]
    fn a_plugin_waits_to_be_turned_on_and_again_when_it_changes() {
        let dir = tempfile::tempdir().unwrap();
        let (folder, file) = (dir.path().join("plugins"), dir.path().join("state.json"));
        std::fs::create_dir(&folder).unwrap();
        let row = r#"{"version":1,"max_age_s":60,"rows":[{"label":"a","value":"b"}]}"#;
        let script = format!("#!/bin/sh\ntouch ../../ran\necho '{row}'\n");
        let mine = plugin(&folder, "mine", ONCE, &script);
        // The agent's own would be this test's program.
        turn_off(COMMIT, &file).unwrap();
        let running = Plugins::start(folder.clone(), file.clone(), Shared::new()).unwrap();
        let plugins = &running.plugins;
        let until = |done: &dyn Fn() -> bool| {
            (0..300).any(|_| {
                std::thread::sleep(POLL);
                done()
            })
        };
        let ran = dir.path().join("ran");
        assert!(until(&|| plugins.list().len() == 2));
        std::thread::sleep(POLL * 10);
        assert!(!plugins.list()[1].on && !ran.exists());

        assert!(turn_on("mine", Some("other files"), &folder, &file).is_err());
        assert!(turn_on("mine", None, &folder, &file).is_err());
        let print = fingerprint(&mine).unwrap();
        turn_on("mine", Some(&print), &folder, &file).unwrap();
        assert!(until(&|| plugins.readings().len() == 1) && ran.exists());

        std::fs::write(mine.join("run"), script.replace("\"b\"", "\"c\"")).unwrap();
        assert!(until(&|| plugins.list()[1].changed));
        assert!(!plugins.list()[1].on && until(&|| plugins.readings().is_empty()));
    }

    #[test]
    fn a_plugin_changed_between_runs_does_not_run() {
        let dir = tempfile::tempdir().unwrap();
        let folder = plugin(dir.path(), "mine", ONCE, "#!/bin/sh\n");
        let loaded = load(&folder).unwrap();
        std::fs::write(folder.join("helper"), "new").unwrap();
        assert!(Process::start(&loaded).err().unwrap().contains("changed"));
    }

    #[test]
    fn a_plugins_own_files_are_in_its_folder() {
        let dir = tempfile::tempdir().unwrap();
        let script = dir.path().join("script");
        std::fs::write(&script, "#!/bin/sh\n").unwrap();
        std::fs::set_permissions(&script, PermissionsExt::from_mode(0o755)).unwrap();
        let elsewhere = script.display();
        let outside = [
            r#"["./../script"]"#.to_owned(),
            r#"["../script"]"#.to_owned(),
            r#"["/bin/sh","../script"]"#.to_owned(),
            format!(r#"["/bin/sh","{elsewhere}"]"#),
            format!(r#"["{elsewhere}"]"#),
        ];
        for (index, run) in outside.iter().enumerate() {
            let manifest = format!(r#"{{"version":1,"run":{run},"every_s":60}}"#);
            let folder = plugin(dir.path(), &format!("p{index}"), &manifest, "");
            assert!(finish(&folder).unwrap_err().contains("outside"), "{run}");
        }
        // A shell by another name is no program of the plugin's.
        let manifest = format!(r#"{{"version":1,"run":["./tool","{elsewhere}"],"every_s":60}}"#);
        let folder = plugin(dir.path(), "disguised", &manifest, "");
        std::os::unix::fs::symlink("/bin/sh", folder.join("tool")).unwrap();
        assert!(finish(&folder).unwrap_err().contains("outside"));

        let manifest = r#"{"version":1,"run":["./run","a\u001b[2Kb"],"every_s":60}"#;
        let folder = plugin(dir.path(), "hiding", manifest, "");
        assert!(finish(&folder).unwrap_err().contains("does not show"));
        assert_eq!(
            shown(&["a b".into(), "-c".into(), "".into()]),
            r#""a b" -c """#
        );

        for word in [
            "a\u{2028}b",
            "\u{200b}",
            "a\u{ad}",
            "\u{202e}x",
            "a\u{a0}b",
            "\u{3164}",
            "\u{e0041}",
        ] {
            assert!(hides(word), "{word:?}");
        }
        for word in ["it's \"{a: .b}\" \\n", "Zoë's Mac", "日本", "🇩🇪"] {
            assert!(!hides(word), "{word:?}");
        }

        // Data for the plugin's own program may be anywhere.
        let manifest = format!(r#"{{"version":1,"run":["./run","{elsewhere}"],"every_s":60}}"#);
        let folder = plugin(dir.path(), "reads", &manifest, "#!/bin/sh\n");
        assert!(finish(&folder).is_ok());
    }

    fn has_ended(pid: &Path) -> bool {
        let pid = std::fs::read_to_string(pid).unwrap();
        let pid = rustix::process::Pid::from_raw(pid.trim().parse().unwrap()).unwrap();
        rustix::process::test_kill_process(pid).is_err()
    }

    #[test]
    fn a_plugin_that_never_stops_printing_can_be_stopped() {
        let dir = tempfile::tempdir().unwrap();
        let line = r#"{"version":1,"max_age_s":9}"#;
        let script = format!("#!/bin/sh\necho $$ > ../pid\nwhile :; do echo '{line}'; done\n");
        let folder = plugin(dir.path(), "chatty", STAYS, &script);
        let process = Process::start(&load(&folder).unwrap()).unwrap();
        let (stop, mut said) = (Stop::default(), 0);
        let started = Instant::now();
        let ended = process.follow(&stop, |_| {
            said += 1;
            if said == 100 {
                stop.set();
            }
        });
        assert_eq!(ended.unwrap_err(), "stopped");
        assert!(started.elapsed() < Duration::from_secs(5));
        assert!(has_ended(&dir.path().join("pid")));
    }

    #[test]
    fn plugins_end_with_the_agent() {
        let dir = tempfile::tempdir().unwrap();
        let (folder, file) = (dir.path().join("plugins"), dir.path().join("state.json"));
        std::fs::create_dir(&folder).unwrap();
        let script = "#!/bin/sh\necho $$ > ../../pid\nexec sleep 60\n";
        let quiet = plugin(&folder, "quiet", STAYS, script);
        turn_off(COMMIT, &file).unwrap();
        turn_on("quiet", Some(&fingerprint(&quiet).unwrap()), &folder, &file).unwrap();
        let running = Plugins::start(folder, file, Shared::new()).unwrap();
        let pid = dir.path().join("pid");
        assert!((0..100).any(|_| {
            std::thread::sleep(POLL);
            std::fs::read_to_string(&pid).is_ok_and(|pid| pid.ends_with('\n'))
        }));
        running.end();
        assert!(has_ended(&pid));
    }

    #[test]
    fn a_failed_run_keeps_the_rows_of_the_last() {
        let (plugins, shared) = (Plugins::default(), Shared::new());
        let row = r#"{"version":1,"max_age_s":60,"rows":[{"label":"a","value":"b"}]}"#;
        plugins.record("mine", document::parse(row.as_bytes()), &shared);
        plugins.record("mine", Err("no network".into()), &shared);
        let shown = &plugins.readings()[0];
        assert!(shown.rows.len() == 1 && shown.problem.is_none());
    }

    #[test]
    fn untouched_files_are_not_read_again_and_touched_ones_are() {
        let dir = tempfile::tempdir().unwrap();
        let mine = plugin(dir.path(), "mine", ONCE, "#!/bin/sh\n");
        let mut seen = Seen::default();
        let approvals = Approvals::default();
        let first = find(dir.path(), &approvals, &mut seen)["mine"].clone();
        let folder = dir.path().join("mine");
        // Told from a fresh look by a mark put on what was kept.
        seen.0.get_mut(&folder).unwrap().2.digest = Some("kept".into());
        assert_eq!(
            find(dir.path(), &approvals, &mut seen)["mine"]
                .digest
                .as_deref(),
            Some("kept")
        );
        std::fs::write(mine.join("run"), "#!/bin/sh\n\n").unwrap();
        let edited = find(dir.path(), &approvals, &mut seen)["mine"].clone();
        assert!(edited.digest.is_some() && edited.digest != first.digest);
        assert_ne!(edited.digest.as_deref(), Some("kept"));
    }

    #[test]
    fn what_a_later_agent_knows_is_left_out_and_named() {
        let dir = tempfile::tempdir().unwrap();
        let manifest = r#"{"version":1,"run":["./run"],"every_s":60,"chart":{}}"#;
        let folder = plugin(dir.path(), "later", manifest, "#!/bin/sh\n");
        let found = Found::read(&folder, &Values::new());
        assert!(found.info("later").problem.unwrap().contains("chart"));
        assert!(found.parts.unwrap().says.is_some());
        assert!(check(&folder, &[]).is_err());

        let both = r#"{"version":1,"run":["./run"],"sync":{"apply":[["a"]]}}"#;
        let folder = plugin(dir.path(), "both", both, "#!/bin/sh\n");
        assert!(
            Found::read(&folder, &Values::new())
                .parts
                .unwrap_err()
                .contains("two plugins")
        );
    }

    #[test]
    fn a_plugin_presents_itself_in_plain_words() {
        let dir = tempfile::tempdir().unwrap();
        for (id, title, fine) in [("a", "Certificates", true), ("b", "a\\u202eb", false)] {
            let manifest = format!(
                r#"{{"version":1,"run":["./run"],"every_s":60,"title":"{title}","icon":"lock"}}"#
            );
            let folder = plugin(dir.path(), id, &manifest, "#!/bin/sh\n");
            let found = Plugin::load(&folder, "", &Values::new());
            assert_eq!(found.is_ok_and(|parts| parts.unknown.is_empty()), fine);
        }
    }

    #[test]
    fn a_setting_changes_without_asking_again() {
        let dir = tempfile::tempdir().unwrap();
        let (folder, file) = (dir.path().join("plugins"), dir.path().join("state.json"));
        std::fs::create_dir(&folder).unwrap();
        let manifest = r#"{"version":1,"run":["./run","{settings.host}"],"every_s":60,
            "settings":[{"name":"host","label":"Host"}]}"#;
        let mine = plugin(&folder, "mine", manifest, "#!/bin/sh\necho \"$1\"\n");
        turn_on("mine", Some(&fingerprint(&mine).unwrap()), &folder, &file).unwrap();
        let mut seen = Seen::default();
        let mut look = || find(&folder, &Approvals::read(&file), &mut seen)["mine"].clone();
        assert!(look().waits().unwrap().contains("Host"));

        assert!(set("mine", "hots", Some("a"), &folder, &file).is_err());
        assert!(set("mine", "host", Some("-a"), &folder, &file).is_err());
        set("mine", "host", Some("a b; c"), &folder, &file).unwrap();
        let found = look();
        assert!(found.on && !found.changed && found.waits().is_none());
        let says = found.parts.unwrap().says.unwrap();
        let printed = Process::start(&says)
            .unwrap()
            .finish(says.timeout, &Stop::default());
        assert_eq!(printed.unwrap(), b"a b; c\n");

        set("mine", "host", None, &folder, &file).unwrap();
        assert!(look().waits().is_some());
        assert!(check(&mine, &["host=x".into(), "other=y".into()]).is_err());
    }

    #[test]
    fn only_a_plugin_that_runs_here_can_ask_for_a_folder() {
        let dir = tempfile::tempdir().unwrap();
        let manifest = r#"{"version":1,"sync":{"apply":[["a","{settings.at}"]]},
            "settings":[{"name":"at","label":"At","kind":"folder"}]}"#;
        let folder = plugin(dir.path(), "mine", manifest, "");
        let problem = Plugin::load(&folder, "", &Values::new()).unwrap_err();
        assert!(problem.contains("only run"), "{problem}");
    }

    #[test]
    fn a_setting_cannot_bring_in_a_script_from_elsewhere() {
        let dir = tempfile::tempdir().unwrap();
        let script = dir.path().join("script");
        std::fs::write(&script, "#!/bin/sh\n").unwrap();
        std::fs::set_permissions(&script, PermissionsExt::from_mode(0o644)).unwrap();
        let manifest = r#"{"version":1,"run":["/bin/sh","{settings.script}"],"every_s":60,
            "settings":[{"name":"script","label":"Script"}]}"#;
        let folder = plugin(dir.path(), "mine", manifest, "");
        let set = Values::from([("script".into(), script.display().to_string())]);
        let problem = Plugin::load(&folder, "", &set).unwrap_err();
        assert!(problem.contains("outside"), "{problem}");
    }

    #[test]
    fn a_plugin_that_only_syncs_runs_nothing_here() {
        let dir = tempfile::tempdir().unwrap();
        let manifest = r#"{"version":1,"sync":{"apply":[["./run","{repo}"]]}}"#;
        let folder = plugin(dir.path(), "dots", manifest, "echo hi\n");
        let parts = Plugin::load(&folder, "", &Values::new()).unwrap();
        assert!(parts.says.is_none());
        assert_eq!(parts.scripts["./run"], "echo hi\n");
    }

    #[test]
    fn menageries_own_names_are_taken() {
        let dir = tempfile::tempdir().unwrap();
        plugin(dir.path(), "nixos", ONCE, "#!/bin/sh\n");
        plugin(dir.path(), COMMIT, ONCE, "#!/bin/sh\n");
        let found = find(dir.path(), &Approvals::default(), &mut Seen::default());
        assert!(found["nixos"].parts.is_err());
        assert!(found[COMMIT].built_in && found[COMMIT].on);
    }
}
