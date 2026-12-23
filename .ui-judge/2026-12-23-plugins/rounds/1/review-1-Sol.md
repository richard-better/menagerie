```scores
subject: A
Typography: 7.5
Hierarchy: 7
Spacing and density: 7
Colour and contrast: 7.5
Iconography: 7
Consistency and polish: 7
Clarity: 6.5
case: Same app: 7.5
case: Informed yes: 6.5
```

```scores
subject: B
Typography: 7.5
Hierarchy: 8
Spacing and density: 8
Colour and contrast: 7.5
Iconography: 8
Consistency and polish: 8
Clarity: 7.5
case: Same app: 1
case: Informed yes: 1
```

- MUST: Say when the plugin runs and what folder it receives, using the setting’s visible name and showing whether it has been set. Keep the account-access warning prominent, and spell out that changing the folder takes effect without another approval. Keep the literal command and the Finder button available for inspection. Where: A-approve-light.png and A-approve-dark.png, approval body above and below the command. Why: Clarity and hierarchy. The checked folder and account scope are clear, but the command placeholder and “without that” leave the timing and the effect of a later settings change to inference.
- MUST: Give the required folder a visible field or a “Choose Folder…” button, and explain next to the switch that it needs a folder before it can run. Where: A-off-light.png, “nord-exit folder” row and the switch above it. Why: Clarity. “Required” looks like a read-only status, even though setting the folder is the next step.
- MUST: Make the country value and chevrons look like one native pop-up control, and label the section “VPN Exit Country” so its scope is clear on the homeserver page. Where: A-machine-light.png and A-machine-dark.png, Country section at the bottom, compared with A-choice-dark.png, Country rows. Why: Clarity and consistency and polish. The machine page currently styles the choices almost like the read-only values directly above them and leaves the relationship to the selected machine implicit.
- SHOULD: Label warnings in words, such as “Expires in 4 days” for Certificate, and give Photo backup an explicit state if the amber value represents stale data or a failed check. Retain the size as secondary information when there is a warning. Where: A-machine-light.png and A-machine-dark.png, Readings values in the left column. Why: Hierarchy and colour and contrast. Amber draws the eye, but “412 GB · 2 days old” alone leaves the owner to work out what needs attention.
- SHOULD: Put installed-plugin status ahead of authoring tools, and give the homeserver’s photo-backup failure its own full-width line under the machine. Keep the owner-facing reason on that line and make the exit status available in details. Where: A-overview-light.png, first group and the Other Machines card. Why: Hierarchy, spacing and density, and clarity. The failure currently shares one row with a long plugin inventory, while the occasional authoring action occupies the first group.
- SHOULD: Give Host and Port the same visible affordance for editing that the Country page gives its settings controls, using a consistently aligned field area. Where: A-extension-light.png, Host and Port in Settings, compared with A-choice-dark.png, Machine and When a country is down. Why: Clarity and consistency and polish. The bare values look much like the read-only certificate result above them.
