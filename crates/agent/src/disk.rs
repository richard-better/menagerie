//! What fills the disk the `disk` probe measures, for `/disk`.
//!
//! A scan runs only when asked, one at a time, in a process of its own: the
//! agent runs itself with `--scan-disk`. The walk holds every entry while it
//! runs, about 50 bytes each, and an allocator keeps much of that once freed;
//! when the process ends it all goes back. Every second the process writes its
//! progress on stderr as a JSON line, with a summary of what it has measured
//! so far, three folders deep, for the app to draw while the walk runs. At the
//! end it prints a summary of the biggest entries on stdout, which is all the
//! agent keeps.

use std::collections::{BinaryHeap, HashMap};
use std::io::{BufRead, BufReader, Read, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use disktree_scanner::walk::walk_parallel;
use disktree_scanner::{
    DirTallyHook, Metric, NodeKind, ScanOptions, TreeArena, WalkConfig, WalkProgress,
};
use menagerie_protocol::{DiskNode, DiskNodeKind, DiskReport, DiskScan, Millis, ScanProgress};
use serde::{Deserialize, Serialize};

use crate::probes;
use crate::snapshot::now_ms;

/// The most entries a summary holds, all directories' together.
const NODE_BUDGET: usize = 10_000;
/// The most entries a summary holds for one directory, besides its rest.
const MAX_CHILDREN: usize = 200;
/// An entry smaller than this share of its directory goes into the rest.
const MIN_SHARE: u64 = 1000;
/// The most entries a summary of a scan under way holds: one goes out every
/// second while the app follows the scan.
const LIVE_BUDGET: usize = 2_000;
/// How many folders deep a scan under way measures each folder.
const LIVE_DEPTH: usize = 3;
/// A scan still running after this long is stopped: something holds it.
const TIME_LIMIT: Duration = Duration::from_secs(60 * 60);
const PROGRESS_EVERY: Duration = Duration::from_secs(1);

#[derive(Clone, Default)]
pub struct Disk(Arc<Mutex<State>>);

#[derive(Default)]
struct State {
    running: Option<Running>,
    last: Option<DiskScan>,
    error: Option<String>,
}

struct Running {
    started: Millis,
    progress: Arc<Progress>,
}

#[derive(Default)]
struct Progress {
    files: AtomicU64,
    bytes: AtomicU64,
    tree: Mutex<Option<DiskNode>>,
}

/// What the scan process writes on stderr every second.
#[derive(Serialize, Deserialize)]
struct ProgressLine {
    files: u64,
    bytes: u64,
    tree: Option<DiskNode>,
}

impl Disk {
    pub fn report(&self) -> DiskReport {
        let state = self.0.lock().unwrap_or_else(|e| e.into_inner());
        DiskReport {
            now: now_ms(),
            scanning: state.running.as_ref().map(|running| ScanProgress {
                started: running.started,
                files: running.progress.files.load(Ordering::Relaxed),
                bytes: running.progress.bytes.load(Ordering::Relaxed),
                tree: running
                    .progress
                    .tree
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .clone(),
            }),
            last: state.last.clone(),
            error: state.error.clone(),
        }
    }

    /// Starts a scan unless one is under way, and reports.
    pub fn scan(&self) -> DiskReport {
        let mut state = self.0.lock().unwrap_or_else(|e| e.into_inner());
        if state.running.is_none() {
            let progress = Arc::new(Progress::default());
            let disk = self.clone();
            let shared = progress.clone();
            let spawned = std::thread::Builder::new()
                .name("disk-scan".into())
                .spawn(move || {
                    let result = run_scan(&shared);
                    let mut state = disk.0.lock().unwrap_or_else(|e| e.into_inner());
                    state.running = None;
                    match result {
                        Ok(scan) => {
                            state.last = Some(scan);
                            state.error = None;
                        }
                        Err(error) => state.error = Some(error),
                    }
                });
            match spawned {
                Ok(_) => {
                    state.running = Some(Running {
                        started: now_ms(),
                        progress,
                    })
                }
                Err(error) => state.error = Some(format!("could not start a scan: {error}")),
            }
        }
        drop(state);
        self.report()
    }
}

/// The header `POST /disk/scan` needs, which a web page cannot send.
pub const SCAN_HEADER: &str = "x-menagerie-scan";

/// Whether a request comes from a web page: browsers mark every request a
/// page makes with these, and the app's requests carry none.
pub fn from_browser(headers: &axum::http::HeaderMap) -> bool {
    ["sec-fetch-site", "sec-fetch-mode", "origin"]
        .iter()
        .any(|name| headers.contains_key(*name))
}

/// Whether a request names the agent by a host no public domain can stand in
/// for, for browsers too old to say they are one: an address, `localhost`, a name with no dot (as a tailnet's short
/// names), or a name under a domain kept off the public internet. A web page
/// that points its own domain at the agent, to read it as its own origin,
/// names that domain instead.
pub fn private_host(headers: &axum::http::HeaderMap) -> bool {
    let Some(host) = headers.get(axum::http::header::HOST) else {
        // Browsers always send one.
        return true;
    };
    let Ok(host) = host.to_str() else {
        return false;
    };
    if host.starts_with('[') {
        return true;
    }
    let name = host.rsplit_once(':').map_or(host, |(name, _)| name);
    let name = name.trim_end_matches('.').to_ascii_lowercase();
    name.parse::<std::net::IpAddr>().is_ok()
        || name == "localhost"
        || !name.contains('.')
        || [
            ".localhost",
            ".ts.net",
            ".local",
            ".lan",
            ".home.arpa",
            ".internal",
        ]
        .iter()
        .any(|domain| name.ends_with(domain))
}

/// Runs a scan in a process of its own and waits for its summary.
fn run_scan(progress: &Progress) -> Result<DiskScan, String> {
    let exe = std::env::current_exe().map_err(|e| format!("could not find the agent: {e}"))?;
    let mut child = Command::new(exe)
        .arg("--scan-disk")
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| format!("could not start a scan: {e}"))?;
    let (Some(mut stdout), Some(stderr)) = (child.stdout.take(), child.stderr.take()) else {
        unreachable!("both are piped");
    };
    let output = std::thread::spawn(move || {
        let mut output = String::new();
        stdout.read_to_string(&mut output).map(|_| output)
    });
    // Progress, and the last other line, such as a panic's message.
    let messages = std::thread::scope(|scope| {
        let lines = scope.spawn(|| {
            let mut last = None;
            for line in BufReader::new(stderr).lines().map_while(Result::ok) {
                match serde_json::from_str::<ProgressLine>(&line) {
                    Ok(line) => {
                        progress.files.store(line.files, Ordering::Relaxed);
                        progress.bytes.store(line.bytes, Ordering::Relaxed);
                        *progress.tree.lock().unwrap_or_else(|e| e.into_inner()) = line.tree;
                    }
                    Err(_) => last = Some(line),
                }
            }
            last
        });
        let deadline = Instant::now() + TIME_LIMIT;
        let status = loop {
            match child.try_wait() {
                Ok(Some(status)) => break Ok(status),
                Ok(None) if Instant::now() < deadline => std::thread::sleep(PROGRESS_EVERY),
                Ok(None) => {
                    let _ = child.kill();
                    let _ = child.wait();
                    break Err("the scan ran for an hour and was stopped".to_owned());
                }
                Err(e) => break Err(format!("lost the scan: {e}")),
            }
        };
        (status, lines.join().ok().flatten())
    });
    let (status, last_line) = messages;
    let status = status?;
    let output = output.join().ok().and_then(Result::ok).unwrap_or_default();
    if !status.success() {
        return Err(match last_line {
            Some(line) => format!("the scan stopped: {line}"),
            None => format!("the scan stopped ({status})"),
        });
    }
    serde_json::from_str::<Result<DiskScan, String>>(&output)
        .map_err(|e| format!("could not read the scan: {e}"))?
}

