# Design review

You are reviewing app screens from screenshots. Work read-only: the only file you write is the review
file named in your task.

## The screen

A native Mac app for one person's small fleet of long-lived machines (laptops, a home server, a small
box). It watches each machine's health and keeps its configuration in sync with a Git repository. It can
be extended with small add-ons that the owner, or their coding agent, writes: some report a value about a
machine, some offer a choice, such as the country a device's traffic leaves from.

Judge within these settled values; never ask to undo them:

- Native macOS look: sidebar and detail, Liquid Glass controls, grouped forms in Settings, following the
  system's light or dark appearance. Sage is the primary-action colour, amber means needs attention, green
  healthy.
- Dot-matrix load chart and meters, with monospaced numbers.
- Online needs no words: a green badge on the device icon; offline is a hollow ring. "↓1" means behind by
  one commit.
- An add-on is off until its owner approves it. The question names it by its folder, which is checked,
  before what it calls itself.
- Add-ons never draw their own interface.
- The most important thing is the most obvious; emphasis comes from weight before size or colour.
- Simple, not minimal: every element earns its place; the common path shows first, advanced options one
  level deeper.
- Colour carries meaning: accent marks state or action, never decoration.
- Every state is designed: empty, loading, long content and error look intended.

Known capture artifacts, not product bugs: the data is made up; Settings windows are fixed in size and
scroll, so a page cut at the bottom edge goes on; shots are scaled down from Retina captures.

## Subjects

Score each subject on its own shots, in this order. Score only what the shots show.

- **A**: `shots/A-machine-dark.png`: one machine's page. `shots/A-disk.png`: what fills its disk.
  `shots/A-timeline.png`: where a sync's time went. `shots/A-history.png`: the commit history with the
  machines on it.
- **B**: `shots/B-machine-light.png`, `shots/B-machine-dark.png`: one machine's page, with values from
  add-ons and a choice at the bottom. `shots/B-overview-light.png`: Settings, the overview of add-ons.
  `shots/B-extension-light.png`: one add-on's page. `shots/B-choice-dark.png`: the page of one that offers
  a choice. `shots/B-off-light.png`: one that is off and needs a value. `shots/B-approve-light.png`,
  `shots/B-approve-dark.png`: the question before one is turned on.

## Rubric

Scale: 1 to 10 in half points. 5 is functional but generic, 7 a good shipping app, 9 best in class.

| Row | Question |
| --- | --- |
| Typography | Type scale, weights and line lengths; how readable long text is |
| Hierarchy | Whether the eye lands first on what matters |
| Spacing and density | Rhythm and grouping; how much fits without feeling cramped |
| Colour and contrast | Calm palette, legible secondary text, accent colour only where it means something |
| Iconography | Icons and symbols: consistent, sized to their text, never decoration |
| Consistency and polish | One way to do each thing; alignment and insets that match across screens |
| Clarity | Whether someone new understands what each element is and what to do next |

Cases (score B only; write 1 for A):

- **Same app**: "Do B's screens look made by the same hand as A's, in type, spacing, colour and controls?
  3: another app, 5: related, 7: the same app, 9: you could not tell which were added later."
- **Informed yes**: "From the question alone, does the owner know what they are allowing and how to look
  closer? 3: no, 5: partly, 7: yes, 9: yes, at a glance."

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
case: Same app: 1
case: Informed yes: 1
```

## Fixes

Subject B is under review. After the score blocks, list fixes for it, each ranked MUST or SHOULD, with
the shot and the location on screen:

- MUST: <fix>. Where: <shot>, <location>. Why: <what it improves, by rubric row>.
