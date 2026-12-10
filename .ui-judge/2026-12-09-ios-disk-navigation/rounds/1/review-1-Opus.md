# Review 1 - Opus

All five share the same cards, treemap and ring, so typography, colour and the card rhythm barely
move between them. What changes the scores is the navigation and the switch, and how much room they
take from the map or how much they clutter the chrome.

## A - title menu, segmented Treemap/Rings in the map card

Notes: the text segmented control is the clearest switch of the five. Both labels say what they
hold and it sits right on top of the map. It costs a full row (about 60 pt) and is heavier than
the map's own labels. Going up depends on the small chevron beside the title. It is a known
iOS 26 pattern, but nothing on the treemap says "you are three folders deep". The ring's centre
chevron is the only in-map way up, and it only exists in rings. The subtitle "studio · scanned
now" does not say where in the disk you are, and the title "Caches" alone does not either.

```scores
subject: A
Typography: 7.5
Hierarchy: 7
Spacing and density: 6.5
Colour and contrast: 7.5
Iconography: 7
Consistency and polish: 7.5
Clarity: 7
case: Going up: 5.5
case: The switch: 7.5
```

## B - breadcrumb in the card, switch in the navigation bar

Notes: the breadcrumb answers "where am I" at a glance, and every level above is one tap away,
with sage meaning "tappable" and the current level in ink. That is the best answer to the owner's
first question. The switch is the weak part. A lone grid or ring glyph in the nav bar capsule
does not say whether it shows the current view or the one you would switch to (here it shows the
current one). It is far from the map it changes, and it crowds Scan Again into a two-button
capsule, which makes the green refresh look like a sibling of the view menu. The "Disk" title
plus the breadcrumb is a good split: screen name above, location in the content.

```scores
subject: B
Typography: 7.5
Hierarchy: 7.5
Spacing and density: 7.5
Colour and contrast: 7.5
Iconography: 6.5
Consistency and polish: 7
Clarity: 7.5
case: Going up: 8.5
case: The switch: 5.5
```

## C - floating bottom bar: up arrow and icon switch

Notes: the map gets the most room, and the bottom bar is thumb-reachable. The selected segment
shows clearly which view is on. But in both shots the glass bar sits over "Can go" and its rows.
That is a known system behaviour, but it reads as a collision: the up arrow covers "Library/Caches"
and the heading. An up arrow alone does not tell you where it goes. Reaching the top takes a long
press nobody will discover, and nothing says where you are beyond "Caches". The switch is at the
far end of the screen from the map when the map is at the top.

```scores
subject: C
Typography: 7
Hierarchy: 6.5
Spacing and density: 6.5
Colour and contrast: 7
Iconography: 7
Consistency and polish: 6
Clarity: 6
case: Going up: 6
case: The switch: 6
```

## D - breadcrumb and icon switch on one row above the map

Notes: this puts both answers where they belong. The path tells you where you are and takes you
anywhere above in one tap. The view switch is a compact segmented pair sitting on the map's own
header row, and the selected pill makes the current view obvious. It costs no extra row compared
with B and frees the nav bar for Scan Again alone, which keeps that button single and legible.
The flaw is visible in both shots: the breadcrumb is clipped at the leading edge ("studio" shows
as ":tudio"), so it looks broken rather than scrolled. On a deeper path it will clip much more.

```scores
subject: D
Typography: 7.5
Hierarchy: 8
Spacing and density: 8
Colour and contrast: 7.5
Iconography: 7.5
Consistency and polish: 6.5
Clarity: 8
case: Going up: 8.5
case: The switch: 8
```

## E - leading title, Back goes up, switch in the navigation bar

Notes: this is the most platform-native and the quietest. The leading title with "scanned 4
seconds ago" is the most specific subtitle of the five. But Back doing double duty is ambiguous.
Nothing on screen says whether Back leaves the disk or goes up a folder, and the way to the top is
a long press. There is no visible path, so "where am I" rests on the word "Caches". The switch has
the same problems as B: an icon-only state, away from the map, sharing a capsule with Scan Again.

```scores
subject: E
Typography: 8
Hierarchy: 7
Spacing and density: 7.5
Colour and contrast: 7.5
Iconography: 6.5
Consistency and polish: 7
Clarity: 6
case: Going up: 5
case: The switch: 5.5
```

## Fixes

Ship D. It is the only subject where both controls sit next to what they change: the path names
every level above as a one-tap link, and the switch rides on the map's header row without costing
a row or crowding Scan Again. Its one real defect, the clipped breadcrumb, is a polish fix, not a
design change. B is close (the same breadcrumb, a worse switch) and A is close on the switch alone.

### D

- MUST: Stop the breadcrumb clipping mid-glyph at the leading edge. Make it a horizontal scroll
  view anchored to the trailing end with a soft leading fade mask. Or, when it overflows, collapse
  the middle crumbs into a "…" crumb that opens a menu of the hidden folders, keeping the root and
  current folder whole. Where: D-treemap-light and D-rings-light, top-left of the map card
  (":tudio"). Why: Consistency and polish, Clarity. Today it reads as a rendering bug, and on
  deeper paths the disk's top, the one crumb that matters most for "back to the top", is the first
  to disappear.
- MUST: Give the two icon-only segments accessibility labels and a long-press/tooltip name
  ("Treemap", "Rings"). Where: D-treemap-light, top-right of the map card. Why: Clarity,
  Iconography. The glyphs are clear once learned, but they are the only unlabelled switch among
  the options.
- SHOULD: Draw the separators (the ⟩ glyphs) in secondary grey, not the sage tint of the crumbs,
  and give each crumb a hit area at least 44 pt tall. Where: D-treemap-light, breadcrumb row. Why:
  Colour and contrast (sage only on what is tappable), Clarity.
- SHOULD: Match the breadcrumb's leading inset to the treemap's left edge and the cards' text
  inset. It sits a few points left of the "Caches" card text below. Where: D-treemap-light,
  breadcrumb start against the map and the card below. Why: Consistency and polish.
- SHOULD: Keep the ring's centre up-chevron, and give the treemap an equal in-map way up (tapping
  the empty band or a two-finger pinch out), or drop the centre chevron so the breadcrumb is the
  only way up. Where: D-rings-light, ring centre. Why: Consistency: one way to do each thing in
  both views.
- SHOULD: Show the legend row (Can go / Cache / Toolchains) in rings too, or a kind legend fitted
  to the ring colours, so switching views does not lose the key. Where: D-rings-light, the empty
  space under the ring. Why: Consistency and polish, Clarity.

### B (close)

- MUST: Move the view switch out of the navigation bar and onto the breadcrumb row, as D does,
  leaving Scan Again alone in the bar. Where: B-treemap-light, top-right capsule. Why: The switch
  case, Iconography (the icon shows current state, which reads as an action), Hierarchy.
- MUST: Same breadcrumb overflow handling as D before paths get deep. Where: B-treemap-light,
  breadcrumb row. Why: Consistency and polish.

### A (close on the switch)

- SHOULD: If A's text segmented control is kept, shrink it to a compact capsule at the map's
  header right edge and add the breadcrumb on its left (which becomes D with text labels). Where:
  A-treemap-light, the segmented row. Why: Spacing and density, Going up.
