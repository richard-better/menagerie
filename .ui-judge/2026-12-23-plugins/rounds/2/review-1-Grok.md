# Grok — round 2

A is a distinctive shipping fleet app: notched sidebar, dot-matrix load, meters, sage Sync. B’s machine additions use that same hand. Settings is System Settings grouped forms, which matches the settled Settings language, with sage toggles and amber for trouble. The gaps are the same fact said two ways, two ambers of different severity, and an approve question that can run while a required path is still empty.

```scores
subject: A
Typography: 8
Hierarchy: 8.5
Spacing and density: 8
Colour and contrast: 8.5
Iconography: 8
Consistency and polish: 8.5
Clarity: 8
case: Same app: 1
case: Informed yes: 1
```

```scores
subject: B
Typography: 7.5
Hierarchy: 7
Spacing and density: 7.5
Colour and contrast: 7
Iconography: 7.5
Consistency and polish: 7
Clarity: 7
case: Same app: 8
case: Informed yes: 7
```

## Fixes

- MUST: Treat the certificate the same on the machine and in Settings. The machine shows amber “4 days left”; Settings Now is calm “until 22 February” with no attention colour. Where: `B-machine-light.png` / `B-machine-dark.png`, Readings, Certificate; `B-extension-light.png`, Now. Why: Colour and contrast, Consistency and polish — amber means needs attention, and the same fact must not change colour or wording by surface.

- MUST: Do not offer Turn On while a required path is unset. The sheet sits over Required / Choose… and the command is `./run <nord-exit folder>`, a placeholder, not a path the owner can check. Where: `B-approve-light.png` / `B-approve-dark.png`, command box and Turn On; background Settings row. Why: Clarity, Informed yes — from the question alone the owner must know what will run, and how to look closer (Show in Finder cannot show a folder that is not chosen).

- MUST: Do not put a failure in a wrapped subtitle at the same weight as a soft warning in the same row. Photo backup leads with “412 GB · 2 days old” and tucks “could not reach the bucket” under it, in the same amber as “4 days left”. Where: `B-machine-light.png` / `B-machine-dark.png`, Readings, Photo backup column. Why: Hierarchy, Colour and contrast — the eye should land on the broken backup first, and colour should not flatten two different kinds of attention.

- SHOULD: On Settings Overview, name the other machine’s add-ons the way the machine page does (Certificate, Photo backup), not the slug list “certificate, containers and photo-backup”. Where: `B-overview-light.png`, Other Machines card. Why: Consistency and polish, Clarity.

- SHOULD: Give NordVPN and NordVPN Country different one-line descriptions. Both read as “which country each device leaves from” (shows vs chooses). Where: `B-off-light.png`, description row; `B-choice-dark.png`, description row; Settings sidebar. Why: Clarity.

- SHOULD: Set reading numbers in the same monospaced figures as Load and the meters (14, 412 GB, 4). Where: `B-machine-light.png` / `B-machine-dark.png`, Readings values. Why: Typography, Same app.

- SHOULD: Split the approve caveat. “If its files change, it turns off…” is the safety; “Changing nord-exit folder does not turn it off” is the exception and should not share a paragraph. Where: `B-approve-light.png` / `B-approve-dark.png`, body under the command. Why: Hierarchy, Informed yes.

- SHOULD: Do not leave a blank third cell in Exit Country on the machine page. Two choices in a three-up meter grid look unfinished next to Readings above. Where: `B-machine-light.png` / `B-machine-dark.png`, Exit Country. Why: Spacing and density, Consistency and polish.

- SHOULD: Pull “Make a plugin” / Copy Prompt out from under Built In so it is not read as another built-in add-on. Where: `B-overview-light.png`, lower grouped card. Why: Hierarchy, Clarity.
