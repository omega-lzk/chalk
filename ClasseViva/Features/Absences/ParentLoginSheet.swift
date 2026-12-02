import ClasseVivaKit
import SwiftUI

/// Account genitore solo per il libretto web: il resto dell'app resta con l'account dello studente.
struct ParentLoginSheet: View {
    @Environment(AppState.self) var state
    @Environment(\.dismiss) var dismiss
    @State var uid = ""
    @State var password = ""
    @State var isChecking = false
    @State var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Codice genitore o email", text: $uid)
                        .textContentType(.username)
                        .plainTextEntry()
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                        .onSubmit { Task { await signIn() } }
                }
                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Palette.negative)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .chalkGroupedForm()
            .navigationTitle("Accesso genitore")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isChecking {
                        ProgressView().chalkControlSize(.small)
                    } else {
                        Button("Accedi") { Task { await signIn() } }
                            .disabled(uid.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 260)
        #endif
        .interactiveDismissDisabled(isChecking)
    }

    private func signIn() async {
        guard !isChecking, !uid.isEmpty, !password.isEmpty else { return }
        isChecking = true
        error = nil
        if await state.useParentAccount(Credentials(uid: uid, password: password)) {
            dismiss()
        } else {
            error = state.librettoError ?? "Con questo account il libretto web non è disponibile."
        }
        isChecking = false
    }
}
