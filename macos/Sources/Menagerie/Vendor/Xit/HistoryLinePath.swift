// Adapted from Xit (https://github.com/Uncommon/Xit), Xit/HistoryView/HistoryCellView.swift
// at 1ccf459814bef80876ce6a944c2e03d94a7ec850.
// Copyright 2013 David Catmull. Licensed under the Apache License, Version 2.0;
// see LICENSE in this directory.
//
// Changes from the original: kept columnCenter, cornerOffset and path(for:);
// ported them from NSBezierPath in a flipped-up AppKit cell to SwiftUI Path with
// y growing downwards; made the column width and line width parameters;
// reformatted with swift-format.

import SwiftUI

/// The geometry of one history row's lines, as Xit draws them.
struct HistoryLinePath {
  var columnWidth: CGFloat
  var lineWidth: CGFloat
  var leftMargin: CGFloat

  /// Finds the center of the given column.
  func columnCenter(_ index: UInt) -> CGFloat {
    leftMargin + columnWidth * CGFloat(index) + columnWidth / 2
  }

  /// Calculates an offset for graph line corners to avoid awkward breaks
  func cornerOffset(_ offset1: UInt, _ offset2: UInt) -> CGFloat {
    let pathOffset = abs(Int(offset1) - Int(offset2))
    let height = Double(pathOffset) * 0.25

    return min(CGFloat(height), lineWidth)
  }

  func path(for line: HistoryLine, dotOffset: UInt, height: CGFloat) -> Path? {
    var path = Path()

    switch (line.parentIndex, line.childIndex) {
    case (nil, let childIndex?):
      path.move(to: CGPoint(x: columnCenter(childIndex), y: 0))
      path.addLine(to: CGPoint(x: columnCenter(childIndex), y: cornerOffset(dotOffset, childIndex)))
      path.addLine(to: CGPoint(x: columnCenter(dotOffset), y: height / 2))

    case (let parentIndex?, nil):
      path.move(to: CGPoint(x: columnCenter(parentIndex), y: height))
      path.addLine(
        to: CGPoint(x: columnCenter(parentIndex), y: height - cornerOffset(dotOffset, parentIndex)))
      path.addLine(to: CGPoint(x: columnCenter(dotOffset), y: height / 2))

    case (let parentIndex?, let childIndex?):
      path.move(to: CGPoint(x: columnCenter(childIndex), y: 0))
      if parentIndex != childIndex {
        let cornerOffset = self.cornerOffset(childIndex, parentIndex)

        path.addLine(to: CGPoint(x: columnCenter(childIndex), y: cornerOffset))
        path.addLine(to: CGPoint(x: columnCenter(parentIndex), y: height - cornerOffset))
      }
      path.addLine(to: CGPoint(x: columnCenter(parentIndex), y: height))

    case (nil, nil):
      return nil
    }
    return path
  }
}