/// `--scan-disk`: scans the disk, reporting progress on stderr, and prints the
/// summary, or why there is none, on stdout.
pub fn scan_in_this_process() -> anyhow::Result<()> {
    let progress = Arc::new(WalkProgress::default());
    let live = Arc::new(Live::default());
    let done = Arc::new(AtomicBool::new(false));
    let reporter = {
        let (progress, live, done) = (progress.clone(), live.clone(), done.clone());
        std::thread::spawn(move || {
            while !done.load(Ordering::Relaxed) {
                let line = ProgressLine {
                    files: progress.files.load(Ordering::Relaxed),
                    bytes: progress.allocated_bytes.load(Ordering::Relaxed),
                    tree: live.summary(),
                };
                let Ok(line) = serde_json::to_string(&line) else {
                    break;
                };
                if writeln!(std::io::stderr(), "{line}").is_err() {
                    break;
                }
                std::thread::sleep(PROGRESS_EVERY);
            }
        })
    };
    let result = scan(progress, &live);
    done.store(true, Ordering::Relaxed);
    let _ = reporter.join();
    serde_json::to_writer(std::io::stdout().lock(), &result)?;
    Ok(())
}

fn scan(progress: Arc<WalkProgress>, live: &Arc<Live>) -> Result<DiskScan, String> {
    let started = now_ms();
    let (root, _) = probes::disk_at()?;
    // The walk names folders under the root as it resolves it.
    let walked_root = root.canonicalize().unwrap_or_else(|_| root.clone());
    live.start(root.display().to_string());
    let tally: DirTallyHook = {
        let live = live.clone();
        Arc::new(move |path, bytes, _, files| {
            if let Ok(relative) = path.strip_prefix(&walked_root) {
                live.add(relative, bytes, files);
            }
        })
    };
    let home = std::env::var_os("HOME").map(PathBuf::from);
    let excluded = privacy_guarded(&root, home.as_deref());
    let options = ScanOptions::default();
    let outcome = walk_parallel(
        &root,
        WalkConfig {
            options: &options,
            cancel: Arc::new(AtomicBool::new(false)),
            progress: progress.clone(),
            pause_gate: None,
            skip_oracle: None,
            on_dir_start: None,
            on_dir_tally: Some(tally),
            on_dir_complete: None,
            excluded: excluded.iter().map(|(walked, _)| walked.clone()).collect(),
        },
    )
    .map_err(|e| format!("could not scan {}: {e}", root.display()))?;
    Ok(DiskScan {
        root: root.display().to_string(),
        started,
        finished: now_ms(),
        disk: probes::disk_at().ok().map(|(_, usage)| usage),
        files: outcome.stats.files,
        unreadable: progress.errors.load(Ordering::Relaxed),
        excluded: excluded.into_iter().map(|(_, shown)| shown).collect(),
        tree: summarize_arena(&outcome.arena, root.display().to_string()),
    })
}

