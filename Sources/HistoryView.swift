import AppKit
import ImageIO
import QuickLookThumbnailing
import SwiftUI

private let accent = Color(white: 0.90)
private let paper = Color(white: 0.055)
private let edge = Color.white.opacity(0.16)

struct HistoryView: View {
    @ObservedObject var model: ClipboardModel
    let paste: (Clip) -> Void
    let copy: (Clip) -> Void
    let requestPermission: () -> Void
    let close: () -> Void
    var openSettings: () -> Void = {}
    @FocusState private var editing: Bool

    var body: some View {
        let clips = model.visible
        let selected = clips.first { $0.id == model.selection } ?? clips.first
        VStack(spacing: 0) {
            toolbar
            if model.showingTypeFilters {
                typeFilters
            } else if model.confirmingClear {
                clearConfirmation
            } else if model.clearingHistory {
                statusBar("Geçmiş siliniyor…")
            } else if let status = model.status {
                statusBar(status)
            }
            if clips.isEmpty {
                empty
            } else {
                gallery(clips, selected: selected?.id)
            }
            footer(count: clips.count, selected: selected)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                if !model.translucentPreview { Frost() }
                paper.opacity(model.translucentPreview ? 0.46 : 0.94)
            }
        }
        .clipShape(.rect(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24).strokeBorder(edge, lineWidth: 1).allowsHitTesting(false)
        }
        .preferredColorScheme(.dark)
        .environment(\.locale, Locale(identifier: "tr_TR"))
        .onChange(of: model.searchRequest) { editing = true }
        .onChange(of: model.query) { model.selection = model.visible.first?.id }
        .onChange(of: model.kindFilter) { model.selection = model.visible.first?.id }
        .onChange(of: model.pinnedOnly) {
            editing = false
            model.selection = model.visible.first?.id
        }
        .onDisappear { editing = false }
    }

    private var toolbar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: "rectangle.on.rectangle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(accent)
                Text("Pano")
                    .font(.system(size: 17, weight: .semibold))
            }
            .accessibilityElement(children: .combine)

            HStack(spacing: 3) {
                tab("Geçmiş", icon: "clock", pinned: false)
                tab("Sabitlenenler", icon: "pin", pinned: true)
            }
            .padding(3)
            .background(.black.opacity(0.23), in: .rect(cornerRadius: 10))

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Panoda ara", text: $model.query)
                    .textFieldStyle(.plain)
                    .focused($editing)
                if !model.query.isEmpty {
                    Button { model.query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Aramayı temizle")
                }
            }
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .frame(height: 32)
            .frame(maxWidth: 290)
            .background(.white.opacity(0.055), in: .rect(cornerRadius: 9))
            .overlay {
                RoundedRectangle(cornerRadius: 9).strokeBorder(editing ? accent : edge, lineWidth: 1)
                    .allowsHitTesting(false)
            }

            Spacer(minLength: 0)
            control(model.kindFilter?.icon ?? "line.3.horizontal.decrease", label: "İçerik türü",
                    selected: model.kindFilter != nil || model.showingTypeFilters) {
                model.confirmingClear = false
                model.showingTypeFilters.toggle()
            }
            .accessibilityValue(model.kindFilter?.label ?? "Tüm türler")
            control(model.paused ? "play.fill" : "pause.fill",
                    label: model.paused ? "Kayda devam et" : "Kaydı duraklat",
                    action: model.togglePaused)
                .disabled(!model.storageReady)
            control("trash", label: "Geçmişi sil") {
                editing = false
                model.showingTypeFilters = false
                model.confirmingClear.toggle()
            }
            .disabled(model.clips.isEmpty || model.clearingHistory)
            control("gearshape", label: "Ayarlar", action: openSettings)
            control("xmark", label: "Paneli kapat", action: close)
        }
        .padding(.horizontal, 19)
        .padding(.vertical, 12)
    }

    private var typeFilters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                typeOption(nil)
                ForEach(ClipKind.allCases) { kind in
                    typeOption(kind)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
        .frame(height: 35)
        .background(.white.opacity(0.065), in: .rect(cornerRadius: 8))
        .padding(.horizontal, 19)
    }

    private func typeOption(_ kind: ClipKind?) -> some View {
        let selected = model.kindFilter == kind
        return Button {
            model.kindFilter = kind
            model.showingTypeFilters = false
        } label: {
            Label(kind?.label ?? "Tüm türler", systemImage: kind?.icon ?? "line.3.horizontal.decrease")
                .font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .foregroundStyle(selected ? accent : Color.secondary)
                .background(selected ? .white.opacity(0.15) : .clear, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func tab(_ title: String, icon: String, pinned: Bool) -> some View {
        let active = model.pinnedOnly == pinned
        return Button {
            model.pinnedOnly = pinned
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .medium))
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundStyle(active ? accent : Color.secondary)
                .background(active ? accent.opacity(0.15) : .clear, in: .rect(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func control(_ icon: String, label: String, selected: Bool = false,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(selected ? accent : Color.secondary)
                .frame(width: 30, height: 30)
                .background(.white.opacity(selected ? 0.17 : 0.065), in: .rect(cornerRadius: 8))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func statusBar(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle")
            Text(message).lineLimit(1)
            Spacer()
            if !model.clearingHistory {
                Button("Kapat") { model.status = nil }
                    .buttonStyle(.plain)
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(accent)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(accent.opacity(0.10), in: .rect(cornerRadius: 8))
        .padding(.horizontal, 19)
    }

    private var clearConfirmation: some View {
        HStack(spacing: 9) {
            Image(systemName: "trash")
                .accessibilityHidden(true)
            Text("Sabitlenenler dahil tüm geçmiş silinsin mi?")
                .lineLimit(1)
            Spacer()
            Button("Vazgeç") { model.confirmingClear = false }
            Button("Geçmişi sil", role: .destructive) { model.clearHistory() }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(accent.opacity(0.10), in: .rect(cornerRadius: 8))
        .padding(.horizontal, 19)
    }

    private var empty: some View {
        let searching = !model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.kindFilter != nil
        let icon = searching ? "magnifyingglass" : model.pinnedOnly ? "pin" : "rectangle.on.rectangle"
        let title = searching ? "Sonuç bulunamadı" : model.pinnedOnly ? "Sabitlenen öğe yok" : "Pano geçmişi boş"
        let detail = searching ? "Başka bir arama yap veya içerik türünü değiştir." :
            model.pinnedOnly ? "Bir karta sağ tıklayıp Sabitle’yi seç." :
            "Başka bir uygulamada ⌘C ile kopyaladıkların burada görünür."
        return VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 45, height: 45)
                .background(accent.opacity(0.13), in: .rect(cornerRadius: 13))
                .accessibilityHidden(true)
            Text(title).font(.system(size: 16, weight: .semibold))
            if model.storageReady {
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            if searching {
                Button("Filtreleri temizle") {
                    model.query = ""
                    model.kindFilter = nil
                }
                .controlSize(.small)
                .padding(.top, 3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(16)
    }

    private func gallery(_ clips: [Clip], selected: UUID?) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 11) {
                    ForEach(clips) { clip in
                        ClipCard(clip: clip, selected: selected == clip.id, current: model.currentID == clip.id,
                                 translucent: model.translucentPreview,
                                 preview: model.archive.previewURL(clip)) {
                            editing = false
                            paste(clip)
                        }
                        .contextMenu {
                            Button("Yapıştır") { paste(clip) }
                            Button("Panoya al") { copy(clip) }
                            Button(clip.pinned ? "Sabitlemeyi kaldır" : "Sabitle") { model.togglePin(clip) }
                            Divider()
                            Button("Geçmişten sil", role: .destructive) { model.delete(clip) }
                        }
                        .disabled(model.confirmingClear || model.clearingHistory)
                        .id(clip.id)
                    }
                }
                .padding(.horizontal, 19)
                .padding(.vertical, 7)
            }
            .onChange(of: model.selection) {
                if let id = model.selection {
                    withAnimation(.easeOut(duration: 0.17)) { proxy.scrollTo(id) }
                }
            }
        }
    }

    private func footer(count: Int, selected: Clip?) -> some View {
        HStack(spacing: 9) {
            Circle()
                .fill(model.paused || !model.storageReady ? Color(white: 0.42) : accent)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text(model.paused ? "Kayıt duraklatıldı" : model.storageReady ? "Pano izleniyor" : "Geçmiş kullanılamıyor")
                .foregroundStyle(.secondary)
            Spacer()
            if selected != nil {
                key("↵")
                Text(model.pastePending ? "Bir kart seç · 3 sn sonra güncel pano yapıştırılır" :
                     model.targetName.map { "\($0) uygulamasına yapıştır" } ?? "Panoya al")
                    .lineLimit(1)
                Text("← →").foregroundStyle(.secondary).help("Kartlar arasında gezin")
            }
            Spacer()
            Text("\(count) öğe").monospacedDigit().foregroundStyle(.secondary)
            if selected?.hasFileReference == true {
                Image(systemName: "exclamationmark.circle")
                    .foregroundStyle(accent)
                    .help("Bu öğenin en az bir dosyası kaynak konumdan okunur.")
                    .accessibilityLabel("Kaynak dosyaya bağlı")
            }
            if !model.pastePermissionGranted || (model.selectOnPaste && !model.pasteShortcutReady) {
                Button("Yapıştırma izni", action: requestPermission)
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                    .padding(.leading, 5)
            }
        }
        .font(.system(size: 11, weight: .medium))
        .padding(.horizontal, 19)
        .padding(.vertical, 11)
        .overlay(alignment: .top) { edge.frame(height: 1).padding(.horizontal, 19) }
    }

    private func key(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(.white.opacity(0.10), in: .rect(cornerRadius: 4))
            .accessibilityLabel("Enter")
    }
}

private struct ClipCard: View {
    let clip: Clip
    let selected: Bool
    let current: Bool
    let translucent: Bool
    let preview: URL?
    let paste: () -> Void
    @State private var hovered = false

    private let tint = Color(white: 0.82)

    var body: some View {
        Button(action: paste) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Image(systemName: clip.kind.icon)
                        .foregroundStyle(tint)
                        .accessibilityHidden(true)
                    Text(clip.kind.label).lineLimit(1)
                    Spacer(minLength: 2)
                    if clip.pinned {
                        Image(systemName: "pin.fill").foregroundStyle(accent).accessibilityLabel("Sabitlendi")
                    }
                    if current {
                        Text("Güncel")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .background(accent.opacity(0.14), in: .capsule)
                    }
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)

                previewBody
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(tint.opacity(0.085), in: .rect(cornerRadius: 9))
                    .clipShape(.rect(cornerRadius: 9))
                    .accessibilityHidden(true)

                Text(clip.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 5) {
                    if let icon = SourceIcons.image(bundleID: clip.bundleID) {
                        Image(nsImage: icon).resizable().frame(width: 12, height: 12)
                            .accessibilityHidden(true)
                    }
                    Text(clip.appName ?? "Sistem panosu").lineLimit(1)
                    Spacer(minLength: 3)
                    Text(clip.date, style: .relative).lineLimit(1)
                        .help(clip.date.formatted(date: .long, time: .shortened))
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            }
            .padding(10)
            .frame(width: 205)
            .frame(maxHeight: .infinity)
            .background {
                let highlighted = hovered || selected
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color(white: highlighted ? 0.17 : 0.10)
                        .opacity(translucent ? (highlighted ? 0.68 : 0.52) : 1))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(selected ? accent : edge, lineWidth: selected ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .contentShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityHint("Yapıştır")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var previewBody: some View {
        switch clip.kind {
        case .image, .video, .pdf:
            if let preview {
                MediaPreview(url: preview, kind: clip.kind, tint: tint)
            } else {
                iconPreview
            }
        case .link:
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(tint)
                Text(clip.summary)
                    .font(.system(size: 11, design: .monospaced))
                    .lineLimit(3)
                    .truncationMode(.middle)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .color:
            Color(hex: clip.title)
        case .text, .files, .data:
            Text(clip.summary)
                .font(.system(size: 12, design: clip.kind == .data ? .monospaced : .default))
                .lineLimit(6)
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var iconPreview: some View {
        Image(systemName: clip.kind.icon)
            .font(.system(size: 28, weight: .light))
            .foregroundStyle(tint)
    }
}

private enum SourceIcons {
    private static let cache: NSCache<NSString, NSImage> = {
        let images = NSCache<NSString, NSImage>()
        images.countLimit = 64
        return images
    }()

    static func image(bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        let key = bundleID as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        cache.setObject(image, forKey: key)
        return image
    }
}

private struct MediaPreview: View {
    let url: URL
    let kind: ClipKind
    let tint: Color
    @State private var image: NSImage?
    private static let cache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 150
        return cache
    }()

    var body: some View {
        GeometryReader { proxy in
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: proxy.size.width, height: proxy.size.height)
            } else {
                Image(systemName: kind.icon)
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: url) {
            if let cached = Self.cache.object(forKey: url as NSURL) {
                image = cached
                return
            }
            let thumbnail = await thumbnail()
            guard !Task.isCancelled, let thumbnail else { return }
            Self.cache.setObject(thumbnail, forKey: url as NSURL)
            image = thumbnail
        }
    }

    private func thumbnail() async -> NSImage? {
        if kind == .image {
            let pixels = await Task.detached(priority: .utility) {
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil as CGImage? }
                let options = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 420
                ] as CFDictionary
                return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
            }.value
            if let pixels { return NSImage(cgImage: pixels, size: .zero) }
        }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 220, height: 160),
                                                    scale: 2, representationTypes: .thumbnail)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
    }
}

private struct Frost: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private extension Color {
    init(hex: String) {
        var code = String(hex.dropFirst())
        if code.count == 3 { code = code.map { "\($0)\($0)" }.joined() }
        let value = UInt32(code, radix: 16) ?? 0
        self.init(red: Double((value >> 16) & 255) / 255,
                  green: Double((value >> 8) & 255) / 255,
                  blue: Double(value & 255) / 255)
    }
}
