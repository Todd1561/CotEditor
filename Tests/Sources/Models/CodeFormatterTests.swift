//
//  CodeFormatterTests.swift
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

import Foundation
import Testing

@testable import CotEditor

struct CodeFormatterTests {

    private let formatter = CodeFormatter()
    private let options = FormatOptions(tabWidth: 2, usesTabs: false, lineEnding: "\n")


    @Test func languageDetection() {

        #expect(FormatLanguage(syntaxName: "JavaScript", fileExtension: "js") == .javascript)
        #expect(FormatLanguage(syntaxName: "JSON", fileExtension: "json") == .javascript)
        #expect(FormatLanguage(syntaxName: "CSS", fileExtension: "css") == .css)
        #expect(FormatLanguage(syntaxName: "HTML", fileExtension: "html") == .html)
        #expect(FormatLanguage(syntaxName: "XML", fileExtension: "xml") == .xml)
        #expect(FormatLanguage(syntaxName: "SVG", fileExtension: "svg") == .xml)
        #expect(FormatLanguage(syntaxName: "None", fileExtension: "config") == .xml)
        #expect(FormatLanguage(syntaxName: "None", fileExtension: "CONFIG") == .xml)
        #expect(FormatLanguage(syntaxName: "YAML", fileExtension: "yml") == .yaml)

        #expect(FormatLanguage(syntaxName: "TypeScript", fileExtension: "ts") == nil)
        #expect(FormatLanguage(syntaxName: "None", fileExtension: "txt") == nil)
        #expect(FormatLanguage(syntaxName: "None", fileExtension: nil) == nil)
    }


    @Test func formatJavaScript() async throws {

        let source = "function a(b){if(b){return {x:1,y:[1,2]}}else{return 0}}"
        let expected = """
            function a(b) {
              if (b) {
                return {
                  x: 1,
                  y: [1, 2]
                }
              } else {
                return 0
              }
            }
            """

        #expect(try await self.formatter.format(source, language: .javascript, options: self.options) == expected)
    }


    @Test func formatJSON() async throws {

        let source = #"{"a":1,"b":{"c":null}}"#
        let expected = """
            {
              "a": 1,
              "b": {
                "c": null
              }
            }
            """

        #expect(try await self.formatter.format(source, language: .javascript, options: self.options) == expected)
    }


    @Test func formatCSS() async throws {

        let source = "a{color:red;background:#fff}"
        let expected = """
            a {
              color: red;
              background: #fff
            }
            """

        #expect(try await self.formatter.format(source, language: .css, options: self.options) == expected)
    }


    @Test func formatHTML() async throws {

        let source = "<div><p>Hello <b>bold</b> text</p><ul><li>a</li><li>b</li></ul></div>"
        let expected = """
            <div>
              <p>Hello <b>bold</b> text</p>
              <ul>
                <li>a</li>
                <li>b</li>
              </ul>
            </div>
            """

        #expect(try await self.formatter.format(source, language: .html, options: self.options) == expected)
    }


    @Test func formatXML() async throws {

        let source = #"<?xml version="1.0" encoding="utf-8"?><configuration><appSettings><add key="a" value="1"/></appSettings><system.web><span>text</span></system.web></configuration>"#
        let expected = """
            <?xml version="1.0" encoding="utf-8"?>
            <configuration>
              <appSettings>
                <add key="a" value="1" />
              </appSettings>
              <system.web>
                <span>text</span>
              </system.web>
            </configuration>
            """

        #expect(try await self.formatter.format(source, language: .xml, options: self.options) == expected)
    }


    @Test func formatYAML() async throws {

        let source = """
            # top comment
            name:   app
            services:
               web:
                  image:   "nginx"   # trailing
                  ports: [ "80:80",'443:443' ]
            list:
            - a
            -   b
            """
        let expected = """
            # top comment
            name: app
            services:
              web:
                image: "nginx" # trailing
                ports: ["80:80", "443:443"]
            list:
              - a
              - b
            """

        #expect(try await self.formatter.format(source, language: .yaml, options: self.options) == expected)
        #expect(try await self.formatter.format(source + "\n", language: .yaml, options: self.options) == expected + "\n")

        // both libraries work in the same context
        #expect(try await self.formatter.format("a{color:red}", language: .css, options: self.options) == "a {\n  color: red\n}")
    }


    @Test func formatYAMLLineEnding() async throws {

        let options = FormatOptions(tabWidth: 4, usesTabs: true, lineEnding: "\r\n")

        #expect(try await self.formatter.format("a:\r\n  b:   1\r\n", language: .yaml, options: options) == "a:\r\n    b: 1\r\n")
    }


    @Test func invalidYAML() async {

        await #expect(throws: CodeFormatter.FormatError.self) {
            try await self.formatter.format("a: [1, 2\nb: : x\n", language: .yaml, options: self.options)
        }
    }


    @Test func dedentLines() {

        #expect("  a:\n    b: 1\n\n  c: 2".removingLineIndent("  ", lineEnding: "\n") == "a:\n  b: 1\n\nc: 2")
        #expect("a\n b".removingLineIndent("", lineEnding: "\n") == "a\n b")
    }


    @Test func indentStyle() async throws {

        let source = "a{color:red}"

        let tabs = FormatOptions(tabWidth: 4, usesTabs: true, lineEnding: "\n")
        #expect(try await self.formatter.format(source, language: .css, options: tabs) == "a {\n\tcolor: red\n}")

        let spaces = FormatOptions(tabWidth: 3, usesTabs: false, lineEnding: "\n")
        #expect(try await self.formatter.format(source, language: .css, options: spaces) == "a {\n   color: red\n}")
    }


    @Test func lineEndings() async throws {

        let options = FormatOptions(tabWidth: 2, usesTabs: false, lineEnding: "\r\n")

        #expect(try await self.formatter.format("a{color:red}", language: .css, options: options) == "a {\r\n  color: red\r\n}")

        // keep the trailing line ending only when the source has one
        #expect(try await self.formatter.format("a{color:red}\r\n", language: .css, options: options) == "a {\r\n  color: red\r\n}\r\n")
    }


    @Test(arguments: [
        (FormatLanguage.javascript, "function a(b){if(b){return {x:1,y:[1,2]}}}"),
        (.css, "a{color:red}@media (max-width:10px){.b,.c{margin:0}}"),
        (.html, "<html><head><style>a{color:red}</style></head><body><p>Hi</p></body></html>"),
        (.xml, "<a><b c=\"d\"/><e>f</e></a>"),
        (.yaml, "a:\n    b:   [1,2]\n"),
    ])
    func idempotence(language: FormatLanguage, source: String) async throws {

        let once = try await self.formatter.format(source, language: language, options: self.options)
        let twice = try await self.formatter.format(once, language: language, options: self.options)

        #expect(once != source)
        #expect(twice == once)
    }


    @Test func indentLines() {

        let string = "a {\n  b\n\n}"

        #expect(string.indentingLines(with: "", firstLineIndent: "", lineEnding: "\n") == string)
        #expect(string.indentingLines(with: "\t", firstLineIndent: "", lineEnding: "\n") == "a {\n\t  b\n\n\t}")
        #expect(string.indentingLines(with: "  ", firstLineIndent: " ", lineEnding: "\n") == " a {\n    b\n\n  }")
    }
}