/// On macOS without Full Disk Access, the home folder: as the walk of `root`
/// meets it, and as the user knows it. Folders all over it are guarded by
/// privacy prompts (Desktop, Documents, the Music library, other apps' data
/// and more), and a prompt for a background agent holds the walk until someone
/// answers it, then comes back whenever a rebuild changes the agent's path.
fn privacy_guarded(root: &Path, home: Option<&Path>) -> Vec<(PathBuf, String)> {
    let Some(home) = home.filter(|_| cfg!(target_os = "macos")) else {
        return Vec::new();
    };
    // Reading the privacy database takes Full Disk Access, and never prompts.
    let database = home.join("Library/Application Support/com.apple.TCC/TCC.db");
    if std::fs::File::open(database).is_ok() {
        return Vec::new();
    }
    // The data volume holds the home under its own path, as `/Users` does.
    let (Ok(relative), Ok(root)) = (home.strip_prefix("/"), root.canonicalize()) else {
        return Vec::new();
    };
    let walked = root.join(relative);
    // Looking at a folder, rather than into it, does not prompt.
    if walked.symlink_metadata().is_err() {
        return Vec::new();
    }
    vec![(walked, home.display().to_string())]
}

/// What a scan under way has measured, folder by folder, `LIVE_DEPTH` deep:
/// the walk reports each folder's own files as it lists them, and each counts
/// toward its folders above. A folder's size grows until the walk is done.
#[derive(Default)]
struct Live {
    root: Mutex<String>,
    folders: Mutex<HashMap<PathBuf, Measured>>,
}

