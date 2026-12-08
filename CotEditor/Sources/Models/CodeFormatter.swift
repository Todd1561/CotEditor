//
//  CodeFormatter.swift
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

import Foundation
import JavaScriptCore

/// A language the code formatter can beautify.
enum FormatLanguage: Sendable {

    case javascript
    case css
    case html
    case xml
    case yaml


    /// Finds the format language suitable for a document.
    ///
    /// - Parameters:
    ///   - syntaxName: The name of the document's syntax.
    ///   - fileExtension: The filename extension of the document, if any.
    init?(syntaxName: String, fileExtension: String?) {

        switch syntaxName {
            case "JavaScript", "JSON":
                self = .javascript
            case "CSS":
                self = .css
            case "HTML":
                self = .html
            case "XML", "SVG":
                self = .xml
            case "YAML":
                self = .yaml
            default:
                guard fileExtension?.lowercased() == "config" else { return nil }
                self = .xml
        }
    }
}


/// The style options to apply when formatting.
struct FormatOptions: Equatable, Sendable {

    /// The number of spaces per indent level (used when `usesTabs` is `false`).
    var tabWidth: Int = 4

    /// Whether to indent with tab characters instead of spaces.
    var usesTabs: Bool = false

    /// The line ending string to use in the output.
    var lineEnding: String = "\n"
}


/// A code beautifier backed by the bundled js-beautify and Prettier libraries running in JavaScriptCore.
actor CodeFormatter {

    enum FormatError: LocalizedError {

        case missingResource(String)
        case scriptFailure(String)


        var errorDescription: String? {

            switch self {
                case .missingResource(let name):
                    String(localized: "The formatter resource “\(name)” could not be loaded.", table: "Document",
                           comment: "error message; %@ is a filename")
                case .scriptFailure:
                    String(localized: "The document could not be formatted.", table: "Document",
                           comment: "error message")
            }
        }


        var recoverySuggestion: String? {

            switch self {
                case .missingResource: nil
                case .scriptFailure(let message): message
            }
        }
    }


    static let shared = CodeFormatter()

    /// A set of bundled scripts to load together at the first use.
    private enum Library {

        case beautify
        case prettier


        var scriptNames: [String] {

            switch self {
                case .beautify: ["beautify", "beautify-css", "beautify-html"]
                case .prettier: ["prettier-standalone", "prettier-yaml"]
            }
        }


        /// The script to evaluate after loading the library.
        var setupScript: String? {

            switch self {
                case .beautify:
                    nil
                case .prettier:
                    // -> The promise settles before the call returns because Prettier performs no real asynchronous work.
                    """
                    function __prettierFormat(source, options) {
                        var result = {};
                        options.plugins = [prettierPlugins.yaml];
                        prettier.format(source, options).then(
                            function (value) { result.formatted = value; },
                            function (error) { result.error = String((error && error.message) || error); });
                        return result;
                    }
                    """
            }
        }
    }


    private let bundle: Bundle
    private var context: JSContext?
    private var loadedLibraries: Set<Library> = []


    init(bundle: Bundle = .main) {

        self.bundle = bundle
    }


    /// Beautifies the given source code.
    ///
    /// - Parameters:
    ///   - source: The source code to format.
    ///   - language: The language of the source code.
    ///   - options: The style options.
    /// - Returns: The formatted source code.
    /// - Throws: `FormatError`
    func format(_ source: String, language: FormatLanguage, options: FormatOptions) throws -> String {

        if language == .yaml {
            return try self.formatYAML(source, options: options)
        }

        let context = try self.context(loading: .beautify)

        var arguments: [String: Any] = [
            "indent_size": max(options.tabWidth, 1),
            "indent_with_tabs": options.usesTabs,
            "eol": options.lineEnding,
            "end_with_newline": source.last?.isNewline == true,
            "wrap_line_length": 0,
        ]

        let functionName: String
        switch language {
            case .javascript:
                functionName = "js_beautify"
            case .css:
                functionName = "css_beautify"
            case .html:
                functionName = "html_beautify"
            case .xml:
                functionName = "html_beautify"
                // do not apply the HTML-specific handling of inline, preformatted, and void elements
                for key in ["inline", "unformatted", "content_unformatted", "extra_liners", "void_elements"] {
                    arguments[key] = [String]()
                }
                arguments["indent_inner_html"] = true
            case .yaml:
                preconditionFailure()
        }

        context.exception = nil
        let result = context.objectForKeyedSubscript(functionName)?.call(withArguments: [source, arguments])

        if let exception = context.exception {
            context.exception = nil
            throw FormatError.scriptFailure(exception.toString() ?? "")
        }
        guard let result, result.isString, let formatted = result.toString() else {
            throw FormatError.scriptFailure("")
        }

        return formatted
    }


    // MARK: Private Methods

    /// Beautifies YAML source code with Prettier.
    private func formatYAML(_ source: String, options: FormatOptions) throws -> String {

        let context = try self.context(loading: .prettier)

        let endOfLine: String? = switch options.lineEnding {
            case "\n": "lf"
            case "\r\n": "crlf"
            case "\r": "cr"
            default: nil
        }
        let arguments: [String: Any] = [
            "parser": "yaml",
            "tabWidth": max(options.tabWidth, 1),
            "useTabs": false,  // YAML does not allow tabs for indentation
            "endOfLine": endOfLine ?? "lf",
        ]

        context.exception = nil
        let result = context.objectForKeyedSubscript("__prettierFormat")?.call(withArguments: [source, arguments])

        if let exception = context.exception {
            context.exception = nil
            throw FormatError.scriptFailure(exception.toString() ?? "")
        }
        if let error = result?.objectForKeyedSubscript("error"), error.isString {
            throw FormatError.scriptFailure(error.toString() ?? "")
        }
        guard
            let value = result?.objectForKeyedSubscript("formatted"), value.isString,
            var formatted = value.toString()
        else { throw FormatError.scriptFailure("") }

        // Prettier always ends the output with a line ending
        if source.last?.isNewline != true, formatted.last?.isNewline == true {
            formatted.removeLast()
        }
        if endOfLine == nil {
            formatted = formatted.replacing("\n", with: options.lineEnding)
        }

        return formatted
    }


    /// Returns the JavaScript context with the given library loaded, loading it at the first use.
    private func context(loading library: Library) throws -> JSContext {

        let context: JSContext
        if let existing = self.context {
            context = existing
        } else {
            guard let new = JSContext() else { throw FormatError.scriptFailure("") }

            // let the scripts export their functions to the global object
            new.evaluateScript("var window = this; var self = this;")
            self.context = new
            context = new
        }

        guard !self.loadedLibraries.contains(library) else { return context }

        context.exception = nil
        for name in library.scriptNames {
            guard
                let url = self.bundle.url(forResource: name, withExtension: "js", subdirectory: "Formatters"),
                let script = try? String(contentsOf: url, encoding: .utf8)
            else { throw FormatError.missingResource(name + ".js") }

            context.evaluateScript(script, withSourceURL: url)

            if let exception = context.exception {
                context.exception = nil
                throw FormatError.scriptFailure(exception.toString() ?? "")
            }
        }
        if let setupScript = library.setupScript {
            context.evaluateScript(setupScript)
        }

        self.loadedLibraries.insert(library)

        return context
    }
}


