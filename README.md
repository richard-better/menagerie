# Menagerie

A macOS menu bar manager for a small fleet of personal machines: pets, not cattle.

Menagerie tracks each machine's health, services, and how far its Nix configuration is ahead of or behind your Git repository. From the menu bar or the fleet window, you can sync machines in one click, roll back from a commit graph, or open an embedded terminal powered by Ghostty.

| Fleet window | Menu bar shortcuts |
| --- | --- |
| [![Fleet window](docs/screenshots/fleet.png)](docs/screenshots/fleet.png)<br>Inspect a machine's load, resources and services, and see how far behind it is. | [![Menu bar shortcuts](docs/screenshots/popover.png)](docs/screenshots/popover.png)<br>Sync a machine or open one of its services from the menu bar. |
| **Sync log** | **Sync trace** |
| [![Sync log](docs/screenshots/sync-log.png)](docs/screenshots/sync-log.png)<br>Follow the push, pull and rebuild as it runs. | [![Sync trace](docs/screenshots/trace.png)](docs/screenshots/trace.png)<br>See where a sync's time went: evaluation, downloads, builds and activation. |
| **Commit graph** | **Embedded terminal** |
| [![Commit graph](docs/screenshots/history.png)](docs/screenshots/history.png)<br>See which commit each machine runs, and roll back to a generation. | [![Embedded terminal](docs/screenshots/terminal.png)](docs/screenshots/terminal.png)<br>Run Git commands in the machine's configuration checkout. |
| **What fills a disk** | **Disk rings** |
| [![What fills a disk](docs/screenshots/disk.png)](docs/screenshots/disk.png)<br>See what fills a machine's disk by kind of data, and what could go. | [![Disk rings](docs/screenshots/disk-rings.png)](docs/screenshots/disk-rings.png)<br>See the same folders as rings around their total. |

The screenshots show a made-up fleet that `scripts/gallery` sets up.

## Highlights

- **Live fleet health and drift:** Polls each machine's read-only agent for status and the commit its configuration was built from, comparing it against `origin/<branch>`.
- **One-click sync and rollback:** Pushes your checkout and rebuilds machines via `nix-darwin`, `nixos`, `home-manager`, or a custom command. Roll back to a previous generation or build a specific commit directly from the History commit graph.
- **Resilient remote rebuilds:** Rebuilds on remote machines run detached over SSH, surviving dropped connections and app restarts, with live log streaming and cancellation.
- **Sync traces:** Each sync's log also gives a trace of where its time went, from Nix's own events, and the history shows how long each generation took to build.
- **Built-in terminal:** Open a local or SSH terminal inside the fleet window (or in its own window) backed by Ghostty's `libghostty-vt` and a native AppKit/CoreText grid.
- **What fills a disk:** Click a machine's Disk meter for a treemap of its disk, scanned by its agent with [disktree](https://github.com/tobi/disktree)'s parallel walker, and open folders to see what is in them.
- **Screen sharing:** See and control another machine's screen, from the Mac or the iPhone. The Screen button appears by itself on a machine that shares its screen: a Mac with Screen Sharing turned on, or anything running a VNC server. Sign in with the account you have there; it stays in the device's own keychain.
- **Service links and health checks:** Quick access to each machine's web services with optional HTTP health probes.

## Installing

