import AppKit
import ObjectiveC

final class TouchBarPreview: NSObject {
    private typealias Present = @convention(c) (AnyObject, Selector, AnyObject, AnyObject?) -> Void
    private typealias Dismiss = @convention(c) (AnyObject, Selector, AnyObject) -> Void

    // AppKit's public Touch Bar provider is scoped to the foreground application.
    // Resolve the system-modal entry points at runtime so the onscreen panel works independently.
    private static let presentSelector = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")
    private static let dismissSelector = NSSelectorFromString("dismissSystemModalTouchBar:")
    private static let modal: (present: Present, dismiss: Dismiss)? = {
        guard let present = class_getClassMethod(NSTouchBar.self, presentSelector),
              let dismiss = class_getClassMethod(NSTouchBar.self, dismissSelector),
              method_getNumberOfArguments(present) == 4,
              method_getNumberOfArguments(dismiss) == 3,
              method_getTypeEncoding(present).map({ String(cString: $0).hasPrefix("v") }) == true,
              method_getTypeEncoding(dismiss).map({ String(cString: $0).hasPrefix("v") }) == true
        else { return nil }
        return (unsafeBitCast(method_getImplementation(present), to: Present.self),
                unsafeBitCast(method_getImplementation(dismiss), to: Dismiss.self))
    }()

    private var bar: NSTouchBar?
    private var timer: Timer?
    var onSelect: ((UUID) -> Void)?

    func show(_ clips: [Clip], seconds: Int) {
        hide()
        guard let modal = Self.modal, !clips.isEmpty else { return }
        let bar = NSTouchBar()
        let items = clips.prefix(3).map { clip in
            let identifier = NSTouchBarItem.Identifier("com.metealpkarvan.pano.clip.\(clip.id)")
            let item = NSCustomTouchBarItem(identifier: identifier)
            let title = clip.title.replacingOccurrences(of: "\n", with: " ")
            let shortened = String(title.prefix(22)) + (title.count > 22 ? "…" : "")
            let button = NSButton(title: shortened, target: self, action: #selector(selectClip))
            button.identifier = NSUserInterfaceItemIdentifier(clip.id.uuidString)
            button.image = NSImage(systemSymbolName: clip.kind.icon, accessibilityDescription: clip.kind.label)
            button.imagePosition = .imageLeading
            item.view = button
            return item
        }
        bar.templateItems = Set(items)
        bar.defaultItemIdentifiers = items.map(\.identifier)
        self.bar = bar
        modal.present(NSTouchBar.self, Self.presentSelector, bar, nil)
        let timer = Timer(timeInterval: TimeInterval(seconds), repeats: false) { [weak self] _ in
            self?.hide()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func hide() {
        timer?.invalidate()
        timer = nil
        if let bar {
            Self.modal?.dismiss(NSTouchBar.self, Self.dismissSelector, bar)
        }
        bar = nil
    }

    @objc private func selectClip(_ sender: NSButton) {
        guard let id = sender.identifier.flatMap({ UUID(uuidString: $0.rawValue) }) else { return }
        hide()
        onSelect?(id)
    }
}
