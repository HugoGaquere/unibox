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
        NavigationStack {
            Form {
                Section {
                    TextField("Server", text: $server, prompt: Text("matrix.example.org"))
                        .keyboardType(.URL)
                        .focused($focus, equals: .server)
                        .submitLabel(.next)
                        .onSubmit { focus = .username }
                    TextField("Username", text: $username)
                        .textContentType(.username)
                        .focused($focus, equals: .username)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                        .focused($focus, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(signIn)
                } header: {
                    Text("Your Matrix server")
                } footer: {
                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red)
                    } else {
                        Text("Unibox talks only to this server. Your password is not stored.")
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                Section {
                    Button(action: signIn) {
                        HStack {
                            Spacer()
                            if isSigningIn { ProgressView() } else { Text("Sign in").bold() }
                            Spacer()
                        }
                    }
                    .disabled(!isComplete || isSigningIn)
                }
            }
            .navigationTitle("Unibox")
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
