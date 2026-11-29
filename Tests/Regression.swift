import AppKit

@main
struct Regression {
    private struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func main() throws {
        try archiveRoundTrip()
        try historyAndPreferences()
        print("Pano regression tests passed.")
    }

    private static func require(_ condition: Bool, _ message: String) throws {
        if !condition { throw Failure(message: message) }
    }

    private static func waitFor(_ message: String, _ predicate: () -> Bool) throws {
        let deadline = Date().addingTimeInterval(5)
        while !predicate() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        try require(predicate(), message)
    }

    private static func withArchive(_ body: (ClipArchive, URL, UserDefaults) throws -> Void) throws {
        let token = "pano-test-\(UUID())"
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(token)
        let archive = ClipArchive(root: root.appendingPathComponent("History"))
        let defaults = UserDefaults(suiteName: token)!
        defer {
            defaults.removePersistentDomain(forName: token)
            try? FileManager.default.removeItem(at: root)
        }
        _ = try archive.load()
        try body(archive, root, defaults)
    }

    private static func save(
        _ items: [ClipboardCapture.Item], to archive: ClipArchive, date: Date = Date()
    ) throws -> Clip {
        let capture = ClipboardCapture(items: items, date: date, appName: "TextEdit",
                                       bundleID: "com.apple.TextEdit", changeCount: 0)
        return try archive.save(capture, fingerprint: capture.fingerprint)
    }

    private static func text(_ value: String) -> ClipboardCapture.Item {
        .init(representations: [.init(type: .string, data: Data(value.utf8))])
    }

    private static func archiveRoundTrip() throws {
        try withArchive { archive, root, _ in
            let html = Data("<b>Pano</b>".utf8)
            let rich = ClipboardCapture.Item(representations: [
                .init(type: .string, data: Data("Pano".utf8)),
                .init(type: .html, data: html)
            ])
            let richClip = try save([rich], to: archive)
            let items = try archive.pasteboardItems(for: richClip)
            try require(items.first?.string(forType: .string) == "Pano", "Plain text changed")
            try require(items.first?.data(forType: .html) == html, "HTML representation was lost")

            let originals = ["first.txt", "second.txt"].map { root.appendingPathComponent($0) }
            for original in originals { try Data(original.lastPathComponent.utf8).write(to: original) }
            let files = originals.map {
                ClipboardCapture.Item(representations: [.init(type: .fileURL, data: Data($0.absoluteString.utf8))])
            }
            let fileClip = try save(files, to: archive)
            for original in originals { try FileManager.default.removeItem(at: original) }
            let restored = try archive.pasteboardItems(for: fileClip)
            try require(restored.count == originals.count, "File items were dropped")
            for (item, original) in zip(restored, originals) {
                guard let location = item.string(forType: .fileURL).flatMap(URL.init(string:)) else {
                    throw Failure(message: "File URL was lost")
                }
                let data = try Data(contentsOf: location)
                try require(data == Data(original.lastPathComponent.utf8), "Archived file could not be restored")
            }

            let unreadable = archive.folder(UUID())
            try FileManager.default.createDirectory(at: unreadable, withIntermediateDirectories: false)
            try Data("invalid metadata".utf8).write(to: unreadable.appendingPathComponent("clip.plist"))
            let contents = try archive.load()
            try require(contents.unreadableCount == 1 && contents.clips.count == 2,
                        "A damaged entry disabled valid archive records")
            try archive.remove(fileClip)
            try archive.remove(fileClip)
            let remaining = try archive.load()
            try require(remaining.clips.map(\.id) == [richClip.id], "Removal changed an unrelated clip")
        }
    }

    private static func historyAndPreferences() throws {
        try withArchive { archive, _, defaults in
            let board = NSPasteboard.withUniqueName()
            defer { board.releaseGlobally() }
            board.clearContents()
            try require(board.setString("Pano deneme", forType: .string), "Test pasteboard is unavailable")
            let current = try save([text("Pano deneme")], to: archive)
            var older = try save([text("https://example.com/dosya")], to: archive,
                                 date: .now.addingTimeInterval(-4 * 3600))
            older.pinned = true
            try archive.update(older)

            let model = ClipboardModel(board: board, archive: archive, preferences: defaults)
            model.start()
            defer { model.stop() }
            try waitFor("Current item did not match its stored record") { model.currentID == current.id }

            model.query = "deneme TextEdit"
            try require(model.visible.map(\.id) == [current.id], "Search did not match words across fields")
            model.kindFilter = .link
            try require(model.visible.isEmpty, "Search ignored the content type")
            model.query = ""
            model.pinnedOnly = true
            try require(model.visible.map(\.id) == [older.id], "Pin filter did not compose with type filter")

            model.showScreenPreview = false
            model.showTouchBarPreview = false
            model.selectOnPaste = false
            model.previewSeconds = 6
            model.retention = .threeHours
            try waitFor("Retention did not remove the older pinned record") { model.clips.count == 1 }

            model.clearHistory()
            try waitFor("Clear history did not finish") { model.clips.isEmpty && !model.clearingHistory }
            try require(board.string(forType: .string) == "Pano deneme", "Clearing history changed the test clipboard")
            model.retention = .never

            let restarted = ClipboardModel(board: board, archive: archive, preferences: defaults)
            restarted.start()
            defer { restarted.stop() }
            try require(!restarted.showScreenPreview && !restarted.showTouchBarPreview &&
                        !restarted.selectOnPaste && restarted.previewSeconds == 6, "Preferences did not persist")
            RunLoop.main.run(until: .now.addingTimeInterval(0.35))
            try require(restarted.clips.isEmpty, "A cleared item was restored on launch")

            let hidden = NSPasteboardItem()
            hidden.setString("Private", forType: .string)
            hidden.setString("", forType: .init("org.nspasteboard.ConcealedType"))
            board.clearContents()
            try require(board.writeObjects([hidden]), "Could not seed the concealed clipboard fixture")
            restarted.poll()
            try require(restarted.clips.isEmpty, "A concealed item entered history")
        }
    }
}
