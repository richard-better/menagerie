//! What fills the disk the `disk` probe measures, for `/disk`.
//!
//! A scan runs only when asked, one at a time, in a process of its own: the
//! agent runs itself with `--scan-disk`. The walk holds every entry while it
//! runs, about 50 bytes each, and an allocator keeps much of that once freed;
//! when the process ends it all goes back. The process reports its progress
//! on stderr as `<files> <bytes>` lines and prints a summary of the biggest
//! entries on stdout, which is all the agent keeps.

use std::collections::BinaryHeap;
use std::io::{BufRead, BufReader, Read, Write};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use disktree_scanner::walk::walk_parallel;
use disktree_scanner::{
    Metric, NodeId, NodeKind, ScanOptions, TreeArena, WalkConfig, WalkProgress,
};
use menagerie_protocol::{DiskNode, DiskNodeKind, DiskReport, DiskScan, Millis, ScanProgress};

use crate::probes;
use crate::snapshot::now_ms;

/// The most entries a summary holds, all directories' together.
const NODE_BUDGET: usize = 10_000;
/// The most entries a summary holds for one directory, besides its rest.
const MAX_CHILDREN: usize = 200;
/// An entry smaller than this share of its directory goes into the rest.
const MIN_SHARE: u64 = 1000;
/// A scan still running after this long is stopped: something holds it.
const TIME_LIMIT: Duration = Duration::from_secs(60 * 60);
const PROGRESS_EVERY: Duration = Duration::from_millis(500);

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
                match parse_progress(&line) {
                    Some((files, bytes)) => {
                        progress.files.store(files, Ordering::Relaxed);
                        progress.bytes.store(bytes, Ordering::Relaxed);
                    }
                    None => last = Some(line),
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

fn parse_progress(line: &str) -> Option<(u64, u64)> {
    let (files, bytes) = line.split_once(' ')?;
    Some((files.parse().ok()?, bytes.parse().ok()?))
}

/// `--scan-disk`: scans the disk, reporting progress on stderr, and prints the
/// summary, or why there is none, on stdout.
pub fn scan_in_this_process() -> anyhow::Result<()> {
    let progress = Arc::new(WalkProgress::default());
    let done = Arc::new(AtomicBool::new(false));
    let reporter = {
        let (progress, done) = (progress.clone(), done.clone());
        std::thread::spawn(move || {
            while !done.load(Ordering::Relaxed) {
                let files = progress.files.load(Ordering::Relaxed);
                let bytes = progress.allocated_bytes.load(Ordering::Relaxed);
                if writeln!(std::io::stderr(), "{files} {bytes}").is_err() {
                    break;
                }
                std::thread::sleep(PROGRESS_EVERY);
            }
        })
    };
    let result = scan(progress);
    done.store(true, Ordering::Relaxed);
    let _ = reporter.join();
    serde_json::to_writer(std::io::stdout().lock(), &result)?;
    Ok(())
}

fn scan(progress: Arc<WalkProgress>) -> Result<DiskScan, String> {
    let started = now_ms();
    let (root, _) = probes::disk_at()?;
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
            on_dir_tally: None,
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
        tree: summarize(&outcome.arena, root.display().to_string()),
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

/// The scan as a tree of its biggest entries: directories are broken down
/// biggest first, each into its entries of at least `1 / MIN_SHARE` of it, at
/// most `MAX_CHILDREN`, and one rest, until the tree holds `NODE_BUDGET`.
fn summarize(arena: &TreeArena, root_name: String) -> DiskNode {
    struct Entry {
        node: DiskNode,
        children: Vec<usize>,
    }
    let entry = |name: String, bytes, kind| Entry {
        node: DiskNode {
            name,
            bytes,
            kind,
            count: 0,
            children: Vec::new(),
        },
        children: Vec::new(),
    };
    let root = arena.root();
    let root_bytes = arena.node(root).value(Metric::Bytes);
    let mut entries = vec![entry(root_name, root_bytes, DiskNodeKind::Directory)];
    // Directories still to break down, biggest first: (bytes, entry, node).
    let mut queue: BinaryHeap<(u64, usize, NodeId)> = BinaryHeap::new();
    queue.push((root_bytes, 0, root));
    while let Some((bytes, index, id)) = queue.pop() {
        let room = NODE_BUDGET.saturating_sub(entries.len());
        if room < 2 {
            break;
        }
        let limit = MAX_CHILDREN.min(room - 1);
        let floor = (bytes / MIN_SHARE).max(1);
        let mut rest = (0u64, 0u64);
        for (child, node, name) in arena.child_entries(id) {
            let child_bytes = node.value(Metric::Bytes);
            if entries[index].children.len() >= limit || child_bytes < floor {
                rest.0 += child_bytes;
                rest.1 += 1;
                continue;
            }
            let kind = match node.kind() {
                NodeKind::Directory => DiskNodeKind::Directory,
                _ => DiskNodeKind::File,
            };
            if kind == DiskNodeKind::Directory && arena.child_count(child) > 0 {
                queue.push((child_bytes, entries.len(), child));
            }
            let next = entries.len();
            entries[index].children.push(next);
            entries.push(entry(name.to_owned(), child_bytes, kind));
        }
        if rest.0 > 0 {
            let mut other = entry(String::new(), rest.0, DiskNodeKind::Rest);
            other.node.count = rest.1;
            let next = entries.len();
            entries[index].children.push(next);
            entries.push(other);
        }
    }
    // Entries come after their directory, so building from the end has each
    // directory's children ready when it is reached.
    let mut built: Vec<Option<DiskNode>> = Vec::with_capacity(entries.len());
    built.resize_with(entries.len(), || None);
    for (index, entry) in entries.into_iter().enumerate().rev() {
        let mut node = entry.node;
        node.children = entry
            .children
            .iter()
            .filter_map(|&child| built[child].take())
            .collect();
        built[index] = Some(node);
    }
    built[0].take().expect("the root is always built")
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
        let tree = summarize(&walk(&root, Vec::new()), "/".into());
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
    fn stops_at_the_budget() {
        let temp = tempfile::tempdir().unwrap();
        let root = temp.path().canonicalize().unwrap();
        for d in 0..60 {
            for f in 0..200 {
                write(&root.join(format!("{d}/{f}.bin")), 4096);
            }
        }
        let tree = summarize(&walk(&root, Vec::new()), "/".into());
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
        let tree = summarize(&walk(&root, vec![root.join("Desktop")]), "/".into());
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
