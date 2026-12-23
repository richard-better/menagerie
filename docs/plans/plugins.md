# Plugins, the mesh and exits

Status: an exploration from 2026-12-23. Readings, syncs, timed work and choices on the Mac are built.

## The rule

Plugins provide data in a few shapes, and Menagerie draws each shape. A new need gets a new shape, never a view of the plugin's own.

| Shape | Where it runs | Built |
| --- | --- | --- |
| Rows | The machine it is about, by its agent | Yes |
| A commit | The same | Yes |
| A sync, with its timed work | The controller, on the machine, over SSH | Yes |
| A choice | The same as a sync | On the Mac |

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
- The owner picks the machine it runs on in Settings, and it is kept with the plugin's settings. It is not in the fleet file, since an older app refuses a file with a field it does not know. An agent never starts it.
- Menagerie fills `{subject}` and `{option}` only with IDs `list` just gave, as single arguments, and reads `list` again afterwards to show what is so, not what was asked.
- `set` runs with a short time limit, and one at a time for each machine.
- Menagerie draws it as a picker where the subject is, never on the machine that runs it: a machine's on its page, an iPhone's in its own app. Settings on the Mac lists every subject.

It is not a general button. An action with no state to read back, such as restarting a service, is a different shape, and should wait for a plugin that needs it.

## Decided

**The iPhone** is to make choices too, and to sync with the owner's plugins (agreed on 2026-12-23). An approved plugin travels sealed as the fleet file does, which already carries commands, along with its settings. The Mac's agent gives only those turned on there (`GET /plugins/{phone}`), so turning one off on the Mac takes it from the phone. Choices are built; syncing with them is not.

**Settings per plugin** are built: declared in the approved files, with the values kept apart.

## Order

1. nord-exit: approve the node, test it live, then DNS per country and starting after a reboot.
2. Settings per plugin (done).
3. Choices on the Mac, with nord-exit as the first (built, and tried with stand-ins).
4. The same on the iPhone (built, and tried in the demo and against a real agent, not yet over SSH from a phone).
5. Syncing with the owner's plugins from the iPhone.
