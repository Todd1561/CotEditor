//
//  ComparisonView.swift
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

import AppKit
import SwiftUI

@MainActor @Observable final class ComparisonModel {

    let left: ComparisonSource
    let right: ComparisonSource

    private(set) var comparison: TextComparison?
    private(set) var errorMessage: String?

    @ObservationIgnored private var task: Task<Void, Never>?


    init(left: ComparisonSource, right: ComparisonSource) {

        self.left = left
        self.right = right
    }


    /// Reads both sides again and compares them.
    func refresh() {

        self.task?.cancel()

        let leftText: String
        let rightText: String
        do {
            leftText = try self.left.load()
            rightText = try self.right.load()
        } catch {
            self.comparison = nil
            self.errorMessage = error.localizedDescription
            return
        }

        self.errorMessage = nil
        self.task = Task {
            let comparison = await TextComparison.make(left: leftText, right: rightText)

            guard !Task.isCancelled else { return }

            self.comparison = comparison
        }
    }
}


// MARK: -

struct ComparisonView: View {

    let model: ComparisonModel

    @State private var selection: Set<Int> = []
    @State private var currentGroup: Int?
    @State private var font: NSFont = UserDefaults.standard.font(for: .monospaced)


    var body: some View {

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                self.header(self.model.left)
                Divider()
                self.header(self.model.right)
            }
            .fixedSize(horizontal: false, vertical: true)

            Divider()

            if let message = self.model.errorMessage {
                VStack(spacing: 8) {
                    Text("The files could not be compared.")
                        .font(.headline)
                    Text(message)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            } else if let comparison = self.model.comparison {
                self.list(comparison)

            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider()

            self.footer
        }
        .frame(minWidth: 480, minHeight: 240)
        .onChange(of: self.model.comparison) {
            self.selection = []
            self.currentGroup = nil
        }
    }


    // MARK: Private Views

