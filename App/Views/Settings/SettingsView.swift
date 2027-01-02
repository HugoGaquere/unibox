import SwiftUI
import UIKit

struct SettingsView: View {
    let inbox: Inbox
    let account: MatrixAccount
    let onOpenChat: (Chat) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    @State private var storage: MatrixAccount.Storage?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink { AccountScreen(inbox: inbox, account: account) } label: {
                        HStack(spacing: 14) {
                            Avatar(name: name, media: inbox.me?.avatar, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(name).font(.headline)
                                Text(account.stored.userId).font(.subheadline).foregroundStyle(Theme.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                if !networks.isEmpty {
                    Section("Networks") { ForEach(networks) { networkRow($0) } }.headerProminence(.increased)
                }
                Section {
                    NavigationLink { InboxSettingsScreen() } label: { Label("Inbox", systemImage: "tray") }
                    NavigationLink { WritingScreen() } label: { Label("Writing", systemImage: "pencil") }
                    NavigationLink { VoiceScreen() } label: { Label("Voice and media", systemImage: "waveform") }
                    NavigationLink { PrivacyScreen(inbox: inbox) } label: { Label("Privacy", systemImage: "hand.raised") }
                    NavigationLink { AppearanceScreen() } label: {
                        LabeledContent { Text(appearance.title).foregroundStyle(Theme.secondary) } label: { Label("Appearance", systemImage: "moon") }
                    }
                    NavigationLink { StorageScreen(account: account) } label: {
                        LabeledContent {
                            if let storage { Text(storage.total.formatted(.byteCount(style: .file))).foregroundStyle(Theme.secondary) }
                        } label: {
                            Label("Storage", systemImage: "internaldrive")
                        }
                    }
                } header: {
                    Text("Preferences")
                } footer: {
                    Text("Favourites, muted chats and the archive are managed in Pip.").foregroundStyle(Theme.secondary)
                }
                .headerProminence(.increased)
                Section { SignOutButton() }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() }.tint(Theme.label) } }
            .task { storage = await account.storage() }
        }
        .tint(Theme.action)
        .modifier(UndoBar())
        .environment(\.mediaLoader, inbox.media)
    }

    private var name: String { inbox.me?.name ?? account.stored.userId }
    private var networks: [Network] { inbox.networks.filter { $0 != .matrix } }

    private func networkRow(_ network: Network) -> some View {
        let needsAttention = inbox.connection != .offline && inbox.problem(with: network) != nil
        return NavigationLink {
            NetworkScreen(network: network, inbox: inbox, onOpenChat: onOpenChat)
        } label: {
            LabeledContent {
                Text(inbox.connection == .offline ? "Status unavailable" : needsAttention ? "Needs attention" : "No problems reported")
                    .foregroundStyle(needsAttention ? Theme.warningText : Theme.secondary)
            } label: {
                Label {
                    Text(network.title)
                } icon: {
                    Image(systemName: needsAttention ? "exclamationmark.triangle" : "link")
                        .foregroundStyle(needsAttention ? Theme.warningText : Theme.action)
                }
            }
        }
    }
}

private struct SignOutButton: View {
    @Environment(AppModel.self) private var model
    @State private var isConfirming = false

    var body: some View {
        Button("Sign out", role: .destructive) { isConfirming = true }
            .foregroundStyle(Theme.destructive)
            .alert("Sign out of Pip?", isPresented: $isConfirming) {
                Button("Cancel", role: .cancel) {}
                Button("Sign out", role: .destructive) { Task { await model.signOut() } }
            } message: {
                Text("This removes local chat data from this iPhone. Make sure you can restore encrypted history before signing out.")
            }
    }
}

private struct AccountScreen: View {
    let inbox: Inbox
    let account: MatrixAccount

    var body: some View {
        let name = inbox.me?.name ?? account.stored.userId
        Form {
            VStack(spacing: 6) {
                Avatar(name: name, media: inbox.me?.avatar, size: 102).padding(.bottom, 6)
                Text(name).font(.title2.bold())
                Text(account.stored.userId).font(.subheadline).foregroundStyle(Theme.secondary).textSelection(.enabled)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
            Section {
                LabeledContent("Server") {
                    Text(URL(string: account.stored.homeserverUrl)?.host() ?? account.stored.homeserverUrl).foregroundStyle(Theme.secondary)
                }
                LabeledContent("Version") {
                    Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "").foregroundStyle(Theme.secondary)
                }
            }
            Section { SignOutButton() }
        }
        .navigationTitle("Account")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Whether Pip is light or dark.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let key = "appearance"
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// Set on the windows, because sheets don't always follow SwiftUI's own setting.
    @MainActor
    func apply() {
        let style: UIUserInterfaceStyle = switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
    }
}

private struct AppearanceScreen: View {
    @AppStorage(Appearance.key) private var appearance = Appearance.system

