# Judge context: Menagerie native app

## Screen
Menagerie is a Mac app for one person's small fleet of long-lived machines (2 to 10: laptops, a home
server, a smart-home box, a phone). It watches each machine's health and keeps its configuration in sync
with a Git repository. Two views:

- **Menu bar popover**: a glance. Which machines are online, which need a sync, one-click sync, and
  one-click links to each machine's services.
- **Fleet window**: machines in a sidebar; the selected machine's actions (Terminal, Sync, Roll Back),
  load history, memory, disk, battery and temperature, its services with health, and the configuration
  checkout's state. A History panel on the right shows the repository as a commit graph with badges for
  origin, the local checkout and the commit each machine runs.

## Settled decisions (judge within these)
- Native macOS look: sidebar and detail, Liquid Glass toolbar and controls, follows the system light or
  dark appearance; sage is the primary-action colour, amber means needs attention, green healthy.
- Dot-matrix load chart and meters, with monospaced numbers.
- In sync and online need no words: online is a green badge on the device icon, offline a hollow ring.
  Drift shows only as its label, such as "↓1" (behind by one commit); its words are a tooltip.
- A machine's role is a tooltip, not a line. No summary or status bars in the popover or window.
- Open, Settings and the fleet file live in the status item's right-click menu, not in the popover.
- Terminals open in their own windows; the commit graph lives in the History panel.

## Known capture artifacts
- Real data from the owner's fleet; the load spike and odd commit subjects ("coderndom", "conf") are real.
- The popover shot shows part of the desktop behind its glass.
- Window shots are scaled down from Retina captures.
- Struck in round 1: the circular arrow at the popover's bottom-right corner is a window behind the
  glass, not a clipped control; richard-hp-server's laptop icon is the fleet file's `device: laptop`,
  not a missing server glyph.

## Taste and rubric
- Taste: ui-judge default (references/taste.md).
- Rubric: ui-judge default general rows, plus the owner's two cases from the mockup round (Glance,
  Control room). No veto row.

## References
The two the owner chose for the mockup round, unchanged: a dark usage dashboard and a light settings
window.

## Panel
Gemini 4 Neon, Grok 4.6, Claude Opus 5.5, GPT-6.1 Sol: the same panel as the mockup round. One run each;
no baseline repeats, so no noise floor.
