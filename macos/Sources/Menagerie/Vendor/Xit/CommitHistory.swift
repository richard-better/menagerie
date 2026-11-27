// Adapted from Xit (https://github.com/Uncommon/Xit), Xit/HistoryView/CommitHistory.swift
// at 1ccf459814bef80876ce6a944c2e03d94a7ec850.
// Copyright 2013 David Catmull. Licensed under the Apache License, Version 2.0;
// see LICENSE in this directory.
//
// Changes from the original: kept HistoryLine, CommitEntry, CommitConnection and
// CommitHistory's generateConnections and generateLines; removed batching,
// background processing, locks, signposts, progress reporting and the unused
// dynamic insertion (process, branchEntries, BranchResult); replaced GitOID with
// String hashes and the Commit protocol with HistoryCommit; replaced the ++
// operator and Sequence.unique() with local equivalents; reformatted with
// swift-format.

import Foundation

/// What the history needs from a commit: its hash and its parents' hashes.
protocol HistoryCommit {
  var id: String { get }
  var parentOIDs: [String] { get }
}

/// One line segment in a row: from a child outlet at the top edge to a parent
/// outlet at the bottom edge. A nil end means that end is the row's dot.
struct HistoryLine: Equatable, Sendable {
  let childIndex, parentIndex: UInt?
  let colorIndex: UInt
}

final class CommitEntry<C: HistoryCommit> {
  let commit: C
  fileprivate(set) var lines = [HistoryLine]()
  var dotOffset: UInt?
  var dotColorIndex: UInt?

  init(commit: C) {
    self.commit = commit
  }
}

/// A connection line between commits in the history list.
struct CommitConnection: Equatable, Sendable {
  let parentOID, childOID: String
  let colorIndex: UInt
}

/// Lays out the lines of a history list given in topological order, children
/// before parents.
final class CommitHistory<C: HistoryCommit> {
  typealias Entry = CommitEntry<C>
  typealias Connection = CommitConnection

  private(set) var entries = [Entry]()

  init(_ commits: some Sequence<C>) {
    entries = commits.map { Entry(commit: $0) }
    let connections = generateConnections(batchStart: 0, batchSize: entries.count, starting: [])
    for (entry, rowConnections) in zip(entries, connections.0) {
      generateLines(entry: entry, connections: rowConnections)
    }
  }

  /// Performs one batch of connection generation.
  /// - returns: The connections for the processed commits, and the starting
  /// connections for the next batch.
  func generateConnections(batchStart: Int, batchSize: Int, starting: [Connection])
    -> ([[Connection]], [Connection])
  {
    var result = [[Connection]]()
    var connections: [Connection] = starting
    var nextColorIndex: UInt = 0
    func takeColor() -> UInt {
      defer { nextColorIndex += 1 }
      return nextColorIndex
    }

    result.reserveCapacity(batchSize)
    for entry in entries[batchStart..<batchStart + batchSize] {
      let commitOID = entry.commit.id
      let incomingIndex = connections.firstIndex {
        $0.parentOID == commitOID
      }
      let incomingColor = incomingIndex.flatMap { connections[$0].colorIndex }

      if let firstParentOID = entry.commit.parentOIDs.first {
        let newConnection = Connection(
          parentOID: firstParentOID,
          childOID: commitOID,
          colorIndex: incomingColor ?? takeColor())
        let insertIndex = incomingIndex.flatMap { $0 + 1 } ?? connections.endIndex

        connections.insert(newConnection, at: insertIndex)
      }

      // Add new connections for the commit's parents
      for parentOID in entry.commit.parentOIDs.dropFirst() {
        connections.append(
          Connection(
            parentOID: parentOID,
            childOID: commitOID,
            colorIndex: takeColor()))
      }

      result.append(connections)
      connections = connections.filter {
        $0.parentOID != commitOID
      }
    }

    return (result, connections)
  }

  func generateLines(entry: Entry, connections: [CommitConnection]) {
    let entryID = entry.commit.id
    var nextChildIndex: UInt = 0
    var seen: Set<String> = []
    let parentOutlets = connections.compactMap {
      ($0.parentOID == entryID) ? nil : $0.parentOID
    }.filter { seen.insert($0).inserted }
    var parentLines: [String: (childIndex: UInt, colorIndex: UInt)] = [:]
    var generatedLines: [HistoryLine] = []

    for connection in connections {
      let commitIsParent = connection.parentOID == entryID
      let commitIsChild = connection.childOID == entryID
      let parentIndexInt =
        commitIsParent
        ? nil : parentOutlets.firstIndex(of: connection.parentOID)
      let parentIndex = parentIndexInt.map { UInt($0) }
      var childIndex: UInt? =
        commitIsChild
        ? nil : nextChildIndex
      var colorIndex = connection.colorIndex

      if (entry.dotOffset == nil) && (commitIsParent || commitIsChild) {
        entry.dotOffset = nextChildIndex
        entry.dotColorIndex = colorIndex
      }
      if let parentLine = parentLines[connection.parentOID] {
        if !commitIsChild {
          childIndex = parentLine.childIndex
          colorIndex = parentLine.colorIndex
        } else if !commitIsParent {
          nextChildIndex += 1
        }
      } else {
        if !commitIsChild {
          parentLines[connection.parentOID] = (
            childIndex: nextChildIndex,
            colorIndex: colorIndex
          )
        }
        if !commitIsParent {
          nextChildIndex += 1
        }
      }
      generatedLines.append(
        HistoryLine(
          childIndex: childIndex,
          parentIndex: parentIndex,
          colorIndex: colorIndex))
    }
    entry.lines.append(contentsOf: generatedLines)
  }
}
