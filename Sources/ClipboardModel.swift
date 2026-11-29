import AppKit
import SwiftUI

enum HistoryRetention: String, CaseIterable, Identifiable {
    case never, oneHour, threeHours, twelveHours, oneDay

    var id: Self { self }
    var title: String {
        switch self {
        case .never: "Kapalı"
        case .oneHour: "1 saat"
        case .threeHours: "3 saat"
        case .twelveHours: "12 saat"
        case .oneDay: "1 gün"
        }
    }

    var seconds: TimeInterval? {
        switch self {
        case .never: nil
        case .oneHour: 3600
        case .threeHours: 10_800
        case .twelveHours: 43_200
        case .oneDay: 86_400
        }
    }
}

final class ClipboardModel: ObservableObject {
    @Published private(set) var clips: [Clip] = []
    @Published private(set) var currentID: UUID?
    @Published private(set) var paused = false
    @Published private(set) var storageReady = false
    @Published var status: String?
    @Published var pinnedOnly = false
    @Published var kindFilter: ClipKind?
    @Published var showingTypeFilters = false
    @Published var query = ""
    @Published var selection: UUID?
    @Published var targetName: String?
    @Published var searchRequest = 0
    @Published var pastePending = false
    @Published var translucentPreview = false
    @Published var confirmingClear = false
    @Published private(set) var clearingHistory = false
    @Published var pasteShortcutReady = false
    @Published var pastePermissionGranted = false
    @Published var showScreenPreview: Bool {
        didSet { preferences?.set(showScreenPreview, forKey: "showScreenPreview") }
    }
    @Published var showTouchBarPreview: Bool {
        didSet { preferences?.set(showTouchBarPreview, forKey: "showTouchBarPreview") }
    }
    @Published var selectOnPaste: Bool {
        didSet { preferences?.set(selectOnPaste, forKey: "selectOnPaste") }
    }
    @Published var previewSeconds: Int {
        didSet { preferences?.set(previewSeconds, forKey: "previewSeconds") }
    }
    @Published var retention: HistoryRetention {
        didSet {
            preferences?.set(retention.rawValue, forKey: "historyRetention")
            removeExpired()
        }
    }
    var onCapture: ((Clip) -> Void)?

    let archive: ClipArchive
    private let board: NSPasteboard
    private let preferences: UserDefaults?
    private let io = DispatchQueue(label: "com.metealpkarvan.pano.archive", qos: .userInitiated)
    private var observedCount: Int?
    private var timer: Timer?
    private var retentionTimer: Timer?
    private var expiring: Set<UUID> = []

    init(board: NSPasteboard, archive: ClipArchive, preferences: UserDefaults? = nil) {
        self.board = board
        self.archive = archive
        self.preferences = preferences
        showScreenPreview = preferences?.object(forKey: "showScreenPreview") as? Bool ?? true
        showTouchBarPreview = preferences?.object(forKey: "showTouchBarPreview") as? Bool ?? true
        selectOnPaste = preferences?.object(forKey: "selectOnPaste") as? Bool ?? true
        let duration = preferences?.object(forKey: "previewSeconds") as? Int ?? 2
        previewSeconds = min(15, max(1, duration))
        retention = preferences?.string(forKey: "historyRetention")
            .flatMap(HistoryRetention.init(rawValue:)) ?? .never
        paused = preferences?.bool(forKey: "recordingPaused") ?? false
        do {
            let archiveContents = try archive.load()
            clips = archiveContents.clips
            if archiveContents.unreadableCount > 0 {
                status = "\(archiveContents.unreadableCount) kayıt okunamadı. Arşivdeki diğer kayıtlar kullanılabilir."
            }
            storageReady = true
        } catch {
            status = "Geçmiş açılamadı. \(error.localizedDescription)"
        }
    }

