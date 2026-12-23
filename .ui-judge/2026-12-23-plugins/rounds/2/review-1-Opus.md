# Review 1 - Opus

## Notes

**A.** The machine page is strong. The load figure has the most weight on the page, the dot-matrix chart and meters share one visual language, and Sync is the only filled button. The trace reads well: the stacked summary bar sits over a Gantt whose colours match it, and the slow steps get amber durations. History is calm, and the pills that put machines on commits are clear. The disk treemap is the weakest of the four. Many tile names are clipped ("Container", "Mobile Documen", "websit", "experiment"), and the colour legend across the top is long. The side panel, though, has good hierarchy (93.69 GB, then Can go, then free space).

**B.** The machine page takes add-ons well. Readings use the same three-column label/value grid as the meters, values right-aligned on the same column edges. Amber appears only on the two readings that need attention. Exit Country uses the same grid with pop-up buttons. The Settings pages are standard grouped forms with consistent section headers ("Settings", "What It Does"), Show in Finder and a Commands disclosure. The approval sheet is honest ("It can do everything your account can on this Mac") and names the folder first. The weak points are naming and wayfinding:
- The machine page says "Readings", Settings says "Plugins", and two entries are called "NordVPN" and "NordVPN Country".
- The Overview names some add-ons by folder ("photo-backup") and the sidebar names others by what they call themselves.
- The machine page doesn't say why homeserver's page offers exit countries for "studio" and "phone".
- Nothing gets you from a reading to its add-on's page.
- The approval sheet shows a required value that is still unset as a placeholder, `./run ‹nord-exit folder›`. It doesn't say the value is missing or what happens if you turn the add-on on without it.

```scores
subject: A
Typography: 8
Hierarchy: 8
Spacing and density: 7.5
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 7.5
Clarity: 7.5
case: Same app: 1
case: Informed yes: 1
```

```scores
subject: B
Typography: 7.5
Hierarchy: 7
Spacing and density: 7.5
Colour and contrast: 7.5
Iconography: 7
Consistency and polish: 6.5
Clarity: 6.5
case: Same app: 7.5
case: Informed yes: 7
```

## Fixes

- MUST: Don't ask to turn on an add-on whose required value is still empty. Either keep the toggle disabled until "nord-exit folder" is chosen, with the Required row as the reason, or replace the code block's placeholder with a plain line such as "nord-exit folder is not set yet; it will not run until you choose one." Where: B-approve-light.png and B-approve-dark.png, the code block `./run ‹nord-exit folder›`; B-off-light.png, the top toggle row. Why: Clarity and Informed yes. The owner can't tell what will actually run.
- MUST: Show where the add-on lives in the approval sheet: its full folder path under the title, or as the command's working directory (for example `~/…/plugins/nord-exit/run`). A bare `./run` doesn't say which files are being trusted, and Show in Finder is the only way to find out. Where: B-approve-light.png and B-approve-dark.png, the subtitle "Calls itself "NordVPN"" and the code block. Why: Informed yes, Clarity.
- MUST: Tell apart the two NordVPN add-ons in the sidebar and on their pages. Use folder-led names, or show each one's folder as a secondary line, so "NordVPN" (shows the country) and "NordVPN Country" (chooses it) can't be mistaken for each other. Where: B-overview-light.png, B-off-light.png and B-choice-dark.png, the sidebar under Plugins. Why: Clarity, Consistency.
- SHOULD: Say on the machine page why a choice about other devices is there. For example, use a secondary line under "Exit Country" such as "Devices leaving through homeserver", or a header tooltip. Right now "studio" and "phone" look like this machine's own settings. Where: B-machine-light.png and B-machine-dark.png, the Exit Country section. Why: Clarity.
- SHOULD: Use one word for add-ons across the app. The machine page heads them "Readings" and Settings calls them "Plugins". Either keep "Readings" only for the values and let each one open its add-on's page (a chevron or context menu, as Disk ›), or make the link between the words obvious. Where: B-machine-light.png, the "Readings" header and its rows; B-overview-light.png, the "Plugins" sidebar section. Why: Consistency, Clarity.
- SHOULD: Name add-ons the same way everywhere. The Overview lists homeserver's add-ons by folder ("certificate, containers and photo-backup"), while the sidebar and the machine page use their own names ("Certificate", "Containers", "Photo backup"). Where: B-overview-light.png, the homeserver row. Why: Consistency.
- SHOULD: Lead the Overview with this Mac. Put the add-ons the owner can actually manage here (Built In, Make a plugin, This Mac's plugins) above "Other Machines", whose own footer says they can't be changed here. Where: B-overview-light.png, the order of the groups. Why: Hierarchy, the common path first.
- SHOULD: Mark an add-on that is off because it needs setup differently from one that is simply off. Show "Needs setup" or an amber dot instead of a grey "Off". Where: B-off-light.png, the sidebar row "NordVPN Off". Why: Colour and contrast (amber means needs attention), Clarity.
- SHOULD: Word the "Now" value the way the machine page does, and label it with what is being watched. Use "example.com" as the label and "until 22 February · 61 days" as the value, not "Certificate" (which repeats the page title) with an absolute date only, while the machine page says "4 days left". Where: B-extension-light.png, the "Now" group. Why: Consistency, Clarity.
- SHOULD: Make Cancel the default button, and Turn On a plain sage button that needs a click, as Gatekeeper-style trust prompts do. Return shouldn't grant full account access. Where: B-approve-light.png and B-approve-dark.png, the bottom-right buttons. Why: Clarity, Informed yes.
- SHOULD: Fix the grammar where a setting's name is dropped into a sentence. "Changing nord-exit folder does not turn it off" should read "Changing the nord-exit folder setting does not turn it off". Where: B-approve-light.png, the footnote. Why: Typography and readability, Clarity.
- SHOULD: Give Docker Compose a glyph other than the cube, which already sits in the main window's foot for a fleet action. Where: B-overview-light.png, the sidebar row "Docker Compose"; compare B-machine-light.png, the bottom-left capsule. Why: Iconography.
- SHOULD: Keep the same rows in "What It Does" on every add-on page. The choice page leaves out "Runs". Add "Runs: When you choose" so the group's shape is predictable. Where: B-choice-dark.png, the "What It Does" group. Why: Consistency.
