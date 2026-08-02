//
//  SurveyFolder.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import Foundation

nonisolated struct SurveyFolder: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    var displayName: String
    var lineIdentifier: String
    var specimenNumber: String
    let createdAt: Date
    var updatedAt: Date
    var lastCapturedAt: Date?
    var photoCount: Int
    var lastIssuedSequence: Int

    init(
        id: UUID = UUID(),
        displayName: String,
        lineIdentifier: String,
        specimenNumber: String,
        createdAt: Date = Date(),
        updatedAt: Date? = nil,
        lastCapturedAt: Date? = nil,
        photoCount: Int = 0,
        lastIssuedSequence: Int = 0
    ) {
        self.id = id
        self.displayName = displayName
        self.lineIdentifier = lineIdentifier
        self.specimenNumber = specimenNumber
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.lastCapturedAt = lastCapturedAt
        self.photoCount = photoCount
        self.lastIssuedSequence = lastIssuedSequence
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case displayName
        case lineIdentifier
        case specimenNumber
        case createdAt
        case updatedAt
        case lastCapturedAt
        case photoCount
        case lastIssuedSequence
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        displayName = try container.decode(String.self, forKey: .displayName)
        lineIdentifier = try container.decode(String.self, forKey: .lineIdentifier)
        specimenNumber = try container.decode(String.self, forKey: .specimenNumber)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        lastCapturedAt = try container.decodeIfPresent(Date.self, forKey: .lastCapturedAt)
        photoCount = try container.decodeIfPresent(Int.self, forKey: .photoCount) ?? 0
        lastIssuedSequence = try container.decodeIfPresent(Int.self, forKey: .lastIssuedSequence) ?? 0
    }
}

nonisolated struct FolderDraft: Equatable, Sendable {
    var displayName = ""
    var lineIdentifier = ""
    var specimenNumber = ""

    var isValid: Bool {
        !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !lineIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !specimenNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
