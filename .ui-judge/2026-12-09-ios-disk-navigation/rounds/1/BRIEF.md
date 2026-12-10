# Design review

You are reviewing app screens from screenshots. Work read-only: the only file you write is the
review file named in your task.

## The screen

An iPhone app that watches a few of one person's own machines. A machine's Disk meter opens this
screen: what fills that machine's disk, as a treemap (tiles sized by space, coloured by kind of data,
hatched where the space can go) or as rings around the folder's total. A tap names a tile or an arc
in the card below the map; a second tap opens that folder. Someone comes here to find what takes
space, drill into folders, and come back up.

Each subject is a different answer to two questions:

1. How you go back up to a parent folder, and to the top of the disk.
2. Where the switch between the treemap and the rings sits.

Judge within these settled values; never ask to undo them:

- Native iOS look: Liquid Glass navigation bar and controls, light and dark.
- Sage green is the accent for links and actions; amber means needs attention.
- The treemap's own design (muted colours by kind, names in bands, a hatch over what can go) and
  the cards under the map (the picked entry, what can go, free space) are settled.
- The circular arrow in the navigation bar is Scan Again and stays there.
- The most important thing is the most obvious; a control sits next to what it changes.
- Every screen answers where am I, where can I go, and how do I get out.
- Familiar before novel: platform conventions hold unless the new pattern is clearly better.
- Specific labels: things are named for what they hold.

Known capture artifacts, not product bugs:

- Every shot shows the same folder, Users/me/Library/Caches on a made-up machine "studio".
- In the subject whose Back button goes up a folder, this folder was reached in one jump, so Back
  shows the disk's top; reached by taps it would go up one level, and long-pressing Back lists every
  folder above.
- In a subject with a menu chevron beside the title, that menu lists the folders above.
- In a subject with an up-arrow button in a floating bar at the bottom, tapping it goes up one
  folder and holding it lists every folder above.
- A toolbar icon showing a grid or a ring, beside the circular arrow, opens a menu to choose
  treemap or rings.
- The rings look small because this folder is only two levels deep; the rings keep room for five.
  Same in every subject.
- A floating bottom bar overlapping the "Can go" card is the system's floating toolbar over
  scrolling content.

## Subjects

Score each subject on its own shots, in this order. Score only what the shots show.

- **A**: `shots/A-treemap-light.png` (treemap), `shots/A-rings-light.png` (rings)
- **B**: `shots/B-treemap-light.png` (treemap), `shots/B-rings-light.png` (rings)
- **C**: `shots/C-treemap-light.png` (treemap), `shots/C-rings-light.png` (rings)
- **D**: `shots/D-treemap-light.png` (treemap), `shots/D-rings-light.png` (rings)
- **E**: `shots/E-treemap-light.png` (treemap), `shots/E-rings-light.png` (rings)

## Context shot

Not scored: the same product's disk view on a Mac, `../../context/mac-disk-light.png`, for
consistency across platforms.

## Rubric

Scale: 1 to 10 in half points. 5 is functional but generic, 7 a good shipping app, 9 best in
class.

| Row | Question |
| --- | --- |
| Typography | Type scale, weights and line lengths; how readable long text is |
| Hierarchy | Whether the eye lands first on what matters: the latest state over history |
| Spacing and density | Rhythm and grouping; how much fits without feeling cramped |
| Colour and contrast | Calm palette, legible secondary text, accent colour only where it means something |
| Iconography | Icons, avatars and symbols: consistent, sized to their text, never decoration |
| Consistency and polish | One way to do each thing; alignment, insets and timing that match across screens |
| Clarity | Whether someone new understands what each element is and what to do next |

Owner's cases:

- **Going up**: How obvious and quick is it to go to the parent folder, and to the top of the disk,
  from what the shots show? 3: you would have to discover a hidden gesture or menu; 5: possible but
  not obvious; 7: obvious, one or two taps; 9: you always know where you are and every level above
  is one tap away.
- **The switch**: How well does the treemap/rings switch work? Findable, clear which view is on,
  sitting near what it changes, and not taking room from the map. 3: hidden or confusing; 5: works
  but costs room or reads oddly; 7: clear and compact; 9: it feels like part of the map.

## Scores

Write one block per subject, every row filled, exactly in this form:

```scores
subject: A
Typography: 7.5
Hierarchy: 8
Spacing and density: 7
Colour and contrast: 7.5
Iconography: 7
Consistency and polish: 7
Clarity: 8
case: Going up: 6.5
case: The switch: 7
```

## Fixes

All five subjects are versions of the product under review. After the score blocks, say which
subject you would ship and why in three sentences or fewer, then list fixes for that subject and
for any other you think is close, each ranked MUST or SHOULD, with the shot and the location on
screen:

- MUST: <fix>. Where: <shot>, <location>. Why: <what it improves, by rubric row>.
