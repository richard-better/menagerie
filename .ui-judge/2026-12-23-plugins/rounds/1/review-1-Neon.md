# Design Review - Neon

## Scores

```scores
subject: A
Typography: 7
Hierarchy: 7
Spacing and density: 6.5
Colour and contrast: 6.5
Iconography: 7
Consistency and polish: 6
Clarity: 6.5
case: Same app: 6.5
case: Informed yes: 7
```

```scores
subject: B
Typography: 8.5
Hierarchy: 9
Spacing and density: 8.5
Colour and contrast: 8.5
Iconography: 8.5
Consistency and polish: 8.5
Clarity: 8.5
case: Same app: 1
case: Informed yes: 1
```

## Notes

- **Subject B** sets a strong native macOS bar: clear weight-first hierarchy, restrained sage/amber semantics, crisp dot-matrix and timeline visualizations, and consistent Liquid Glass controls across all four screens. Only minor treemap label clipping on narrow cells and one middle-truncated trace label hold it back from higher polish scores.
- **Subject A** integrates cleanly into the machine page's structure and adopts the app's sage/amber palette and plain-spoken copy, so it clearly reads as the same app. Its main gaps are in interactive affordance (borderless inputs, muted pickers on the machine page, greyed-out sidebar items), layout alignment (two-column proximity on the machine page, top-aligned buttons in two-line Settings rows, dimmed Settings titles, indented `Commands` row), and missing schedule/setting-mapping context in the approval sheet.

## Fixes

- MUST: Separate key-value pairs cleanly in the two-column `Readings` and `Country` grids by widening the center gutter, tightening label-to-value proximity, or giving each item a light container so column 1 values do not visually attach to column 2 labels (`4 days left` next to `Containers`, `Japan` next to `phone`). Where: `A-machine-light.png`, `A-machine-dark.png`, `Readings` and `Country` sections at the bottom of the machine page. Why: Spacing and density, Clarity, Same app.
- MUST: Style the `Country` pickers on the machine page as clearly interactive controls in primary ink with a visible control bezel or circular chevron badge matching Settings, instead of muted secondary grey text that reads like passive status (`14 running`). Where: `A-machine-light.png`, `A-machine-dark.png`, `Country` section (`studio` / `Japan`, `phone` / `Germany`). Why: Clarity, Colour and contrast, Consistency and polish, Same app.
- MUST: State the plugin's run cadence (`Every minute`) inside the approval sheet and connect the command's `{settings.checkout}` placeholder directly to the `nord-exit folder` setting label (and show whether a value is set), so the owner knows both how often it runs and what argument it receives without looking behind the dialog. Where: `A-approve-light.png`, `A-approve-dark.png`, center approval sheet body and monospaced command block. Why: Clarity, Informed yes.
- MUST: Give editable plugin settings visible input affordances, add a `Choose...` folder picker for path settings, and highlight missing required values with amber attention styling instead of muted grey `Required` text that looks identical to read-only values (`Every minute`, `until 22 February`). Where: `A-off-light.png`, `Settings` section (`nord-exit folder` / `Required`); `A-extension-light.png`, `Settings` section (`Host`, `Port`). Why: Clarity, Hierarchy, Colour and contrast.
- MUST: Render Settings detail pane titles in primary ink rather than dimmed secondary grey so page titles lead the visual hierarchy over section headers (`Built In`, `Now`, `Settings`, `What It Does`). Where: `A-overview-light.png`, `A-extension-light.png`, `A-choice-dark.png`, `A-off-light.png`, top-left title bar of the right detail pane (`Plugins`, `Certificate`, `NordVPN Country`, `NordVPN`). Why: Hierarchy, Typography, Colour and contrast.
- MUST: Stop dimming turned-off plugins in the Settings sidebar to low-contrast disabled-looking grey, and keep their on/off distinction visible even when selected (currently selecting off `NordVPN` renders the exact same solid sage pill as enabled `Certificate`). Where: `A-overview-light.png`, `A-extension-light.png`, `A-choice-dark.png`, `A-off-light.png`, left sidebar under `Plugins` (`chezmoi`, `Docker Compose`, `NordVPN`). Why: Colour and contrast, Clarity, Consistency and polish.
- MUST: Unify Settings action buttons (`Copy Prompt`, `Show in Finder`) with the app's Liquid Glass capsule button style used in the approval sheet and toolbar, and vertically center trailing controls in two-line rows so `Copy Prompt` and the `Deployed commit` toggle do not crowd the top edge of their cards. Where: `A-overview-light.png`, `Make a plugin` and `Built In` cards; `A-extension-light.png`, `A-choice-dark.png`, `A-off-light.png`, `What It Does` (`Show in Finder`). Why: Consistency and polish, Spacing and density, Same app.
- SHOULD: Let the amber error text in `Other Machines` span the full row width below the machine name and plugin list instead of wrapping awkwardly inside the left half of the card. Where: `A-overview-light.png`, `Other Machines` card (`homeserver`, `photo-backup: could not reach the bucket (exit status: 1)`). Why: Spacing and density, Typography.
- SHOULD: Use a neutral surface fill rather than a sage-green tint for the command preview box in the approval sheet so the sage accent stays reserved for the primary `Turn On` action and does not subtly read as safe or approved on an untrusted command. Where: `A-approve-light.png`, `A-approve-dark.png`, monospaced `./run {settings.checkout}` container. Why: Colour and contrast, Informed yes.
- SHOULD: Align the approval sheet's header icon cleanly with its two-line title block (either vertically centered across both lines at a slightly larger size or with the subtitle flush left) so the left edge does not step in and back out before the body paragraph. Where: `A-approve-light.png`, `A-approve-dark.png`, sheet header (`Turn on "nord-exit"?` / `Calls itself "NordVPN"`). Why: Iconography, Consistency and polish.
- SHOULD: Align `Commands` with the left edge of `Runs` and `Files` (for example by placing the disclosure chevron on the trailing edge) and trim the extra bottom padding inside the `What It Does` card when collapsed. Where: `A-extension-light.png`, `A-choice-dark.png`, `A-off-light.png`, bottom row (`> Commands`) of `What It Does`. Why: Consistency and polish, Spacing and density, Iconography.
- SHOULD: Give the `Country` section on the machine page a more descriptive heading (such as `NordVPN Country` or `Exit Country`) so listing `studio` and `phone` on `homeserver`'s page is immediately clear without visiting Settings. Where: `A-machine-light.png`, `A-machine-dark.png`, `Country` section header. Why: Clarity.
- SHOULD: Distinguish adjacent sidebar plugins that share the same globe icon (`NordVPN` and `NordVPN Country`) and warm the light-mode Settings canvas slightly to match the light machine window's stone-neutral palette. Where: `A-overview-light.png`, `A-extension-light.png`, `A-off-light.png`, left sidebar and detail background vs `A-machine-light.png`. Why: Iconography, Colour and contrast, Same app.
