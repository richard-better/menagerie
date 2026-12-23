# Grok — round 1

Subject A is the add-on surfaces (machine readings and choice, Settings overview and pages, the turn-on question). Subject B is the existing machine, disk, trace and history.

```scores
subject: A
Typography: 7.5
Hierarchy: 7
Spacing and density: 7.5
Colour and contrast: 7
Iconography: 7
Consistency and polish: 7.5
Clarity: 6.5
case: Same app: 7.5
case: Informed yes: 6.5
```

```scores
subject: B
Typography: 8
Hierarchy: 8.5
Spacing and density: 8
Colour and contrast: 8
Iconography: 8
Consistency and polish: 8.5
Clarity: 8
case: Same app: 1
case: Informed yes: 1
```

## Notes

A's plugin pages (Certificate, NordVPN Country, NordVPN off) are one template: tagline and toggle, live values, Settings, then What It Does with Commands folded. That is the right depth. Grouped Settings, sage primary, amber for trouble, and the machine chrome (load figure, dot-matrix, device badges, Sync) match B. Light and dark approve dialogs match each other.

The tells that A was added later sit on the machine page and in the question. Readings and Country are Settings-style key/value rows under a health page whose built-in metrics use meters and monospaced figures. The turn-on question names the folder first and offers Show in Finder, but the command is still a template and the sage wash on that block fights Turn On.

B's machine, disk, trace and history already read as one hand: weight before colour, focused views with Back, colour only for kind or phase.

## Fixes

- MUST: Do not fill the command preview with sage. Set it as a monospaced inset in the dialog's own surface colour, and keep sage for Turn On only. Where: `A-approve-light.png`, `A-approve-dark.png`, the `./run {settings.checkout}` panel. Why: Colour and contrast (accent marks action, never decoration); Hierarchy (the wash competes with the primary button).

- MUST: Resolve the command the owner is allowing. Show the line as it will run, not `{settings.checkout}` template syntax. Where: `A-approve-light.png`, `A-approve-dark.png`, the command panel. Why: Informed yes; Clarity.

- MUST: Treat a missing required setting as an empty state that needs a value: amber "Required", and a row that looks like a control to fill, not a caption. Where: `A-off-light.png`, Settings → nord-exit folder. Why: Colour and contrast (amber means needs attention); Clarity; every state is designed.

- SHOULD: Put what is already installed, and the homeserver error, above "Make a plugin" / Copy Prompt. Making one is a level deeper. Where: `A-overview-light.png`, top of the Plugins pane. Why: Hierarchy (common path first).

- SHOULD: Rewrite the turn-on caveat as two short sentences: files changing turns it off; which settings may change without that. Where: `A-approve-light.png`, `A-approve-dark.png`, the paragraph under the command. Why: Typography (line length and density); Clarity; Informed yes.

- SHOULD: Give Readings and Country the machine page's value type (tabular / monospaced figures), not Settings form rows, so they sit with Load, Memory and Disk. Where: `A-machine-light.png`, `A-machine-dark.png`, Readings and Country. Why: Same app; Consistency and polish.

- SHOULD: Split the two globe glyphs. NordVPN and NordVPN Country read as the same item in the sidebar. Where: `A-overview-light.png`, `A-choice-dark.png`, `A-off-light.png`, Plugins list. Why: Iconography; Clarity.

- SHOULD: Make Host and Port look like fields, not static trailing labels. Where: `A-extension-light.png`, Settings group. Why: Clarity.

- SHOULD: Drop "menagerie-agent" and "exit status: 1" from owner-facing copy. Where: `A-overview-light.png`, Other Machines card and the line under it. Why: Clarity.
