//
//  TextDocument+Comparison.swift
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
import FileEncoding
import StringUtils

extension TextDocument {

    // MARK: Action Messages

    /// Compares the document with a file the user chooses.
    @IBAction func compareWithFile(_ sender: Any?) {

        guard let window = self.windowForSheet else { return NSSound.beep() }

        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = self.fileURL?.deletingLastPathComponent()
        panel.message = String(localized: "Choose a file to compare with “\(self.displayName ?? "")”.", table: "Comparison")
        panel.prompt = String(localized: "Compare", table: "Comparison")

        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let self, let url = panel.url else { return }

            self.showComparison(left: self.comparisonSource, right: .file(url))
        }
    }


    /// Compares the document with another open document the user chooses.
    @IBAction func compareWithOpenDocument(_ sender: Any?) {

        let documents = self.otherTextDocuments

        guard let window = self.windowForSheet, !documents.isEmpty else { return NSSound.beep() }

        let popUpButton = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 300, height: 26), pullsDown: false)
        for document in documents {
            let item = NSMenuItem(title: document.displayName ?? "", action: nil, keyEquivalent: "")
            item.toolTip = document.fileURL?.path(percentEncoded: false)
            popUpButton.menu?.addItem(item)
        }

        let alert = NSAlert()
        alert.messageText = String(localized: "Compare “\(self.displayName ?? "")” with:", table: "Comparison")
        alert.accessoryView = popUpButton
        alert.addButton(withTitle: String(localized: "Compare", table: "Comparison"))
        alert.addButton(withTitle: String(localized: .cancel))

        alert.beginSheetModal(for: window) { [weak self] response in
            guard
                response == .alertFirstButtonReturn,
                let self,
                let document = documents[safe: popUpButton.indexOfSelectedItem]
            else { return }

            self.showComparison(left: self.comparisonSource, right: document.comparisonSource)
        }
    }


    /// Compares the saved file with the current contents of the document.
    @IBAction func compareWithSavedVersion(_ sender: Any?) {

        guard let fileURL = self.fileURL else { return NSSound.beep() }

        var saved = ComparisonSource.file(fileURL, preferredEncoding: self.fileEncoding.encoding)
        saved.name = String(localized: "\(saved.name) (Saved)", table: "Comparison")

        var current = self.comparisonSource
        current.name = String(localized: "\(current.name) (Current)", table: "Comparison")

        self.showComparison(left: saved, right: current)
    }


    // MARK: Public Methods

    /// Whether there is another text document to compare with.
    var canCompareWithOpenDocument: Bool {

        !self.otherTextDocuments.isEmpty
    }


    /// Whether the document has unsaved changes to compare with the saved file.
    var canCompareWithSavedVersion: Bool {

        self.fileURL != nil && self.isDocumentEdited
    }


    // MARK: Private Methods

    /// The other text documents currently open.
    private var otherTextDocuments: [TextDocument] {

        var documents = NSDocumentController.shared.documents
        documents += documents.compactMap { ($0 as? DirectoryDocument)?.currentDocument }

        var seen: Set<ObjectIdentifier> = [ObjectIdentifier(self)]

        return documents
            .compactMap { $0 as? TextDocument }
            .filter { seen.insert(ObjectIdentifier($0)).inserted }
    }


    /// The live contents of the document as a comparison source.
    private var comparisonSource: ComparisonSource {

        ComparisonSource(
            name: self.displayName ?? "",
            detail: self.fileURL?.path(percentEncoded: false) ?? String(localized: "Unsaved", table: "Comparison")
        ) { [weak self] in
            guard let self else { throw CocoaError(.fileNoSuchFile) }

            return self.textStorage.string.immutable
        }
    }


    /// Opens a comparison tab next to the document window.
    private func showComparison(left: ComparisonSource, right: ComparisonSource) {

        ComparisonWindowController(left: left, right: right)
            .show(asTabOf: self.windowForSheet)
    }
}


private extension ComparisonSource {

    /// Creates a source that reads a file.
    ///
    /// - Parameters:
    ///   - url: The file to read.
    ///   - preferredEncoding: The text encoding to try first.
    static func file(_ url: URL, preferredEncoding: String.Encoding? = nil) -> ComparisonSource {

        ComparisonSource(name: url.lastPathComponent, detail: url.path(percentEncoded: false)) {
            let data = try Data(contentsOf: url)  // FILE_READ
            var candidates = EncodingManager.shared.fileEncodingCandidates
            if let preferredEncoding {
                candidates.insert(preferredEncoding, at: 0)
            }

            return try String.string(data: data, decodingStrategy: .automatic(.init(candidates: candidates))).0
        }
    }
}
