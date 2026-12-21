//
//  TextComparisonTests.swift
//  Tests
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
import Testing

@testable import CotEditor

struct TextComparisonTests {

    private typealias Kind = TextComparison.Kind


    @Test func identical() {

        let comparison = TextComparison(left: "a\nb\nc\n", right: "a\nb\nc\n")

        #expect(comparison.rows.map(\.kind) == [.same, .same, .same, .same])
        #expect(comparison.changeGroups.isEmpty)
        #expect(comparison.rows.map(\.left?.number) == [1, 2, 3, 4])
        #expect(comparison.rows.map(\.right?.text) == ["a", "b", "c", ""])
    }


    @Test func lineEndingsAreIgnored() {

        let comparison = TextComparison(left: "a\r\nb\r\nc", right: "a\nb\rc")

        #expect(comparison.rows.map(\.kind) == [.same, .same, .same])
        #expect(comparison.changeGroups.isEmpty)
    }


    @Test func added() {

        let comparison = TextComparison(left: "a\nd", right: "a\nb\nc\nd")

        #expect(comparison.rows.map(\.kind) == [.same, .added, .added, .same])
        #expect(comparison.rows.map(\.left?.number) == [1, nil, nil, 2])
        #expect(comparison.rows.map(\.right?.number) == [1, 2, 3, 4])
        #expect(comparison.rows.map(\.right?.text) == ["a", "b", "c", "d"])
        #expect(comparison.changeGroups == [1..<3])
    }


    @Test func removed() {

        let comparison = TextComparison(left: "a\nb\nc\nd", right: "a\nd")

        #expect(comparison.rows.map(\.kind) == [.same, .removed, .removed, .same])
        #expect(comparison.rows.map(\.left?.number) == [1, 2, 3, 4])
        #expect(comparison.rows.map(\.right?.number) == [1, nil, nil, 2])
        #expect(comparison.changeGroups == [1..<3])
    }


    @Test func changed() throws {

        let comparison = TextComparison(left: "a\nlet value = 1\nc", right: "a\nlet value = 22\nc")

        #expect(comparison.rows.map(\.kind) == [.same, .changed, .same])

        let row = comparison.rows[1]
        let left = try #require(row.left)
        let right = try #require(row.right)

        #expect(left.number == 2)
        #expect(right.number == 2)
        #expect(left.changedRanges == [12..<13])
        #expect(right.changedRanges == [12..<14])
        #expect(comparison.rows[0].left?.changedRanges.isEmpty == true)
    }


    @Test func unevenChange() {

        // two lines are replaced with three
        let comparison = TextComparison(left: "a\nx\ny\nb", right: "a\n1\n2\n3\nb")

        #expect(comparison.rows.map(\.kind) == [.same, .changed, .changed, .added, .same])
        #expect(comparison.rows.map(\.left?.text) == ["a", "x", "y", nil, "b"])
        #expect(comparison.rows.map(\.right?.text) == ["a", "1", "2", "3", "b"])
        #expect(comparison.changeGroups == [1..<4])
    }


    @Test func separateChangeGroups() {

        let comparison = TextComparison(left: "a\nb\nc\nd\ne", right: "A\nb\nc\nd\ne\nf")

        #expect(comparison.rows.map(\.kind) == [.changed, .same, .same, .same, .same, .added])
        #expect(comparison.changeGroups == [0..<1, 5..<6])
    }


    @Test func emptySide() {

        let added = TextComparison(left: "", right: "a\nb")
        #expect(added.rows.map(\.kind) == [.added, .added])
        #expect(added.rows.allSatisfy { $0.left == nil })

        let removed = TextComparison(left: "a\nb", right: "")
        #expect(removed.rows.map(\.kind) == [.removed, .removed])

        let empty = TextComparison(left: "", right: "")
        #expect(empty.rows.isEmpty)
        #expect(empty.changeGroups.isEmpty)
    }


    @Test func trailingNewline() {

        let comparison = TextComparison(left: "a\nb", right: "a\nb\n")

        #expect(comparison.rows.map(\.kind) == [.same, .same, .added])
        #expect(comparison.rows.last?.right?.text == "")
        #expect(comparison.changeGroups == [2..<3])
    }


    @Test func longLinesSkipCharacterDiff() throws {

        let long = String(repeating: "x", count: TextComparison.maximumIntralineLength + 1)
        let comparison = TextComparison(left: long, right: long + "y")

        #expect(comparison.rows.map(\.kind) == [.changed])
        #expect(try #require(comparison.rows.first?.right).changedRanges.isEmpty)
    }


    @Test func background() async {

        let comparison = await TextComparison.make(left: "a\nb", right: "a\nc")

        #expect(comparison == TextComparison(left: "a\nb", right: "a\nc"))
    }
}
