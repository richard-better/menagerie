# Review 1 - Opus

## Notes

**A (settings, light).** A calm, confident settings window. The numbered steps give an obvious reading order, the selected cards use the accent as state only, and each card's title and caption are well weighted. The toolbar's gear and eye buttons are unlabeled and their meaning is unclear, and the "..." on the selected card is a small, faint secondary control. Very good, close to a reference.

**B (dashboard, dark).** Dense but well grouped: the big spend figure leads, each service is a clear section, and dot-matrix charts and quota bars read at a glance with monospaced values. Weaker spots: many accents at once (orange, green, amber, purple "1"), captions such as "Too early in this window to forecast" sit tight under the bars, and the grey secondary text is near the contrast floor. A good shipping app.

**C (Menagerie).**

- *Popover.* The strongest screen. Big bold machine names, a green online badge, and a single sage button holding the sync glyph and `↓1` on the one machine that needs it: the attention case is found without reading. The service tiles are tidy but carry no health signal, so a down service would be invisible here. The popover puts the drift label inside the sage button while the window shows it as a separate amber label beside Sync, which is two ways to show the same thing.
- *Window, top.* The toolbar title and subtitle are small, and the subtitle ("home-manager sync · up 40d · generation 3 · fe5550f") is dense grey text. The action row works: Terminal on the left, amber `↓1` and the sage Sync on the right, and Roll Back behind the ellipsis. The three toolbar icons (refresh, document, history) are unlabeled, and the document icon's meaning is not guessable.
- *Window, body.* About half the detail pane is empty below the checkout row in both window shots, so the screen looks unfinished rather than calm. The load chart spends most of its area on a flat baseline with a single spike, has no y scale, and leaves the current value ("0,00") visually invisible on the chart. Section headings ("Load", "Services") are the same size as body text with slightly more weight, so the type scale is flat and the sections barely separate. Sage appears on the selected "24 Hours" segment and on "Commit Changes…" as well as Sync, which gives the window three sage fills, two of them looking like primary actions. The services grid uses wide fixed columns, which leaves each name, `↗` and status floating with large gaps, and the mix of real glyphs and letter monograms (S, P, B) is uneven in weight. The uncommitted-changes row is low-contrast grey on grey, although it is a state that needs action.
- *History panel.* The graph and badges are compact and the right-aligned relative times scan well. The bold conventional-commit prefix ("feat(wise-agents):") outweighs the subject, so the eye reads types, not changes, and with the panel at this width most subjects are truncated. On the first row an unlabeled laptop icon sits beside the `main` and `origin/main` badges, so it is unclear which machine runs that commit; the second row's machine badge is labeled, which is inconsistent. The amber and hollow nodes are meaningful, but nothing explains them in the panel itself.
- *Light appearance.* It holds up: the dot meters and chart read well in ink and the sage darkens properly. The grey secondary text ("0,00 on 8 CPUs", the checkout message) is weaker in light mode than in dark.

## Scores

```scores
subject: A
Typography: 8
Hierarchy: 8.5
Spacing and density: 8
Colour and contrast: 8
Iconography: 7
Consistency and polish: 8
Clarity: 8
case: Glance: 1
case: Control room: 1
```

```scores
subject: B
Typography: 8
Hierarchy: 8
Spacing and density: 7.5
Colour and contrast: 7
Iconography: 7
Consistency and polish: 7.5
Clarity: 7.5
case: Glance: 1
case: Control room: 1
```

```scores
subject: C
Typography: 6.5
Hierarchy: 6.5
Spacing and density: 5.5
Colour and contrast: 6.5
Iconography: 6.5
Consistency and polish: 6.5
Clarity: 7
case: Glance: 8
case: Control room: 7
```

## Fixes

- MUST: Fill the window's height. Let the load chart and meters grow with the pane (or give the services and checkout state real room) so the detail does not end halfway down with an empty lower half. Where: C-window-dark.png and C-window-light.png, everything below the "Your checkout has uncommitted changes" row. Why: Spacing and density, Consistency and polish; the empty state of the pane currently looks unintended.
- MUST: Keep sage for the one primary action. Make the selected segment of "1 Hour / 24 Hours" a neutral selected segment, and make "Commit Changes…" a glass or bordered button unless it is the machine's main action. Where: C-window-dark.png, load chart header right and checkout row right. Why: Colour and contrast, Hierarchy; Sync should be the only filled sage control in the window.
- MUST: Make the load chart say something at a glance: add a light y scale or ceiling line (for example the CPU count), show the current value at the "now" end, and scale so one spike does not flatten the rest into the baseline. Where: C-window-dark.png, Load chart. Why: Clarity, Hierarchy; the latest state should read before the history.
- MUST: Give the type a scale. Make the machine title larger, the section headings ("Load", "Services") clearly heavier or larger than body, and the meter labels and values slightly larger. Where: C-window-dark.png, toolbar title and section headings. Why: Typography, Hierarchy.
- MUST: Show the uncommitted-changes state as attention, not as grey-on-grey: amber glyph or text and a stronger message, matching how drift uses amber. Where: C-window-dark.png, checkout row. Why: Colour and contrast, Clarity.
- SHOULD: Show drift the same way in both views. Either put the amber `↓1` beside the Sync button in the popover, or put the label inside Sync in the window. Where: C-popover-dark.png, hp-server row; C-window-dark.png, action row. Why: Consistency and polish.
- SHOULD: Pack the services as compact chips or a tighter grid sized to content, with name, status dot and latency together, and make the open action the whole chip rather than a small `↗`. Where: C-window-dark.png, Services. Why: Spacing and density, Clarity.
- SHOULD: Show service health in the popover: mark a down or slow service tile with an amber or red dot so the glance covers services too. Where: C-popover-dark.png, service tile rows. Why: Clarity, Glance.
- SHOULD: In the history panel, weight the subject over the conventional-commit prefix (prefix in secondary colour, subject in primary), and label every machine badge, including the laptop icon on the top row. Where: C-history-dark.png, commit rows and first row badges. Why: Typography, Clarity, Consistency and polish.
- SHOULD: Give the toolbar's document icon a clearer symbol or a tooltip that names what it opens, and check that refresh earns a permanent slot. Where: C-window-dark.png, toolbar top right. Why: Iconography, Clarity.
- SHOULD: Raise the contrast of secondary text in light mode ("0,00 on 8 CPUs", "Peak 15,64", the checkout message). Where: C-window-light.png, load header and checkout row. Why: Colour and contrast.
- SHOULD: Give letter monograms the same visual weight as the real service glyphs (same tile, same stroke weight) so the row looks like one set. Where: C-window-dark.png and C-popover-dark.png, Seerr, Prowlarr and Bazarr. Why: Iconography.