#[derive(Default, Clone, Copy)]
struct Measured {
    /// Everything under the folder measured so far.
    bytes: u64,
    /// Its own files, or for a folder `LIVE_DEPTH` deep, everything under it.
    own_bytes: u64,
    own_files: u64,
}

impl Live {
    fn start(&self, root: String) {
        *self.root.lock().unwrap_or_else(|e| e.into_inner()) = root;
    }

    /// Counts the files of the folder at `relative`, under the root.
    fn add(&self, relative: &Path, bytes: u64, files: u64) {
        let parts: Vec<_> = relative.components().collect();
        let deep = parts.len().min(LIVE_DEPTH);
        let mut folders = self.folders.lock().unwrap_or_else(|e| e.into_inner());
        let mut key = PathBuf::new();
        folders.entry(key.clone()).or_default().bytes += bytes;
        for part in &parts[..deep] {
            key.push(part);
            folders.entry(key.clone()).or_default().bytes += bytes;
        }
        let own = folders.entry(key).or_default();
        own.own_bytes += bytes;
        own.own_files += files;
    }

    /// The biggest folders measured so far, or `None` before any.
    fn summary(&self) -> Option<DiskNode> {
        let folders = self
            .folders
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let root = folders.get(Path::new(""))?;
        let mut children: HashMap<&Path, Vec<(&Path, u64)>> = HashMap::new();
        for (path, measured) in &folders {
            if let Some(parent) = path.parent() {
                children
                    .entry(parent)
                    .or_default()
                    .push((path, measured.bytes));
            }
        }
        for list in children.values_mut() {
            list.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.0.cmp(b.0)));
        }
        let name = self.root.lock().unwrap_or_else(|e| e.into_inner()).clone();
        Some(summarize(
            Path::new(""),
            name,
            root.bytes,
            LIVE_BUDGET,
            |path| {
                let list = children.get(path).map(Vec::as_slice).unwrap_or_default();
                let own = folders.get(*path).copied().unwrap_or_default();
                (
                    list.iter()
                        .map(|&(child, bytes)| Entry {
                            key: child,
                            name: child
                                .file_name()
                                .map(|n| n.to_string_lossy().into_owned())
                                .unwrap_or_default(),
                            bytes,
                            kind: DiskNodeKind::Directory,
                            broken_down: children.contains_key(child),
                        })
                        .collect(),
                    (own.own_bytes, own.own_files),
                )
            },
        ))
    }
}

/// One entry of a directory, for `summarize`.
struct Entry<K> {
    key: K,
    name: String,
    bytes: u64,
    kind: DiskNodeKind,
    /// It is a directory with entries of its own to break down.
    broken_down: bool,
}

/// The finished scan as a tree of its biggest entries.
fn summarize_arena(arena: &TreeArena, root_name: String) -> DiskNode {
    let root = arena.root();
    summarize(
        root,
        root_name,
        arena.node(root).value(Metric::Bytes),
        NODE_BUDGET,
        |&id| {
            let entries = arena
                .child_entries(id)
                .map(|(child, node, name)| {
                    let directory = node.kind() == NodeKind::Directory;
                    Entry {
                        key: child,
                        name: name.to_owned(),
                        bytes: node.value(Metric::Bytes),
                        kind: if directory {
                            DiskNodeKind::Directory
                        } else {
                            DiskNodeKind::File
                        },
                        broken_down: directory && arena.child_count(child) > 0,
                    }
                })
                .collect();
            (entries, (0, 0))
        },
    )
}

