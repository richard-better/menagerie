# Judge context: iPhone disk screen, going up and the view switch

## Screen
Menagerie's iPhone app watches a small fleet of one person's machines. A machine's Disk meter opens
this screen: what fills that machine's disk, as a treemap (tiles sized by space, coloured by kind of
data, hatched where the space can go) or as rings around the folder's total. A tap names a tile or an
arc in the card below the map; a second tap opens that folder. Someone comes here to find what is
taking space and drill into it, then come back up.

Two questions are being decided, each prototyped five ways (one per subject):
1. How you go back up to a parent folder, and to the root of the disk.
2. Where the switch between treemap and rings sits.

## Settled decisions (judge within these)
- Native iOS 27 look: Liquid Glass navigation bar and controls, follows light and dark.
- Sage is the accent for links and actions; amber means needs attention.
- The treemap's design (disktree's: muted colours by kind, names in bands, a hatch over what can go)
  and the cards under the map (the picked entry, what can go, free space) are settled.
- The system Back button leaves the disk screen for the machine, except where a variant uses it
  to go up a folder.
- Scan Again (the circular arrow) stays in the navigation bar.

## Known capture artifacts
- Every shot is the same folder, `/Users/me/Library/Caches` on a made-up machine, reached from a
  "Can go" row in one jump. The variant that pushes a screen per folder (Back goes up) therefore
  shows Back going straight to the disk's root here; with taps through each folder it would go up
  one level at a time, and long-pressing Back lists every folder above.
- The rings look small in this folder because it is only two levels deep; the rings keep room for
  five levels. That is the same in every subject.
- In two subjects the floating bottom bar overlaps the "Can go" card: that is the system's floating
  toolbar over scrolling content, not a layout bug.

## Taste and rubric
- Taste: ui-judge default (references/taste.md).
- Rubric: ui-judge default general rows, plus two owner's cases, Going up and The switch. No veto
  row.

## References
None scored. The Mac app's disk view (`context/mac-disk-light.png`) is shown as the product's own
screen on another platform, for consistency.

## Panel
Gemini 4 Neon, Grok 4.6, Claude Opus 5.5, GPT-6.1 Sol: the same panel as the earlier Menagerie
rounds. One run each; no baseline repeats, so no noise floor.

## Outcome

Round 1 compared five ways up and five switches; round 2 compared the path above the map with the
path in the bottom bar. The owner then chose a design neither round judged, after Files: the disk
in a sheet, back and forward through the folders seen, a pill naming the machine over the folded
path that lists every folder above, and Scan Again and the switch in the bottom bar, the switch as
two buttons in one glass capsule.
