import SwiftUI

struct DemoSignInView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var phone = ""
    @State private var password = ""
    @State private var failed = false
    @State private var demo: RideStore?
    @State private var router = Router()
    @State private var live = LiveRide()

    var body: some View {
        if let demo {
            RootView()
                .environment(demo)
                .environment(router)
                .environment(live)
                .onChange(of: router.exitDemo) { if router.exitDemo { dismiss() } }
        } else {
            NavigationStack {
                Form {
                    Section {
                        TextField("Demo phone number", text: $phone)
                            .keyboardType(.phonePad)
                            .textContentType(.telephoneNumber)
                        SecureField("Demo password", text: $password)
                            .textContentType(.oneTimeCode) // Keep public sample credentials out of password autofill.
                            .submitLabel(.go)
                            .onSubmit(signIn)
                    } footer: {
                        Text("Use the sample credentials below. No text message will be sent. Your demo rides reset when you sign out.")
                    }
                    if failed {
                        Text("Check the demo phone number and password. The password is case-sensitive.")
                            .foregroundStyle(.red)
                    }
                    Section {
                        Button("Sign in to demo", action: signIn)
                            .disabled(phone.isEmpty || password.isEmpty)
                    }
                    Section("Sample credentials") {
                        LabeledContent("Phone", value: DemoAccount.phone)
                        LabeledContent("Password", value: DemoAccount.password)
                        Button("Fill demo credentials") {
                            phone = DemoAccount.phone
                            password = DemoAccount.password
                            failed = false
                        }
                    }
                }
                .navigationTitle("Demo sign-in")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
            }
        }
    }

    private func signIn() {
        guard let account = DemoAccount.signIn(phone: phone, password: password) else {
            failed = true
            return
        }
        password = ""
        demo = RideStore(demoAccount: account)
    }
}
