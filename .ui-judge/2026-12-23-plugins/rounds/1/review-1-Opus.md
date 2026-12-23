# Review 1 - Opus

## Subject A

The add-on work sits well inside the app. On the machine page, Readings and Country take the same
section-header rhythm, inset and hairline dividers as Configuration and Services. In Settings the
grouped forms are native, and "What It Does" with Commands folded away is good progressive disclosure.
The approval sheet is the strongest screen. It names the folder first, gives the self-name second, states
the power plainly ("everything your account can on this Mac"), shows the command, and offers Show in
Finder. The weaknesses are in the joins. Values on the machine page don't line up with the grid above
them. The same choice uses two control styles. An error shows in Settings but not on the machine it
affects. Off/on state in the Settings sidebar is shown only by dimming. A required setting reads as
neutral grey with no visible way to fill it in. The approval sheet shows a raw template placeholder.

Screen notes:

- A-machine (light and dark): Readings sets its values right-aligned at x≈655 and x≈1113. Memory, Disk
  and Temperature end at 542, 897 and 1252, and Flake Updates ends at 1252. So the right column stops
  about 140 px short of the content edge, and there is a long empty run between each label and its
  value. "Photo backup 412 GB · 2 days old" is amber, but nothing here says why. The cause ("could not
  reach the bucket") shows only in Settings > Overview. "Country" with rows "studio" and "phone" on
  homeserver's page reads at first as data about those machines. It doesn't say it is the exit country
  this machine routes them through. The pickers here are plain text with a chevron. In Settings the same
  pickers have a round bezelled chevron.
- A-overview: the homeserver error wraps "(exit status: 1)" into a narrow left column. Next to it sits a
  long secondary list "certificate, containers and photo-backup". The error has no action (log, retry).
  This Mac's own add-ons (Certificate, chezmoi, Docker Compose, NordVPN, NordVPN Country) are not listed
  on the overview at all. Their on/off state exists only as dimmed sidebar rows, and dimmed rows read as
  "unavailable", not "off". "nix-darwin · Syncs studio" in Built In has no toggle and no explanation,
  unlike "Deployed commit" above it.
- A-extension: "Now / Certificate / until 22 February" repeats the add-on's name as a row label, and
  "Now" is a weak header. It doesn't say which host or machine the value is for. The machine page shows
  the same kind of value as amber "4 days left", so the same reading has two phrasings and two colours.
  Host and Port show as plain trailing text, and it isn't clear they can be edited.
- A-choice (dark): the Country rows lead, which is right. "Machine: homeserver" sits under Settings, but
  it sets the context for everything above (where the choice takes effect), so it is easy to miss. The
  page is cut at the bottom (a capture artifact).
- A-off: "Required" is grey, the same weight and colour as "Every minute" below it. Nothing marks it as
  the thing blocking this add-on. No field, button or folder picker is visible, so the next step is
  unclear. The setting "nord-exit folder" shares its name with the add-on's own folder "nord-exit"
  (from the approval sheet), which is easy to confuse.
- A-approve (light and dark): good overall. But the code block shows `./run {settings.checkout}`. The
  owner never sees a setting called "checkout", only "nord-exit folder", so the placeholder doesn't map
  to anything on screen. "Its settings can change without that: nord-exit folder." is clumsy, and it
  reads as if the add-on's own folder may change. The sheet doesn't say how often it runs (Every minute
  is on the page behind it), and frequency is part of what is being allowed. The full-width code block
  for one short line has a lot of empty fill.
- Iconography: NordVPN and NordVPN Country share the same globe, so the sidebar can't tell them apart.
  Other glyphs are consistent SF-Symbol-weight outlines sized to their text.

```scores
subject: A
Typography: 7.5
Hierarchy: 7
Spacing and density: 7
Colour and contrast: 7.5
Iconography: 7
Consistency and polish: 6.5
Clarity: 6.5
case: Same app: 7
case: Informed yes: 7
```

## Subject B

Focused views (disk, trace, history) and the machine page share one dark palette, type scale and inset.
The treemap and trace legends carry meaning in colour. Minor: the trace's first row is truncated in the
middle of a word ("unc...mitted").

```scores
subject: B
Typography: 8
Hierarchy: 8
Spacing and density: 8
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 8
Clarity: 7.5
case: Same app: 1
case: Informed yes: 1
```

## Fixes (subject A)

- MUST: Show the command as the owner knows it. Replace `{settings.checkout}` with the setting's
  label or its current value, e.g. `./run <nord-exit folder: not set>`, and reword the last sentence:
  "If its files change, it turns off until you approve it again. Changing its settings (nord-exit
  folder) does not." Where: A-approve-light and A-approve-dark, code block and the paragraph under it.
  Why: Informed yes, Clarity.
