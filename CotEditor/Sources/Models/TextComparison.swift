//
//  TextComparison.swift
//
//  CotEditor
//  https://coteditor.com
//
//  Created on 2026-12-21.
//
//  ---------------------------------------------------------------------------
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//  https://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

import Foundation

/// The line-by-line difference between two texts, laid out in rows so that both sides stay aligned.
struct TextComparison: Equatable, Sendable {

    enum Kind: Equatable, Sendable {

        /// The line is the same on both sides.
        case same

        /// The line exists only on the left side.
        case removed

        /// The line exists only on the right side.
        case added

        /// The line exists on both sides with different contents.
        case changed
    }


    struct Line: Equatable, Sendable {

        /// The 1-based line number in the original text.
        var number: Int

        /// The line contents without the line ending.
        var text: String

        /// The character offset ranges in `text` that differ from the line on the other side.
        var changedRanges: [Range<Int>] = []
    }


    struct Row: Equatable, Identifiable, Sendable {

        /// The index of the row.
        var id: Int

        var kind: Kind

        /// The line on the left side, or `nil` for a filler.
        var left: Line?

        /// The line on the right side, or `nil` for a filler.
        var right: Line?
    }


    /// The maximum line length, in characters, to look for the changed characters in.
    static let maximumIntralineLength = 2_000


    // MARK: Public Properties

    /// The aligned rows of both sides.
    private(set) var rows: [Row] = []

    /// The row index ranges of the consecutive rows that differ.
    private(set) var changeGroups: [Range<Int>] = []


    // MARK: Lifecycle

    /// Compares two texts.
    ///
    /// - Parameters:
    ///   - left: The text for the left side (the original).
    ///   - right: The text for the right side.
    init(left: String, right: String) {

        let leftLines = Self.lines(of: left)
        let rightLines = Self.lines(of: right)

        // skip the common leading and trailing lines to keep the diffing small
        var prefixCount = 0
        while prefixCount < min(leftLines.count, rightLines.count), leftLines[prefixCount] == rightLines[prefixCount] {
            prefixCount += 1
        }
        var suffixCount = 0
        while suffixCount < min(leftLines.count, rightLines.count) - prefixCount,
              leftLines[leftLines.count - 1 - suffixCount] == rightLines[rightLines.count - 1 - suffixCount]
        {
            suffixCount += 1
        }

        let leftMiddle = leftLines[prefixCount..<(leftLines.count - suffixCount)]
        let rightMiddle = rightLines[prefixCount..<(rightLines.count - suffixCount)]

        var removedOffsets: Set<Int> = []
        var insertedOffsets: Set<Int> = []
        for change in Array(rightMiddle).difference(from: Array(leftMiddle)) {
            switch change {
                case .remove(let offset, _, _): removedOffsets.insert(offset + prefixCount)
                case .insert(let offset, _, _): insertedOffsets.insert(offset + prefixCount)
            }
        }

        // lay out the lines in rows
        var rows: [Row] = []
        rows.reserveCapacity(max(leftLines.count, rightLines.count))
        var leftIndex = 0
        var rightIndex = 0

        func append(_ kind: Kind, left: Int?, right: Int?) {

            var leftLine = left.map { Line(number: $0 + 1, text: String(leftLines[$0])) }
            var rightLine = right.map { Line(number: $0 + 1, text: String(rightLines[$0])) }

            if kind == .changed, let leftText = leftLine?.text, let rightText = rightLine?.text {
                let (leftRanges, rightRanges) = Self.changedRanges(left: leftText, right: rightText)
                leftLine?.changedRanges = leftRanges
                rightLine?.changedRanges = rightRanges
            }

            rows.append(Row(id: rows.count, kind: kind, left: leftLine, right: rightLine))
        }

        while leftIndex < leftLines.count || rightIndex < rightLines.count {
            let removedStart = leftIndex
            while removedOffsets.contains(leftIndex) {
                leftIndex += 1
            }
            let insertedStart = rightIndex
            while insertedOffsets.contains(rightIndex) {
                rightIndex += 1
            }
            let removedCount = leftIndex - removedStart
            let insertedCount = rightIndex - insertedStart

            // pair the removed lines with the inserted ones as changed lines
            for offset in 0..<max(removedCount, insertedCount) {
                let left = (offset < removedCount) ? removedStart + offset : nil
                let right = (offset < insertedCount) ? insertedStart + offset : nil
                let kind: Kind = (left == nil) ? .added : (right == nil) ? .removed : .changed
                append(kind, left: left, right: right)
            }

            if leftIndex < leftLines.count, rightIndex < rightLines.count,
               !removedOffsets.contains(leftIndex), !insertedOffsets.contains(rightIndex)
            {
                append(.same, left: leftIndex, right: rightIndex)
                leftIndex += 1
                rightIndex += 1
            }
        }

        self.rows = rows
        self.changeGroups = Self.changeGroups(in: rows)
    }


    /// Compares two texts in the background.
    ///
    /// - Parameters:
    ///   - left: The text for the left side (the original).
    ///   - right: The text for the right side.
    /// - Returns: The comparison.
    static func make(left: String, right: String) async -> TextComparison {

        await Task.detached(priority: .userInitiated) {
            TextComparison(left: left, right: right)
        }.value
    }


    // MARK: Private Methods

    /// Splits the text into the line contents, regardless of the type of the line endings.
    private static func lines(of string: String) -> [Substring] {

        guard !string.isEmpty else { return [] }

        return string.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    }


    /// Finds the characters that differ between two lines.
    ///
    /// - Returns: The character offset ranges that exist only in the left and only in the right line.
    private static func changedRanges(left: String, right: String) -> (left: [Range<Int>], right: [Range<Int>]) {

        let leftCharacters = Array(left)
        let rightCharacters = Array(right)

        guard
            leftCharacters.count <= self.maximumIntralineLength,
            rightCharacters.count <= self.maximumIntralineLength
        else { return ([], []) }

        var removedOffsets: [Int] = []
        var insertedOffsets: [Int] = []
        for change in rightCharacters.difference(from: leftCharacters) {
            switch change {
                case .remove(let offset, _, _): removedOffsets.append(offset)
                case .insert(let offset, _, _): insertedOffsets.append(offset)
            }
        }

        return (self.ranges(of: removedOffsets), self.ranges(of: insertedOffsets))
    }


    /// Merges offsets into ranges of consecutive offsets.
    private static func ranges(of offsets: [Int]) -> [Range<Int>] {

        offsets.sorted().reduce(into: [Range<Int>]()) { ranges, offset in
            if let last = ranges.last, last.upperBound == offset {
                ranges[ranges.count - 1] = last.lowerBound..<(offset + 1)
            } else {
                ranges.append(offset..<(offset + 1))
            }
        }
    }


    /// Finds the ranges of the consecutive rows that differ.
    private static func changeGroups(in rows: [Row]) -> [Range<Int>] {

        var groups: [Range<Int>] = []
        var start: Int?
        for row in rows {
            if row.kind == .same {
                if let groupStart = start {
                    groups.append(groupStart..<row.id)
                    start = nil
                }
            } else if start == nil {
                start = row.id
            }
        }
        if let start {
            groups.append(start..<rows.count)
        }

        return groups
    }
}
