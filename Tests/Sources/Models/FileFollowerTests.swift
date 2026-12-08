//
//  FileFollowerTests.swift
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

@Suite(.timeLimit(.minutes(1)))
struct FileFollowerTests {

    private let url: URL


    init() throws {

        self.url = FileManager.default.temporaryDirectory
            .appending(component: "FileFollowerTests-\(UUID().uuidString).log")
        try Data("first\n".utf8).write(to: self.url)
    }


    @Test func append() async throws {

        defer { try? FileManager.default.removeItem(at: self.url) }

        let follower = FileFollower(url: self.url, offset: 6, pollInterval: 0.1)
        var iterator = follower.events.makeAsyncIterator()
        follower.start()
        defer { follower.cancel() }

        try self.append("second\n")
        #expect(await iterator.next() == .appended(Data("second\n".utf8)))

        try self.append("third\n")
        #expect(await iterator.next() == .appended(Data("third\n".utf8)))
    }


    @Test func existingUnreadContents() async throws {

        defer { try? FileManager.default.removeItem(at: self.url) }

        // the contents after the offset are reported at start
        let follower = FileFollower(url: self.url, offset: 2, pollInterval: 0.1)
        var iterator = follower.events.makeAsyncIterator()
        follower.start()
        defer { follower.cancel() }

        #expect(await iterator.next() == .appended(Data("rst\n".utf8)))
    }


    @Test func truncate() async throws {

        defer { try? FileManager.default.removeItem(at: self.url) }

        let follower = FileFollower(url: self.url, offset: 6, pollInterval: 0.1)
        var iterator = follower.events.makeAsyncIterator()
        follower.start()
        defer { follower.cancel() }

        try Data("new\n".utf8).write(to: self.url, options: [])  // rewrite in place with shorter contents
        #expect(await iterator.next() == .reset)

        // the follower stays paused until it is told where to continue from
        follower.seek(to: 4)
        try self.append("more\n")
        #expect(await iterator.next() == .appended(Data("more\n".utf8)))
    }


    @Test func replace() async throws {

        defer { try? FileManager.default.removeItem(at: self.url) }

        let follower = FileFollower(url: self.url, offset: 6, pollInterval: 0.1)
        var iterator = follower.events.makeAsyncIterator()
        follower.start()
        defer { follower.cancel() }

        // delete and recreate, like a log rotation
        try FileManager.default.removeItem(at: self.url)
        try await Task.sleep(for: .milliseconds(300))
        try Data("rotated log with longer contents\n".utf8).write(to: self.url)

        #expect(await iterator.next() == .reset)
    }


    @Test func cancel() async throws {

        defer { try? FileManager.default.removeItem(at: self.url) }

        let follower = FileFollower(url: self.url, offset: 6, pollInterval: 0.1)
        var iterator = follower.events.makeAsyncIterator()
        follower.start()
        follower.cancel()

        #expect(await iterator.next() == nil)
    }


    // MARK: Private Methods

    private func append(_ string: String) throws {

        let handle = try FileHandle(forWritingTo: self.url)
        defer { try? handle.close() }

        try handle.seekToEnd()
        try handle.write(contentsOf: Data(string.utf8))
    }
}
