# Changelog

What changed in each release of the Mac app and its agent.

## 0.6.0 - 2026-12-23

### Added

- **Screen sharing.** See and control another machine's screen in the fleet window. The Screen button appears on a machine that shares its screen: a Mac with Screen Sharing turned on, or anything running a VNC server. Sign in with your account on that machine; it is saved only in this Mac's keychain. If the screen is not on port 5900 at the machine's own address, set `screen` in the fleet file.
- **Add machines from Tailscale.** Add Machines lists the devices on your tailnet, grouped by owner, with search. Click + to save one to your fleet file, which is created if you have none. To open SSH without adding a computer, right-click it while it is online. Adding a computer sets up SSH to its Tailscale address but installs nothing there. Its badge shows whether Tailscale sees it online; for load, memory and disk it still needs an agent. Tailscale has to be installed and connected on this Mac.
- **The agent comes with the app.** Turn on Run the agent in Settings to report this Mac's load, memory and disk, with no separate install. It keeps running when Menagerie is closed. It is off by default, and an agent you already run yourself stays in place.
- **Share on Tailscale.** A second switch in Settings, also off by default, lets your other devices read this Mac's agent through `tailscale serve`. It never replaces something else you publish on the same port.
- **Pair an iPhone.** Pair iPhone shows a QR code that gives the Menagerie iPhone app, which is not released yet, a copy of your fleet file. The code works for one iPhone, for five minutes, and both devices must use the same Tailscale account. Later changes to the file reach the iPhone only while this Mac runs an agent from this release and shares it on Tailscale. Settings lists paired iPhones and removes them; a removed one keeps its copy but gets no more changes.
- **Agents keep track of each other.** Every minute, an agent reads the agents it can reach on your other computers over Tailscale, and serves what it last knew of them at `/network`. The Mac app does not show this yet.

### Changed

- **The agent checks who is asking.** With Tailscale on its machine, the agent now refuses devices on your tailnet that belong to other people, for every page including `/status` and `/disk`. `/network` and the fleet file for paired iPhones answer only that machine and devices on the same Tailscale account. Tagged devices and callers from outside the tailnet, such as your home network, can still read the rest, so keep the agent off public networks. A machine with a Tailscale tag belongs to no account, so its agent answers `/status` and `/disk` to any device your tailnet's access rules let through. Without a Tailscale client beside it, as in the Home Assistant add-on, the agent cannot tell callers apart and still answers `/status` and `/disk` to anyone who can reach it.
- **Shared fleet files need this release.** 0.5.0 cannot load a file with the new `tailscale` and `screen` fields. Update every Mac that shares the file before you use Add Machines or set `screen`.
- **Fleet actions in one place.** Add Machines, Pair iPhone, Flake Updates and Settings sit together under the machines in the fleet window. The first two appear only with Tailscale installed, and Flake Updates only when the fleet file names a checkout.
- **Quieter syncs.** A running sync no longer puts a notice above the machine's details; its Sync button shows it and opens the log. A notice appears only when a sync does not succeed or waits for you to sign in to Tailscale, now with a Sign In link. Show Last Log in the Sync button's menu reopens the log afterwards, until you dismiss a failed sync's notice.

### Fixed

- A machine no longer shows how far behind it was before a sync once that sync has ended.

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