Menagerie needs macOS 27 on Apple silicon. Install it from [Richard's Homebrew tap](https://github.com/richard-better/homebrew-tap):

```sh
brew install --cask richard-better/tap/menagerie
```

Or download the notarized `Menagerie-<version>.zip` from the [latest release](https://github.com/richard-better/menagerie/releases/latest). Update with `brew upgrade --cask menagerie`.

## Discovering Tailscale devices on Mac

With Tailscale installed and connected, click **Add Machines** (+) at the foot of the machine column. Without a fleet file, Menagerie opens **Add Machines** directly. Devices on your account appear first, tagged devices have their own section, and other people’s devices appear below their name and avatar in the two-column grid. Search by owner, name, address, tag or OS. Right-click a device to change its grouping on this Mac, copy its address or open SSH on an online computer.

Click **+** on a card to save the device in the fleet file. The first addition creates the usual starter file with this Mac. A checkmark opens an existing entry. Menagerie matches the Tailscale node ID first, then SSH and agent hostnames or addresses. New computers use their Tailscale IP for SSH. Adding a device neither installs an agent nor starts an SSH session.

Menagerie reads local Tailscale status every 15 seconds while it shows discovery or the fleet file has saved Tailscale nodes. For devices without an agent, the status badge reflects Tailscale availability. Owner names and photos stay out of the fleet file.

## The fleet file

Menagerie reads `~/.config/menagerie/fleet.yaml` (or the path in `$MENAGERIE_FLEET`). If no fleet file exists on first launch, the app opens its window and offers to create a starter file for this Mac. See [examples/fleet.yaml](examples/fleet.yaml) for a fuller example.

The file is reloaded every 10 seconds. If an edit fails to parse, Menagerie keeps the last working fleet and reports what to fix.

| Field | Meaning |
| --- | --- |
| `repo`, `branch` | Local checkout of your configuration repo and the branch machines follow (`main` by default). Machines are compared with `origin/<branch>`. |
| `commit_message` | Optional command that drafts a commit message from the diff on stdin (runs in `repo`). |
| `machines.<name>.tailscale` | Stable node ID saved by Add Machines for Tailscale discovery and status on Mac. |
| `machines.<name>.agent` | Machine's agent URL, such as `http://server:9184`. Without it, health and revision are omitted. |
| `machines.<name>.ssh` | SSH destination for syncing and the terminal, such as `me@server`. |
| `machines.<name>.ssh_users` | Optional extra Mac terminal logins, e.g. `[deploy, media]`. Sync and history keep using `ssh`. |
| `machines.<name>.sync` | Rebuild config: `preset` (`nix-darwin`, `nixos`, `home-manager`, `custom` with `command`, or the name of a [plugin](docs/extending.md) turned on in Settings), `repo` (checkout path on that machine), and optional `flake` output override (defaults to the machine's name). |
| `machines.<name>.screen` | Where the machine shares its screen, if not on port 5900 of its own address: `host`, `port`, and the `user` to offer when signing in. |
| `machines.<name>.services` | Service links for the machine: `name`, `url`, and optional `icon` and `health` URL (expects 2xx). |
| `role`, `device` | Tooltip text and device icon: `laptop`, `linux-laptop`, `desktop`, `server`, `box`, `raspberry-pi`, `phone`, or `other`. |

A machine is treated as the local Mac when its name matches the Mac's host name, or when its agent is on `localhost` and it has no `ssh` field. The local Mac is rebuilt directly; all other machines are rebuilt over SSH.

Sync pushes unpushed commits from your checkout and deploys commits, never a dirty working tree. Each machine fetches and builds the target commit, so local uncommitted edits do not block a sync or leak into a deploy. To commit and push local changes first, use **Commit Changes...** in the window (using `commit_message` if configured).

## Setting up a machine

### 1. Run the agent

The agent is read-only and serves `/status` on `127.0.0.1:9184`. It also scans its disk when the app asks (`POST /disk/scan`, one scan at a time, in a process of its own) and serves the biggest entries at `/disk`.

On the Mac that runs Menagerie, the agent is in the app: turn on Run the agent in Settings, or choose Run the Agent on this Mac's page, and Share on Tailscale to reach it from your iPhone and other machines. It is a login item, so it runs with the app closed; macOS lists it under Login Items. Settings leaves an agent you already run yourself in place, and can still share it. Use one or the other: turn off the app's agent before you set one up with Home Manager.

With Home Manager on macOS or Linux:

```nix
{
  inputs.menagerie.url = "github:richard-better/menagerie";
  # In your Home Manager modules:
  imports = [ inputs.menagerie.homeManagerModules.agent ];
  services.menagerie-agent.enable = true;
}
```

To reach that one from another machine, turn on Share on Tailscale in the app, or publish it on your tailnet once:

```sh
tailscale serve --bg --http 9184 http://127.0.0.1:9184
```

The agent also reads your other machines' agents every minute and serves what it last knew of them, with each reading's age, at `/network`. It finds them through the machine's own Tailscale client, asks only computers on the same account, and takes from another agent only a reading of a machine it cannot reach itself.

Tailscale tells the agent whose device is asking. `/network` answers the machine itself and devices on the same account; other people's devices on the tailnet get nothing at all. A machine with a Tailscale tag belongs to no account, so its agent cannot tell yours from theirs: any device your tailnet's access rules let through can read `/status`, `/metrics` and `/disk` there, and none can read `/network`. An agent with no Tailscale client beside it, such as the Home Assistant add-on, cannot tell callers apart: it answers `/status` to anyone who can reach it, and has nothing at `/network`. The rest answers anyone else who can reach the port, so keep it off public networks, and put no proxy but `tailscale serve` in front of it.

Without Home Manager, run `nix run github:richard-better/menagerie` under your service manager. For Home Assistant OS, see [deploy/home-assistant](deploy/home-assistant/menagerie_agent/README.md).

### 2. Record the built commit

Menagerie compares each machine's running commit with your checkout.

For `nix-darwin` and `nixos`:

```nix
system.configurationRevision = self.rev or self.dirtyRev or null;
```

For standalone `home-manager`:

```nix
home.extraBuilderCommands = ''
  printf '%s' ${self.rev or self.dirtyRev} > "$out/configuration-revision"
'';
```

### 3. Enable syncing

Each synced machine needs a checkout of the configuration repo at `sync.repo`, on the fleet's branch, with an `origin` remote it can fetch.

- **Local Mac:** No extra setup. Rebuilds prompt for an administrator password, or run without a prompt if `sudoers` allows the exact `darwin-rebuild` command.
- **Remote machines:** Key-based SSH with no interactive prompt (`BatchMode`), plus passwordless `sudo` for `nixos` and `nix-darwin` rebuilds (`home-manager` does not need `sudo`).

Remote rebuilds run detached on the target machine using `setsid` or `perl` and store logs for a week under `~/.local/state/menagerie/jobs`. If the connection drops or Menagerie quits, the rebuild continues and the app reattaches on return. Cancelling a root rebuild remotely requires `sudo` permission to run `kill`; otherwise Menagerie reports that and waits. Local rebuilds are tied to the app and stop if you quit after confirming.

## Using the app

- **Menu bar:** Left-click for the fleet popover. Right-click to open the fleet window, open Settings, edit the fleet file, or quit.
- **Fleet window:** While open, Menagerie appears in the Dock with a **Machine** menu to sync, open a terminal, view history, commit checkout changes, and switch machines with `Command-1` to `Command-9`.
- **Terminal and SSH** open inline, or in a separate window from the context menu. Add `ssh_users` to choose an account when connecting. Switch User keeps each shell running until it exits or its window closes. Other User opens a one-off login. Command-T opens the default account.
- **Disk (`Command-Shift-D`):** Click the Disk meter for a treemap of what fills the disk, coloured by kind of data (code, toolchains, git, media, caches, apps, the system), four levels deep, with what could go (caches, build output, trash) hatched and listed under Can Go beside it; it is drawn as the scan goes and finished when it is done. The agent scans the disk its meter measures. The switch above it shows the same folders as rings around their total instead, after DaisyDisk. Hover a tile or an arc to see its size and kind, and click one to open the folder under the pointer, with crumbs back up. On a Mac the agent leaves your home folder out unless it has Full Disk Access, because macOS would stop the scan with a privacy prompt for a background agent; add `menagerie-agent` under Privacy & Security, again after an update changes its path in the Nix store.
- **Flake Updates** (Shift-Command-U) shows direct inputs in your checkout. Select an input to inspect its locked revision and up to 20 commit subjects, or open the full comparison on GitHub. Menagerie checks GitHub when you open this view and every 30 minutes while it stays open. It uses the GitHub CLI when available, with public API access as a fallback. Other sources are resolved by Nix at update time.
- **Review Updates** previews only checked inputs. New GitHub revisions are checked by default unless the histories diverged. Right-click the list to select all eligible inputs, just Nix or Homebrew inputs, or none. Menagerie runs `nix flake update` against the checked-out commit and writes the preview to a temporary file. Review the full lockfile diff, then apply locally or commit only `flake.lock` and push the branch. Sync machines separately. Commit any local edits to `flake.nix` and `flake.lock` first.
- **History (`Command-Y`):** Displays the configuration checkout as a commit graph with badges for `origin`, your checkout, and each machine's running commit. Commits the selected machine is missing are marked with amber dots, and commits that built one of its generations carry the generation's number and how long it took to build. Hover or right-click a commit to roll back to its generation or build it, or open the trace of the build that made it.
- For machines using nix-darwin, NixOS or Home Manager, inspect Nix on demand from the relevant view.
  - **History → Nix Generations** compares package versions and changed store paths locally or over SSH. Expand a package and a path to follow references in either direction and see a shortest path from the profile. **History → Builds** shows saved runs and failures. Open a row for its timeline.
  - **Disk → Nix Store** estimates what could become collectible if you removed selected generations. **Machine → Inspect Nix Store** opens it without starting a disk scan. Shared paths count once. These are archive sizes, so disk savings can differ. The preview never deletes anything.
  - **Flake Updates → Inspect Inputs** shows the local lock graph, including follows and separate nixpkgs pins. The magnifying glass in **Configuration** searches options evaluated locally at the checkout commit. Expand an option for definitions and declarations when available. Free-form values show types and sensitive names are filtered.
  - **Sync → Preview Sync** in the arrow menu runs a dry run on the target for the checkout commit. A remote checkout must already contain the commit. The preview does not push, activate or update the lock file. The main Sync button still starts a sync immediately.
- **Sync log and trace:** A sync opens its log, and Log/Trace in the toolbar switches to its trace: the time spent evaluating, checking caches, building and activating, then each step, build and download on one timeline. The newest 20 traces of each machine are kept.

## Building from source

**Requirements:** macOS 27, Xcode 27.2 (Swift 6.4), `mise` (for pinned Zig 0.17.1), a Developer ID Application signing identity for the signed bundle, and Rust for the agent and shared crates.

```sh
mise install
scripts/build-ghostty
swift test --package-path macos
swift format lint --strict --recursive macos/Sources macos/Tests macos/Package.swift
scripts/bundle
open target/Menagerie.app
cargo test --workspace
cargo clippy --workspace --all-targets -- -D warnings
```

- `scripts/build-ghostty` checks out Ghostty commit `573c4a21e02311ae87844af26b6a7a179f82858e` (matching `libghostty-rs` `4466c0f`), builds `libghostty-vt.a` with Zig 0.17.1 for the host architecture and macOS 27.0, and compiles the `MenageriePTYHost` launcher into ignored `target/` directories. `scripts/bundle` runs this automatically, builds the agent with Cargo, and signs the launcher, the agent and the app.
- `scripts/bundle` produces a Developer ID signed `target/Menagerie.app`. Pass `--notarize` to notarize with the `menagerie` notarytool keychain profile (macOS only offers Touch ID in the administrator prompt for notarized apps), or `--release` to also zip it as `target/release/Menagerie-<version>.zip` with its `SHA256SUMS`. [docs/releasing.md](docs/releasing.md) explains how releases are published.
- `scripts/gallery` runs the bundled app as a separate copy against a made-up fleet with fake agents and a scripted rebuild, as in the screenshots above. Pass `--show-popover` to open the popover instead of the window.
- For testing and inspection, launch `target/Menagerie.app/Contents/MacOS/Menagerie --show-window` or `--show-popover`, and set `MENAGERIE_FLEET=/path/to/fleet.yaml` to target disposable repositories. See [macos/TESTING.md](macos/TESTING.md) for testing details.

### The iPhone app

<img src="docs/screenshots/iphone-disk.png" alt="What fills a disk, on iPhone" width="280" align="right">

`ios/` holds an early iPhone app: the fleet with its services, each machine's load and resources, what fills its disk (tap the Disk meter, or Disk in the bar at the bottom, beside History, Screen and Sync; tap a tile or an arc to see what it is, and again to open it; back and forward step through the folders you have seen, and the machine's name at the top lists the folders above), its history as a commit graph to roll back or build from, and a sync with its log.

Pair it with your Mac to give it your fleet: choose Pair iPhone… on the Mac, from the Menagerie menu or the menu bar item's right-click menu, and scan the code with the iPhone's camera or with Scan Code in the app. Both have to be signed in to the same Tailscale account. The code works for one iPhone, for five minutes, and is served on the tailnet only while it shows. The iPhone gets a copy of the fleet file and the SSH host keys of machines that run Tailscale SSH; the Mac's own SSH aliases are written out for it. After that it follows changes to the file through the Mac's agent, which has to be [published on the tailnet](#1-run-the-agent) and recent enough to have `/fleet`. Settings on the Mac lists the paired iPhones and removes them: a removed one keeps its copy but gets no more changes.

Without a Mac to pair with, open a fleet file from iCloud Drive or Files, or copy `fleet.yaml` into Menagerie's folder in Files. The phone reaches the fleet over Tailscale, so the Tailscale app has to be connected:

- Agents and services are read over HTTP, as on the Mac. An agent on `127.0.0.1` can only be read on its own machine, so bind it to its Tailscale address (see above). A machine with no `ssh:` that uses `localhost` in the fleet file, such as the Mac that owns the file, is reached by its name on the tailnet, or as the Mac the phone paired with.
- Sync, Build and Roll Back run the Mac's own remote rebuild scripts over SSH, with no key on the phone: turn on [Tailscale SSH](https://tailscale.com/kb/1193/tailscale-ssh) on each machine (`tailscale set --ssh`, or `services.tailscale.extraUpFlags = [ "--ssh" ]` on NixOS) and allow the phone in the tailnet's SSH policy. In `check` mode Tailscale asks you to sign in now and then; the app opens the page and carries on once you approve. `ssh:` has to name the user (`me@server`), since the phone has no SSH config. The machine pulls its own checkout, so nothing is pushed from the phone.
- The history and drift come from a machine's own checkout, read over the same SSH.
- The first host key each machine shows is trusted and remembered, unless pairing already brought its keys; a machine that shows another later is refused until Forget Host Keys.

Show the Demo in the fleet menu switches to a made-up fleet, down to a screen to point and type at on `studio`. The app shares the fleet file, agent protocol, rebuild scripts and history parsing with the Mac app through `FleetKit` in `macos/Package.swift`.

```sh
mise install
scripts/ios --build   # or scripts/ios, then open ios/Menagerie.xcodeproj
```

## Credits

- [Ghostty](https://github.com/ghostty-org/ghostty) (`libghostty-vt`) for terminal emulation.
- [Yams](https://github.com/jpsim/Yams) for YAML parsing.
- [Xit](https://github.com/Uncommon/Xit) (Apache-2.0) for the commit graph's lane layout and line geometry.

## License

[MIT](LICENSE)
