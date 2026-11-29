# Menagerie

A menu bar manager for a small fleet of personal machines: pets, not cattle.

Menagerie shows each machine's health, its services, and how far its configuration is ahead of or behind your repo, and syncs it in one click. The plan is in [docs/plans/master-plan-v1.html](docs/plans/master-plan-v1.html).

**Status:** early, and in daily use on one fleet. The agent reports each machine's health and the commit its configuration was built from; the app shows that live, syncs or rolls a machine back (on this Mac behind the system's administrator prompt, or none at all if sudoers allows the exact rebuild command; elsewhere over SSH), and opens a terminal on any machine, using Ghostty's libghostty-vt and an AppKit grid.

## The fleet file

Menagerie reads `~/.config/menagerie/fleet.yaml` (or `$MENAGERIE_FLEET`). With no fleet file, the app opens its window on first launch and offers to create one that lists the Mac it runs on. [examples/fleet.yaml](examples/fleet.yaml) shows a fuller fleet. The app reads the file again every ten seconds; if an edit doesn't parse, it keeps the last fleet that worked and says what to fix.

| Field | Meaning |
| --- | --- |
| `repo`, `branch` | Your checkout of the configuration repo and the branch machines follow (`main` by default). Machines are compared with `origin/<branch>`. |
| `commit_message` | A command that drafts a commit message. It runs in the checkout with the diff on stdin. |
| `machines.<name>.agent` | The machine's agent, such as `http://server:9184`. Without it the machine shows no health or revision. |
| `machines.<name>.ssh` | The SSH destination for syncing and the terminal, such as `me@server`. |
| `machines.<name>.sync` | How to rebuild it: `preset` is `nix-darwin`, `nixos`, `home-manager` or `custom` (with a `command`); `repo` is the checkout on that machine; `flake` overrides the flake output, which defaults to the machine's name. |
| `machines.<name>.services` | Links shown with the machine: `name`, `url`, and optionally `icon` and a `health` URL that answers 2xx. |
| `role`, `device` | A tooltip and an icon: `laptop`, `linux-laptop`, `desktop`, `server`, `box`, `raspberry-pi`, `phone` or `other`. |

A machine is the Mac the app runs on when it carries that Mac's host name, or when its agent is on `localhost` and it has no `ssh`. That Mac is rebuilt directly; every other machine over SSH.

Sync pushes your checkout's unpushed commits, then deploys commits, never a working tree: each machine pulls and builds the commit its checkout is on, so uncommitted edits (often a tool rewriting its own settings) neither block a sync nor end up in one. To deploy them, use Commit Changes… in the window to commit and push them. Set `commit_message` in the fleet file to a command, such as a coding agent's CLI, and it drafts the message from the diff.

## Setting up a machine

**Run the agent.** It is read-only and serves `/status` on `127.0.0.1:9184`. With Home Manager, on macOS or Linux:

```nix
{
  inputs.menagerie.url = "github:richard-better/menagerie";
  # in your Home Manager modules:
  imports = [ inputs.menagerie.homeManagerModules.agent ];
  services.menagerie-agent.enable = true;
  # To reach it from another machine, listen on its Tailscale address:
  # services.menagerie-agent.listen = "100.64.0.12:9184";
}
```

Without Home Manager, run `nix run github:richard-better/menagerie -- --listen ADDR` under your own service manager. The agent has no authentication, so keep it on a private network such as a tailnet. [deploy/home-assistant](deploy/home-assistant/menagerie_agent/README.md) runs it on Home Assistant OS.

**Record which commit built the machine.** Menagerie compares that commit with your checkout. nix-darwin and NixOS report it once the configuration sets it:

```nix
system.configurationRevision = self.rev or self.dirtyRev or null;
```

Home Manager has no equivalent, so a machine that only runs Home Manager writes it into each generation:

```nix
home.extraBuilderCommands = ''
  printf '%s' ${self.rev or self.dirtyRev} > "$out/configuration-revision"
'';
```

**Let it sync.** The machine needs a checkout of the configuration repo at `sync.repo`, on the fleet's branch, with an `origin` it can fetch.

- The Mac the app runs on: nothing more. The rebuild asks for an administrator password, or for none if sudoers allows that exact `darwin-rebuild` command.
- Other machines: key-based SSH that needs no prompt (the app uses `BatchMode`), and for `nixos` and `nix-darwin` a `sudo` that needs no password for the rebuild. `home-manager` needs no `sudo`.

A rebuild on another machine runs there on its own, so it carries on if the connection drops or the app quits, and the app follows it again when it is back. It needs `setsid` or `perl` on that machine, and keeps its log for a week under `~/.local/state/menagerie/jobs`. Cancel stops it there; for a rebuild running as root that takes a `sudo` that may also run `kill`, and without it the app says so and waits. A rebuild on the Mac the app runs on is tied to the app: quitting asks first, then stops it.

## Building

The app requires macOS 27 and Xcode 27.2 (Swift 6.4). It is a Swift package in `macos/`, with native SwiftUI controls and system Liquid Glass chrome. Rust is needed only for the agent and shared crates. Zig 0.17.1 builds the terminal library; `mise install` provides the pinned version.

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

The app starts in the menu bar. Left-click its mark for the fleet popover; right-click to open the fleet window or Settings, edit the fleet file, or quit. While a window is open, Menagerie shows in the Dock and has a menu bar: the Machine menu syncs, opens a terminal, shows the history, commits checkout changes, and selects machines with Command-1 to 9. A terminal opens in the window, or in a window of its own from the Terminal button's context menu. The toolbar's History button (Command-Y) shows the configuration checkout as a commit graph, with badges for origin, your checkout and the commit each machine runs; commits the selected machine is missing have amber dots. Hover or right-click a commit there to roll the machine back to the generation it built. Launch `target/Menagerie.app/Contents/MacOS/Menagerie --show-window` to inspect the full window directly, or use `--show-popover` for the popover. Only run one copy while testing. Use `MENAGERIE_FLEET=/path/to/fleet.yaml` to exercise disposable repositories.

`scripts/build-ghostty` checks out Ghostty commit `573c4a21e02311ae87844af26b6a7a179f82858e`, the revision used by libghostty-rs `4466c0f`, and builds its C library with Zig 0.17.1 for the host architecture and macOS 27.0. SwiftPM's `CGhostty` system-library module links the static archive through a small C bridge. Sources, headers, archives, and the PTY launcher binary stay under ignored `target/` directories. The bundle script runs this prerequisite automatically and signs the launcher as well as the app. No prebuilt Ghostty output is checked in.

[macos/TESTING.md](macos/TESTING.md) describes terminal safety, the legacy-test migration, and real-app verification.

`scripts/bundle` builds `target/Menagerie.app` signed with your Developer ID, and `scripts/bundle --notarize` also notarizes it (with a notarytool keychain profile named `menagerie`). macOS offers Touch ID in the administrator prompt only to notarized apps; other builds get a password field.

Screenshots with `screencapture` need Screen Recording permission for the terminal that runs it.

## Credits

The app uses [Yams](https://github.com/jpsim/Yams) for YAML and [Ghostty](https://github.com/ghostty-org/ghostty) for terminal emulation. Its AppKit/CoreText grid supports mouse selection, copying, and visible-text accessibility.

## License

MIT