extension String {

    /// Reindents a formatted fragment so that it fits where it is inserted.
    ///
    /// - Parameters:
    ///   - indent: The indentation to prepend to every non-empty line but the first.
    ///   - firstLineIndent: The indentation to prepend to the first line.
    ///   - lineEnding: The line ending string that separates the lines.
    /// - Returns: The reindented string.
    func indentingLines(with indent: String, firstLineIndent: String, lineEnding: String) -> String {

        guard !indent.isEmpty || !firstLineIndent.isEmpty else { return self }

        return self.components(separatedBy: lineEnding)
            .enumerated()
            .map { index, line in
                if line.isEmpty { line } else { ((index == 0) ? firstLineIndent : indent) + line }
            }
            .joined(separator: lineEnding)
    }


    /// Removes the given leading indentation from every line that starts with it.
    ///
    /// - Parameters:
    ///   - indent: The indentation to remove.
    ///   - lineEnding: The line ending string that separates the lines.
    /// - Returns: The dedented string.
    func removingLineIndent(_ indent: String, lineEnding: String) -> String {

        guard !indent.isEmpty else { return self }

        return self.components(separatedBy: lineEnding)
            .map { $0.hasPrefix(indent) ? String($0.dropFirst(indent.count)) : $0 }
            .joined(separator: lineEnding)
    }
}
