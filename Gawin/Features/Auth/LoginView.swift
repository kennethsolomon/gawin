import SwiftUI

struct LoginView: View {
    @Environment(AuthStateManager.self) private var auth
    @State private var email    = ""
    @State private var password = ""
    @State private var isSignUp = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            Color("GawinBackground").ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    Spacer().frame(height: 80)

                    logoSection
                    Spacer().frame(height: 48)
                    fieldsSection
                    Spacer().frame(height: 24)
                    actionButton
                    Spacer().frame(height: 16)
                    toggleButton

                    Spacer().frame(height: 80)
                }
                .padding(.horizontal, 24)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isSignUp)
        .animation(.easeInOut(duration: 0.2), value: errorMessage)
    }

    // MARK: - Sections

    private var logoSection: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 72, weight: .light))
                .foregroundStyle(Color("GawinMint"))

            Text("Gawin")
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text(isSignUp ? "Create your account" : "Welcome back")
                .font(.subheadline)
                .foregroundStyle(Color("GawinSecondary"))
        }
    }

    private var fieldsSection: some View {
        VStack(spacing: 12) {
            inputField(
                placeholder: "Email",
                text: Binding(get: { email }, set: { email = $0 }),
                keyboardType: .emailAddress,
                isSecure: false
            )

            inputField(
                placeholder: "Password",
                text: Binding(get: { password }, set: { password = $0 }),
                keyboardType: .default,
                isSecure: true
            )

            if let error = errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 4)
                    .transition(.opacity)
            }
        }
    }

    private var actionButton: some View {
        Button {
            Task { await submit() }
        } label: {
            ZStack {
                if isLoading {
                    ProgressView().tint(.white)
                } else {
                    Text(isSignUp ? "Create Account" : "Sign In")
                        .fontWeight(.semibold)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(isFormValid ? Color("GawinPrimary") : Color("GawinPrimary").opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(.white)
        }
        .disabled(!isFormValid || isLoading)
    }

    private var toggleButton: some View {
        Button {
            isSignUp.toggle()
            errorMessage = nil
        } label: {
            Text(isSignUp ? "Already have an account? Sign in" : "No account? Create one")
                .font(.footnote)
                .foregroundStyle(Color("GawinSecondary"))
        }
    }

    // MARK: - Helpers

    private var isFormValid: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty && password.count >= 6
    }

    @ViewBuilder
    private func inputField(
        placeholder: String,
        text: Binding<String>,
        keyboardType: UIKeyboardType,
        isSecure: Bool
    ) -> some View {
        Group {
            if isSecure {
                SecureField(placeholder, text: text)
            } else {
                TextField(placeholder, text: text)
                    .textInputAutocapitalization(.never)
                    .keyboardType(keyboardType)
                    .autocorrectionDisabled()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Color("GawinSurface"))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .foregroundStyle(.white)
        .tint(Color("GawinMint"))
    }

    // MARK: - Submit

    private func submit() async {
        guard isFormValid else { return }
        isLoading    = true
        errorMessage = nil

        do {
            if isSignUp {
                try await auth.signUp(email: email, password: password)
            } else {
                try await auth.signIn(email: email, password: password)
            }
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }
}
