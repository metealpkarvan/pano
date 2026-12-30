import AppKit
import Carbon.HIToolbox
import SwiftUI

final class HistoryPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class HistoryHostingView: NSHostingView<HistoryView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class PanoAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var model: ClipboardModel!
    private var panel: HistoryPanel!
    private var statusItem: NSStatusItem!
    private var eventMonitor: Any?
    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var activationObserver: NSObjectProtocol?
    private var lastExternalApp: NSRunningApplication?
    private var target: NSRunningApplication?
    private var panelGeneration = 0
    private var pasteRequest = 0
    private let pasteShortcut = PasteShortcut()
    private var permissionTimer: Timer?
    private var panelTimer: DispatchWorkItem?
    private var copyPreviewTimer: Timer?
    private var copyPreviewDeadline: TimeInterval = 0
    private let touchBarPreview = TouchBarPreview()
    private var settingsWindow: NSWindow?
    private var showingCopyPreview = false
    private var closingPanel = false
    private var pendingPaste: (destination: NSRunningApplication, count: Int)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let root = support.appendingPathComponent("Pano/History", isDirectory: true)
        model = ClipboardModel(board: .general, archive: ClipArchive(root: root), preferences: .standard)
        configurePanel()
        configureStatusItem()
        observeActivation()
        registerHotKey()
        configurePasteShortcut()
        touchBarPreview.onSelect = { [weak self] id in self?.useTouchBarClip(id) }
        model.onCapture = { [weak self] clip in self?.showCopyPreview(clip) }
        model.start()

        if !UserDefaults.standard.bool(forKey: "hasOpenedPanel") {
            showPanel()
            UserDefaults.standard.set(true, forKey: "hasOpenedPanel")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        panelTimer?.cancel()
        stopCopyPreviewMonitoring()
        touchBarPreview.hide()
        permissionTimer?.invalidate()
        pasteShortcut.stop()
        model.stop()
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }

    func windowDidResignKey(_ notification: Notification) {
        dismiss()
    }

    private func configurePanel() {
        panel = HistoryPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        panel.delegate = self
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.hasShadow = true
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.contentView = HistoryHostingView(rootView: HistoryView(
            model: model, paste: { [weak self] in self?.use($0, paste: true) },
            copy: { [weak self] in self?.use($0, paste: false) },
            requestPermission: { [weak self] in self?.openPermissionSettings() },
            close: { [weak self] in self?.dismiss() },
            openSettings: { [weak self] in self?.openSettings() }
        ))

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event)
        }
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "rectangle.on.rectangle", accessibilityDescription: "Pano")
        button.toolTip = "Pano · ⌘⇧V"
        button.target = self
        button.action = #selector(statusClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func statusClicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp else {
            togglePanel()
            return
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "Pano geçmişini aç", action: #selector(showPanel), keyEquivalent: "")
        let pause = menu.addItem(withTitle: model.paused ? "Kayda devam et" : "Kaydı duraklat",
                                 action: #selector(toggleRecording), keyEquivalent: "")
        pause.isEnabled = model.storageReady
        menu.addItem(withTitle: "Otomatik yapıştırma izni", action: #selector(openPermissionSettings),
                     keyEquivalent: "")
        menu.addItem(withTitle: "Ayarlar…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Pano’dan çık", action: #selector(quit), keyEquivalent: "")
        for item in menu.items { item.target = self }
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleRecording() {
        model.togglePaused()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func openSettings() {
        dismiss()
        touchBarPreview.hide()
        let window: NSWindow
        if let settingsWindow {
            window = settingsWindow
        } else {
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 414),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Pano Ayarları"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: PanoSettingsView(model: model))
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func registerHotKey() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            let app = Unmanaged<PanoAppDelegate>.fromOpaque(context).takeUnretainedValue()
            app.togglePanel()
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
        if result == noErr,
           RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(cmdKey | shiftKey),
                               EventHotKeyID(signature: 0x50414E4F, id: 1),
                               GetApplicationEventTarget(), 0, &hotKey) == noErr {
            return
        }
        if model.status == nil {
            model.status = "⌘⇧V şu anda kullanılamıyor. Paneli menü çubuğundan açabilirsin."
        }
    }

    private func observeActivation() {
        let workspace = NSWorkspace.shared
        lastExternalApp = workspace.frontmostApplication
        activationObserver = workspace.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            if let active = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               active != NSRunningApplication.current {
                self?.lastExternalApp = active
            }
        }
    }

    private func togglePanel() {
        panel.isVisible && !showingCopyPreview && !closingPanel ? dismiss() : showPanel()
    }

    @objc private func showPanel() {
        guard !panel.isVisible || showingCopyPreview || closingPanel else { return }
        model.poll()
        _ = presentPanel(destination: externalApp(), takingFocus: true)
    }

    private func externalApp() -> NSRunningApplication? {
        let workspace = NSWorkspace.shared
        return [workspace.frontmostApplication, workspace.menuBarOwningApplication, lastExternalApp]
            .compactMap { $0 }
            .first { $0 != NSRunningApplication.current && !$0.isTerminated }
    }

    @discardableResult
    private func presentPanel(destination: NSRunningApplication?, takingFocus: Bool) -> Bool {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return false }
        panelTimer?.cancel()
        stopCopyPreviewMonitoring()
        target = destination
        panelGeneration += 1
        model.targetName = target?.localizedName
        model.showingTypeFilters = false
        if takingFocus { model.confirmingClear = false }
        model.query = ""
        model.selection = model.visible.first?.id
        let width = min(frame.width - 32, 1160)
        let restingFrame = NSRect(x: frame.midX - width / 2, y: frame.minY + 18,
                                  width: width, height: 344)
        let entering = !panel.isVisible || closingPanel
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if !panel.isVisible {
            panel.alphaValue = reduceMotion ? 1 : 0
            panel.setFrame(restingFrame.offsetBy(dx: 0, dy: reduceMotion ? 0 : -12), display: true)
        } else if !closingPanel {
            panel.setFrame(restingFrame, display: true)
        }
        closingPanel = false
        panel.ignoresMouseEvents = false
        showingCopyPreview = !takingFocus
        model.translucentPreview = showingCopyPreview && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        if takingFocus {
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(panel.contentView)
        } else {
            panel.orderFrontRegardless()
        }
        if entering {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = reduceMotion ? 0 : 0.24
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
                panel.animator().setFrame(restingFrame, display: true)
            }
        }
        return true
    }

    private func showCopyPreview(_ clip: Clip) {
        if model.showTouchBarPreview {
            touchBarPreview.show(model.clips, seconds: model.previewSeconds)
        }
        guard model.showScreenPreview, settingsWindow?.isKeyWindow != true,
              pendingPaste == nil, !panel.isVisible || showingCopyPreview || closingPanel else { return }
        model.pinnedOnly = false
        model.kindFilter = nil
        guard presentPanel(destination: externalApp(), takingFocus: false) else { return }
        model.selection = clip.id
        copyPreviewDeadline = ProcessInfo.processInfo.systemUptime + TimeInterval(model.previewSeconds)
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.updateCopyPreview()
        }
        RunLoop.main.add(timer, forMode: .common)
        copyPreviewTimer = timer

        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        // Global monitors only receive events delivered to other applications.
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            self?.dismiss()
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            if let self, event.window !== self.panel, event.window?.parent !== self.panel {
                self.dismiss()
            }
            return event
        }
    }

    private func updateCopyPreview() {
        let now = ProcessInfo.processInfo.systemUptime
        if panel.frame.contains(NSEvent.mouseLocation) {
            copyPreviewDeadline = now + TimeInterval(model.previewSeconds)
        } else if now >= copyPreviewDeadline {
            dismiss()
        }
    }

    private func stopCopyPreviewMonitoring() {
        copyPreviewTimer?.invalidate()
        copyPreviewTimer = nil
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        localMouseMonitor = nil
        globalMouseMonitor = nil
    }

    private func useTouchBarClip(_ id: UUID) {
        guard let clip = model.clips.first(where: { $0.id == id }) else { return }
        if !panel.isVisible || closingPanel || showingCopyPreview {
            guard presentPanel(destination: externalApp(), takingFocus: false) else { return }
        }
        use(clip, paste: true)
    }

    private func configurePasteShortcut() {
        pasteShortcut.onPaste = { [weak self] in self?.queuePastePanel() ?? false }
        refreshPasteShortcut()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.refreshPasteShortcut()
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionTimer = timer
    }

    private func refreshPasteShortcut() {
        let canPost = CGPreflightPostEventAccess()
        if model.pastePermissionGranted != canPost { model.pastePermissionGranted = canPost }
        if model.selectOnPaste && canPost {
            pasteShortcut.start()
        } else {
            pasteShortcut.stop()
        }
        if model.pasteShortcutReady != pasteShortcut.available {
            model.pasteShortcutReady = pasteShortcut.available
        }
    }

    private func queuePastePanel() -> Bool {
        guard model.selectOnPaste, model.storageReady, !model.clips.isEmpty, !IsSecureEventInputEnabled(),
              !(panel.isKeyWindow && panel.firstResponder is NSTextView),
              let destination = externalApp(), destination.isActive, NSScreen.main != nil else { return false }
        let count = model.pasteboardCount
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.pendingPaste != nil {
                self.finishPendingPaste()
                return
            }
            self.model.pinnedOnly = false
            self.model.kindFilter = nil
            guard self.presentPanel(destination: destination, takingFocus: true) else {
                self.sendPaste(to: destination, count: count, generation: self.panelGeneration, attempts: 0)
                return
            }
            self.pendingPaste = (destination, count)
            self.model.pastePending = true
            self.schedulePanelTimer(seconds: 3) { [weak self] in self?.finishPendingPaste() }
        }
        return true
    }

    private func schedulePanelTimer(seconds: TimeInterval, action: @escaping () -> Void) {
        panelTimer?.cancel()
        let item = DispatchWorkItem(block: action)
        panelTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
    }

    private func finishPendingPaste() {
        guard let pending = pendingPaste else { return }
        let generation = panelGeneration
        dismiss { [weak self] in
            self?.sendPaste(to: pending.destination, count: pending.count, generation: generation, attempts: 12)
        }
    }

    private func dismiss(completion: (() -> Void)? = nil) {
        guard !closingPanel else { return }
        stopCopyPreviewMonitoring()
        panelTimer?.cancel()
        panelTimer = nil
        pendingPaste = nil
        model.pastePending = false
        model.confirmingClear = false
        model.showingTypeFilters = false
        showingCopyPreview = false
        guard panel.isVisible else {
            completion?()
            return
        }
        closingPanel = true
        panel.ignoresMouseEvents = true
        let generation = panelGeneration
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let exitFrame = panel.frame.offsetBy(dx: 0, dy: -9)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = reduceMotion ? 0 : 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
            if !reduceMotion { panel.animator().setFrame(exitFrame, display: true) }
        } completionHandler: { [weak self] in
            guard let self, self.panelGeneration == generation, self.closingPanel else { return }
            self.panel.orderOut(nil)
            self.closingPanel = false
            completion?()
        }
    }

    private func handleKey(_ event: NSEvent) -> NSEvent? {
        guard panel.isKeyWindow, !closingPanel else { return event }
        if model.confirmingClear {
            guard Int(event.keyCode) == kVK_Escape else { return event }
            model.confirmingClear = false
            return nil
        }
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if modifiers == .command, event.charactersIgnoringModifiers == "f" {
            model.searchRequest += 1
            return nil
        }
        if modifiers == .command, event.charactersIgnoringModifiers == "c",
           !(panel.firstResponder is NSTextView), let selected = model.selected {
            use(selected, paste: false)
            return nil
        }
        guard modifiers.isDisjoint(with: [.command, .control, .option]) else { return event }
        switch Int(event.keyCode) {
        case kVK_Escape:
            if model.showingTypeFilters { model.showingTypeFilters = false } else { dismiss() }
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if let selected = model.selected { use(selected, paste: true) }
        case kVK_LeftArrow, kVK_RightArrow:
            guard !(panel.firstResponder is NSTextView) else { return event }
            model.moveSelection(Int(event.keyCode) == kVK_LeftArrow ? -1 : 1)
        case kVK_Home, kVK_End:
            guard !(panel.firstResponder is NSTextView) else { return event }
            model.selection = Int(event.keyCode) == kVK_Home ? model.visible.first?.id : model.visible.last?.id
        default:
            return event
        }
        return nil
    }

    private func use(_ clip: Clip, paste: Bool) {
        guard !closingPanel else { return }
        stopCopyPreviewMonitoring()
        touchBarPreview.hide()
        panelTimer?.cancel()
        pendingPaste = nil
        model.pastePending = false
        showingCopyPreview = false
        let destination = target
        let generation = panelGeneration
        pasteRequest += 1
        let request = pasteRequest
        model.selection = clip.id
        model.restore(clip, shouldRestore: { [weak self] in
            guard let self else { return false }
            return self.panel.isVisible && !self.closingPanel &&
                self.panelGeneration == generation && self.pasteRequest == request
        }) { [weak self] count in
            guard let self else { return }
            self.model.status = nil
            self.dismiss { [weak self] in
                guard let self, paste, let destination, !destination.isTerminated else { return }
                guard CGPreflightPostEventAccess() else {
                    self.model.status = "Öğe panoya alındı. ⌘V ile yapıştırabilirsin."
                    self.requestPermission(promptOnly: true)
                    return
                }
                self.sendPaste(to: destination, count: count, generation: generation, attempts: 12)
            }
        }
    }

    private func sendPaste(to destination: NSRunningApplication, count: Int, generation: Int, attempts: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
            guard let self, self.panelGeneration == generation, self.model.stillOwnsPasteboard(count)
            else { return }
            if destination.isActive {
                guard let source = CGEventSource(stateID: .combinedSessionState),
                      let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
                      let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
                else { return }
                down.flags = .maskCommand
                up.flags = .maskCommand
                down.setIntegerValueField(.eventSourceUserData, value: PasteShortcut.replayTag)
                up.setIntegerValueField(.eventSourceUserData, value: PasteShortcut.replayTag)
                down.postToPid(destination.processIdentifier)
                up.postToPid(destination.processIdentifier)
            } else if attempts > 0 && !destination.isTerminated {
                self.sendPaste(to: destination, count: count, generation: generation, attempts: attempts - 1)
            } else {
                self.model.status = "Öğe panoya alındı. ⌘V ile yapıştırabilirsin."
            }
        }
    }

    @objc private func openPermissionSettings() {
        if !CGPreflightPostEventAccess() {
            requestPermission(promptOnly: false)
        } else if model.selectOnPaste && !pasteShortcut.available {
            _ = CGRequestListenEventAccess()
            if let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                NSWorkspace.shared.open(settings)
            }
        }
    }

    private func requestPermission(promptOnly: Bool) {
        if CGPreflightPostEventAccess() { return }
        _ = CGRequestPostEventAccess()
        if !promptOnly, !CGPreflightPostEventAccess(),
           let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(settings)
        }
    }
}

let app = NSApplication.shared
let delegate = PanoAppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