    var body: some View {
        Form {
            Section {
                ForEach(Appearance.allCases) { choice in
                    ChoiceRow(title: choice.title, isSelected: choice == appearance) { appearance = choice }
                }
            } header: {
                Text("Theme")
            } footer: {
                Text("System follows the appearance of your iPhone.").foregroundStyle(Theme.secondary)
            }
            .headerProminence(.increased)
            Section("Preview") {
                VStack(spacing: 8) {
                    bubble("Still up for a hike on Sunday?", isOwn: false)
                    bubble("Absolutely. Where to?", isOwn: true)
                }
                .padding(.vertical, 8)
                .listRowBackground(Theme.conversation)
            }
            .headerProminence(.increased)
        }
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bubble(_ text: String, isOwn: Bool) -> some View {
        Text(text)
            .foregroundStyle(isOwn ? Theme.onAction : Theme.label)
            .padding(.horizontal, 15)
            .padding(.vertical, 10)
            .background(isOwn ? Theme.action : Theme.incoming, in: .rect(cornerRadius: 21))
            .frame(maxWidth: .infinity, alignment: isOwn ? .trailing : .leading)
    }
}

private struct VoiceScreen: View {
    @Environment(VoicePlayer.self) private var player
    @AppStorage(VoicePlayer.raiseToListenKey) private var raisesToListen = true
    @AppStorage(SpeechService.languageKey) private var language = ""

    var body: some View {
        Form {
            Section {
                Toggle("Raise to Listen", isOn: $raisesToListen).tint(.green)
                Picker("Playback speed", selection: Binding { player.speed } set: { player.setSpeed($0) }) {
                    ForEach(VoicePlayer.speeds, id: \.self) { Text($0.speedText).tag($0) }
                }
                .pickerStyle(.navigationLink)
            } footer: {
                Text("Lift your iPhone to your ear during playback to use the earpiece.").foregroundStyle(Theme.secondary)
            }
            Section {
                NavigationLink { SpokenLanguageScreen() } label: {
                    LabeledContent("Spoken language") {
                        Text(SpokenLanguageScreen.name(of: language.isEmpty ? SpeechService.language() : Locale(identifier: language)))
                            .foregroundStyle(Theme.secondary)
                    }
                }
            } header: {
                Text("Transcription")
            } footer: {
                Text("Audio stays on this iPhone.").foregroundStyle(Theme.secondary)
            }
            .headerProminence(.increased)
        }
        .navigationTitle("Voice and media")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct StorageScreen: View {
    let account: MatrixAccount

    @Environment(AppModel.self) private var model
    @State private var storage: MatrixAccount.Storage?
    @State private var isConfirming = false

    var body: some View {
        Form {
            if let storage {
                VStack(spacing: 4) {
                    Text(size(storage.total)).font(.largeTitle.bold())
                    Text("Used on this iPhone").foregroundStyle(Theme.secondary)
                    bar(storage).padding(.top, 14).padding(.horizontal, 4)
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .accessibilityElement(children: .combine)
                Section {
                    LabeledContent { Text(size(storage.media)).foregroundStyle(Theme.secondary) } label: { Label("Cached media", systemImage: "photo") }
                    LabeledContent { Text(size(storage.messages)).foregroundStyle(Theme.secondary) } label: { Label("Messages and index", systemImage: "internaldrive") }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            }
            Section {
                Button("Clear media cache", role: .destructive) { isConfirming = true }
                    .foregroundStyle(Theme.destructive)
                    .confirmationDialog("Clear media cache?", isPresented: $isConfirming, titleVisibility: .visible) {
                        Button("Clear media cache", role: .destructive) { Task { await model.clearMedia() } }
                    } message: {
                        Text("Pip opens your inbox again afterwards.")
                    }
            } footer: {
                Text("This removes downloaded copies from this iPhone. You'll need a connection to download them again. Your messages and drafts stay here.").foregroundStyle(Theme.secondary)
            }
        }
        .navigationTitle("Storage")
        .navigationBarTitleDisplayMode(.inline)
        .task { storage = await account.storage() }
    }

    private func size(_ bytes: Int) -> String { bytes.formatted(.byteCount(style: .file)) }

    private func bar(_ storage: MatrixAccount.Storage) -> some View {
        GeometryReader { area in
            let share = storage.total > 0 ? CGFloat(storage.media) / CGFloat(storage.total) : 0
            HStack(spacing: 3) {
                Theme.action.frame(width: max(0, (area.size.width - 3) * share))
                Theme.action.opacity(0.5)
            }
        }
        .frame(height: 16)
        .clipShape(.capsule)
        .accessibilityHidden(true)
    }
}
