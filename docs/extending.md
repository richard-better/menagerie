# Writing a plugin for Menagerie

This is for whoever writes the plugin, a person or a coding agent. It is all you need: do not read or change Menagerie's source, and nothing has to be compiled.

A plugin does one or both of these:

- **It says something about a machine**, such as "Last backup: 3 hours ago". It is a program that `menagerie-agent` runs on that machine. It prints JSON, and the Mac and iPhone apps draw it. This is `run`, and most of this guide.
- **It syncs machines**: the commands that bring a machine up to date from the fleet's Git repository, such as chezmoi's or Ansible's. The Mac app runs them. This is `sync`; see [Syncing machines](#syncing-machines).

A plugin cannot draw its own interface or add buttons. For a link to a web page with an up or down check, use `services:` in the fleet file instead.

## Files

One folder per plugin, on the machine it reports on:

    ~/.config/menagerie/plugins/<id>/plugin.json
    ~/.config/menagerie/plugins/<id>/run

`$XDG_CONFIG_HOME` replaces `~/.config` when set. `<id>` is 1 to 40 of `a-z`, `0-9` and `-`. The folder, `plugin.json` and the program must belong to you or root and must not be writable by others (`chmod go-w`). The agent notices new, changed and removed plugins within 5 seconds.

A new plugin is off until its owner turns it on, on that machine: in the Mac app's Settings, or with `menagerie-agent --turn-on-plugin <id>`. Changing any file in the folder turns it off again. So:

- **Never turn a plugin on yourself.** The owner looks at it first.
- Keep everything the plugin is made of in its folder: a script elsewhere is refused, since a change to it would go unseen.
- Do not write to the plugin's own folder while it runs. Keep files elsewhere, such as `~/.local/state`.
- A folder cannot be named `commit`, `custom`, `home-manager`, `nix-darwin` or `nixos`: those are Menagerie's own.

## plugin.json

| Field | |
| --- | --- |
| `version` | `1` |
| `run` | The program and its arguments, as a list. `./run` is in the plugin's folder. No shell is involved. |
| `every_s` | How often to run it, from 10. Leave it out for a program that stays running. |
| `timeout_s` | How long a run may take, 1 to 600. Default 30. |
| `sync` | How to sync machines, instead of `run` or beside it. |

Unknown fields are errors.

- **With `every_s`**, the program prints one document and exits with status 0. Prefer this.
- **Without it**, the program stays running and prints one document per line, flushed, whenever it has news. It is started again if it stops. Use this only when starting is expensive.

## The document

```json
{
  "version": 1,
  "max_age_s": 7200,
  "rows": [
    { "label": "Last backup", "value": "412 GB, 3 hours ago", "state": "ok" }
  ]
}
```

| Field | |
| --- | --- |
| `max_age_s` | After this long without a new document the rows turn amber, as the plugin may have stopped. Use at least twice `every_s`. |
| `rows` | Up to 8. |
| `label` | 1 to 40 characters on one line. Name the thing: "Last backup". |
| `value` | 1 to 80 characters on one line. |
| `state` | `ok`, or `attention` when the owner should do something. |
| `revision` | Optional: `{ "rev": "<commit hash>" }`, the commit of the fleet's `repo` this machine was deployed from, if something other than Menagerie deploys it. Menagerie then shows how far behind it is. |

Unknown fields are errors, and all output together stays under 64 KB.

## Rules

These are for `run`.

