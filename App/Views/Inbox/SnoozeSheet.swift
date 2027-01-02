import SwiftUI

/// Chooses when a chat comes back to the inbox.
struct SnoozeSheet: View {
    let chat: Chat
    let inbox: Inbox

    @Environment(\.dismiss) private var dismiss
    @State private var path: [Date] = []
    private let presets = SnoozePreset.all()

    private var current: SavedChatSettings.Snooze? { chat.snoozedUntil == nil ? nil : inbox.settings.snooze(of: chat.id) }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let current {
                    SnoozeTimeForm(chat: chat, inbox: inbox, date: current.date, alerts: current.alerts, onDone: { dismiss() })
                        .toolbar { closeButton }
                } else {
                    choices.toolbar { closeButton }
                }
            }
            .navigationDestination(for: Date.self) { date in
                SnoozeTimeForm(chat: chat, inbox: inbox, date: date, alerts: true, onDone: { dismiss() })
            }
        }
        .tint(Theme.action)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var closeButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() }.tint(Theme.label) }
    }

    private var choices: some View {
        Form {
            Section {
                ForEach(presets) { preset in
                    NavigationLink(value: preset.date) {
                        LabeledContent(preset.title) {
                            Text(preset.date.formatted(date: .omitted, time: .shortened)).foregroundStyle(Theme.secondary)
                        }
                    }
                }
                NavigationLink("Choose date and time", value: SnoozePreset.custom())
            } footer: {
                Text("\(chat.name) will return to your inbox at the time you choose.").foregroundStyle(Theme.secondary)
            }
        }
        .navigationTitle("Snooze")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SnoozeTimeForm: View {
    let chat: Chat
    let inbox: Inbox
    @State var date: Date
    @State var alerts: Bool
    let onDone: () -> Void

    @Environment(Router.self) private var router
    @State private var isPast = false

    var body: some View {
        Form {
            Section {
                DatePicker("Date", selection: $date, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                DatePicker("Time", selection: $date, displayedComponents: .hourAndMinute)
            } footer: {
                if isPast {
                    Text("Choose a time in the future.").foregroundStyle(Theme.destructive)
                } else {
                    Text("Times use your iPhone's time zone.").foregroundStyle(Theme.secondary)
                }
            }
            Section {
                Toggle("Alert me", isOn: $alerts).tint(.green)
            } footer: {
                Text("If alerts are off, Pip will show this when you next open the app.").foregroundStyle(Theme.secondary)
            }
        }
        .navigationTitle("Snooze until")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Snooze", systemImage: "checkmark", action: save)
                    .accessibilityIdentifier("confirm-snooze")
                    .modifier(ConfirmStyle())
                    .disabled(isPast)
            }
        }
        .task(id: date) {
            isPast = date <= .now
            guard !isPast else { return }
            // The time can also pass while you look at it.
            try? await Task.sleep(for: .seconds(date.timeIntervalSinceNow))
            if !Task.isCancelled { isPast = true }
        }
    }

    private func save() {
        onDone()
        Task { await snooze() }
    }

    private func snooze() async {
        let previous = inbox.settings.snooze(of: chat.id)
        if alerts { await SnoozeAlerts.askPermission() }
        if await inbox.snooze(chat, until: date, alerts: alerts) {
            router.offerUndo("Snoozed · \(date.dayAtTime())") {
                await inbox.snooze(chat, until: previous?.date, alerts: previous?.alerts ?? false)
            }
        } else {
            router.failure = Router.Failure(title: "Couldn't snooze \(chat.name)", detail: "The chat hasn't changed.") { await snooze() }
        }
    }
}

/// The filled tick of iOS 26.
private struct ConfirmStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content.buttonStyle(.glassProminent) } else { content }
    }
}
