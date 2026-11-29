import SwiftUI

struct PanoSettingsView: View {
    @ObservedObject var model: ClipboardModel

    var body: some View {
        Form {
            Section("Kopyalama önizlemesi") {
                Toggle("Ekranda göster", isOn: $model.showScreenPreview)
                Toggle("Touch Bar’da göster", isOn: $model.showTouchBarPreview)
                Stepper(value: $model.previewSeconds, in: 1...15) {
                    LabeledContent("Gösterim süresi", value: "\(model.previewSeconds) saniye")
                        .monospacedDigit()
                }
                .disabled(!model.showScreenPreview && !model.showTouchBarPreview)
                Text("İmleç ekran panelinin üzerindeyken panel açık kalır.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Yapıştırma") {
                Toggle("⌘V ile geçmişten seçim yap", isOn: $model.selectOnPaste)
                Text("Kapalıyken ⌘V doğrudan yapıştırır. Geçmişe ⌘⇧V ile erişebilirsin.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Geçmiş") {
                Picker("Otomatik sil", selection: $model.retention) {
                    ForEach(HistoryRetention.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                Text("Süre kopyalama anından başlar. Bu ayar mevcut geçmişe ve sabitlenen öğelere de uygulanır.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 414)
        .environment(\.locale, Locale(identifier: "tr_TR"))
    }
}
