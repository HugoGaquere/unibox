import SwiftUI

/// The language spoken in voice messages, for their transcripts.
struct SpokenLanguageScreen: View {
    @Environment(Transcripts.self) private var transcripts
    @AppStorage(SpeechService.languageKey) private var chosen = ""
    @State private var languages: [Locale]?

    private var current: String? { SpeechService.language()?.identifier }

    var body: some View {
        Form {
            if let languages {
                Section {
                    ForEach(languages, id: \.identifier) { language in
                        ChoiceRow(title: Self.name(of: language), isSelected: language.identifier == (chosen.isEmpty ? current : chosen)) {
                            guard chosen != language.identifier else { return }
                            chosen = language.identifier
                            transcripts.languageChanged()
                        }
                    }
                } footer: {
                    Text(languages.isEmpty ? "No language is available offline. Add one in Settings, under General, Keyboard and Dictation."
                        : "These languages work offline. Audio stays on this iPhone.").foregroundStyle(Theme.secondary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Spoken language")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let found = await Task.detached { await SpeechService.offlineLanguages() }.value
            languages = found.sorted { Self.name(of: $0).localizedStandardCompare(Self.name(of: $1)) == .orderedAscending }
        }
    }

    /// "English (United Kingdom)"
    static func name(of language: Locale?) -> String {
        guard let language else { return "None" }
        let name = Locale.current.localizedString(forIdentifier: language.identifier) ?? language.identifier
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}

/// The same list, opened from a voice message whose language isn't available.
struct SpokenLanguageSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SpokenLanguageScreen()
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() }.tint(Theme.label) } }
        }
        .tint(Theme.action)
    }
}
