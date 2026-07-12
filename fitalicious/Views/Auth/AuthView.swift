//
//  AuthView.swift
//  fitalicious
//

import SwiftUI
import Supabase
import AuthenticationServices
import CryptoKit

struct AuthView: View {
    private enum Mode: String, CaseIterable {
        case signIn = "Sign In"
        case signUp = "Sign Up"
    }

    @Environment(\.colorScheme) private var colorScheme

    @State private var mode: Mode = .signIn
    @State private var displayName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var currentNonce: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Train. Log. Repeat.")
                        .dsSectionHeader()
                    Text("fitalicious")
                        .font(DSFont.display(40, relativeTo: .largeTitle))
                        .foregroundStyle(Color.chalk)
                }
                .padding(.top, Spacing.xxl)

                Picker("Mode", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { mode in
                        Text(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                fieldsCard

                if let errorMessage {
                    Text(errorMessage)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button {
                    Task { await submit() }
                } label: {
                    if isSubmitting {
                        ProgressView()
                            .tint(Color(red: 0.96, green: 0.94, blue: 0.90))
                    } else {
                        Text(mode.rawValue)
                    }
                }
                .buttonStyle(.dsPrimary)
                .disabled(isSubmitting || email.isEmpty || password.isEmpty)

                HStack(spacing: Spacing.m) {
                    Rectangle().fill(Color.hairline).frame(height: 1)
                    Text("or")
                        .font(.footnote)
                        .foregroundStyle(Color.ash)
                    Rectangle().fill(Color.hairline).frame(height: 1)
                }

                SignInWithAppleButton(.signIn) { request in
                    let nonce = randomNonceString()
                    currentNonce = nonce
                    request.requestedScopes = [.fullName, .email]
                    // Apple wants the SHA256 of the nonce; the raw nonce goes
                    // to Supabase afterward so it can verify the token binding.
                    request.nonce = sha256Hex(nonce)
                } onCompletion: { result in
                    Task { await handleAppleSignIn(result) }
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 50)
                .clipShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                .disabled(isSubmitting)

                Button("Continue with Google") {
                    Task { await signInWithGoogle() }
                }
                .buttonStyle(.dsGhost)
                .disabled(isSubmitting)
            }
            .padding(Spacing.l)
        }
        .background(Color.coal)
    }

    private var fieldsCard: some View {
        VStack(spacing: 0) {
            if mode == .signUp {
                TextField("Display name", text: $displayName)
                    .textContentType(.name)
                    .padding(Spacing.l)
                Divider()
                    .overlay(Color.hairline)
                    .padding(.leading, Spacing.l)
            }
            TextField("Email", text: $email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(Spacing.l)
            Divider()
                .overlay(Color.hairline)
                .padding(.leading, Spacing.l)
            // .password (not .newPassword) on purpose: .newPassword triggers
            // iOS's Automatic Strong Password cover view, which can get stuck
            // over the field. .id(mode) rebuilds the field on mode switch so
            // no AutoFill state carries across.
            SecureField("Password", text: $password)
                .textContentType(.password)
                .id(mode)
                .padding(Spacing.l)
        }
        .foregroundStyle(Color.chalk)
        .background(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(Color.plate)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Color.hairline)
        )
    }

    // MARK: - Email / password

    private func submit() async {
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            let auth = SupabaseService.client.auth
            switch mode {
            case .signIn:
                try await auth.signIn(email: email, password: password)
            case .signUp:
                // display_name lands in raw_user_meta_data; the on_auth_user_created
                // trigger copies it into public.users.
                try await auth.signUp(
                    email: email,
                    password: password,
                    data: ["display_name": .string(displayName)]
                )
            }
            // On success SessionStore's auth listener flips the root view.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Sign in with Apple

    private func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) async {
        switch result {
        case .success(let authorization):
            guard
                let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let tokenData = credential.identityToken,
                let idToken = String(data: tokenData, encoding: .utf8),
                let nonce = currentNonce
            else {
                errorMessage = "Apple sign-in returned no identity token."
                return
            }
            do {
                try await SupabaseService.client.auth.signInWithIdToken(
                    credentials: .init(provider: .apple, idToken: idToken, nonce: nonce)
                )
                // Apple only provides the name on the very first authorization,
                // so persist it to the profile row while we have it.
                if let name = credential.fullName?.formatted(), !name.isEmpty {
                    let userID = try await SupabaseService.client.auth.session.user.id
                    try? await SupabaseService.client
                        .from("users")
                        .update(["display_name": name])
                        .eq("id", value: userID)
                        .execute()
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func randomNonceString(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        while result.count < length {
            var byte: UInt8 = 0
            guard SecRandomCopyBytes(kSecRandomDefault, 1, &byte) == errSecSuccess else { continue }
            if byte < charset.count {
                result.append(charset[Int(byte)])
            }
        }
        return result
    }

    private func sha256Hex(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    // MARK: - Google (Supabase OAuth flow in a browser sheet)

    private func signInWithGoogle() async {
        // Guard against re-entry: every OAuth start mints a new PKCE verifier,
        // and a second start invalidates the first flow ("code challenge does
        // not match previously saved code verifier").
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            try await SupabaseService.client.auth.signInWithOAuth(
                provider: .google,
                redirectTo: URL(string: "fitalicious://auth-callback")
            )
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // User closed the sheet — not an error worth showing.
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    AuthView()
        .preferredColorScheme(.dark)
}
