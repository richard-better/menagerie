# Changelog

What changed in each release of the Mac app and its agent.

## 0.5.0 - 2026-12-17

### Added

- **Nix Explorer** brings generations, store usage, build history, flake inputs, configuration options and Sync Preview together for each machine. Compare generations, trace dependencies and see what Nix expects to build or download before you sync. Available tabs depend on the machine’s profile and checkout.
- **Separate SSH terminals per login.** Add `ssh_users` to a machine in your fleet file to keep a terminal open for each account. Sync still uses the configured `ssh` destination.

### Fixed

- Selecting a machine keeps its sidebar icon and name in place.
- Local checkout notices now appear only on this Mac.

## 0.4.0 - 2026-12-15

### Added

- **Flake Updates** (Shift-Command-U) shows the direct inputs in your checkout. Switch between All, Nix and Homebrew to see locked revisions and dates. For GitHub inputs, click the commit count to compare the locked revision with the tip of the tracked branch.
- **Review before updating.** Update a single input, a selection or all unpinned inputs in the current view. Nix prepares a temporary lockfile so you can review the full diff, including changes to indirect dependencies. Apply it locally or commit the lockfile and push your branch. Sync your machines when you’re ready.

### Fixed

- Remote machines that share a configuration checkout can rebuild in parallel. Once the push finishes, the next sync can use the checkout while the first machine builds.

## 0.3.0 - 2026-12-10

### Added

- **Disk usage.** The Disk meter opens a treemap of what fills the disk, which the machine's agent scans with disktree's parallel walker. It draws four levels at once, after disktree: each folder named above its own entries, tiles coloured by kind of data and hatched where the space can go, and beside the map the entry under the pointer, the biggest folders that can go, and the free space. A switch shows the folder as rings instead, after DaisyDisk. Both move: a live scan's sizes slide into place, and an opened folder grows out of its tile or arc and shrinks back into it, unless Reduce Motion is on. A first scan draws what it has measured every second until it is done. Folders open on click, with crumbs back up, and Scan Again in the toolbar scans afresh. It needs the agent from this release: `/disk` and `/disk/scan`. On a Mac, the agent leaves the home folder out unless it has Full Disk Access.
- **Disk usage on iPhone.** The iPhone app's Disk meter opens the same treemap and rings in a sheet, with the entry you tap, what can go and the free space under them. A second tap opens a folder. Back and forward step through the folders you have seen, as in Files, and the machine's name at the top, over the path, lists every folder above.

## 0.2.0 - 2026-12-07

### Added

- **Sync trace.** A sync's log can switch to its trace from Log/Trace in the toolbar: how long it spent evaluating, checking binary caches, building and activating, then every step, build and download as a bar on one timeline. Work that takes a large share of a long sync has its time in amber, and a running sync's bars grow as it runs.
- **Build times in the history.** Each finished sync's trace is kept with the generation it built, the newest 20 per machine. A generation's badge says how long building it took, and Show Build Trace in a commit's menu opens that build's trace.
- **Rebuilds log Nix's events.** `darwin-rebuild`, `nixos-rebuild` and `home-manager` run with `--log-format internal-json`, which gives the trace its detail. The log still reads as Nix would have printed it.
- **Times from the machine.** A rebuild on another machine writes each log line with that machine's time, so a trace is right even when the log is followed later, after a dropped connection or a relaunch.
- **Waiting for Tailscale.** A sync held by Tailscale SSH in check mode waits for you to sign in instead of failing. The sync log's toolbar offers Sign In to Tailscale, then Sync Again once the sign-in page is open.
- **Fleet actions with one machine.** A window with one machine has no device column, so Refresh and Edit Fleet File sit in its toolbar instead.

### Changed

- The fleet window opens at 940x560, wide enough for a 120-column terminal. The meters sit under the load chart unless the window is wide.
- The popover keeps a line under a machine only for a sync that failed, not one that succeeded or was cancelled.
- Hovering a service icon in the popover shows the service's name. Tooltips did not appear, because the popover opens without activating the app.
- The popover's row highlights follow its rounded corners.

### Fixed

- Only the connection's own banner can supply the Sign In to Tailscale link. Before, a build that printed Tailscale's prompt could put a link of its own behind the button.
- A trace from a machine whose awk is mawk, as on Debian, has the right times.

## 0.1.0 - 2026-11-30

The first release: the native Swift menu bar app for macOS 27, with fleet health and drift, one-click sync and rollback, detached remote rebuilds, the commit graph, and the embedded Ghostty terminal.
