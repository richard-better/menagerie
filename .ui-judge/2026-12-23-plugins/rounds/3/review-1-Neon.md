# Design Review - Neon

## Scores

```scores
subject: A
Typography: 7.5
Hierarchy: 7.5
Spacing and density: 7.5
Colour and contrast: 7.5
Iconography: 7.5
Consistency and polish: 7
Clarity: 8
case: Same app: 7.5
case: Informed yes: 7.5
```

```scores
subject: B
Typography: 8.5
Hierarchy: 8.5
Spacing and density: 8.5
Colour and contrast: 9
Iconography: 8.5
Consistency and polish: 8.5
Clarity: 8.5
case: Same app: 1
case: Informed yes: 1
```

## Notes

### Subject A
- **Machine page (`A-machine-light.png`, `A-machine-dark.png`)**: `Readings` fits Menagerie's quiet layout well - matching section typography, hairline dividers, 3-column meter alignment, and restrained amber for attention states (`4 days left`, `could not reach the bucket`). `Exit Country` is the main visual break on this page: its flat borderless pills (`Japan`, `Germany`) do not match the Liquid Glass pill style of `Flake Updates >` directly above or the native pop-up pickers used for the same choices in `A-choice-dark.png`, and the `studio`/`phone` labels sit on the outer pill edge while the value text steps inward. In `A-machine-light.png`, `Photo backup` and its stale value `412 GB · 2 days old` sit very close in gray value.
- **Settings (`A-overview-light.png`, `A-extension-light.png`, `A-choice-dark.png`, `A-off-light.png`)**: Strong structure (`Header` -> live `Now`/`Choices` -> `Settings` -> `What It Does`) and clear plain-English copy (`When you look or choose`, `To turn it on, first set "nord-exit folder".`, `Required` in amber). However, in all four active Settings shots, the detail pane title (`Plugins`, `Certificate`, `NordVPN Country`, `NordVPN Status`) renders in muted gray, dimmer than the section headings beneath it (most jarring in `A-choice-dark.png`). On `A-overview-light.png`, `nix-darwin` has an empty trailing edge right below `Deployed commit`'s toggle with no status cue. On `A-extension-light.png`, `61 days left` under `Now` is dimmed to secondary gray while the redundant `Certificate` label stays primary. In the sidebar, `Off` plugins keep full-saturation sage icons identical to enabled plugins.
- **Approval sheet (`A-approve-light.png`, `A-approve-dark.png`)**: Very clear trust model overall - leads with verified folder name (`Turn on "nord-exit"?`), follows with self-declared name, states privilege scope plainly in bold (`It can do everything your account can on this Mac.`), explains re-approval on file changes and the setting exception, and places `Show in Finder` prominently beside `Cancel` and sage `Turn On`. Three details hold it back from a 9: the disk path middle-truncates (`reading...-config`), the command box has visibly uneven vertical padding with dead space beneath the single line, and `<nord-exit folder: /srv/nord-exit>` mixes angle-bracket placeholder syntax with a concrete path at low contrast in dark mode.

### Subject B
- **Baseline (`B-machine-dark.png`, `B-disk.png`, `B-timeline.png`, `B-history.png`)**: Cohesive, calm, high-craft macOS design across four distinct information-dense views. Sage and semantic colors earn their place everywhere, tabular numbers and dot-matrix telemetry read effortlessly, and custom views (treemap, trace timeline, commit graph) share a unified visual hand. Only minor blemishes are clipped labels on narrow treemap cells (`B-disk.png`) and middle truncation on `Push checkout commits` (`B-timeline.png`).

## Fixes

- MUST: Restyle the `Exit Country` pop-up controls to match the page's Liquid Glass button treatment (`Flake Updates >`) or native macOS bordered pop-up pickers (`A-choice-dark.png`), and align the `studio` and `phone` labels cleanly with the control text instead of stepping inward from the outer pill edge. Where: `A-machine-light.png`, `A-machine-dark.png`, bottom `Exit Country` section. Why: Removes the control-style mismatch with the rest of the machine page and Settings, and fixes uneven left alignment under `Readings` (Consistency and polish, Spacing and density, Same app).
- MUST: Render the Settings detail page title (`Plugins`, `Certificate`, `NordVPN Country`, `NordVPN Status`) in primary label color when the window is active instead of muted secondary gray. Where: `A-overview-light.png`, `A-extension-light.png`, `A-choice-dark.png`, `A-off-light.png`, top-left detail pane header. Why: Fixes inverted hierarchy where section headings look more prominent than the page title, and improves dark-mode contrast (Hierarchy, Colour and contrast, Typography).
- MUST: Wrap the full plugin folder path onto two lines in the approval sheet instead of middle-truncating it (`reading...-config`). Where: `A-approve-light.png`, `A-approve-dark.png`, second subtitle line under `Turn on "nord-exit"?`. Why: Lets the owner verify the complete path on disk without hidden segments before granting full account access (Clarity, Typography, Informed yes).
- MUST: Tighten vertical padding in the approval sheet's command box so top and bottom insets match (removing the extra blank line below `./run`), and replace the ambiguous muted-italic `<nord-exit folder: /srv/nord-exit>` notation with higher-contrast, unambiguous argument formatting. Where: `A-approve-light.png`, `A-approve-dark.png`, rounded command box under `Every minute, it runs:`. Why: Fixes lopsided box spacing, improves dark-mode legibility, and makes clear what is actually passed when `./run` executes (Spacing and density, Colour and contrast, Clarity, Informed yes).
- SHOULD: Style the live reading value (`61 days left`) under `Now` in primary text weight/color instead of muted secondary gray. Where: `A-extension-light.png`, `Now` section card, trailing value. Why: Emphasizes the live value over the repeated `Certificate` label and aligns with how values are emphasized on `A-machine-light.png` and `A-choice-dark.png` (Hierarchy, Consistency and polish).
- SHOULD: Add a muted trailing status label (such as `Always on`) to `nix-darwin` under `Built In` so its row does not sit blank beneath `Deployed commit`'s toggle. Where: `A-overview-light.png`, `Built In` section, `nix-darwin` row. Why: Clarifies that `nix-darwin` is active without a switch and makes rows inside the same card visually consistent (Clarity, Consistency and polish).
- SHOULD: Use a muted secondary icon color instead of full-saturation sage for `Off` plugins (`chezmoi`, `Docker Compose`, `NordVPN Status`) in the Settings sidebar. Where: `A-overview-light.png`, `A-extension-light.png`, `A-choice-dark.png`, `A-off-light.png`, left sidebar under `Plugins`. Why: Makes enabled vs off plugins scannable at a glance and reserves sage accent color for active state (Iconography, Colour and contrast, Hierarchy).
- SHOULD: Increase contrast between the `Photo backup` label and its stale last reading (`412 GB · 2 days old`) in light mode so the three-line reading block (`label` / `last reading` / `amber error`) separates cleanly. Where: `A-machine-light.png`, `Readings` section, right column (`Photo backup`). Why: Makes the stale value clearly distinct from its field label without losing the muted stale cue (Hierarchy, Colour and contrast).
- SHOULD: Align the `Commands` row label inside `What It Does` with `Runs` and `Files` above it (for example by placing the disclosure chevron on the trailing edge or outdenting the leading chevron) instead of indenting `Commands` inward. Where: `A-extension-light.png`, `A-off-light.png`, `What It Does` section, bottom row (`> Commands`). Why: Keeps a consistent left text axis across all rows in the same grouped card (Spacing and density, Consistency and polish).
