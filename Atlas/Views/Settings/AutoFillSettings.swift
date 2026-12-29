import AuthenticationServices
import SwiftUI

struct AutoFillSettings: View {
    @State private var failed = false

    var body: some View {
        List {
            Section {
                Button("AutoFill Passwords & Passkeys", systemImage: "key") {
                    Task {
                        do { try await ASSettingsHelper.openCredentialProviderAppSettings() }
                        catch { failed = true }
                    }
                }
                Button("Verification Codes", systemImage: "number.square") {
                    Task {
                        do { try await ASSettingsHelper.openVerificationCodeAppSettings() }
                        catch { failed = true }
                    }
                }
            } footer: {
                Text("Enable AutoFill Passwords and Passkeys and select Passwords in iOS Settings. On a website, tap a sign-in field and choose a suggested account or tap the key on the keyboard.")
            }
        }
        .navigationTitle("AutoFill")
        .alert("Couldn’t open Settings", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Search for AutoFill in the Settings app.")
        }
    }
}
