//
//  MarkdownPreviewViewController.swift
//
//  CotEditor
//  https://coteditor.com
//
//  Created on 2026-12-08.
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
import WebKit
import StringUtils

/// The Markdown renderer backed by the bundled markdown-it library running in a web view.
@MainActor enum MarkdownPreview {

    /// The name of the syntax whose documents can be previewed.
    static let syntaxName = "Markdown"


    /// Loads the preview page into the given web view.
    ///
    /// - Parameters:
    ///   - webView: The web view to load the page into.
    ///   - bundle: The bundle that contains the preview resources.
    /// - Returns: `true` if the page was found and started loading.
    @discardableResult static func loadPage(in webView: WKWebView, bundle: Bundle = .main) -> Bool {

        guard let url = bundle.url(forResource: "markdown-preview", withExtension: "html", subdirectory: "Formatters") else { return false }

        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())

        return true
    }


    /// Renders the Markdown source in the web view where the preview page was loaded.
    ///
    /// - Parameters:
    ///   - source: The Markdown source.
    ///   - webView: The web view with the preview page.
    static func render(_ source: String, in webView: WKWebView) async throws {

        _ = try await webView.callAsyncJavaScript("render(source)", arguments: ["source": source], contentWorld: .page)
    }
}


/// The inspector pane that shows the live preview of a Markdown document.
final class MarkdownPreviewViewController: NSViewController, InspectorPaneHosting, WKNavigationDelegate {

    // MARK: Public Properties

    var document: DataDocument? {

        didSet {
            guard self.isPresented, document !== oldValue else { return }

            self.observeDocument()
        }
    }


    // MARK: Private Properties

    private let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
    private let messageField = NSTextField(wrappingLabelWithString: "")

    private var isPresented = false
    private var isPageLoaded = false
    private var textObserver: (any NSObjectProtocol)?
    private var syntaxObserver: Task<Void, Never>?
    private var renderTask: Task<Void, Never>?


    // MARK: Lifecycle

    convenience init(document: DataDocument?) {

        self.init(nibName: nil, bundle: nil)

        self.document = document
    }


    override func loadView() {

        let view = NSView()

        self.webView.navigationDelegate = self
        self.webView.allowsLinkPreview = false
        self.webView.translatesAutoresizingMaskIntoConstraints = false
        self.webView.isHidden = true
        view.addSubview(self.webView)

        self.messageField.stringValue = String(localized: "The preview is available for Markdown documents.", table: "Document",
                                               comment: "message shown in the preview inspector for non-Markdown documents")
        self.messageField.alignment = .center
        self.messageField.textColor = .secondaryLabelColor
        self.messageField.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(self.messageField)

        NSLayoutConstraint.activate([
            self.webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            self.webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            self.webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            self.webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            self.messageField.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            self.messageField.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            self.messageField.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
        ])

        self.view = view

        MarkdownPreview.loadPage(in: self.webView)
    }


    override func viewWillAppear() {

        super.viewWillAppear()

        self.isPresented = true
        self.observeDocument()
    }


    override func viewDidDisappear() {

        super.viewDidDisappear()

        self.isPresented = false
        self.stopObservingDocument()
    }


    // MARK: Navigation Delegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {

        self.isPageLoaded = true
        self.render()
    }


    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {

        // allow only loading the preview page itself
        if navigationAction.navigationType == .other, navigationAction.request.url?.isFileURL == true {
            return .allow
        }

        // open the links the user clicked in the default browser
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url,
           ["http", "https", "mailto"].contains(url.scheme?.lowercased())
        {
            NSWorkspace.shared.open(url)
        }

        return .cancel
    }


    // MARK: Private Methods

    /// The text document to preview, if the current document is a Markdown document.
    private var markdownDocument: TextDocument? {

        guard let document = self.document as? TextDocument, document.syntaxName == MarkdownPreview.syntaxName else { return nil }

        return document
    }


    /// Starts observing the document to keep the preview up to date.
    private func observeDocument() {

        self.stopObservingDocument()

        if let document = self.document as? TextDocument {
            self.textObserver = NotificationCenter.default.addObserver(forName: NSTextStorage.didProcessEditingNotification,
                                                                       object: document.textStorage, queue: .main)
            { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.scheduleRender()
                }
            }
            self.syntaxObserver = Task { [weak self] in
                for await _ in Observations({ document.syntaxName }) {
                    self?.render()
                }
            }
        }

        self.render()
    }


    /// Stops observing the document.
    private func stopObservingDocument() {

        if let textObserver {
            NotificationCenter.default.removeObserver(textObserver)
        }
        self.textObserver = nil
        self.syntaxObserver?.cancel()
        self.syntaxObserver = nil
        self.renderTask?.cancel()
        self.renderTask = nil
    }


    /// Updates the preview shortly after the last text change.
    private func scheduleRender() {

        guard self.markdownDocument != nil else { return }

        self.renderTask?.cancel()
        self.renderTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }

            self?.render()
        }
    }


    /// Renders the current document contents into the web view.
    private func render() {

        let document = self.markdownDocument

        self.webView.isHidden = (document == nil)
        self.messageField.isHidden = (document != nil)

        guard self.isPageLoaded, let document else { return }

        let source = document.textStorage.string.immutable
        let webView = self.webView

        Task {
            try? await MarkdownPreview.render(source, in: webView)
        }
    }
}
