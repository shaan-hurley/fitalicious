//
//  SessionStore.swift
//  fitalicious
//
//  App-level auth state. The root view switches between the auth screen and
//  the main app based on `state`; everything else just reads it from the
//  environment.
//

import Foundation
import Observation
import Supabase

@Observable
@MainActor
final class SessionStore {
    enum State {
        case loading
        case signedOut
        case signedIn(User)
    }

    private(set) var state: State = .loading

    /// Runs for the app's lifetime. `authStateChanges` emits `.initialSession`
    /// immediately on subscribe (restored from the keychain, or nil), so this
    /// single loop handles cold-launch restore, sign-in, and sign-out.
    func start() async {
        for await (event, session) in SupabaseService.client.auth.authStateChanges {
            switch event {
            case .initialSession, .signedIn, .signedOut, .tokenRefreshed, .userUpdated:
                if let user = session?.user {
                    state = .signedIn(user)
                } else {
                    state = .signedOut
                }
            default:
                break
            }
        }
    }

    func signOut() async {
        try? await SupabaseService.client.auth.signOut()
    }
}
