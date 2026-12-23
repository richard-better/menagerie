# Grok — round 3

A’s machine page is the same object as B’s, with two new bands under Services. Settings is native grouped forms, sage on the primary action, amber only for attention. The add-on surfaces are a shipping app, not a prototype — the miss is hierarchy inside Readings, two layouts for the same choice, and an approve sheet that informs but does not glance.

```scores
subject: A
Typography: 7.5
Hierarchy: 7
Spacing and density: 7
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 7
Clarity: 7.5
case: Same app: 7.5
case: Informed yes: 7
```

```scores
subject: B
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

## Fixes

- MUST: In Readings, a failure must read stronger than a healthy value. "could not reach the bucket" sits as a second amber line under a quiet "412 GB · 2 days old", while "14 running" is bold primary ink in the middle column. The error is the most important reading and the least obvious. Where: `A-machine-light.png`, `A-machine-dark.png`, Readings, Photo backup column. Why: Hierarchy — the most important thing is the most obvious; weight before size.

- MUST: Do not ellipsize the folder path in the middle of the approve question. The title names "nord-exit", then the path becomes `~/dev/worktrees/menagerie/reading...-config/menagerie/plugins/nord-exit`. Checking the folder is the point of the question; the owner should see the full location at a glance, wrapping onto another line if needed. Show in Finder is the look-closer, not a substitute for seeing the path. Where: `A-approve-light.png`, `A-approve-dark.png`, subtitle under the title. Why: Informed yes, Clarity — from the question alone, the folder being turned on must be checkable without opening another window.

- SHOULD: Give the same choice one layout. On the machine, Exit Country is two captioned pop-ups in a sparse row (label above, control below, empty field to the right). In Settings it is a grouped list, label left and value right. Pick the Settings pattern on the machine, or a compact two-column row that uses the same alignment as Memory / Disk / Temperature. Where: `A-machine-light.png`, `A-machine-dark.png`, Exit Country; `A-choice-dark.png`, Exit Country group. Why: Consistency and polish, Same app, Spacing and density.

- SHOULD: Inside Readings, a warning and a failure should not share one amber treatment at one size. "4 days left" is a countdown; "could not reach the bucket" is a break. Keep amber for attention, but let the failure take the value line (not a footnote under a healthy-looking size). Where: `A-machine-light.png`, `A-machine-dark.png`, Certificate vs Photo backup. Why: Hierarchy, Colour and contrast — accent marks state, and the states are not the same.

- SHOULD: Name the thing the reading is about. "Certificate" / "4 days left" does not say which host; the plugin page holds `example.com` one screen away. Put the host on the machine (and on the Now row, which currently repeats the page title "Certificate"). Where: `A-machine-light.png`, `A-machine-dark.png`, Readings, Certificate; `A-extension-light.png`, Now. Why: Clarity.

- SHOULD: Make the permission line and the inspect path three beats, not a paragraph plus two caveats. "It can do everything your account can on this Mac." is the right sentence and already bold. The command block earns its place. The two notes about files vs the folder setting are easy to skip and look like footer copy. One secondary line: files changing turns it off; changing the setting does not. Where: `A-approve-light.png`, `A-approve-dark.png`, body of the sheet. Why: Informed yes, Typography — long text should scan; at a glance is the 9.

- SHOULD: If a required setting blocks turning on, the switch should look unavailable, and the Required row should be the thing you do next. The helper "To turn it on, first set "nord-exit folder"." is clear but the header switch still reads as a normal Off toggle; the quotes around the setting name are noise. Where: `A-off-light.png`, header switch, helper, Settings row. Why: Clarity, Hierarchy — every state is designed; the common path shows first.

- SHOULD: In Built In, do not put a toggle on one row and a dead label on the next without a reason in the row. "Deployed commit" can be switched; "nix-darwin" cannot. A new owner will try the second row. Where: `A-overview-light.png`, Built In group. Why: Clarity, Consistency and polish.

- SHOULD: Title the Overview pane Overview, or select Plugins as a category without a child named Overview. The sidebar says Overview is selected; the detail title says Plugins. Where: `A-overview-light.png`, window title vs sidebar. Why: Consistency and polish.

- SHOULD: Drop the glyph in the plugin header row (shield, flag, globe). The sidebar already has that icon; repeating it beside the one-line description is decoration. Where: `A-extension-light.png`, `A-choice-dark.png`, `A-off-light.png`, description + switch group. Why: Iconography — never decoration.
