# Design review - Neon

```scores
subject: A
Typography: 8
Hierarchy: 8.5
Spacing and density: 8
Colour and contrast: 8.5
Iconography: 8
Consistency and polish: 8
Clarity: 8
case: Same app: 1
case: Informed yes: 1
```

```scores
subject: B
Typography: 7
Hierarchy: 6.5
Spacing and density: 6.5
Colour and contrast: 7
Iconography: 7
Consistency and polish: 6.5
Clarity: 7
case: Same app: 7
case: Informed yes: 7
```

## Notes

Subject A sets a cohesive, calm bar: clear hierarchy, restrained sage/amber/green semantics, and crisp alignment across machine, disk, trace, and history views. Subject B fits comfortably into the same Mac app family and brings a genuinely thoughtful approval flow (folder name before self-declared name, exact command preview, `Show in Finder` access), but loses polish in three main areas: unbridged 3-column label/value splits on the machine page, decorative sage tinting and weak hierarchy in Settings, and a few phrasing/emphasis gaps in the approval sheet.

## Fixes

- MUST: Fix label-to-value proximity in the `Readings` and `Exit Country` grids so each label clearly owns its value or picker (for example, stack values under labels, keep label and control tightly paired on the left of each column, or enclose each item in a subtle tile/row like `Services`). Without a full-width meter bar bridging left and right edges, the empty middle of each column is far wider than the inter-column gutter, causing `4 days left` to crowd `Containers`, `14 running` to crowd `Photo backup`, and `Japan` to crowd `phone`. Where: `B-machine-light.png`, `B-machine-dark.png`, `Readings` and `Exit Country` sections at the bottom of the detail pane. Why: Spacing and density, Clarity, Same app.
- MUST: Visually separate and emphasize the full-account privilege warning in the approval sheet, and disambiguate the footnote wording. Add a paragraph break and medium weight to "It can do everything your account can on this Mac." so it stands apart from "Every minute, it runs:", and quote the setting as a setting (e.g. `Changing the "nord-exit folder" setting does not turn it off.`) so it does not read as contradicting "If its files change, it turns off until you turn it on again." when the plugin folder is also named `nord-exit`. Where: `B-approve-light.png`, `B-approve-dark.png`, body copy above the command well and footnote below it. Why: Hierarchy, Clarity, Informed yes.
- MUST: Remove the sage accent tint from unselected Settings sidebar icons, especially on `Off` plugins (`chezmoi`, `Docker Compose`, `NordVPN`). Use monochrome ink (dimmer for `Off` rows) and keep sage for the selected pill and active actions, matching Subject A's monochrome navigation icons and the monochrome plugin icons already used inside Subject B's detail cards. Where: `B-overview-light.png`, `B-extension-light.png`, `B-choice-dark.png`, `B-off-light.png`, left sidebar navigation list. Why: Colour and contrast, Iconography, Consistency and polish, Same app.
- MUST: Add a section header above the bottom card (`Make a plugin` / `This Mac's plugins`) so it does not visually read as part of `Built In`, and establish clear row hierarchy inside the `Other Machines` card (stronger primary weight on `homeserver`, smaller secondary text for its plugin list and error, using display names like `Photo backup` rather than raw folder slugs like `photo-backup`). Where: `B-overview-light.png`, `Other Machines` card at top and unheaded card below `Built In`. Why: Hierarchy, Typography, Consistency and polish.
- MUST: Unify error styling and reading legibility on the machine page with the rest of the app. Render `could not reach the bucket` under `Photo backup` in amber (matching `photo-backup: could not reach the bucket` in `Overview`) rather than tiny muted grey, and raise `Readings` sizing and healthy-value contrast (`14 running`) so readings sit cleanly alongside the meters above. Where: `B-machine-light.png`, `B-machine-dark.png`, `Readings` row (`Containers` and `Photo backup` columns). Why: Colour and contrast, Typography, Consistency and polish.
- SHOULD: Show the plugin's path on disk in the approval sheet and label the bottom-left button `Show Plugin in Finder` (or similar). Because both the plugin folder (`nord-exit`) and a folder setting (`nord-exit folder`) are mentioned, stating the path and naming the button's target clarifies where the code lives and confirms what the button reveals. Where: `B-approve-light.png`, `B-approve-dark.png`, subtitle area and bottom-left button of the modal sheet. Why: Clarity, Informed yes.
- SHOULD: Render active Settings detail titles (`Plugins`, `Certificate`, `NordVPN Country`, `NordVPN`) in primary ink rather than muted grey so the page title leads the bold section headings (`Other Machines`, `Now`, `Exit Country`, `Settings`) beneath it, matching Subject A's active toolbar titles. Where: `B-overview-light.png`, `B-extension-light.png`, `B-choice-dark.png`, `B-off-light.png`, top-left title bar of the detail pane. Why: Hierarchy, Colour and contrast, Same app.
- SHOULD: Clarify how an unset `Required` setting interacts with turning a plugin on. Either disable the top toggle with a short note until `nord-exit folder` is chosen, or surface the missing required setting inside the approval sheet so the owner is not prompted to `Turn On` a plugin that cannot yet run. Where: `B-off-light.png` (top toggle card and `Settings` row `nord-exit folder`) and `B-approve-light.png`, `B-approve-dark.png` (command well and `Turn On` button). Why: Clarity, Consistency and polish.
- SHOULD: Add a short secondary subtitle to the `nix-darwin` row under `Built In` (matching `Deployed commit` above it) explaining why it is built in and has no toggle, so `Syncs studio` makes immediate sense to a new user. Where: `B-overview-light.png`, `Built In` section, second row. Why: Clarity, Consistency and polish.
- SHOULD: Give the live value in the `Now` card (`until 22 February`) primary ink contrast so the current reading stands out ahead of the repeated `Certificate` label. Where: `B-extension-light.png`, `Now` section. Why: Hierarchy, Typography.
