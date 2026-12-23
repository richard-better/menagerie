//! Plugins: programs the agent runs, each in a process of its own, for rows to
//! show and for the commit the machine runs. What the agent knows of Nix is
//! itself one (`--plugin nix`), under the same rules as the owner's.
//!
//! The owner's are folders in `~/.config/menagerie/plugins`, each with a
//! `plugin.json`. One with `every_s` runs on that schedule, prints a document
//! and exits. One without stays running and prints a document a line whenever
//! it has news. Nothing a request says starts or changes a plugin: the Mac app
//! turns one off through a file on the same machine, `off_file`.

use std::collections::{BTreeMap, BTreeSet};
use std::io::{BufRead, BufReader, Read};
use std::os::unix::fs::MetadataExt;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{self, RecvTimeoutError};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant, SystemTime};

use menagerie_protocol::{CustomReading, PluginInfo, Probe, Revision};
use serde::Deserialize;

use crate::document::{self, Document};
use crate::snapshot::{Shared, now_ms};

/// The agent's own plugin for nix-darwin, NixOS and Home Manager.
const NIX: &str = "nix";
const MAX_PLUGINS: usize = 32;
const MAX_BYTES: usize = 64 * 1024;
const DEFAULT_TIMEOUT: Duration = Duration::from_secs(30);
const RESCAN: Duration = Duration::from_secs(5);
const POLL: Duration = Duration::from_millis(50);
/// How long a plugin that stopped waits to run again, doubling to the longest.
const RESTART: Duration = Duration::from_secs(5);
const LONGEST_RESTART: Duration = Duration::from_secs(300);

#[derive(Debug, Clone, PartialEq, Deserialize)]
#[serde(deny_unknown_fields)]
struct Manifest {
    #[serde(rename = "version")]
    _version: u32,
    /// The program and its arguments. `./x` is in the plugin's folder.
    run: Vec<String>,
    every_s: Option<u64>,
    timeout_s: Option<u64>,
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
    changed: Option<SystemTime>,
}

/// The last a plugin said. A failure keeps the document before it.
#[derive(Default)]
struct Output {
    document: Option<Document>,
    at: Option<(SystemTime, i64)>,
    error: Option<String>,
}

#[derive(Clone, Default)]
pub struct Plugins(Arc<Mutex<State>>);

#[derive(Default)]
struct State {
    outputs: BTreeMap<String, Output>,
    /// Every plugin there is, with those turned off.
    found: BTreeMap<String, Result<Plugin, String>>,
    off: BTreeSet<String>,
}

/// The names of the plugins turned off, as a JSON list, written by the Mac app.
pub fn off_file() -> PathBuf {
    crate::state::folder().join("plugins-off.json")
}

fn turned_off(file: &Path) -> BTreeSet<String> {
    let text = std::fs::read(file).unwrap_or_default();
    serde_json::from_slice(&text).unwrap_or_default()
}