- MUST: Make the required setting look like the blocker and give it a control. Show the value as an
  amber "Not set" with a Choose… button (folder picker), and tie the toggle to it ("Set nord-exit
  folder to turn on"). Where: A-off, Settings group, "nord-exit folder / Required" row. Why: Clarity,
  Hierarchy, Colour (amber means needs attention).
- MUST: Surface an add-on's error on the machine it affects. Next to the amber "412 GB · 2 days old",
  show the cause on hover or as a secondary line ("Last run failed: could not reach the bucket").
  Where: A-machine-light and A-machine-dark, Readings, Photo backup row. Why: Clarity; every state
  designed.
- MUST: Align Readings and Country to the page grid. End the right column's values at the content edge
  (x≈1252), as Temperature and Flake Updates do, or put values closer to their labels so there are no
  long empty runs. Where: A-machine-light and A-machine-dark, Readings and Country sections. Why:
  Spacing and density, Consistency and polish.
- SHOULD: Use one picker style for the same choice. The machine page's bare "Japan ⇅" and Settings'
  bezelled chevron should match. Use the native pop-up button in both, or at least the same glyph
  treatment. Where: A-machine (Country) vs A-choice-dark (Country). Why: Consistency and polish,
  Clarity (bare text doesn't look clickable).
- SHOULD: Retitle the machine page's choice section so it says what is chosen and where: e.g. "Exit
  Country" with a secondary "through homeserver", rather than a bare "Country" over other machines'
  names. Where: A-machine, Country section header. Why: Clarity.
- SHOULD: List this Mac's add-ons on the overview with their state (On, Off, Needs a value), and stop
  using dimming as the only on/off signal in the sidebar. Dimmed rows read as disabled. Use full-ink
  labels and a small "Off" or hollow status mark instead. Where: A-overview, main pane and sidebar
  Plugins list. Why: Clarity, Hierarchy.
- SHOULD: Give the overview error room and an action. Put the error on its own full-width line under
  "homeserver" with a Show Log button. Move the add-on list to a secondary line rather than a ragged
  right column. Where: A-overview, Other Machines group. Why: Spacing and density, Clarity.
- SHOULD: Say what "Now" is about and match the machine page's wording. Use "example.com · expires in
  4 days (22 February)", in amber when under the warning threshold, under a header that names the
  machine or host. Where: A-extension-light, "Now / Certificate" row. Why: Consistency and polish,
  Clarity, Colour.
- SHOULD: Add how often it runs to the approval sheet ("and runs every minute:"). Where:
  A-approve-light and A-approve-dark, the line above the code block. Why: Informed yes.
- SHOULD: Move "Machine" above the Country rows, or show it as the group's footer ("Applied on
  homeserver"), since it scopes the choices. Where: A-choice-dark, Settings group, Machine row. Why:
  Hierarchy, Clarity.
- SHOULD: Give NordVPN and NordVPN Country different glyphs (e.g. globe vs a location/arrow glyph), or
  let an add-on declare its symbol. Where: A-overview and the other Settings shots, sidebar Plugins
  list. Why: Iconography.
- SHOULD: Make Host and Port look editable (inline text fields with a visible field on hover or
  focus). Where: A-extension-light, Settings group. Why: Clarity.