    var visible: [Clip] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        return clips.filter { clip in
            (!pinnedOnly || clip.pinned) &&
                (kindFilter == nil || clip.kind == kindFilter) &&
                words.allSatisfy(clip.matches)
        }
    }

    var selected: Clip? {
        visible.first { $0.id == selection } ?? visible.first
    }

    func start() {
        guard storageReady else { return }
        poll()
        let timer = Timer(timeInterval: 0.24, repeats: true) { [weak self] _ in
            self?.poll()
        }
        timer.tolerance = 0.04
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        removeExpired()
        let retentionTimer = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            self?.removeExpired()
        }
        retentionTimer.tolerance = 1
        RunLoop.main.add(retentionTimer, forMode: .common)
        self.retentionTimer = retentionTimer
    }

    func stop() {
        timer?.invalidate()
        retentionTimer?.invalidate()
        io.sync {}
    }

    func poll() {
        guard storageReady else { return }
        let count = board.changeCount
        guard count != observedCount else { return }
        let initial = observedCount == nil
        observedCount = count
        currentID = nil
        let source = NSWorkspace.shared.frontmostApplication
        let otherApp = source?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : source
        guard !paused,
              let capture = ClipboardCapture.read(board, source: initial ? nil : otherApp, count: count)
        else { return }
        let existing = initial ? clips : []
        let expiredFingerprint = initial ? preferences?.string(forKey: "expiredCurrentFingerprint") : nil
        let retentionSeconds = retention.seconds
        io.async {
            do {
                let fingerprint = capture.fingerprint
                let previous = existing.first { $0.fingerprint == fingerprint }
                if initial, previous == nil, fingerprint == expiredFingerprint { return }
                if initial, let retentionSeconds {
                    if let previous, capture.date.timeIntervalSince(previous.date) >= retentionSeconds {
                        DispatchQueue.main.async {
                            if self.observedCount == capture.changeCount {
                                self.preferences?.set(fingerprint, forKey: "expiredCurrentFingerprint")
                            }
                        }
                        return
                    }
                }
                let clip = try previous ?? self.archive.save(capture, fingerprint: fingerprint)
                DispatchQueue.main.async {
                    if previous == nil {
                        self.clips.insert(clip, at: 0)
                    }
                    if self.observedCount == capture.changeCount, !self.expiring.contains(clip.id) {
                        self.currentID = clip.id
                        if !initial, !self.paused { self.onCapture?(clip) }
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.status = "Pano kaydedilemedi. \(error.localizedDescription)"
                }
            }
        }
    }

    func togglePaused() {
        guard storageReady else { return }
        poll()
        paused.toggle()
        preferences?.set(paused, forKey: "recordingPaused")
        status = nil
    }

    func moveSelection(_ offset: Int) {
        let items = visible
        guard !items.isEmpty else { return }
        let current = items.firstIndex { $0.id == selection } ?? 0
        selection = items[min(max(current + offset, 0), items.count - 1)].id
    }

    func togglePin(_ clip: Clip) {
        guard !expiring.contains(clip.id),
              let index = clips.firstIndex(where: { $0.id == clip.id }) else { return }
        var updated = clips[index]
        updated.pinned.toggle()
        do {
            try archive.update(updated)
            clips[index] = updated
        } catch {
            status = "Sabitleme kaydedilemedi. \(error.localizedDescription)"
        }
    }

    func delete(_ clip: Clip) {
        removeClips([clip])
    }

    func removeExpired(now: Date = Date()) {
        guard let lifetime = retention.seconds else { return }
        let cutoff = now.addingTimeInterval(-lifetime)
        removeClips(clips.filter { $0.date <= cutoff })
    }

    func clearHistory() {
        guard !clearingHistory else { return }
        confirmingClear = false
        clearingHistory = true
        status = nil
        removeClips(clips) { [weak self] in self?.clearingHistory = false }
    }

    private func removeClips(_ candidates: [Clip], completion: (() -> Void)? = nil) {
        let deletable = candidates.filter { !expiring.contains($0.id) }
        guard !deletable.isEmpty else {
            completion?()
            return
        }
        let ids = Set(deletable.map(\.id))
        expiring.formUnion(ids)
        if let current = deletable.first(where: { $0.id == currentID }) {
            preferences?.set(current.fingerprint, forKey: "expiredCurrentFingerprint")
        }
        io.async {
            var removed: Set<UUID> = []
            var failure: String?
            for clip in deletable {
                do {
                    try self.archive.remove(clip)
                    removed.insert(clip.id)
                } catch {
                    failure = error.localizedDescription
                }
            }
            DispatchQueue.main.async {
                self.expiring.subtract(ids)
                self.clips.removeAll { removed.contains($0.id) }
                if let id = self.currentID, removed.contains(id) { self.currentID = nil }
                if let id = self.selection, removed.contains(id) { self.selection = nil }
                if let failure { self.status = "Bazı öğeler silinemedi. \(failure)" }
                completion?()
            }
        }
    }

    func restore(_ clip: Clip, shouldRestore: @escaping () -> Bool, completion: @escaping (Int) -> Void) {
        guard !expiring.contains(clip.id) else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let items = try self.archive.pasteboardItems(for: clip)
                DispatchQueue.main.async {
                    guard shouldRestore(), !self.expiring.contains(clip.id),
                          self.clips.contains(where: { $0.id == clip.id }) else { return }
                    self.poll()
                    self.board.clearContents()
                    let success = self.board.writeObjects(items)
                    let count = self.board.changeCount
                    self.observedCount = count
                    self.currentID = success ? clip.id : nil
                    guard success else {
                        self.status = "Öğe sistem panosuna yazılamadı."
                        return
                    }
                    completion(count)
                }
            } catch {
                DispatchQueue.main.async {
                    if shouldRestore() { self.status = error.localizedDescription }
                }
            }
        }
    }

    func stillOwnsPasteboard(_ count: Int) -> Bool {
        board.changeCount == count
    }

    var pasteboardCount: Int { board.changeCount }
}
