# Writing a plugin for Menagerie

This is for whoever writes the plugin, a person or a coding agent. It is all you need: do not read or change Menagerie's source, and nothing has to be compiled.

A plugin does one of these:

- **It says something about a machine**, such as "Last backup: 3 hours ago". It is a program that `menagerie-agent` runs on that machine. It prints JSON, and the Mac and iPhone apps draw it. This is `run`, and most of this guide.
- **It syncs machines**: the commands that bring a machine up to date from the fleet's Git repository, such as chezmoi's or Docker Compose's. The Mac app runs them, on the machine. A tool that runs on one machine and changes others from there, such as Ansible, does not fit yet. This is `sync`; see [Syncing machines](#syncing-machines).

- **It offers a choice**, such as the country a device's traffic leaves from. The Mac app draws the picker and runs the commands. This is `choice`; see [Offering a choice](#offering-a-choice).

A plugin cannot draw its own interface or add buttons. For a link to a web page with an up or down check, use `services:` in the fleet file instead.

## Files

One folder per plugin, on the machine it reports on:

    ~/.config/menagerie/plugins/<id>/plugin.json
    ~/.config/menagerie/plugins/<id>/run

`$XDG_CONFIG_HOME` replaces `~/.config` when set. `<id>` is 1 to 40 of `a-z`, `0-9` and `-`. The folder, `plugin.json` and the program must belong to you or root and must not be writable by others (`chmod go-w`). The agent notices new, changed and removed plugins within 5 seconds.

A new plugin is off until its owner turns it on, on that machine: in the Mac app's Settings, or with `menagerie-agent --turn-on-plugin <id>`, which shows what it runs and asks for its fingerprint. Changing any file in the folder turns it off again. So:

- **Never turn a plugin on yourself.** The owner looks at it first.
- Keep everything the plugin is made of in its folder: a program or script of yours elsewhere is refused, since a change to it would go unseen. A tool that is installed is fine by its name alone (`restic`, not `/opt/homebrew/bin/restic`) if it is on the agent's `PATH`, or by its full path inside your script.
- Do not write to the plugin's own folder while it runs. Keep files elsewhere, such as `~/.local/state`.
- A folder cannot be named `commit`, `custom`, `home-manager`, `nix-darwin` or `nixos`: those are Menagerie's own.

## plugin.json

