# Plugins, the mesh and exits

Status: an exploration from 2026-12-23. Readings, syncs and timed work are built. Choices, below, are a proposal.

## The rule

Plugins provide data in a few shapes, and Menagerie draws each shape. A new need gets a new shape, never a view of the plugin's own.

| Shape | Where it runs | Built |
| --- | --- | --- |
| Rows | The machine it is about, by its agent | Yes |
| A commit | The same | Yes |
| A sync, with its timed work | The controller, on the machine, over SSH | Yes |
| A choice | The same as a sync | Proposed |

## Which parts of the mesh can be plugins

| Part | Plugin? | Why |
| --- | --- | --- |
| Finding machines, who owns them, who may ask | No | Everything else, plugins included, trusts it. |
| Relaying readings between agents | No | It is how plugins' rows would travel. |
| Pairing, SSH, Screen | No | They hold keys and passwords. |
| Showing which exit or country a device uses | Yes, as rows | `examples/plugins/nord-exit` does it today. |
| Changing a device's country behind an exit | Yes, as a choice | The gateway owns the routes. The device keeps its exit, so it stays reachable. |
| Changing a machine's Tailscale exit | No | A wrong one can cut the machine off. It needs the timer in `mesh.md` that puts the old one back, which only Menagerie can keep. |

A single Mac needs none of it. With no fleet file the fleet is that Mac, and what is about other machines stays out of the way until there is another.

## nord-exit

nord-exit is a gateway of its own, not a part of Menagerie: one Tailscale exit that sends each device through the country set for it. It is a prototype with two fixed countries.

It already has the two commands a choice needs, `./shared list` and `./shared set ADDRESS COUNTRY`. It would help if it also:

- printed its countries and routes as JSON
- took a Tailscale device ID, since an address can be given to another device
- said whether a country's tunnel is up, so a choice that would cut the device off can be marked

## Choices

Something a machine can be asked to set for one of several subjects, from a list. For nord-exit the subjects are devices and the options are countries.

```json
{
  "version": 1,
  "choice": {
    "title": "Country",
    "list": ["./list.sh"],
    "set": ["./set.sh", "{subject}", "{option}"]
  }
}
```

`list` prints what there is:

```json
{
  "version": 1,
  "options": [{ "id": "de", "label": "Germany" }, { "id": "jp", "label": "Japan" }],
  "subjects": [{ "id": "100.101.102.103", "label": "MacBook", "option": "de" }]
}
```

- It lives on the controller and is approved there, like a sync. The machine needs nothing and cannot offer a command: control does not spread.
- The fleet file says which machine it runs on. An agent never starts it.
- Menagerie fills `{subject}` and `{option}` only with IDs `list` just gave, as single arguments, and reads `list` again afterwards to show what is so, not what was asked.
- `set` runs with a short time limit, and one at a time for each machine.
- Menagerie draws it as a picker: on the machine that is the subject when its address is in the fleet, and otherwise on the machine that runs it. The simulated country picker is the drawing to start from.

It is not a general button. An action with no state to read back, such as restarting a service, is a different shape, and should wait for a plugin that needs it.

## Open questions

1. **The iPhone.** The owner's plugins are on the Mac, so the phone could not make a choice. An approved plugin could travel with the sealed fleet file, which already carries commands. That is worth it for choices, and would let the phone sync with them too.
2. **Settings per plugin.** `nord-exit` needs the path of its checkout, and changing it in `plugin.json` asks for approval again. Values kept apart from the approved files would fix that. They still reach a command, so they must stay single arguments, and the approval should name them.

## Order

1. nord-exit: approve the node, test it live, then DNS per country and starting after a reboot.
2. Settings per plugin.
3. Choices on the Mac, with nord-exit as the first.
4. The same on the iPhone.