pub fn folder() -> PathBuf {
    let set = |name| std::env::var_os(name).filter(|v| !v.is_empty());
    set("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(set("HOME").unwrap_or_default()).join(".config"))
        .join("menagerie/plugins")
}

impl Plugins {
    /// Starts the plugins and keeps up with their folder.
    pub fn start(folder: PathBuf, off: PathBuf, shared: Shared) -> std::io::Result<Self> {
        let plugins = Self::default();
        let kept = plugins.clone();
        std::thread::Builder::new()
            .name("plugins".into())
            .spawn(move || kept.supervise(&folder, &off, &shared))?;
        Ok(plugins)
    }

    /// Waits for the machine's commit, so that the first request has it.
    pub fn settle(&self, longest: Duration) {
        let deadline = Instant::now() + longest;
        while Instant::now() < deadline {
            {
                let state = self.0.lock().unwrap();
                if state.outputs.contains_key(NIX) || state.off.contains(NIX) {
                    return;
                }
            }
            std::thread::sleep(POLL);
        }
    }

    fn supervise(&self, folder: &Path, off: &Path, shared: &Shared) {
        let mut running: BTreeMap<String, (Result<Plugin, String>, Arc<AtomicBool>)> =
            BTreeMap::new();
        loop {
            let mut found = find(folder);
            let off = turned_off(off);
            {
                let mut state = self.0.lock().unwrap();
                state.found = found.clone();
                state.off = off.clone();
            }
            found.retain(|id, _| !off.contains(id));
            running.retain(|id, (plugin, stop)| {
                let same = found.get(id) == Some(plugin);
                if !same {
                    stop.store(true, Ordering::Relaxed);
                    self.0.lock().unwrap().outputs.remove(id);
                    shared.set_revision(self.revision());
                }
                same
            });
            for (id, plugin) in found {
                if running.contains_key(&id) {
                    continue;
                }
                let stop = Arc::new(AtomicBool::new(false));
                match &plugin {
                    Err(problem) => self.record(&id, Err(problem.clone()), &stop, shared),
                    Ok(plugin) => {
                        let (all, plugin, stop) = (self.clone(), plugin.clone(), stop.clone());
                        let (name, shared) = (id.clone(), shared.clone());
                        std::thread::spawn(move || {
                            plugin.keep_running(&stop, |said| {
                                all.record(&name, said, &stop, &shared);
                            });
                        });
                    }
                }
                running.insert(id, (plugin, stop));
            }
            std::thread::sleep(RESCAN);
        }
    }

    fn record(&self, id: &str, said: Result<Document, String>, stop: &AtomicBool, shared: &Shared) {
        {
            let mut state = self.0.lock().unwrap();
            // One removed or replaced has nothing more to say.
            if stop.load(Ordering::Relaxed) {
                return;
            }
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

    /// The commit the machine runs: Nix's answer, which is what a sync there
    /// rebuilds, else the first plugin's that has one.
    fn revision(&self) -> Probe<Revision> {
        let state = self.0.lock().unwrap();
        let outputs = &state.outputs;
        let says = |output: &&Output| {
            let document = output.document.as_ref();
            document.is_some_and(|d| d.revision.is_some())
        };
        let nix = outputs.get(NIX);
        let Some(output) = nix
            .filter(says)
            .or_else(|| outputs.values().find(says))
            .or(nix)
        else {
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

    /// The rows for `/readings`, and what is wrong with a plugin of the owner's.
    pub fn readings(&self) -> Vec<CustomReading> {
        let state = self.0.lock().unwrap();
        let outputs = &state.outputs;
        let shown = outputs.iter().filter_map(|(id, output)| {
            let document = output.document.as_ref();
            let rows = document.map(|d| d.rows.clone()).unwrap_or_default();
            let problem = output.error.clone();
            if rows.is_empty() && problem.is_none() {
                return None;
            }
            let age = output.at.and_then(|(at, _)| at.elapsed().ok());
            Some(CustomReading {
                id: id.clone(),
                age_ms: age.unwrap_or_default().as_millis() as u64,
                max_age_s: document.map_or(0, |d| d.max_age_s),
                rows: if problem.is_none() { rows } else { Vec::new() },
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
        let info = |(id, plugin): (&String, &Result<Plugin, String>)| {
            let output = state.outputs.get(id);
            let plugin = plugin.as_ref();
            let age = output.and_then(|o| o.at?.0.elapsed().ok());
            PluginInfo {
                id: id.clone(),
                built_in: plugin.is_ok_and(|p| p.folder.is_none()),
                on: !state.off.contains(id),
                every_s: plugin.ok().and_then(|p| p.every).map(|e| e.as_secs()),
                age_ms: age.map(|age| age.as_millis() as u64),
                problem: output
                    .and_then(|o| o.error.clone())
                    .or_else(|| plugin.err().cloned()),
            }
        };
        state.found.iter().map(info).collect()
    }
}

/// The plugins there are: the agent's own, and the folder's, one of which can
/// take the place of the agent's by its name.
fn find(folder: &Path) -> BTreeMap<String, Result<Plugin, String>> {
    let mut found = BTreeMap::new();
    let mut ids: Vec<String> = std::fs::read_dir(folder)
        .into_iter()
        .flatten()
        .flatten()
        .filter(|entry| entry.path().is_dir())
        .map(|entry| entry.file_name().to_string_lossy().into_owned())
        .filter(|id| !id.starts_with('.'))
        .collect();
    ids.sort();
    ids.truncate(MAX_PLUGINS);
    for id in ids {
        let plugin = document::check_id(&id).and_then(|()| Plugin::load(&folder.join(&id)));
        found.insert(id.chars().take(document::MAX_LABEL).collect(), plugin);
    }
    found
        .entry(NIX.to_owned())
        .or_insert_with(|| Plugin::own(NIX));
    found
}

/// Refuses a file that someone else on the machine could have written or put
/// in its place: it would run as the agent's user. Gives the file itself, past
/// any links, so that what runs is what was checked.
fn trusted(path: &Path) -> Result<(PathBuf, std::fs::Metadata), String> {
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
            changed: None,
        })
    }

    fn load(folder: &Path) -> Result<Self, String> {
        let (folder, _) = trusted(folder)?;
        let (path, found) = trusted(&folder.join("plugin.json"))?;
        let mut changed = found.modified().ok();
        let text = std::fs::read(&path).map_err(|e| format!("plugin.json: {e}"))?;
        let manifest: Manifest =
            document::versioned(&text).map_err(|e| format!("plugin.json: {e}"))?;
        let mut run: Vec<PathBuf> = manifest.run.iter().map(PathBuf::from).collect();
        let mut name = None;
        let Some(program) = run.first_mut() else {
            return Err("plugin.json: run names no program".into());
        };
        // A bare name is looked up in the agent's own PATH.
        if program.components().count() > 1 {
            let (file, found) = trusted(&folder.join(&*program))?;
            if found.mode() & 0o111 == 0 {
                return Err(format!("{} is not executable", program.display()));
            }
            changed = changed.max(found.modified().ok());
            // Some programs, such as BusyBox, go by the name of the link.
            name = Some(std::mem::replace(program, file));
        }
        // A script given to an interpreter runs just the same.
        for argument in &mut run[1..] {
            if folder.join(&*argument).is_file() {
                let (file, found) = trusted(&folder.join(&*argument))?;
                changed = changed.max(found.modified().ok());
                *argument = file;
            }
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
        Ok(Self {
            run,
            name,
            folder: Some(folder),
            every: manifest.every_s.map(Duration::from_secs),
            timeout: manifest
                .timeout_s
                .map_or(DEFAULT_TIMEOUT, Duration::from_secs),
            changed,
        })
    }

    fn keep_running(&self, stop: &AtomicBool, mut say: impl FnMut(Result<Document, String>)) {
        let mut wait = RESTART;
        while !stop.load(Ordering::Relaxed) {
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
            // By the wall clock, which goes on while the machine sleeps.
            let then = SystemTime::now();
            while !stop.load(Ordering::Relaxed) && then.elapsed().is_ok_and(|e| e < next) {
                std::thread::sleep(POLL * 10);
            }
        }
    }
}

/// A plugin's process, at the head of a group that ends with it.
struct Process {
    child: Child,
    messages: std::thread::JoinHandle<String>,
}

impl Process {
    fn start(plugin: &Plugin) -> Result<Self, String> {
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
        let last = self.messages.join().unwrap_or_default();
        let sep = if last.is_empty() { "" } else { ": " };
        format!("{status}{sep}{last}")
    }

    /// All it prints, once it exits.
    fn finish(mut self, timeout: Duration, stop: &AtomicBool) -> Result<Vec<u8>, String> {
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
                Ok(None) if stop.load(Ordering::Relaxed) => {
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
        mut self,
        stop: &AtomicBool,
        mut say: impl FnMut(Result<Document, String>),
    ) -> Result<(), String> {
        let mut stdout = BufReader::new(self.child.stdout.take().expect("piped"));
        let (send, lines) = mpsc::channel();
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
            match lines.recv_timeout(POLL * 10) {
                Ok(line) if line.len() > MAX_BYTES => {
                    self.kill();
                    return Err(format!("printed a line of more than {MAX_BYTES} bytes"));
                }
                Ok(line) => say(document::parse(&line)),
                Err(RecvTimeoutError::Timeout) if !stop.load(Ordering::Relaxed) => {}
                Err(RecvTimeoutError::Timeout) => {
                    self.kill();
                    return Err("stopped".into());
                }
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

/// `--check-plugin`: runs the plugin in `folder` as the agent would, and
/// prints the first it says.
pub fn check(folder: &Path) -> anyhow::Result<()> {
    let folder = std::fs::canonicalize(folder)?;
    let id = folder.file_name().unwrap_or_default().to_string_lossy();
    let said = document::check_id(&id)
        .and_then(|()| Plugin::load(&folder))
        .and_then(|plugin| {
            let stop = AtomicBool::new(false);
            if plugin.every.is_some() {
                let text = Process::start(&plugin)?.finish(plugin.timeout, &stop)?;
                return document::parse(&text);
            }
            let (send, first) = mpsc::channel();
            std::thread::scope(|scope| {
                let (stop, timeout) = (&stop, plugin.timeout);
                let process = Process::start(&plugin)?;
                let following = scope.spawn(move || process.follow(stop, |s| drop(send.send(s))));
                let said = first.recv_timeout(timeout);
                stop.store(true, Ordering::Relaxed);
                let ended = following.join().unwrap_or(Ok(()));
                said.unwrap_or_else(|_| Err(ended.err().unwrap_or_default()))
            })
        });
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

    fn finish(folder: &Path) -> Result<Vec<u8>, String> {
        let plugin = Plugin::load(folder)?;
        Process::start(&plugin)?.finish(plugin.timeout, &AtomicBool::new(false))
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
        assert!(
            problem.contains('3') && problem.ends_with("no disk"),
            "{problem}"
        );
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
        let process = Process::start(&Plugin::load(&folder).unwrap()).unwrap();
        let ended = process.follow(&AtomicBool::new(false), |s| said.push(s.is_ok()));
        assert_eq!(said, [true, false]);
        assert!(ended.unwrap_err().ends_with("bye"));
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
            Plugin::load(&link).unwrap().run[0],
            std::fs::canonicalize(inside.join("run")).unwrap()
        );
        std::fs::set_permissions(&parent, PermissionsExt::from_mode(0o777)).unwrap();
        assert!(finish(&link).is_err());
        assert!(finish(&inside).unwrap_err().contains("other users"));
    }

    #[test]
    fn nix_answers_first_and_a_failure_keeps_the_commit() {
        let (plugins, shared) = (Plugins::default(), Shared::new());
        let going = AtomicBool::new(false);
        let commit = |rev: &str| {
            let text = format!(r#"{{"version":1,"max_age_s":30,"revision":{{"rev":"{rev}"}}}}"#);
            document::parse(text.as_bytes())
        };
        let runs = || shared.status().probes.revision;
        plugins.record("ansible", commit("aaaaaaa"), &going, &shared);
        assert_eq!(runs().value.unwrap().rev, "aaaaaaa");
        plugins.record(NIX, commit("bbbbbbb"), &going, &shared);
        plugins.record(NIX, Err("boom".into()), &going, &shared);
        assert_eq!(runs().value.unwrap().rev, "bbbbbbb");
        assert_eq!(
            (runs().every_s, runs().error),
            (10, Some("the plugin that reads the commit failed".into()))
        );
        assert_eq!(plugins.readings()[0].problem.as_deref(), Some("boom"));
        plugins.record("ansible", Err("lost".into()), &going, &shared);
        assert_eq!(plugins.readings()[0].problem.as_deref(), Some("lost"));
    }

    #[test]
    fn the_folder_is_followed_while_the_agent_runs() {
        let dir = tempfile::tempdir().unwrap();
        let (folder, off) = (dir.path().join("plugins"), dir.path().join("off.json"));
        std::fs::create_dir(&folder).unwrap();
        // In place of the agent's own, which in a test would be the tests.
        let row = r#"{"version":1,"max_age_s":60,"rows":[{"label":"a","value":"b"}]}"#;
        plugin(&folder, NIX, ONCE, &format!("#!/bin/sh\necho '{row}'\n"));
        plugin(&folder, "broken", "{}", "");
        let plugins = Plugins::start(folder, off.clone(), Shared::new()).unwrap();
        let until = |done: &dyn Fn() -> bool| {
            (0..300).any(|_| {
                std::thread::sleep(POLL);
                done()
            })
        };
        assert!(until(&|| plugins.readings().len() == 2));
        let list = plugins.list();
        assert_eq!(
            (list[0].id.as_str(), list[0].problem.is_some()),
            ("broken", true)
        );
        assert!(list[1].on && !list[1].built_in && list[1].every_s == Some(60));
        std::fs::write(&off, r#"["nix"]"#).unwrap();
        assert!(until(&|| plugins.readings().len() == 1));
        assert!(!plugins.list()[1].on);
    }

    #[test]
    fn a_plugin_can_stand_in_for_the_agents_own() {
        let dir = tempfile::tempdir().unwrap();
        assert_eq!(find(dir.path())[NIX], Plugin::own(NIX));
        let mine = plugin(dir.path(), NIX, ONCE, "#!/bin/sh\n");
        assert_eq!(
            find(dir.path())[NIX].as_ref().unwrap().folder,
            Some(std::fs::canonicalize(mine).unwrap())
        );
    }
}
