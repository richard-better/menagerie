# Design review - Opus

## Subject A

The add-on surfaces fit the app well. On the machine page, Readings uses the same three-column grid as
Memory, Disk and Temperature above it. The headings, dividers and insets match Configuration and
Services. Amber appears only where something needs attention ("4 days left", "could not reach the
bucket", "Required"). The stale Photo backup value is dimmed, with the reason in amber under it, so that
state looks intended. The Settings pages are plain grouped forms with a single pattern throughout: a
header card holding the icon, what the add-on does and its switch, then Now or the choice, then Settings,
then What It Does with Commands folded one level down. The approval question names the folder first and
then what the add-on calls itself. It states the risk in bold and shows the exact command and schedule,
and it offers Show in Finder for a closer look. The weak spots are about clarity, not looks:

- On homeserver's page, the Exit Country section lists devices ("studio", "phone") without saying why
  they appear there. "phone" is not even in the fleet column.
- The command in the question uses a private placeholder notation.
- The Overview's "Your Own" section holds only actions and none of the owner's add-ons.
- An add-on that cannot be turned on until a setting is filled in looks the same as any other off one.

```scores
subject: A
Typography: 8
Hierarchy: 8
Spacing and density: 8
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 7.5
Clarity: 7.5
case: Same app: 8
case: Informed yes: 8
```

## Subject B

```scores
subject: B
Typography: 8
Hierarchy: 8
Spacing and density: 8
Colour and contrast: 8
Iconography: 7.5
Consistency and polish: 8
Clarity: 7.5
case: Same app: 1
case: Informed yes: 1
```

## Fixes for A

- MUST: Say why the Exit Country section shows other devices on this machine's page. Add one secondary
  line under the heading, such as "Devices whose traffic leaves through homeserver". Give each row its
  small device glyph, like the fleet column has, so "studio" and "phone" read as devices and not as
  settings. Where: A-machine-light.png and A-machine-dark.png, the Exit Country section at the bottom.
  Why: Clarity, because someone new sees choices for two other devices under homeserver with no reason
  given. Hierarchy, because a section name alone does not tie the section to this machine.
- MUST: Show the command as it will really run. Use `./run /srv/nord-exit` and mark the substituted
  value with a tint or underline, and name its setting in the caption or a tooltip. Drop the italic
  `‹nord-exit folder: /srv/nord-exit›` notation. Where: A-approve-light.png and A-approve-dark.png, the
  code block. Why: Informed yes and Clarity. The angle-bracket form looks like literal syntax, so the
  owner cannot be sure what will be executed.
- SHOULD: Show the add-on's location in full instead of truncating its middle. The folder is under the
  plugins folder, so "plugins/nord-exit" with the full path in a tooltip, or a wrapped and selectable
  path, keeps the part that tells where the code lives. Where: A-approve-light.png, the second subtitle
  line ("~/dev/.worktrees/menagerie/reading…-config/…"). Why: Informed yes, because the ellipsis hides
  exactly the part of the path the owner checks. Typography, because a full-width grey path line is the
  noisiest line in the dialog.
- SHOULD: List the owner's add-ons under "Your Own", each with its state (On, Off, Needs a setting) and
  linked to its page. Keep Make a plugin and Plugins folder below them. Where: A-overview-light.png, the
  Your Own group. Why: Clarity and Hierarchy. Today the overview of add-ons leaves out the add-ons
  themselves, so that group reads as two utilities.
- SHOULD: Give the toggle-less nix-darwin row an explicit state, such as a trailing "Always on" or a
  chevron to its page, so it does not read as an add-on with a missing switch. Where:
  A-overview-light.png, Built In, the nix-darwin row under Deployed commit. Why: Consistency and polish,
  because two rows in one group look alike but behave differently.
- SHOULD: Mark an add-on that is blocked on a setting apart from one that is simply off. In the column,
  show "Set up" in amber instead of "Off". Dim the header switch while it cannot turn on, so the
  caption explains a control that is visibly unavailable. Where: A-off-light.png, the NordVPN Status row
  in the column and the switch in the header card. Why: Colour and contrast, since amber should mark
  what needs attention. Clarity, because the switch currently looks usable.
- SHOULD: Retitle the "Now" group so it says what it is and where it comes from. For example, use "On
  This Mac" with the row labelled by its host ("example.com - 61 days left"), not "Certificate", which
  repeats the page title. Where: A-extension-light.png, the Now group. Why: Clarity, because the
  machine page shows Certificate "4 days left" while this page shows "61 days left" and nothing explains
  the difference.
- SHOULD: Rephrase "When you look or choose" to say when it actually runs, such as "When its page
  opens and when you pick a country". Where: A-choice-dark.png, What It Does, the Runs row. Why:
  Clarity and Typography, because the phrase reads like a fragment, unlike the plain "Every hour" and
  "Every minute" on the other pages.
- SHOULD: Pick a different symbol for Docker Compose or for the plugins button in the fleet capsule.
  Both use the same cube. Where: A-overview-light.png, the Docker Compose row, against A-machine-light.png,
  the third icon in the capsule at the foot of the column. Why: Iconography, because one glyph should
  mean one thing in the app.
- SHOULD: Move Machine (homeserver) out of Settings into the header card or the Exit Country group, for
  example "Runs on homeserver". Where the add-on runs is what explains its section on the machine page.
  Where: A-choice-dark.png, Settings, the Machine row. Why: Clarity and Hierarchy. The fact that
  connects the two screens is buried between an IPv6 switch and a failure policy.
