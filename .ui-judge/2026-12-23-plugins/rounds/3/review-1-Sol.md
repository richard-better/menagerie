```scores
subject: A
Typography: 7.5
Hierarchy: 7
Spacing and density: 7.5
Colour and contrast: 7
Iconography: 7.5
Consistency and polish: 7.5
Clarity: 7
case: Same app: 8
case: Informed yes: 7
```

```scores
subject: B
Typography: 8
Hierarchy: 8.5
Spacing and density: 8
Colour and contrast: 8
Iconography: 8
Consistency and polish: 8
Clarity: 7.5
case: Same app: 1
case: Informed yes: 1
```

- MUST: Bring the plugin's stated purpose into the approval itself. Keep “nord-exit” in the title as the checked identity, and put “Calls itself ‘NordVPN Status’” and “Lists the exit country of each device” together as the plugin's claims. Keep the bold account-access warning and the run cadence prominent. Where: A-approve-light.png and A-approve-dark.png, between the title and command preview. Why: Clarity and Informed yes improve when the owner can read the stated purpose, the access granted and the run cadence in the same dialog.
- SHOULD: Label the executable and the configured folder separately so `/srv/nord-exit` reads as the value currently in use. Keep the plugin's own path with the Finder action, label the button “Show Plugin in Finder”, and give the full location room to wrap in a disclosure. Where: A-approve-light.png and A-approve-dark.png, identity path, command preview and lower-left button. Why: Typography, Clarity and Informed yes improve when the two locations are distinguishable, long paths are inspectable and the owner knows which folder Finder will open.
- MUST: Make “Choose Folder…” the primary action while the required setting is missing. Explain the prerequisite alongside that control and give the off switch a clearly disabled appearance until a folder is set. Where: A-off-light.png, top switch and “nord-exit folder” row. Why: Hierarchy and Clarity improve when the only step that can unblock activation is also the most obvious control.
- SHOULD: Lead the Photo backup reading with “Could not reach the bucket” in amber and label the size and age as the last successful reading if they are retained from an earlier check. Where: A-machine-light.png and A-machine-dark.png, rightmost item in Readings. Why: Hierarchy and Clarity improve when the failed check is the first result the owner sees and the numbers have an explicit time context.
- SHOULD: Raise the dark-mode contrast of the “Plugins” group heading and the “Off” labels with a legible neutral secondary text colour. Where: A-choice-dark.png, Settings sidebar above Overview and at the trailing edge of the disabled plugins. Why: Colour and contrast improve when section boundaries and plugin states remain readable at the same glance as their row names.