| Field | |
| --- | --- |
| `version` | `1` |
| `run` | The program and its arguments, as a list. `./run` is in the plugin's folder. No shell is involved. |
| `every_s` | How often to run it, from 10. Leave it out for a program that stays running. |
| `timeout_s` | How long a run may take, 1 to 600. Default 30. |
| `sync` | How to sync machines, instead of `run` |
| `choice` | What to choose on a machine, instead of `run`. A plugin has one of the three: for more, write more. |
| `title` | Its name in Menagerie's Settings, where it has a page of its own. Up to 40 characters; the folder's name without it. |
| `description` | One line on what it is for, up to 120 characters |
| `icon` | The name of an SF Symbol, such as `lock.shield` |
| `settings` | What the owner can set, such as a host or a folder. See [Settings](#settings). |

The checker refuses fields it does not know. An older agent leaves them out and says so in Settings, except in `sync`, where it refuses the plugin.

- **With `every_s`**, the program prints one document and exits with status 0. Prefer this.
- **Without it**, the program stays running and prints one document per line, flushed, whenever it has news. It is started again if it stops. Use this only when starting is expensive.

## Settings

Anything the owner may want to change belongs in a setting, not in `run` itself: they can change a setting without having to approve the plugin again.

```json
{
  "version": 1,
  "run": ["./run", "{settings.host}", "{settings.port}"],
  "every_s": 3600,
  "settings": [
    { "name": "host", "label": "Host", "help": "The site to look at" },
    { "name": "port", "label": "Port", "default": "443" }
  ]
}
```

| Field | |
| --- | --- |
| `name` | What the arguments call it, as `{settings.name}`: `a-z`, `0-9` and `-` |
| `label` | What Menagerie's Settings calls it, up to 40 characters |
| `help` | Optional: a line under it, up to 120 characters |
| `default` | Without one, the plugin waits until the owner gives a value |
| `kind` | `text` when left out. `switch` is `on` or `off`, and off by default. `list` is one of `options`. `folder` is the full path of a folder, which the owner picks; only with `run`, since it is on the machine that has the plugin. |
| `options` | For a `list`, up to 32: `[{ "value": "daily", "label": "Every day" }]` |

Up to 8. They work in the arguments of `run` and of the commands in `sync`, not as the program to run. A value is text of up to 200 characters on one line that does not start with `-`. It arrives as a part of one argument, whatever is in it. In a script, quote it (`"$1"`), and never pass it to `eval` or `sh -c`.

Settings are not for secrets: they are kept in plain text. Have the plugin read a secret from where the owner already keeps it.

The owner changes them in the Mac app's Settings, or with `menagerie-agent --set-plugin <id> <setting> <value>`.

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

The checker refuses unknown fields, and all output together stays under 64 KB. A run that fails leaves the last rows in place until `max_age_s`, with the reason in Settings.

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

Give settings after the folder, such as `host=example.com port=8443`. It runs the plugin once and prints what it said, or what to fix, and exits with status 1 on a problem. The folder can be anywhere, so you can check copies. A check runs with your terminal's permissions, which on macOS can be more than the agent has: only the running agent, once the plugin is on, proves that it can read the same. In the Mac app the agent is at `Menagerie.app/Contents/MacOS/menagerie-agent`.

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

On a sync, Menagerie goes to the checkout on the machine, over SSH if it is not this Mac, fast-forwards it to the fleet's branch, and runs `apply`. When that works it records the commit, so do not report a `revision` too. The output is the sync's log. If the checkout has changes that are not committed, the machine shows as modified.

| Field | |
| --- | --- |
| `apply` | Commands, one after another, each a list of a program and its arguments. The first to fail ends the sync. No shell is involved. |
| `any_commit` | `true` if `apply` deploys the commit in `{rev}`, whichever it is, and not just what the checkout has. The history then offers to build older commits. |
| `root` | `true` to run them all with `sudo -n`. Only for other machines: on the Mac itself Menagerie refuses. Avoid it, and use root only for the command that needs it. |

These are filled in wherever they appear in an argument:

| | |
| --- | --- |
| `{repo}` | The checkout's folder on the machine, which is also the working directory |
| `{branch}`, `{rev}` | The fleet's branch, and the commit being deployed |
| `{machine}` | Its name in the fleet file |
| `{home}` | The home folder of the account that syncs |
| `{flake}` | The checkout at that commit as a Nix flake, with the machine's output |

A program named `./apply.sh` is a script in the plugin's folder. Menagerie sends its text to the machine and runs it with `sh`, whatever its first line says, so write POSIX shell and do not count on other files of the plugin being there.

### Timing its work

Every sync gets a trace: a timeline of where its time went. A line the tool prints that ends in `...` starts a section of it. For more, print an event on a line of its own when a piece of work starts and when it ends:

```
@menagerie {"start":"web","name":"Restart web","kind":"deploy"}
@menagerie {"stop":"web"}
```

| Field | |
| --- | --- |
| `start`, `stop` | A name of your own for this piece of work, the same in both |
| `name` | What the log and the trace call it, up to 120 characters |
| `kind` | `download`, `build`, `deploy`, `check`, or leave it out. It gives the colour, and its share of the summary. |
| `parent` | The `start` of the work this is a part of, while that runs. Work can also run side by side. |

Menagerie takes the time from when the line is printed, so print it at the moment, and flush it. Work still open when the sync ends is closed then. A line it cannot read is shown as it is.

### Trying it

Nobody can answer a prompt during a sync: use the tool's flags for that, and know what they do. chezmoi's `--force`, for one, overwrites files that were edited on the machine.

`--check-plugin` checks `sync` but does not run it. Do not try it on the owner's machines or checkout. Run the commands yourself against a disposable repository and home folder, and tell the owner what you tried and what you could not.

## Offering a choice

```json
{
  "version": 1,
  "title": "NordVPN Country",
  "choice": {
    "title": "Exit Country",
    "list": ["./list.sh", "{settings.checkout}"],
    "set": ["./set.sh", "{settings.checkout}", "{subject}", "{option}"]
  },
  "settings": [{ "name": "checkout", "label": "nord-exit folder" }]
}
```

For picking one of a few options for one or more things. Like a sync, this plugin lives on the owner's Mac and its commands run on another machine, or on the Mac itself: the owner picks which in Settings, so do not make a setting called `machine`. That machine needs the programs the commands use, and nothing else.

`list` prints what there is, and what is so now:

```json
{
  "version": 1,
  "options": [{ "id": "de", "label": "Germany" }, { "id": "jp", "label": "Japan" }],
  "subjects": [{ "id": "100.70.0.1", "label": "macbook", "option": "de" }]
}
```

| Field | |
| --- | --- |
| `options` | Up to 64. `id` goes to `set`; `label` is shown, up to 40 characters. |
| `subjects` | Up to 64 things to choose for. A device's `id` is its Tailscale IPv4 address, and its `label` its name: that is how Menagerie knows which one to show where. |
| `option` | The `id` of what it has now. Leave it out if it has none. |

An `id` is up to 100 characters on one line and does not start with `-`.

Each device shows its own choice, not the machine that makes it so: a machine of the fleet on its page, on the Mac and the iPhone, and an iPhone paired with the Mac in its own list of machines. The plugin's page in the Mac's Settings has them all, for what has no page, such as a television. The iPhone gets the plugin from the Mac once it is turned on there, with its settings, and runs the same commands over Tailscale SSH, so the machine needs an `ssh:` in the fleet file.

`set` makes `{option}` so for `{subject}`, with IDs `list` gave. Menagerie then runs `list` again and shows what that says, so read the real state there and never repeat what was asked. Fail with a reason on stderr when it cannot be done.

- `list` only looks. Menagerie runs it whenever the choice is on screen.
- Each command has 30 seconds, and nobody can answer a prompt.
- `{machine}` and `{home}` are filled in too. Scripts are sent to the machine as in a sync: POSIX shell, one file each.
- A change should be one the owner can undo by choosing again. Do not offer one that could cut the machine off from them.

`--check-plugin` checks `choice` but does not run it. Check what `list` prints with `sh list.sh ... | menagerie-agent --check-choices`, against stand-ins for the programs it uses, and try `set` the same way.

## Examples

[`examples/plugins/certificate`](../examples/plugins/certificate) warns when a site's certificate is about to expire. [`examples/plugins/chezmoi`](../examples/plugins/chezmoi) syncs dotfiles, and [`examples/plugins/compose`](../examples/plugins/compose) a Docker Compose project, timing its work. [`examples/plugins/nord-exit`](../examples/plugins/nord-exit) shows which country each device leaves from, and [`examples/plugins/nord-country`](../examples/plugins/nord-country) chooses it.
