//! `disktree-scanner`: high-efficiency filesystem scanner with a compact
//! directory/packed-leaf arena tree.
//!
//! Vendored from disktree; see this crate's README for what was kept and
//! what changed.

pub mod backend;
pub(crate) mod compact;
pub(crate) mod leaves;
#[cfg(target_os = "linux")]
mod linux;
#[cfg(target_os = "macos")]
pub mod macos;
pub mod mounts;
pub(crate) mod names;
pub mod stream;
pub mod tree;
pub mod types;
pub mod walk;

#[cfg(windows)]
compile_error!("the vendored disktree scanner leaves out its Windows backend");

pub use backend::{DirEntryMeta, ScanBackend};
pub use mounts::space_info;
pub use stream::{
    StreamConfig, StreamItem, stream_walk, stream_walk_with_config,
};
pub use tree::{
    ArenaNode, ChildEntriesIter, ChildrenIter, DirectLeavesIter, HardlinkEntry,
    NodeFlags, NodeId, RawLeaf, RawLeafRef, TreeArena,
};
pub use types::{
    Metric, NodeKind, ScanOptions, ScanStats, SpaceInfo, SubtreeStatus,
    unix_now,
};
pub use walk::{
    DirFreshness, DirTallyHook, PauseGate, SkipOracle, WalkConfig, WalkOutcome,
    WalkProgress,
};
