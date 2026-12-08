//
//  MarkdownPreviewTests.swift
//  Tests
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
import Testing
import WebKit

@testable import CotEditor

@Suite(.timeLimit(.minutes(1)))
@MainActor struct MarkdownPreviewTests {

    @Test func render() async throws {

        let webView = try await self.loadedWebView()

        try await MarkdownPreview.render("# Title\n\nSome *text* and ~~old~~.\n\n| a | b |\n|---|---|\n| 1 | 2 |\n", in: webView)
        let html = try await self.contentHTML(in: webView)

        #expect(html.contains("<h1>Title</h1>"))
        #expect(html.contains("<em>text</em>"))
        #expect(html.contains("<s>old</s>"))
        #expect(html.contains("<table>"))

        // the preview is replaced on the next render
        try await MarkdownPreview.render("plain", in: webView)
        #expect(try await self.contentHTML(in: webView) == "<p>plain</p>\n")
    }


    @Test func escapeRawHTML() async throws {

        let webView = try await self.loadedWebView()

        try await MarkdownPreview.render("<script>window.injected = true</script>\n\n<b>bold</b>\n", in: webView)
        let html = try await self.contentHTML(in: webView)

        #expect(!html.contains("<script>"))
        #expect(html.contains("&lt;script&gt;"))
        #expect(!html.contains("<b>"))
        #expect(try await webView.evaluateJavaScript("typeof window.injected") as? String == "undefined")
    }


    // MARK: Private Methods

    /// Returns a web view where the preview page finished loading.
    private func loadedWebView() async throws -> WKWebView {

        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 400, height: 400))
        try #require(MarkdownPreview.loadPage(in: webView))

        for _ in 0..<200 {
            if !webView.isLoading, (try? await webView.evaluateJavaScript("typeof render")) as? String == "function" {
                return webView
            }
            try await Task.sleep(for: .milliseconds(50))
        }

        throw CancellationError()
    }


    /// Returns the rendered HTML in the preview page.
    private func contentHTML(in webView: WKWebView) async throws -> String {

        try #require(try await webView.evaluateJavaScript("document.getElementById('content').innerHTML") as? String)
    }
}
