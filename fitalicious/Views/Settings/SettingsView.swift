//
//  SettingsView.swift
//  fitalicious
//
//  Basic profile + sign out. Family/sharing preferences come in a later
//  milestone per the brief.
//

import SwiftUI
import Supabase

struct SettingsView: View {
    let user: User
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var profile: UserProfile?

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        return "fitalicious \(version)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    DSCard {
                        HStack(spacing: Spacing.l) {
                            ZStack {
                                Circle()
                                    .fill(Color.ember.opacity(0.15))
                                Text((profile?.displayName ?? user.email ?? "?").prefix(1).uppercased())
                                    .font(DSFont.display(24, relativeTo: .title3))
                                    .foregroundStyle(Color.ember)
                            }
                            .frame(width: 56, height: 56)

                            VStack(alignment: .leading, spacing: Spacing.xs) {
                                Text(profile?.displayName ?? "—")
                                    .font(DSFont.display(22, relativeTo: .title3))
                                    .foregroundStyle(Color.chalk)
                                Text(user.email ?? "")
                                    .dsCaption()
                            }
                        }
                    }

                    Button("Sign Out") {
                        Task { await session.signOut() }
                    }
                    .buttonStyle(.dsGhost)

                    Text(appVersion)
                        .dsCaption()
                        .frame(maxWidth: .infinity)
                }
                .padding(Spacing.l)
            }
            .background(Color.coal)
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .tint(.ember)
                }
            }
        }
        .task { await loadProfile() }
    }

    private func loadProfile() async {
        profile = try? await SupabaseService.client
            .from("users")
            .select()
            .eq("id", value: user.id)
            .single()
            .execute()
            .value
    }
}
