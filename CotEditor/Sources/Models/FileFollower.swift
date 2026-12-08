//
//  FileFollower.swift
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

/// Watches a file and reports the data appended to it, like `tail -f`.
final class FileFollower: @unchecked Sendable {

    enum Event: Equatable, Sendable {

        /// New data was appended to the end of the file.
        case appended(Data)

        /// The file was truncated or replaced and needs to be read again from the beginning.
        ///
        /// The follower pauses after this event until `seek(to:)` is invoked.
        case reset
    }


    private struct FileID: Equatable {

        var device: dev_t
        var inode: ino_t
    }


    // MARK: Public Properties

    /// The events of the followed file.
    let events: AsyncStream<Event>

    /// The URL of the followed file.
    let url: URL


    // MARK: Private Properties

    private let pollInterval: TimeInterval
    private let continuation: AsyncStream<Event>.Continuation
    private let queue = DispatchQueue(label: "com.coteditor.CotEditor.FileFollower", qos: .utility)

    // -> The properties below must be accessed only in `queue`.
    private var offset: UInt64
    private var fileID: FileID?
    private var isPaused = false
    private var isCancelled = false
    private var source: (any DispatchSourceFileSystemObject)?
    private var timer: (any DispatchSourceTimer)?


    // MARK: Lifecycle

    /// Creates a follower.
    ///
    /// - Parameters:
    ///   - url: The URL of the file to follow.
    ///   - offset: The length of the file contents already known, in bytes.
    ///   - pollInterval: The interval to check the file in addition to observing file system events.
    init(url: URL, offset: UInt64, pollInterval: TimeInterval = 2) {

        self.url = url
        self.offset = offset
        self.pollInterval = pollInterval
        (self.events, self.continuation) = AsyncStream.makeStream(of: Event.self)
    }


    // MARK: Public Methods

    /// Starts following the file.
    func start() {

        self.queue.async {
            guard !self.isCancelled, self.timer == nil else { return }

            self.fileID = self.fileStatus()?.id
            self.openSource()

            // check periodically as well for volumes where file system events are not delivered
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + self.pollInterval, repeating: self.pollInterval)
            timer.setEventHandler { [weak self] in self?.check() }
            timer.resume()
            self.timer = timer

            self.check()
        }
    }


    /// Tells the follower up to where the file contents are known and resumes following after a reset.
    ///
    /// - Parameter offset: The length of the file contents already known, in bytes.
    func seek(to offset: UInt64) {

        self.queue.async {
            self.offset = offset
            self.isPaused = false
            self.check()
        }
    }


    /// Stops following the file and finishes the event stream.
    func cancel() {

        self.queue.async {
            guard !self.isCancelled else { return }

            self.isCancelled = true
            self.timer?.cancel()
            self.timer = nil
            self.closeSource()
            self.continuation.finish()
        }
    }


    // MARK: Private Methods

    /// Checks the current state of the file and emits an event if needed.
    private func check() {

        guard !self.isCancelled, !self.isPaused else { return }

        // wait for the file to come back when it was deleted or moved away
        guard let status = self.fileStatus() else {
            self.closeSource()
            return
        }

        if self.source == nil {
            self.openSource()
        }

        guard status.id == self.fileID, status.size >= self.offset else {
            // the file was replaced or truncated
            self.fileID = status.id
            self.closeSource()
            self.openSource()
            self.isPaused = true
            self.continuation.yield(.reset)
            return
        }

        guard status.size > self.offset else { return }

        guard
            let handle = try? FileHandle(forReadingFrom: self.url),
            (try? handle.seek(toOffset: self.offset)) != nil,
            let data = try? handle.read(upToCount: Int(status.size - self.offset)),
            !data.isEmpty
        else { return }

        try? handle.close()

        self.offset += UInt64(data.count)
        self.continuation.yield(.appended(data))
    }


    /// Returns the identity and the size of the file, or `nil` if the file doesn't exist.
    private func fileStatus() -> (id: FileID, size: UInt64)? {

        var status = stat()
        guard stat(self.url.path(percentEncoded: false), &status) == 0 else { return nil }

        return (FileID(device: status.st_dev, inode: status.st_ino), UInt64(max(status.st_size, 0)))
    }


    /// Starts observing file system events of the file.
    private func openSource() {

        guard self.source == nil else { return }

        let descriptor = open(self.url.path(percentEncoded: false), O_EVTONLY)
        guard descriptor >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor,
                                                               eventMask: [.write, .extend, .delete, .rename, .revoke],
                                                               queue: self.queue)
        source.setEventHandler { [weak self, weak source] in
            guard let self, let source else { return }

            if !source.data.isDisjoint(with: [.delete, .rename, .revoke]) {
                // -> The descriptor no longer points to the file at the path.
                self.closeSource()
            }
            self.check()
        }
        source.setCancelHandler {
            close(descriptor)
        }
        source.resume()
        self.source = source
    }


    /// Stops observing file system events of the file.
    private func closeSource() {

        self.source?.cancel()
        self.source = nil
    }
}
