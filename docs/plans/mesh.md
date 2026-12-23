# Mesh, phone and Screen

Status: agreed on 2026-12-22, in progress. Current source is authoritative once a step has landed.

## What we are building

From any Menagerie app you can see and control every machine you own, over Tailscale. Setting up one device is enough: pairing the iPhone with one Mac brings in the whole fleet. The agent and Nix are optional extras. A machine is useful in Menagerie with only Tailscale and SSH.

In scope: the iPhone app on a real phone, the mesh, Screen, the agent, and the website's downloads. The NordVPN and Tailscale gateway is a project of its own, nord-exit. It now routes each device behind one exit, so its countries are not exits of their own: `plugins.md` says how Menagerie could show and change them.

## Rules

1. **Information spreads, control does not.** Agents share what they know about each other. No agent can act on another machine, and nothing an agent says grants access.
2. **Direct beats relayed.** A reading from the machine itself wins. A relayed one fills a gap, and always shows its age and who saw it.
3. **Identity comes from Tailscale, not from peers.** An agent takes device IDs, addresses and owners from its own Tailscale client. A peer can report a reading for a device we already know. It cannot add a device or change an address.
4. **The Mac's fleet file is the master copy.** The iPhone keeps a synced copy and cannot edit it yet.

## Who can do what

| Level | Example | Can do |
| --- | --- | --- |
| Controller | MacBook, iPhone | See everything; use SSH, Screen, exits and sync |
| Reporter | A server running the agent | Share and read status; control nothing |
| No access | Another person's device on the tailnet | Nothing |

- Controllers hold SSH keys. Menagerie never puts a key on a reporter. SSH access set up outside Menagerie still works, so the app should point it out rather than claim to prevent it.
- `/network` answers this machine and devices on the same Tailscale account. Tagged devices belong to no account, so they do not get it. A Tailscale grant can widen this later.
- Every endpoint refuses a device that Tailscale says belongs to someone else, except on a tagged machine: it belongs to no account and cannot tell, so it answers `/status`, `/metrics` and `/disk` to whatever the tailnet's access rules let through, and keeps `/network` and `/fleet` closed. The Home Assistant add-on has no Tailscale client to ask, so it cannot do this yet. `/status` still answers callers Tailscale does not know, such as those on a private LAN, as it did before.
- Agents listen on loopback and are published with `tailscale serve`, which names the caller in `X-Forwarded-For` and replaces anything the caller put there. Tailscale takes the connection, so macOS never asks about incoming connections and nothing listens on the LAN. Putting any other proxy in front is unsupported.

## The agent

| Endpoint | Answers with |
| --- | --- |
| `GET /status` | This machine, live |
| `GET /fleet/{phone}` | The fleet file, sealed for one paired iPhone |
| `GET /plugins/{phone}` | The choices turned on on this machine, sealed the same way |
| `GET /network` | The last reading of every other machine on the account, with its age and which agent saw it |

- It finds other agents from `tailscale status --json`, with no configuration, and asks only computers on the same account.
- It reads each machine's `/status`. For a machine it cannot reach, it uses the freshest reading from the other agents' `/network`.
- Ages, not timestamps, cross the network, so machines need not agree on the time.
- The Mac app bundles the agent and runs it as a login item, published with `tailscale serve`, so it keeps sharing with the window closed. Where Home Manager already runs one, the app uses that. Done on 2026-12-22.
- Releases gain static Linux builds for x86-64 and ARM64, with an installer for systemd. "Install agent" in the app runs the same installer over SSH.

## Pairing the iPhone

1. The Mac shows a QR code with its Tailscale address and a one-time key that lasts five minutes.
2. The iPhone, on the same Tailscale account, scans it and calls the Mac. The key is never sent: it seals both the request and the answer.
3. The Mac sends the fleet file, what its SSH configuration makes of each `ssh:`, the SSH host keys Tailscale knows, and a key for this phone alone.
4. The iPhone reads every machine directly, and follows the fleet file through the Mac's agent, sealed with its own key. Settings on the Mac removes a phone.

Done on 2026-12-22, and tested between a Mac and the Simulator. Still to do: scanning with a real iPhone.

Left out for now:

- **An SSH key for the phone, and choosing its machines.** The phone uses SSH only to read history and to rebuild, and Tailscale SSH already lets it into machines that run it. A key would add standing access that Menagerie would have to manage and revoke. It is needed once the phone controls a machine without Tailscale SSH, above all a Mac: Tailscale's standard Mac apps cannot host it, so that takes Remote Login and an ordinary key.
- **Relayed readings on the phone.** It does not read `/network` yet, so a machine it cannot reach itself shows as offline even if another agent has seen it.

## Screen

A view beside Terminal on both apps, using [rootshellVNC](https://github.com/kitknox/rootshell-vnc) (MIT), pinned to an exact version. It shares its protocol, drawing and input code between Mac and iPhone and speaks Apple's own login. Before adopting it, test it against a Mac and a Linux machine: login, picture, pointer, keyboard, reconnecting, and use from a real iPhone.

Tested on 2026-12-22 with 0.1.61 from a Mac, against TigerVNC on Debian: a wrong password is refused with a clear error, the first picture took 0.1 s on the same machine, pointer and keyboard arrive intact, and a dropped connection came back in 0.8 s. Both apps have it. Against that server, signing in, pointing, dragging, typing and reconnecting work from the Mac, and the same with touch and turning the phone in the Simulator. Still to do: a Mac with its own login and a real iPhone, which need the owner; servers that listen only on loopback, through SSH; and a desktop to share on the Linux machines.

- Macs need Screen Sharing on and the Mac's own account. Credentials stay in each device's Keychain and are never shared through pairing or `/network`.
- Linux machines need a desktop to share, or a virtual one, listening on loopback and reached through SSH.

## Exits

Switching a machine between existing Tailscale exits, over SSH. The change is made with a timer on the machine that restores the old exit unless the app confirms it can still reach it. The simulated Mesh view stays behind its build flag until this is real.

## Order

1. iPhone: signed builds installed on a real phone, then TestFlight.
2. Agent: `/network`, access checks; then bundled in the Mac app (done).
3. Screen: the test above, alongside 1 and 2.
4. iPhone: pairing and the cached fleet (done); its key and `/network` when they are needed.
5. Linux builds, the installer, and "Install agent". Basic readings over SSH for machines without an agent.
6. Website: a download page with the app (agent included), the iPhone app, and the agent alone. It lists only what can be downloaded.
7. Exits.