/// A tree of the biggest entries under `root`: directories are broken down
/// biggest first, each into its entries of at least `1 / MIN_SHARE` of it, at
/// most `MAX_CHILDREN`, and one rest, until the tree holds `budget`.
/// `entries` lists a directory's entries, biggest first, and what it holds
/// that they leave out, as bytes and a count, which goes into its rest.
fn summarize<K: Ord>(
    root: K,
    root_name: String,
    root_bytes: u64,
    budget: usize,
    mut entries: impl FnMut(&K) -> (Vec<Entry<K>>, (u64, u64)),
) -> DiskNode {
    struct Built {
        node: DiskNode,
        children: Vec<usize>,
    }
    let built = |name: String, bytes, kind| Built {
        node: DiskNode {
            name,
            bytes,
            kind,
            count: 0,
            children: Vec::new(),
        },
        children: Vec::new(),
    };
    let mut nodes = vec![built(root_name, root_bytes, DiskNodeKind::Directory)];
    // Directories still to break down, biggest first: (bytes, node, key).
    let mut queue: BinaryHeap<(u64, usize, K)> = BinaryHeap::new();
    queue.push((root_bytes, 0, root));
    while let Some((bytes, index, key)) = queue.pop() {
        let room = budget.saturating_sub(nodes.len());
        if room < 2 {
            break;
        }
        let limit = MAX_CHILDREN.min(room - 1);
        let floor = (bytes / MIN_SHARE).max(1);
        let (list, (mut rest_bytes, mut rest_count)) = entries(&key);
        for entry in list {
            if nodes[index].children.len() >= limit || entry.bytes < floor {
                rest_bytes += entry.bytes;
                rest_count += 1;
                continue;
            }
            if entry.broken_down {
                queue.push((entry.bytes, nodes.len(), entry.key));
            }
            let next = nodes.len();
            nodes[index].children.push(next);
            nodes.push(built(entry.name, entry.bytes, entry.kind));
        }
        if rest_bytes > 0 {
            let mut rest = built(String::new(), rest_bytes, DiskNodeKind::Rest);
            rest.node.count = rest_count;
            let next = nodes.len();
            nodes[index].children.push(next);
            nodes.push(rest);
        }
    }
    // Nodes come after their directory, so building from the end has each
    // directory's children ready when it is reached.
    let mut done: Vec<Option<DiskNode>> = Vec::with_capacity(nodes.len());
    done.resize_with(nodes.len(), || None);
    for (index, node) in nodes.into_iter().enumerate().rev() {
        let mut tree = node.node;
        tree.children = node
            .children
            .iter()
            .filter_map(|&child| done[child].take())
            .collect();
        done[index] = Some(tree);
    }
    done[0].take().expect("the root is always built")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn walk(root: &Path, excluded: Vec<PathBuf>) -> TreeArena {
        walk_parallel(
            root,
            WalkConfig {
                options: &ScanOptions::default(),
                cancel: Arc::new(AtomicBool::new(false)),
                progress: Arc::new(WalkProgress::default()),
                pause_gate: None,
                skip_oracle: None,
                on_dir_start: None,
                on_dir_tally: None,
                on_dir_complete: None,
                excluded: excluded.into_iter().collect(),
            },
        )
        .unwrap()
        .arena
    }

    fn write(path: &Path, bytes: usize) {
        std::fs::create_dir_all(path.parent().unwrap()).unwrap();
        std::fs::write(path, vec![1u8; bytes]).unwrap();
    }

    #[test]
    fn answers_only_hosts_a_web_page_cannot_claim() {
        let allowed = |host: &str| {
            let mut headers = axum::http::HeaderMap::new();
            headers.insert(axum::http::header::HOST, host.parse().unwrap());
            private_host(&headers)
        };
        for host in [
            "127.0.0.1:9184",
            "[::1]:9184",
            "100.64.0.12:9184",
            "localhost:9184",
            "home-server:9184",
            "studio.tail1234.ts.net:9184",
            "studio.local.",
        ] {
            assert!(allowed(host), "{host}");
        }
        for host in [
            "evil.example:9184",
            "127.0.0.1.evil.example",
            "ts.net.evil.example",
        ] {
            assert!(!allowed(host), "{host}");
        }
        assert!(private_host(&axum::http::HeaderMap::new()));
    }

    #[test]
    fn knows_a_web_page_by_what_browsers_send() {
        let mut headers = axum::http::HeaderMap::new();
        assert!(!from_browser(&headers));
        headers.insert("sec-fetch-site", "same-origin".parse().unwrap());
        assert!(from_browser(&headers));
    }

    #[test]
    fn keeps_the_biggest_entries_and_gathers_the_rest() {
        let temp = tempfile::tempdir().unwrap();
        let root = temp.path().canonicalize().unwrap();
        write(&root.join("big/inner.bin"), 4 << 20);
        // Each under a thousandth of their folder.
        for n in 0..50 {
            write(&root.join(format!("big/{n}.txt")), 10);
        }
        write(&root.join("medium.bin"), 1 << 20);
        let tree = summarize_arena(&walk(&root, Vec::new()), "/".into());
        let names: Vec<_> = tree.children.iter().map(|c| c.name.as_str()).collect();
        assert_eq!(names, ["big", "medium.bin"]);
        assert_eq!(tree.children[1].kind, DiskNodeKind::File);
        let big = &tree.children[0];
        assert_eq!(big.kind, DiskNodeKind::Directory);
        let kinds: Vec<_> = big
            .children
            .iter()
            .map(|c| (c.name.as_str(), c.kind, c.count))
            .collect();
        assert_eq!(
            kinds,
            [
                ("inner.bin", DiskNodeKind::File, 0),
                ("", DiskNodeKind::Rest, 50)
            ]
        );
        assert_eq!(big.children.iter().map(|c| c.bytes).sum::<u64>(), big.bytes);
    }

    #[test]
    fn measures_folders_while_the_walk_runs() {
        let live = Live::default();
        assert!(live.summary().is_none());
        live.start("/".into());
        live.add(Path::new(""), 1, 1);
        live.add(Path::new("a"), 10, 2);
        live.add(Path::new("a/b"), 100, 3);
        // Deeper than LIVE_DEPTH counts toward the folder at that depth.
        live.add(Path::new("a/b/c/d/e"), 1000, 4);
        live.add(Path::new("z"), 500, 1);
        let tree = live.summary().unwrap();
        assert_eq!((tree.name.as_str(), tree.bytes), ("/", 1611));
        let names: Vec<_> = tree
            .children
            .iter()
            .map(|c| (c.name.as_str(), c.bytes))
            .collect();
        assert_eq!(names, [("a", 1110), ("z", 500), ("", 1)]);
        let b = &tree.children[0].children[0];
        assert_eq!((b.name.as_str(), b.bytes), ("b", 1100));
        let c = &b.children[0];
        assert_eq!((c.name.as_str(), c.bytes, c.children.len()), ("c", 1000, 0));
        // A folder's own files are its rest.
        assert_eq!(
            (b.children[1].kind, b.children[1].count),
            (DiskNodeKind::Rest, 3)
        );
    }

    #[test]
    fn stops_at_the_budget() {
        let temp = tempfile::tempdir().unwrap();
        let root = temp.path().canonicalize().unwrap();
        for d in 0..60 {
            for f in 0..200 {
                write(&root.join(format!("{d}/{f}.bin")), 4096);
            }
        }
        let tree = summarize_arena(&walk(&root, Vec::new()), "/".into());
        fn count(node: &DiskNode) -> usize {
            1 + node.children.iter().map(count).sum::<usize>()
        }
        assert!(count(&tree) <= NODE_BUDGET);
        assert_eq!(tree.children.len(), 60);
    }

    #[test]
    fn never_enters_an_excluded_folder() {
        let temp = tempfile::tempdir().unwrap();
        let root = temp.path().canonicalize().unwrap();
        write(&root.join("Desktop/secret.bin"), 1 << 20);
        write(&root.join("kept.bin"), 1 << 20);
        let tree = summarize_arena(&walk(&root, vec![root.join("Desktop")]), "/".into());
        let names: Vec<_> = tree.children.iter().map(|c| c.name.as_str()).collect();
        assert_eq!(names, ["kept.bin"]);
    }

    #[test]
    #[cfg(target_os = "macos")]
    fn leaves_out_the_home_folder_without_full_disk_access() {
        let temp = tempfile::tempdir().unwrap();
        let root = temp.path().canonicalize().unwrap();
        // A data volume holding /Users/me, as /System/Volumes/Data does.
        let walked = root.join("Users/me");
        assert!(privacy_guarded(&root, Some(Path::new("/Users/me"))).is_empty());
        std::fs::create_dir_all(&walked).unwrap();
        assert_eq!(
            privacy_guarded(&root, Some(Path::new("/Users/me"))),
            [(walked, "/Users/me".to_owned())]
        );
    }
}
