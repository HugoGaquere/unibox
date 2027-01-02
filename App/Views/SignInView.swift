import SwiftUI

struct SignInView: View {
    private enum Field { case server, username, password }

    @Environment(AppModel.self) private var model
    @State private var server = ""
    @State private var username = ""
    @State private var password = ""
    @State private var isSigningIn = false
    @State private var errorMessage: String?
    @FocusState private var focus: Field?

    private var isComplete: Bool { !server.isEmpty && !username.isEmpty && !password.isEmpty }

    var body: some View {
        Form {
            Section {
                LabeledContent("Server") {
                    TextField("Server", text: $server, prompt: Text("matrix.example.org"))
                        .keyboardType(.URL)
                        .focused($focus, equals: .server)
                        .submitLabel(.next)
                        .onSubmit { focus = .username }
                }
                LabeledContent("Username") {
                    TextField("Username", text: $username, prompt: Text("Required"))
                        .textContentType(.username)
                        .focused($focus, equals: .username)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                }
                LabeledContent("Password") {
                    SecureField("Password", text: $password, prompt: Text("Required"))
                        .textContentType(.password)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(signIn)
                }
            } header: {
                VStack(spacing: 6) {
                    PipLogo().padding(.bottom, 12)
                    Text("Pip").font(.largeTitle.bold()).foregroundStyle(Theme.label)
                    Text("Sign in to your Matrix server.").font(.body).foregroundStyle(Theme.secondary)
                }
                .textCase(nil)
                .frame(maxWidth: .infinity)
                .padding(.top, 50)
                .padding(.bottom, 28)
            }
            .multilineTextAlignment(.trailing)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()

            Section {
                Button(action: signIn) {
                    Group {
                        if isSigningIn { ProgressView().tint(Theme.onAction) } else { Text("Sign in").bold() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(Theme.onAction)
                    .background(Theme.action, in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled(!isComplete || isSigningIn)
                .opacity(isComplete ? 1 : 0.4)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(Theme.destructive)
                } else {
                    Text("Your password goes to your Matrix server. Pip doesn't save it.")
                }
            }
        }
    }

    private func signIn() {
        guard isComplete, !isSigningIn else { return }
        focus = nil
        isSigningIn = true
        errorMessage = nil
        Task {
            do {
                try await model.signIn(server: server.trimmingCharacters(in: .whitespacesAndNewlines),
                                       username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                                       password: password)
            } catch {
                errorMessage = friendlyMessage(for: error)
            }
            isSigningIn = false
        }
    }
}
