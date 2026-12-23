# Writing a plugin for Menagerie

This is for whoever writes the plugin, a person or a coding agent. It is all you need: do not read or change Menagerie's source, and nothing has to be compiled.

A plugin is a program that `menagerie-agent` runs on the machine it reports on. It prints JSON, and the Mac and iPhone apps draw it. Use one to show a fact about a machine ("Last backup: 3 hours ago"), or to tell Menagerie which commit a machine runs when Nix does not configure it.

A plugin cannot draw its own interface, add buttons, or be started by a request. For a link to a web page with an up or down check, use `services:` in the fleet file instead.

## Files

One folder per plugin, on the machine it reports on:

    ~/.config/menagerie/plugins/<id>/plugin.json
    ~/.config/menagerie/plugins/<id>/run

`$XDG_CONFIG_HOME` replaces `~/.config` when set. `<id>` is 1 to 40 of `a-z`, `0-9` and `-`. The folder, `plugin.json` and the program must belong to you or root and must not be writable by others (`chmod go-w`). The agent notices new, changed and removed plugins within 5 seconds.

## plugin.json

| Field | |
| --- | --- |
| `version` | `1` |
| `run` | The program and its arguments, as a list. `./run` is in the plugin's folder. No shell is involved. |
| `every_s` | How often to run it, from 10. Leave it out for a program that stays running. |
| `timeout_s` | How long a run may take, 1 to 600. Default 30. |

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
| `revision` | Optional: `{ "rev": "<commit hash>" }`, the commit of the fleet's `repo` this machine was deployed from. Menagerie then shows how far behind it is. |

Unknown fields are errors, and all output together stays under 64 KB.

## Rules

- Only read. A plugin runs unasked, so it must not change the machine. Some commands that look like reads do more, such as mounting a disk or starting a service: avoid those.
- Print no secrets: every device of the owner's can read the rows.
- When you cannot find out, print the reason to stderr and exit with another status. Never print a guess, and never report `ok` for something you did not check. "It never happened" is an answer; "I could not look" is a failure. If the two look alike, fail.
- Text such as "3 hours ago" stays as printed until the next run. Run often enough for it to stay true, or print a date.
- Use `attention` sparingly. Something healthy is `ok` with a plain value, with no "OK" or "healthy" in the text.
- Expect a small environment: no terminal, nobody to answer a prompt, and a short `PATH`. Give full paths to tools outside `/usr/bin` and `/bin`, and check that an interpreter exists: `/bin/sh` always does, `python3` and `jq` may not. On macOS, reading Desktop, Documents, Downloads or other apps' data can fail for lack of permission.
- Build JSON with a tool that escapes strings (`jq -n --arg`, Python's `json`) if a value can hold a quote or a backslash.

## Checking your work

    menagerie-agent --check-plugin ~/.config/menagerie/plugins/<id>

It runs the plugin once and prints what it said, or what to fix, and exits with status 1 on a problem. The folder can be anywhere, so you can check copies. A check runs with your terminal's permissions, which on macOS can be more than the agent has: only step 4 below proves that the agent can read what the plugin reads. In the Mac app the agent is at `Menagerie.app/Contents/MacOS/menagerie-agent`.

You are done when:

1. The check passes, and its values match what you find by hand.
2. You have made it fail on purpose, in a copy of the folder whose `run` arguments name a host or a file that does not exist, and the check gives a reason the owner would understand.
3. You have made the `attention` case happen, or shown how it would.
4. The running agent lists it: `curl -s http://localhost:9184/readings`.

Tell the owner what it reads, how often, and that deleting the folder removes it.

## Without a plugin

A script that already runs on its own schedule, such as a backup job, can write the same document, without `revision`, to `~/.local/state/menagerie/readings/<id>.json`. Write it under another name first and rename it, so it is never read half written. The file's modification time counts as when it was said. Check it with `menagerie-agent --check-readings`.

## An example

[`examples/plugins/certificate`](../examples/plugins/certificate) warns when a site's certificate is about to expire.
