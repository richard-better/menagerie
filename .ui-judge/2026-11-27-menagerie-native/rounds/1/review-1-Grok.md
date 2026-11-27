# Review 1 - Grok

Scored from the six listed shots only. Known capture artifacts (real load spike and terse commit subjects, desktop visible through popover glass, Retina window shots scaled down) are ignored.

```scores
subject: A
Typography: 8
Hierarchy: 8
Spacing and density: 7.5
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 8
Clarity: 8
case: Glance: 1
case: Control room: 1
```

```scores
subject: B
Typography: 8
Hierarchy: 8.5
Spacing and density: 7.5
Colour and contrast: 8.5
Iconography: 7.5
Consistency and polish: 7.5
Clarity: 7.5
case: Glance: 1
case: Control room: 1
```

```scores
subject: C
Typography: 7.5
Hierarchy: 7
Spacing and density: 7
Colour and contrast: 7
Iconography: 7
Consistency and polish: 7
Clarity: 7.5
case: Glance: 7.5
case: Control room: 7.5
```

## Notes

**A.** Numbered steps, one card treatment, accent only on the selected option. Type and contrast are calm. Miniature menu-bar previews in the cards earn their place. The display hero is sparse next to the tight option rows, and the gear/eye control has no label, so Settings vs Preview is inferred. A clear chooser.

**B.** Hero spend wins, then the quota bar, then the expensive service. Charts sit under current totals, which is the right order. Type is a real scale (hero number, section names, captions) and the dotted meters carry state (green remaining, yellow near-limit, orange spend). Density is a tool density: Session 2% and Weekly 14% still need the bar to explain them, and "Reset credits 1" arrives with no setup. One mood, one chart language.

**C.** The two views already contain the product: popover as glance, window as control room, sage Sync, amber `↓1`, green online dots on device icons, dot-matrix load and meters, services with live checks, History as a commit graph. Light and dark are the same layout. Craft is a shipping utility.

The misses are hierarchy and one language for attention. In the popover the action is obvious (one sage button on `richard-hp-server`), but drift rides inside that sage pill instead of as the amber `↓1` the window already uses, so "needs you" and "the primary action" share a colour. A circular-arrow control is sliced by the popover's bottom-right corner. `richard-hp-server` and `richard-m4-max` share a laptop silhouette.

In the window, current load is present (`0,00 on 8 CPUs`) and Sync/Terminal/services are all on the selected machine. The 24h chart is still the largest surface, so the idle baseline and the -12h spike outrank the live number. Sage is reused on the selected `24 Hours` segment and on Commit Changes. The dark checkout banner nearly matches the pane. History is a dense, useful graph; HEAD's machine mark is an unlabeled computer icon while `richard-hp-server` gets a named pill, and the clock toolbar button does not read as on. The lower half of the detail pane is vacant, so the checkout row floats in empty space.

Glance: the Sync pill is the first optical hit; a few seconds, not instant, because sage reads as action/healthy and the service glyphs add noise on the same row. Control room: health, Sync, services, and a shell are all on the selected machine; generation/hash, a second `↓1`, the empty chart, and the vacant lower pane keep it off 9.

## Fixes (subject C)

- MUST: Split drift from Sync in the popover: amber `↓1` plus a sage Sync control, same pairing as the window. Where: `shots/C-popover-dark.png`, trailing control on the `richard-hp-server` row. Why: Colour and contrast, Consistency and polish, Glance - amber is attention, sage is the action; one pill encodes both and disagrees with the window.
- MUST: Give `richard-hp-server` a server glyph. Where: `shots/C-popover-dark.png` row icon; `shots/C-window-dark.png` and `shots/C-window-light.png` sidebar. Why: Iconography, Clarity - two machines currently share a laptop silhouette.
- MUST: Inset the circular-arrow control so the popover corner does not clip it. Where: `shots/C-popover-dark.png`, bottom-right of the glass. Why: Consistency and polish - nothing is sliced at an edge.
- MUST: Make current load the first read in the Load block, heavier than the 24h chart. Where: `shots/C-window-dark.png`, `shots/C-window-light.png`, and `shots/C-history-dark.png`, Load block (`0,00 on 8 CPUs` vs the empty dotted chart and -12h spike). Why: Hierarchy - latest state over history.
- MUST: Lift the dark checkout banner so the message and Commit Changes read against the pane. Where: `shots/C-window-dark.png` and `shots/C-history-dark.png`, row below Services. Why: Colour and contrast, Clarity - the light shot already shows a designed strip; the dark one almost vanishes.

- SHOULD: Keep sage on Sync and Commit Changes; give the selected `24 Hours` segment a neutral selected treatment. Where: `shots/C-window-dark.png` / `shots/C-window-light.png` / `shots/C-history-dark.png`, time-range control. Why: Colour and contrast - accent marks action, not a filter.
- SHOULD: Tint the checkout warning amber and leave the button sage. Where: same checkout row as the MUST. Why: Colour and contrast - uncommitted changes is attention.
- SHOULD: Collapse the subtitle to identity plus uptime; put generation and `fe5550f` on the checkout or History. Where: `shots/C-window-dark.png` / `shots/C-window-light.png`, under `richard-hp-server`. Why: Typography, Clarity - one long same-weight inventory line.
- SHOULD: Show the History toolbar button in its on state while the panel is open. Where: `shots/C-history-dark.png`, clock control at the top right. Why: Clarity - the panel answers where you are; the control should too.
- SHOULD: Label every machine badge on the graph the same way (`richard-hp-server`, not a bare computer icon). Where: `shots/C-history-dark.png`, first commit row between `origin/main` and the subject. Why: Iconography, Clarity - origin, checkout, and each machine should be named.
- SHOULD: Drop the word `up` on service rows; keep the green dot and the latency. Where: `shots/C-window-dark.png` / `shots/C-window-light.png` / `shots/C-history-dark.png`, Services. Why: Clarity - healthy is already the dot.
- SHOULD: Pin the checkout row to the bottom of the detail pane (or otherwise fill the vacant lower half) so the void is an intended state. Where: `shots/C-window-dark.png` / `shots/C-window-light.png`, below Services. Why: Spacing and density - every state is designed.
- SHOULD: Give service glyphs more weight on the glass so they hold up over the desktop. Where: `shots/C-popover-dark.png`, icon row under `richard-hp-server`. Why: Colour and contrast - text and symbols over a material need more contrast.
- SHOULD: Let commit subjects use the row width before they ellipsize; keep the relative time. Where: `shots/C-history-dark.png`, subject column. Why: Typography - long text should stay readable when the row has room.
