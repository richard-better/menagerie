//! Where Menagerie keeps its state on this machine.

use std::path::PathBuf;

/// `$XDG_STATE_HOME/menagerie`, else `~/.local/state/menagerie`.
pub fn folder() -> PathBuf {
    let set = |name| std::env::var_os(name).filter(|v| !v.is_empty());
    set("XDG_STATE_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(set("HOME").unwrap_or_default()).join(".local/state"))
        .join("menagerie")
}
