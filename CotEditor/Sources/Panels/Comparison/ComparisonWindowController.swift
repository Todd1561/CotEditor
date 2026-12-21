//
//  ComparisonWindowController.swift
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

/// A text to compare.
struct ComparisonSource {

    /// The short name to display.
    var name: String

    /// The secondary description, such as the file path.
    var detail: String

    /// Reads the current contents.
    var load: @MainActor () throws -> String
}


/// The controller for a read-only view that shows two texts side by side, displayed as a tab of a document window.
final class ComparisonWindowController: NSWindowController, NSWindowDelegate {

    // MARK: Private Properties

    /// The controllers currently displayed, to keep them alive until their window closes.
    private static var controllers: Set<ComparisonWindowController> = []


    // MARK: Lifecycle

    init(left: ComparisonSource, right: ComparisonSource) {

        let model = ComparisonModel(left: left, right: right)
        let viewController = NSHostingController(rootView: ComparisonView(model: model))
        viewController.sizingOptions = []

        let window = NSWindow(contentViewController: viewController)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.title = "\(left.name) ↔ \(right.name)"
        window.tab.title = window.title
        window.tab.toolTip = "\(left.detail)\n\(right.detail)"
        window.isRestorable = false
        window.setContentSize(NSSize(width: 900, height: 600))

        super.init(window: window)

        window.delegate = self

        model.refresh()
    }


    required init?(coder: NSCoder) {

        fatalError("init(coder:) has not been implemented")
    }


    // MARK: Public Methods

    /// Shows the comparison as a new tab next to the given window, or as a separate window if the window doesn't accept tabs.
    ///
    /// - Parameter parentWindow: The window to add the tab to.
    func show(asTabOf parentWindow: NSWindow?) {

        guard let window = self.window else { return assertionFailure() }

        Self.controllers.insert(self)

        if let parentWindow, parentWindow.tabbingMode != .disallowed {
            window.tabbingIdentifier = parentWindow.tabbingIdentifier
            window.setFrame(parentWindow.frame, display: false)
            parentWindow.addTabbedWindow(window, ordered: .above)
        } else {
            window.tabbingMode = .disallowed
            window.center()
        }

        window.makeKeyAndOrderFront(nil)
    }


    // MARK: Window Delegate

    func windowWillClose(_ notification: Notification) {

        Self.controllers.remove(self)
    }
}