    private func header(_ source: ComparisonSource) -> some View {

        VStack(alignment: .leading, spacing: 1) {
            Text(source.name)
                .fontWeight(.semibold)
                .lineLimit(1)
            Text(source.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.head)
                .help(source.detail)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
    }


    private func list(_ comparison: TextComparison) -> some View {

        let font = Font(self.font)
        let numberWidth = self.numberWidth(for: comparison)

        return ScrollViewReader { proxy in
            List(comparison.rows, selection: $selection) { row in
                ComparisonRowView(row: row, font: font, numberWidth: numberWidth)
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 1)
            .contextMenu(forSelectionType: Int.self) { ids in
                Button(String(localized: "Copy Left Side", table: "Comparison")) {
                    self.copy(ids, of: comparison, side: \.left)
                }
                Button(String(localized: "Copy Right Side", table: "Comparison")) {
                    self.copy(ids, of: comparison, side: \.right)
                }
            }
            .onCopyCommand {
                let text = self.text(self.selection, of: comparison, side: \.right)
                return [NSItemProvider(object: text as NSString)]
            }
            .onChange(of: self.currentGroup) { _, newValue in
                guard let newValue, let group = comparison.changeGroups[safe: newValue] else { return }

                self.selection = Set(group)
                withAnimation {
                    proxy.scrollTo(group.lowerBound, anchor: .center)
                }
            }
        }
    }


    private var footer: some View {

        let groupCount = self.model.comparison?.changeGroups.count

        return HStack {
            if let groupCount {
                Text(groupCount == 0
                     ? String(localized: "No differences", table: "Comparison")
                     : self.currentGroup.map { String(localized: "Difference \($0 + 1) of \(groupCount)", table: "Comparison") }
                        ?? String(localized: "\(groupCount) differences", table: "Comparison"))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(String(localized: "Previous Difference", table: "Comparison"), systemImage: "chevron.up") {
                self.moveGroup(by: -1)
            }
            .labelStyle(.titleAndIcon)
            .keyboardShortcut(.upArrow, modifiers: [.command, .option])
            .disabled((groupCount ?? 0) == 0)
            .help(String(localized: "Jump to the previous difference (⌥⌘↑)", table: "Comparison"))

            Button(String(localized: "Next Difference", table: "Comparison"), systemImage: "chevron.down") {
                self.moveGroup(by: 1)
            }
            .labelStyle(.titleAndIcon)
            .keyboardShortcut(.downArrow, modifiers: [.command, .option])
            .disabled((groupCount ?? 0) == 0)
            .help(String(localized: "Jump to the next difference (⌥⌘↓)", table: "Comparison"))

            Button(String(localized: "Refresh", table: "Comparison"), systemImage: "arrow.clockwise") {
                self.font = UserDefaults.standard.font(for: .monospaced)
                self.model.refresh()
            }
            .labelStyle(.iconOnly)
            .help(String(localized: "Read both sides again and compare them", table: "Comparison"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
    }


    // MARK: Private Methods

    /// Selects and reveals the next or the previous group of changed lines, wrapping around.
    private func moveGroup(by delta: Int) {

        guard let count = self.model.comparison?.changeGroups.count, count > 0 else { return }

        if let currentGroup {
            self.currentGroup = (currentGroup + delta + count) % count
        } else {
            self.currentGroup = (delta > 0) ? 0 : count - 1
        }
    }


    /// Returns the width for the line numbers.
    private func numberWidth(for comparison: TextComparison) -> CGFloat {

        let maxNumber = max(comparison.rows.last?.left?.number ?? 0,
                            comparison.rows.last?.right?.number ?? 0,
                            comparison.rows.count)
        let digitWidth = ("0" as NSString).size(withAttributes: [.font: self.font]).width

        return ceil(digitWidth * CGFloat(max(String(maxNumber).count, 2)))
    }


    /// Returns the lines of the given rows on one side.
    private func text(_ ids: Set<Int>, of comparison: TextComparison, side: KeyPath<TextComparison.Row, TextComparison.Line?>) -> String {

        ids.sorted()
            .compactMap { comparison.rows[safe: $0]?[keyPath: side]?.text }
            .joined(separator: "\n")
    }


    private func copy(_ ids: Set<Int>, of comparison: TextComparison, side: KeyPath<TextComparison.Row, TextComparison.Line?>) {

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(self.text(ids, of: comparison, side: side), forType: .string)
    }
}


// MARK: -

private struct ComparisonRowView: View {

    var row: TextComparison.Row
    var font: Font
    var numberWidth: CGFloat


    var body: some View {

        HStack(spacing: 0) {
            self.side(self.row.left, color: self.color(isLeft: true))
            Divider()
            self.side(self.row.right, color: self.color(isLeft: false))
        }
        .fixedSize(horizontal: false, vertical: true)
        .font(self.font)
    }


    private func side(_ line: TextComparison.Line?, color: Color) -> some View {

        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(line.map { String($0.number) } ?? " ")
                .foregroundStyle(.secondary)
                .frame(width: self.numberWidth, alignment: .trailing)

            Text(line.map(self.attributedText) ?? AttributedString(" "))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(color)
    }


    /// The background color for a side of the row.
    private func color(isLeft: Bool) -> Color {

        switch self.row.kind {
            case .same: .clear
            case .changed: .yellow.opacity(0.2)
            case .removed: isLeft ? .red.opacity(0.2) : .secondary.opacity(0.1)
            case .added: isLeft ? .secondary.opacity(0.1) : .green.opacity(0.2)
        }
    }


    /// The line contents with the changed characters highlighted.
    private func attributedText(_ line: TextComparison.Line) -> AttributedString {

        let text = line.text

        guard !text.isEmpty else { return AttributedString(" ") }
        guard !line.changedRanges.isEmpty else { return AttributedString(text) }

        var result = AttributedString()
        var cursor = text.startIndex
        var offset = 0
        for range in line.changedRanges {
            let start = text.index(cursor, offsetBy: range.lowerBound - offset)
            let end = text.index(start, offsetBy: range.count)

            result += AttributedString(text[cursor..<start])
            var highlighted = AttributedString(text[start..<end])
            highlighted.backgroundColor = .orange.opacity(0.45)
            result += highlighted

            cursor = end
            offset = range.upperBound
        }
        result += AttributedString(text[cursor...])

        return result
    }
}
