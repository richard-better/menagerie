# disktree-scanner (vendored)

The parallel filesystem walker from [disktree](https://github.com/tobi/disktree)
by Tobi Lütke, under the MIT license in `LICENSE`. `menagerie-agent` uses it to
scan a machine's disk for the app's treemap.

Taken from commit `a1d24b2bf3b225e26903838e8ca898f7885b5b83` (release 1.6.0),
`crates/disktree-scanner`. Keep the files close to upstream so later fixes can
be brought over, keep its `rustfmt.toml` (80 columns), and record every change
here.

## What was kept

`walk.rs`, `tree.rs`, `leaves.rs`, `compact.rs`, `names.rs`, `types.rs`,
`mounts.rs`, `stream.rs`, `backend.rs`, `linux.rs` and `macos.rs`, unchanged
apart from the edits below, and `tests/compact_oracle.rs`.

## What was left out

- The cache database and its encoding (`db.rs`, `proto.rs`), the scan session
  that drives them (`session.rs`), and the string pool only they use
  (`strings.rs`). Their dependencies (redb, prost, lz4_flex) go with them.
- The Windows backends (`windows.rs`, `mft.rs`). `lib.rs` refuses to build on
  Windows.
- `tests/integration.rs`, which tests the cache database.

## Changes

- `lib.rs`: declares only the kept modules and re-exports what they define.
- `tree.rs`: removed `TreeArena::dir_subtree_counts`, which only the cache
  database used, and `is_finalized`, which only it called.
- `walk.rs`: `WalkConfig::excluded`, directories the walk never enters on top
  of `never_scanned`; the agent passes folders macOS would show a privacy
  prompt for. The test constructors of `WalkConfig` in `walk.rs` and
  `backend.rs` set it empty.
