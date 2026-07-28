//
//  CaptureRecord.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import Foundation

nonisolated struct CaptureRecord: Codable, Hashable, Identifiable, Sendable {
    static let schemaVersion = 1

    let id: UUID
    let folderID: UUID
    let fileName: String
    let capturedAt: Date
    let timeZoneIdentifier: String
    let sequence: Int
    let pixelWidth: Int
    let pixelHeight: Int
    let byteCount: Int64
    let sha256: String

    init(
        id: UUID,
        folderID: UUID,
        fileName: String,
        capturedAt: Date,
        timeZoneIdentifier: String,
        sequence: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        byteCount: Int64,
        sha256: String
    ) {
        self.id = id
        self.folderID = folderID
        self.fileName = fileName
        self.capturedAt = capturedAt
        self.timeZoneIdentifier = timeZoneIdentifier
        self.sequence = sequence
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.byteCount = byteCount
        self.sha256 = sha256
    }
}

nonisolated struct CaptureIntent: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let folderID: UUID
    let folderSnapshot: SurveyFolder
    let fileName: String
    let capturedAt: Date
    let timeZoneIdentifier: String
    let sequence: Int
}

nonisolated struct FolderManifest: Codable, Sendable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let generatedAt: Date
    let folder: SurveyFolder
    let photos: [CaptureRecord]

    init(folder: SurveyFolder, photos: [CaptureRecord], generatedAt: Date = Date()) {
        schemaVersion = Self.currentSchemaVersion
        self.generatedAt = generatedAt
        self.folder = folder
        self.photos = photos
    }
}

nonisolated struct LibrarySnapshot: Equatable, Sendable {
    var folders: [SurveyFolder]
    var recordsByFolder: [UUID: [CaptureRecord]]

    static let empty = LibrarySnapshot(folders: [], recordsByFolder: [:])

    func records(for folderID: UUID) -> [CaptureRecord] {
        recordsByFolder[folderID, default: []]
    }
}

nonisolated struct ExportedArchive: Equatable, Identifiable, Sendable {
    let url: URL
    let photoCount: Int
    let byteCount: Int64

    var id: URL { url }
}
