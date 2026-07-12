//
//  ContentView.swift
//  fitalicious
//
//  Root view: switches on auth state.
//

import SwiftUI

struct ContentView: View {
    @State private var session = SessionStore()

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                ProgressView()
            case .signedOut:
                AuthView()
            case .signedIn(let user):
                MainTabView(user: user)
            }
        }
        .environment(session)
        .task { await session.start() }
    }
}

#Preview {
    ContentView()
}
