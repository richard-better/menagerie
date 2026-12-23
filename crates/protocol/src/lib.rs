//! What a Menagerie agent reports at `GET /status`, shared by the agent
//! that writes it and the app that reads it.
//!
//! Every probe carries the time it was measured and the agent's own clock
//! is included, so a reader can tell how old each value is without
//! trusting its own clock to match.

use serde::{Deserialize, Serialize};

/// The protocol version this build speaks.
pub const VERSION: u32 = 1;

/// Milliseconds since the Unix epoch.
pub type Millis = i64;

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Status {
    pub version: u32,
    /// The machine's hostname, as it knows itself.
    pub host: String,
    pub agent: AgentInfo,
    pub probes: Probes,
    /// One-minute load average, sampled once a minute, oldest first,
    /// covering at most the last 24 hours.
    #[serde(default)]
    pub load_history: Vec<Sample>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AgentInfo {
    pub version: String,
    /// The agent's clock when it answered.
    pub now: Millis,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Sample {
    pub at: Millis,
    pub value: f64,
}

#[derive(Debug, Clone, PartialEq, Default, Serialize, Deserialize)]
pub struct Probes {
    pub load: Probe<Load>,
    pub memory: Probe<Usage>,
    pub disk: Probe<Usage>,
    /// `value: None` with no error means the machine has no battery.
    pub battery: Probe<Battery>,
    /// `value: None` with no error means no sensor could be read.
    pub temperature: Probe<Temperature>,
    pub revision: Probe<Revision>,
    pub system: Probe<SystemInfo>,
}

/// One probe's latest result.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Probe<T> {
    /// The last good value. Kept when a later run fails.
    pub value: Option<T>,
    /// When `value` was measured.
    pub at: Option<Millis>,
    /// How often the agent refreshes this probe, in seconds.
    pub every_s: u32,
    /// Why the latest run failed, if it did.
    pub error: Option<String>,
}

impl<T> Default for Probe<T> {
    fn default() -> Self {
        Self {
            value: None,
            at: None,
            every_s: 0,
            error: None,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Load {
    pub one: f64,
    pub five: f64,
    pub fifteen: f64,
    /// Logical CPUs, to put the averages in proportion.
    pub cpus: u32,
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Usage {
    pub used_bytes: u64,
    pub total_bytes: u64,
}

impl Usage {
    pub fn fraction(&self) -> f64 {
        if self.total_bytes == 0 {
            0.0
        } else {
            self.used_bytes as f64 / self.total_bytes as f64
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Battery {
    /// 0 to 100.
    pub percent: f64,
    pub charging: bool,
    /// Full-charge capacity as a percentage of design capacity.
    pub health_percent: Option<f64>,
    pub cycles: Option<u32>,
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Temperature {
    /// The hottest sensor the agent could read.
    pub celsius: f64,
}

/// Which commit of the configuration repo built what the machine runs.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Revision {
    /// The full commit hash, without any `-dirty` suffix.
    pub rev: String,
    /// Built from a tree with uncommitted changes.
    pub dirty: bool,
    /// The generation number of the profile it came from, when known.
    pub generation: Option<u64>,
    pub source: RevisionSource,
    /// The profile's generations that record their commit, oldest first,
    /// the running one included: what a rollback can return to.
    #[serde(default)]
    pub generations: Vec<Generation>,
}

/// One generation of the profile and the commit that built it.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Generation {
    pub number: u64,
    /// The full commit hash, without any `-dirty` suffix.
    pub rev: String,
    pub dirty: bool,
}

impl Revision {
    /// Parse a stamped revision such as `f460dc1…` or `f460dc1…-dirty`.
    pub fn parse(stamp: &str, generation: Option<u64>, source: RevisionSource) -> Option<Self> {
        let stamp = stamp.trim();
        let (rev, dirty) = match stamp.strip_suffix("-dirty") {
            Some(rev) => (rev, true),
            None => (stamp, false),
        };
        is_commit_hash(rev).then(|| Self {
            rev: rev.to_owned(),
            dirty,
            generation,
            source,
            generations: Vec::new(),
        })
    }

    /// Whether `rev` is a plausible commit hash. A reader must check this
    /// before using a revision that came over the network.
    pub fn is_valid(&self) -> bool {
        is_commit_hash(&self.rev)
    }

    pub fn short(&self) -> &str {
        self.rev.get(..7).unwrap_or(&self.rev)
    }
}

/// 7 to 64 hex digits: an abbreviated or full SHA-1 or SHA-256 hash.
fn is_commit_hash(rev: &str) -> bool {
    (7..=64).contains(&rev.len()) && rev.chars().all(|c| c.is_ascii_hexdigit())
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum RevisionSource {
    NixDarwin,
    Nixos,
    HomeManager,
    /// A sync of Menagerie's own, for a machine Nix does not configure.
    Deployed,
    /// A plugin of the owner's.
    Plugin,
    /// One of a later version: a report is not refused for it.
    #[serde(other)]
    Unknown,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SystemInfo {
    pub os: String,
    pub os_version: Option<String>,
    pub uptime_s: u64,
}

/// What an agent reports at `GET /network`: the owner's other machines, as it
/// last knew them.
///
/// It is information only. The machines, their names and their addresses come
/// from the agent's own Tailscale client; other agents fill in readings.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Network {
    pub version: u32,
    /// The hostname of the machine that answered.
    pub host: String,
    pub machines: Vec<NetworkMachine>,
    /// Why the agent could not look at the tailnet, if it could not.
    pub error: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct NetworkMachine {
    /// Tailscale's stable ID for the device.
    pub id: String,
    pub name: String,
    /// Its Tailscale address.
    pub address: String,
    /// Whether Tailscale says the device is connected.
    pub online: bool,
    /// The newest reading of its agent, if any agent has reached it.
    pub reading: Option<Reading>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Reading {
    /// How long ago the reading was taken, when this was answered: machines
    /// need not agree on the time.
    pub age_ms: u64,
    /// The machine whose agent took the reading. Absent when the agent that
    /// answered took it itself.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub via: Option<String>,
    /// What the machine reported, without its load history.
    pub status: Status,
}

/// What an agent reports at `GET /readings`: what the owner's own scripts
/// left in its readings folder. See `docs/extending.md`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CustomReadings {
    pub version: u32,
    pub readings: Vec<CustomReading>,
    /// The plugins the machine has, for Settings.
    #[serde(default)]
    pub plugins: Vec<PluginInfo>,
}

/// A plugin of the machine's agent, and how it is doing.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PluginInfo {
    pub id: String,
    /// What it calls itself.
    #[serde(default)]
    pub title: Option<String>,
    /// Comes with the agent, rather than from the owner's folder.
    pub built_in: bool,
    /// The owner's are off until turned on, on the machine itself.
    pub on: bool,
    /// It was turned on, and its files have changed since.
    pub changed: bool,
    /// The Mac app can sync machines with it.
    pub syncs: bool,
    /// The Mac app offers a choice with it.
    pub chooses: bool,
    /// It stays running instead of running every so often.
    pub stays: bool,
    pub every_s: Option<u64>,
    /// How long ago it last said something the agent could use.
    pub age_ms: Option<u64>,
    pub problem: Option<String>,
}

/// One file of the readings folder.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CustomReading {
    /// The file's name, without `.json`.
    pub id: String,
    /// How long ago the file was written, when this was answered: machines
    /// need not agree on the time.
    pub age_ms: u64,
    /// The age past which the rows are out of date.
    pub max_age_s: u64,
    pub rows: Vec<ReadingRow>,
    /// Why the file could not be used. It has no rows then.
    pub problem: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ReadingRow {
    pub label: String,
    pub value: String,
    #[serde(default)]
    pub state: ReadingState,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum ReadingState {
    #[default]
    Ok,
    Attention,
    /// One of a later version, which the apps show as needing attention.
    #[serde(other)]
    Other,
}

/// What an agent reports at `GET /disk`, and answers `POST /disk/scan` with:
/// what fills the disk its `disk` probe measures.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DiskReport {
    /// The agent's clock when it answered.
    pub now: Millis,
    /// The scan under way, if one is.
    pub scanning: Option<ScanProgress>,
    /// The last scan that finished. Kept while a new one runs or after one fails.
    pub last: Option<DiskScan>,
    /// Why the latest scan failed, if it did.
    pub error: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ScanProgress {
    pub started: Millis,
    /// Files counted so far.
    pub files: u64,
    /// Bytes counted so far.
    pub bytes: u64,
    /// The biggest folders measured so far, a few deep: each one's size grows
    /// until the scan is done.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub tree: Option<DiskNode>,
}

/// One finished scan of a disk, summarized as a tree of its biggest entries.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DiskScan {
    /// The directory scanned: the disk's mount point.
    pub root: String,
    pub started: Millis,
    pub finished: Millis,
    /// The disk's used and total space when the scan finished.
    pub disk: Option<Usage>,
    pub files: u64,
    /// Entries the scan could not read, such as another user's folders.
    pub unreadable: u64,
    /// Folders left out on purpose, as full paths: on macOS, those it would
    /// take a privacy prompt to read.
    #[serde(default)]
    pub excluded: Vec<String>,
    /// The root, named by its path. Directories hold their biggest entries;
    /// the rest of a directory is one `Rest` entry, and a directory with no
    /// children was not broken down further.
    pub tree: DiskNode,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DiskNode {
    pub name: String,
    /// Allocated bytes, each hard-linked file counted once.
    pub bytes: u64,
    pub kind: DiskNodeKind,
    /// How many entries a `Rest` stands for.
    #[serde(default, skip_serializing_if = "is_zero")]
    pub count: u64,
    /// Biggest first.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub children: Vec<DiskNode>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum DiskNodeKind {
    Directory,
    /// A file, a symbolic link, or any other entry that is not a directory.
    File,
    /// A directory's smaller entries, together.
    Rest,
}

fn is_zero(n: &u64) -> bool {
    *n == 0
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_clean_and_dirty_stamps() {
        let clean = Revision::parse("9b06a19abc\n", Some(4), RevisionSource::NixDarwin).unwrap();
        assert_eq!((clean.rev.as_str(), clean.dirty), ("9b06a19abc", false));
        assert_eq!(clean.short(), "9b06a19");
        let dirty = Revision::parse("9b06a19abc-dirty", None, RevisionSource::HomeManager).unwrap();
        assert!(dirty.dirty);
        assert!(Revision::parse("unknown", None, RevisionSource::Nixos).is_none());
        assert!(Revision::parse("--output=x", None, RevisionSource::Nixos).is_none());
    }

    #[test]
    fn short_is_safe_on_any_string() {
        let odd = Revision {
            rev: "ééééé".into(),
            dirty: false,
            generation: None,
            source: RevisionSource::Nixos,
            generations: Vec::new(),
        };
        assert!(!odd.is_valid());
        assert_eq!(odd.short(), "ééééé");
    }

    #[test]
    fn missing_history_defaults_to_empty() {
        let json = serde_json::json!({
            "version": 1,
            "host": "h",
            "agent": { "version": "0.1.0", "now": 1 },
            "probes": Probes::default(),
        });
        let status: Status = serde_json::from_value(json).unwrap();
        assert!(status.load_history.is_empty());
    }

    #[test]
    fn disk_nodes_leave_out_what_they_do_not_have() {
        let file = DiskNode {
            name: "a".into(),
            bytes: 1,
            kind: DiskNodeKind::File,
            count: 0,
            children: Vec::new(),
        };
        assert_eq!(
            serde_json::to_value(&file).unwrap(),
            serde_json::json!({ "name": "a", "bytes": 1, "kind": "file" })
        );
        let rest = serde_json::json!({ "name": "", "bytes": 9, "kind": "rest", "count": 3 });
        let rest: DiskNode = serde_json::from_value(rest).unwrap();
        assert_eq!((rest.kind, rest.count), (DiskNodeKind::Rest, 3));
    }
}
