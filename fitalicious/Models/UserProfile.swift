//
//  UserProfile.swift
//  fitalicious
//
//  Plain Codable mirror of the public.users row (not a SwiftData model —
//  those come with the water-tracking step). Explicit CodingKeys because the
//  supabase-swift decoder does not convert snake_case.
//

import Foundation

struct UserProfile: Codable, Identifiable {
    let id: UUID
    let displayName: String
    let email: String
    let avatarURL: String?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case email
        case avatarURL = "avatar_url"
        case createdAt = "created_at"
    }
}
