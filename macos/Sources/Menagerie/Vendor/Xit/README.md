# Xit commit graph

The commit graph's lane layout and line geometry come from
[Xit](https://github.com/Uncommon/Xit), a Git client for macOS by David Catmull,
at commit `1ccf459814bef80876ce6a944c2e03d94a7ec850`. Xit is licensed under the
Apache License, Version 2.0; its full text is in [LICENSE](LICENSE), and Xit's
own notice reads "Copyright 2013 David Catmull".

| File | Source | Changes |
| --- | --- | --- |
| `CommitHistory.swift` | `Xit/HistoryView/CommitHistory.swift` | Kept the line model and `generateConnections`/`generateLines`; removed batching, background work, locks, signposts, progress and the unused dynamic insertion; `String` hashes and a `HistoryCommit` protocol in place of Xit's `GitOID` and `Commit`; reformatted. |
| `HistoryLinePath.swift` | `Xit/HistoryView/HistoryCellView.swift` | Kept `columnCenter`, `cornerOffset` and `path(for:)`, ported from `NSBezierPath` to SwiftUI `Path`; reformatted. |

Each file's header records the same. Keep this folder's code close to upstream so
fixes from Xit can be compared and applied; Menagerie's own drawing, colours and
badges live outside it.

The iOS app (`ios/project.yml`) compiles these two files from here too, so there
is one copy.
