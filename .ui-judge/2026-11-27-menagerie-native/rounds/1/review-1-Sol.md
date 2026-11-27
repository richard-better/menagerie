```scores
subject: A
Typography: 8
Hierarchy: 8.5
Spacing and density: 8
Colour and contrast: 8
Iconography: 8
Consistency and polish: 8.5
Clarity: 8.5
case: Glance: 1
case: Control room: 1
```

```scores
subject: B
Typography: 8
Hierarchy: 8.5
Spacing and density: 8
Colour and contrast: 7
Iconography: 7.5
Consistency and polish: 8
Clarity: 7.5
case: Glance: 1
case: Control room: 1
```

```scores
subject: C
Typography: 7
Hierarchy: 7
Spacing and density: 7
Colour and contrast: 7
Iconography: 7.5
Consistency and polish: 7.5
Clarity: 7
case: Glance: 8
case: Control room: 7.5
```

C has a convincing native shell, restrained state vocabulary, and a particularly direct popover. The server's isolated sync control makes the next action obvious without adding explanatory status copy. The window puts the necessary controls and machine readings together, but its strongest visual emphasis does not consistently track the current machine's state. Scores account for the scaled window captures and the popover's known desktop transparency; neither is treated as a defect. Only the shown populated states are assessed.

- MUST: Strengthen the current machine's identity and current readings through weight and contrast. Give the selected machine title clearer emphasis and make current load and metric values easier to find than historical peak and supporting metadata. Where: C-window-dark.png and C-window-light.png, detail title and upper metrics area. Why: Typography and Hierarchy. The machine title is currently close in weight and apparent scale to minor labels, while the current load is quieter than its section label; the window needs a clearer first read without making all text larger.

- MUST: Reserve the filled sage treatment for the machine's primary Sync action. Make Commit Changes a secondary native control and neutralize the healthy-looking treatment of the uncommitted-checkout strip. Where: C-window-dark.png, C-window-light.png, and C-history-dark.png, checkout strip below Services. Why: Colour and contrast and Hierarchy. Sync and Commit Changes currently compete as equally primary actions, and green styling makes pending checkout work look like a healthy-state confirmation. Keep the checkout message and action visible.

- SHOULD: Raise the contrast of secondary operational text and inactive dot tracks enough to remain comfortably readable in both appearances. Prioritize service latency, chart time labels, current metric values, and graph timestamps. Where: C-window-dark.png and C-window-light.png, chart and Services; C-history-dark.png, timestamp column. Why: Colour and contrast and Typography. These details are materially quieter than labels and buttons, especially in the dark window. Preserve subdued hierarchy while making the data usable.

- SHOULD: Establish a clearer opening group in History for the local checkout, origin, and deployed machine positions, and reduce the weight of older commit subjects. Preserve the graph and compact badges, but give the position-bearing rows a little more breathing room and a stronger separation from the long historical list. Where: C-history-dark.png, top rows of the right panel and commit list below. Why: Hierarchy and Clarity. The dense, frequently bold historical subjects currently compete with the two rows that explain why this machine needs syncing. This is a presentation issue, not a request to rewrite terse real commit subjects.

- SHOULD: Give the Services grid a more cohesive row rhythm and clearer per-service grouping. Bring each name, launch arrow, and health reading into a tighter unit and use available width for modestly more comfortable vertical spacing; keep the same grouping when History narrows the detail. Where: C-window-dark.png and C-window-light.png, four-column Services grid; C-history-dark.png, three-column Services grid. Why: Spacing and density and Consistency and polish. The broad gaps between names and health readings make the section read as scattered fragments, while the large unused lower canvas offers room for a more deliberate operational layout without adding content.
