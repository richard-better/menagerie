# Design review

You are reviewing app screens from screenshots. Work read-only: the only file you write is the
review file named in your task.

## The screen

The product is a native Mac app for one person's small fleet of long-lived machines (2 to 10: laptops,
a home server, a smart-home box, a phone). It watches each machine's health and keeps its configuration
in sync with a Git repository. It has two views:

- **Menu bar popover**: a glance. Which machines are online, which need a sync, one-click sync, and
  one-click links to each machine's services.
- **Fleet window**: machines in a sidebar; the selected machine's actions (Terminal, Sync, Roll Back
  behind the ellipsis), load history, memory, disk, battery and temperature, its services with health,
  and the configuration checkout's state. A History panel on the right shows the repository as a commit
  graph, with badges for origin, the local checkout and the commit each machine runs.

Judge within these settled values; never ask to undo them:

- Native macOS look: sidebar and detail, Liquid Glass toolbar and controls, following the system's light
  or dark appearance. Sage is the primary-action colour, amber means needs attention, green healthy.
- Dot-matrix load chart and meters, with monospaced numbers.
- In sync and online need no words: online is a green badge on the device icon, offline a hollow ring.
  Drift shows only as its label, such as "↓1" (behind by one commit); its words are a tooltip.
- A machine's role is a tooltip, not a line. No summary or status bars in the popover or the window.
- Open, Settings and the fleet file live in the menu bar item's right-click menu, not in the popover.
- Terminals open in their own windows; the commit graph lives in the History panel.
- The most important thing is the most obvious; emphasis comes from weight before size or colour.
- Simple, not minimal: every element earns its place; the common path shows first, advanced options one
  level deeper.
- Colour carries meaning: accent marks state or action, never decoration.
- Every state is designed: empty, loading, long content and error look intended.

Known capture artifacts, not product bugs: the data is real, including a load spike and terse commit
subjects; the popover shot shows part of the desktop behind its glass; window shots are scaled down from
Retina captures.

## Subjects

Score each subject on its own shots, in this order. Score only what the shots show.

- **A**: `shots/A-settings-light.png`: a light settings window with a device picker at the top and two
  rows of selectable option cards.
- **B**: `shots/B-dashboard-dark.png`: a dark usage dashboard (spend over time, per-service sections with
  dot-matrix charts and quota bars).
- **C**: `shots/C-window-dark.png`: a dark window with a sidebar of machines and one machine selected;
  `shots/C-window-light.png`: the same window in light appearance; `shots/C-history-dark.png`: the same
  window with a commit-history panel open on the right; `shots/C-popover-dark.png`: a compact menu bar
  popover listing the same machines.

## Rubric

Scale: 1 to 10 in half points. 5 is functional but generic, 7 a good shipping app, 9 best in class.

| Row | Question |
| --- | --- |
| Typography | Type scale, weights and line lengths; how readable long text is |
| Hierarchy | Whether the eye lands first on what matters: the latest state over history |
| Spacing and density | Rhythm and grouping; how much fits without feeling cramped |
| Colour and contrast | Calm palette, legible secondary text, accent colour only where it means something |
| Iconography | Icons, avatars and symbols: consistent, sized to their text, never decoration |
| Consistency and polish | One way to do each thing; alignment, insets and timing that match across screens |
| Clarity | Whether someone new understands what each element is and what to do next |

Owner's cases (score C only; write 1 for A and B):

- **Glance**: "From the popover alone, can you tell which machine needs attention and what to do about
  it? 3: no, 5: with effort, 7: yes within a few seconds, 9: instantly, without reading."
- **Control room**: "From the window alone, can you understand one machine's state and act on it (sync,
  open a service, use a shell) without going anywhere else? 3: no, 5: partly, 7: yes, 9: yes, and
  nothing on screen is superfluous."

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
case: Glance: 1
case: Control room: 1
```

Rows prefixed `case:` are the owner's cases; write them with the same names as the rubric.

## Fixes

Subject C is the product under review. After the score blocks, list fixes for it, each ranked MUST or
SHOULD, with the shot and the location on screen:

- MUST: <fix>. Where: <shot>, <location>. Why: <what it improves, by rubric row>.