- Only read. It runs unasked, so it must not change the machine. Some commands that look like reads do more, such as mounting a disk or starting a service: avoid those.
- Print no secrets: every device of the owner's can read the rows.
- When you cannot find out, print the reason to stderr and exit with another status. Never print a guess, and never report `ok` for something you did not check. "It never happened" is an answer; "I could not look" is a failure. If the two look alike, fail.
- Text such as "3 hours ago" stays as printed until the next run. Run often enough for it to stay true, or print a date.
- Use `attention` sparingly. Something healthy is `ok` with a plain value, with no "OK" or "healthy" in the text.
- Expect a small environment: no terminal, nobody to answer a prompt, and a short `PATH`. Give full paths to tools outside `/usr/bin` and `/bin`, and check that an interpreter exists: `/bin/sh` always does, `python3` and `jq` may not. On macOS, reading Desktop, Documents, Downloads or other apps' data can fail for lack of permission.
- Build JSON with a tool that escapes strings (`jq -n --arg`, Python's `json`) if a value can hold a quote or a backslash.

## Checking your work

    menagerie-agent --check-plugin ~/.config/menagerie/plugins/<id>

It runs the plugin once and prints what it said, or what to fix, and exits with status 1 on a problem. The folder can be anywhere, so you can check copies. A check runs with your terminal's permissions, which on macOS can be more than the agent has: only the running agent, once the plugin is on, proves that it can read the same. In the Mac app the agent is at `Menagerie.app/Contents/MacOS/menagerie-agent`.

You are done when:

1. The check passes, and its values match what you find by hand.
2. You have made it fail on purpose, in a copy of the folder whose `run` arguments name a host or a file that does not exist, and the check gives a reason the owner would understand.
3. You have made the `attention` case happen, or shown how it would.
4. You have told the owner what it reads, how often, and that it waits for them to turn it on. Deleting the folder removes it.

Once it is on, `curl -s http://localhost:9184/readings` shows what the running agent makes of it.

## Syncing machines

```json
{
  "version": 1,
  "sync": {
    "apply": [["chezmoi", "apply", "--source", "{repo}", "--no-tty", "--force"]]
  }
}
```

This plugin lives on the owner's Mac, whichever machine it syncs. The fleet file names it: `sync: { preset: <id>, repo: ~/dotfiles }`. The machine needs a checkout at that `repo`, and the programs the commands use.

On a sync, Menagerie goes to the checkout on the machine, over SSH if it is not this Mac, fast-forwards it to the fleet's branch, and runs `apply`. When that works it records the commit, so do not report a `revision` too. The output is the sync's log.

| Field | |
| --- | --- |
| `apply` | Commands, one after another, each a list of a program and its arguments. The first to fail ends the sync. No shell is involved. |
| `rollback` | Commands that go back to `{generation}`. Leave it out unless the machine reports numbered generations. |
| `any_commit` | `true` if `apply` deploys the commit in `{rev}`, whichever it is, and not just what the checkout has. The history then offers to build older commits. |
| `root` | `true` to run them all as root: with `sudo -n` on another machine, and after asking the owner on this Mac. Avoid it: let the tool ask for root where it needs to. |
| `path` | With `root`, the folder on this Mac to find programs named without one. |

These are filled in wherever they appear in an argument:

| | |
| --- | --- |
| `{repo}` | The checkout's folder on the machine, which is also the working directory |
| `{branch}`, `{rev}` | The fleet's branch, and the commit being deployed. As root on this Mac there is no `{rev}` unless an older commit is built. |
| `{machine}` | Its name in the fleet file |
| `{home}` | The home folder of the account that syncs |
| `{flake}` | The checkout at that commit as a Nix flake, with the machine's output |
| `{generation}` | For `rollback` |

A program named `./apply.sh` is a script in the plugin's folder. Menagerie sends its text to the machine and runs it with `sh`, whatever its first line says, so write POSIX shell and do not count on other files of the plugin being there.

Nobody can answer a prompt during a sync: use the tool's flags for that, and know what they do. chezmoi's `--force`, for one, overwrites files that were edited on the machine.

`--check-plugin` checks `sync` but does not run it. Do not try it on the owner's machines or checkout. Run the commands yourself against a disposable repository and home folder, and tell the owner what you tried and what you could not.

## Without a plugin

A script that already runs on its own schedule, such as a backup job, can write the same document, without `revision`, to `~/.local/state/menagerie/readings/<id>.json`. Write it under another name first and rename it, so it is never read half written. The file's modification time counts as when it was said. Check it with `menagerie-agent --check-readings`.

## Examples

[`examples/plugins/certificate`](../examples/plugins/certificate) warns when a site's certificate is about to expire. [`examples/plugins/chezmoi`](../examples/plugins/chezmoi) syncs dotfiles.
