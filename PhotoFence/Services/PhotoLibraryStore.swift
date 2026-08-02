//
//  PhotoLibraryStore.swift
//  PhotoFence
//
//  Created by 이돈혁 on 7/28/26.
//

import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import ZIPFoundation

actor PhotoLibraryStore {
    private struct FolderCatalog: Codable {
        static let currentSchemaVersion = 1

        let schemaVersion: Int
        var folders: [SurveyFolder]

        init(folders: [SurveyFolder]) {
            schemaVersion = Self.currentSchemaVersion
            self.folders = folders
        }
    }

    private struct JPEGProperties {
        let width: Int
        let height: Int
    }

    private struct PendingDeletion: Codable {
        let id: UUID
        let record: CaptureRecord
        let photoTrashName: String
        let thumbnailTrashName: String
        let requestedAt: Date
    }

    private let locations: StorageLocations
    private let fileManager: FileManager
    private let calendar: Calendar
    private var cachedSnapshot: LibrarySnapshot?

    init(
        locations: StorageLocations,
        fileManager: FileManager = .default,
        calendar: Calendar = .current
    ) {
        self.locations = locations
        self.fileManager = fileManager
        var gregorianCalendar = Calendar(identifier: .gregorian)
        gregorianCalendar.timeZone = calendar.timeZone
        self.calendar = gregorianCalendar
    }

    nonisolated static func live() throws -> PhotoLibraryStore {
        try PhotoLibraryStore(locations: .live())
    }

    func load() throws -> LibrarySnapshot {
        try ensureLoaded()
    }

    func createFolder(from draft: FolderDraft, now: Date = Date()) throws -> SurveyFolder {
        var snapshot = try ensureLoaded()

        let displayName = draft.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !displayName.isEmpty else {
            throw PhotoFenceError.invalidFolderName
        }

        let identifier = WindowsSafeName.component(from: draft.lineIdentifier)
        guard !identifier.isEmpty else {
            throw PhotoFenceError.invalidLineIdentifier
        }

        let specimen = WindowsSafeName.component(from: draft.specimenNumber)
        guard !specimen.isEmpty else {
            throw PhotoFenceError.invalidSpecimenNumber
        }

        let folder = SurveyFolder(
            displayName: displayName,
            lineIdentifier: identifier,
            specimenNumber: specimen,
            createdAt: now
        )

        try createFolderDirectories(for: folder.id)
        snapshot.folders.append(folder)
        snapshot.folders.sort { $0.updatedAt > $1.updatedAt }
        snapshot.recordsByFolder[folder.id] = []

        try persistManifest(folder: folder, records: [])
        try persistCatalog(snapshot.folders)
        cachedSnapshot = snapshot
        return folder
    }

    func prepareCapture(
        in folderID: UUID,
        capturedAt: Date = Date(),
        timeZone: TimeZone = .current
    ) throws -> CaptureIntent {
        let snapshot = try ensureLoaded()
        guard let folder = snapshot.folders.first(where: { $0.id == folderID }) else {
            throw PhotoFenceError.folderNotFound
        }

        let existingRecords = snapshot.records(for: folderID)
        let pendingSequences = try pendingIntents(for: folderID).map(\.sequence)
        let issuedSequences = existingRecords.map(\.sequence) + pendingSequences + [folder.lastIssuedSequence]
        var sequence = (issuedSequences.max() ?? 0) + 1
        var captureCalendar = calendar
        captureCalendar.timeZone = timeZone
        var fileName = try CaptureFileNameGenerator.fileName(
            folder: folder,
            capturedAt: capturedAt,
            sequence: sequence,
            calendar: captureCalendar
        )

        while fileManager.fileExists(atPath: photoURL(folderID: folderID, fileName: fileName).path) {
            sequence += 1
            fileName = try CaptureFileNameGenerator.fileName(
                folder: folder,
                capturedAt: capturedAt,
                sequence: sequence,
                calendar: captureCalendar
            )
        }

        let intent = CaptureIntent(
            id: UUID(),
            folderID: folderID,
            folderSnapshot: folder,
            fileName: fileName,
            capturedAt: capturedAt,
            timeZoneIdentifier: timeZone.identifier,
            sequence: sequence
        )
        try createBaseDirectories()
        try encodedData(intent).write(to: pendingURL(for: intent.id), options: .atomic)
        return intent
    }

    func cancelCapture(_ intent: CaptureIntent) throws {
        let url = pendingURL(for: intent.id)
        guard fileManager.fileExists(atPath: url.path) else {
            return
        }
        try fileManager.removeItem(at: url)
    }

    func commitPhoto(_ data: Data, for intent: CaptureIntent) throws -> CaptureRecord {
        var snapshot = try ensureLoaded()
        guard let folderIndex = snapshot.folders.firstIndex(where: { $0.id == intent.folderID }) else {
            throw PhotoFenceError.folderNotFound
        }
        guard
            let pendingData = try? Data(contentsOf: pendingURL(for: intent.id)),
            let pendingIntent = try? decode(CaptureIntent.self, from: pendingData),
            pendingIntent.matchesPersistedIdentity(of: intent)
        else {
            throw PhotoFenceError.captureNotPrepared
        }

        let properties = try jpegProperties(from: data)
        let finalURL = photoURL(folderID: intent.folderID, fileName: intent.fileName)
        guard !fileManager.fileExists(atPath: finalURL.path) else {
            throw PhotoFenceError.fileAlreadyExists
        }

        try createFolderDirectories(for: intent.folderID)
        let stagingURL = partialPhotoURL(for: intent)
        do {
            try data.write(to: stagingURL, options: .atomic)
            guard !fileManager.fileExists(atPath: finalURL.path) else {
                throw PhotoFenceError.fileAlreadyExists
            }
            try fileManager.moveItem(at: stagingURL, to: finalURL)

            let record = CaptureRecord(
                id: intent.id,
                folderID: intent.folderID,
                fileName: intent.fileName,
                capturedAt: intent.capturedAt,
                timeZoneIdentifier: intent.timeZoneIdentifier,
                sequence: intent.sequence,
                pixelWidth: properties.width,
                pixelHeight: properties.height,
                byteCount: Int64(data.count),
                sha256: SHA256.hash(data: data).hexString
            )

            try writeThumbnail(from: data, record: record)

            var records = snapshot.records(for: intent.folderID)
            records.append(record)
            records.sort { $0.capturedAt > $1.capturedAt }
            snapshot.recordsByFolder[intent.folderID] = records

            snapshot.folders[folderIndex].photoCount = records.count
            snapshot.folders[folderIndex].lastCapturedAt = intent.capturedAt
            snapshot.folders[folderIndex].updatedAt = intent.capturedAt
            snapshot.folders[folderIndex].lastIssuedSequence = max(
                snapshot.folders[folderIndex].lastIssuedSequence,
                intent.sequence
            )
            let updatedFolder = snapshot.folders[folderIndex]
            snapshot.folders.sort { $0.updatedAt > $1.updatedAt }

            try persistManifest(folder: updatedFolder, records: records)
            try persistCatalog(snapshot.folders)
            try removePendingIfPresent(intent.id)
            cachedSnapshot = snapshot
            return record
        } catch {
            cachedSnapshot = nil
            throw error
        }
    }

    func deleteRecord(_ recordID: UUID, in folderID: UUID) throws {
        var snapshot = try ensureLoaded()
        let originalFolders = snapshot.folders
        let originalRecords = snapshot.records(for: folderID)
        guard
            let folderIndex = snapshot.folders.firstIndex(where: { $0.id == folderID }),
            let record = originalRecords.first(where: { $0.id == recordID })
        else {
            throw PhotoFenceError.folderNotFound
        }

        try createFolderDirectories(for: folderID)
        let photo = photoURL(folderID: folderID, fileName: record.fileName)
        let thumbnail = thumbnailURL(folderID: folderID, recordID: record.id)
        guard fileManager.fileExists(atPath: photo.path) else {
            throw PhotoFenceError.missingPhotoFile
        }

        let deletion = PendingDeletion(
            id: UUID(),
            record: record,
            photoTrashName: "\(UUID().uuidString)-\(record.fileName)",
            thumbnailTrashName: "\(UUID().uuidString)-\(record.id.uuidString).thumb.jpg",
            requestedAt: Date()
        )
        let trashedPhoto = trashFolderURL(for: folderID).appending(path: deletion.photoTrashName)
        let trashedThumbnail = trashFolderURL(for: folderID).appending(
            path: deletion.thumbnailTrashName
        )
        let deletionURL = pendingDeletionURL(for: deletion.id)
        try encodedData(deletion).write(to: deletionURL, options: .atomic)

        var movedItems: [(from: URL, to: URL)] = []
        do {
            try fileManager.moveItem(at: photo, to: trashedPhoto)
            movedItems.append((trashedPhoto, photo))
            if fileManager.fileExists(atPath: thumbnail.path) {
                try fileManager.moveItem(at: thumbnail, to: trashedThumbnail)
                movedItems.append((trashedThumbnail, thumbnail))
            }

            let records = snapshot.records(for: folderID).filter { $0.id != recordID }
            snapshot.recordsByFolder[folderID] = records
            snapshot.folders[folderIndex].photoCount = records.count
            snapshot.folders[folderIndex].lastCapturedAt = records.map(\.capturedAt).max()
            snapshot.folders[folderIndex].updatedAt = Date()

            try persistManifest(folder: snapshot.folders[folderIndex], records: records)
            try persistCatalog(snapshot.folders)
            cachedSnapshot = snapshot
        } catch {
            let deletionError = error
            var rollbackSucceeded = true
            for item in movedItems.reversed() where fileManager.fileExists(atPath: item.from.path) {
                do {
                    try fileManager.moveItem(at: item.from, to: item.to)
                } catch {
                    rollbackSucceeded = false
                }
            }
            if let originalFolder = originalFolders.first(where: { $0.id == folderID }) {
                do {
                    try persistManifest(folder: originalFolder, records: originalRecords)
                    try persistCatalog(originalFolders)
                } catch {
                    rollbackSucceeded = false
                }
            } else {
                rollbackSucceeded = false
            }
            if rollbackSucceeded {
                try? fileManager.removeItem(at: deletionURL)
            }
            cachedSnapshot = nil
            throw deletionError
        }

        var cleanupSucceeded = true
        for item in movedItems where fileManager.fileExists(atPath: item.from.path) {
            do {
                try fileManager.removeItem(at: item.from)
            } catch {
                cleanupSucceeded = false
            }
        }
        if cleanupSucceeded {
            try? fileManager.removeItem(at: deletionURL)
        }
    }

    func exportFolder(_ folderID: UUID, now: Date = Date()) throws -> ExportedArchive {
        let snapshot = try ensureLoaded()
        guard let folder = snapshot.folders.first(where: { $0.id == folderID }) else {
            throw PhotoFenceError.folderNotFound
        }

        let records = snapshot.records(for: folderID)
        try persistManifest(folder: folder, records: records)
        try fileManager.createDirectory(at: locations.exportRoot, withIntermediateDirectories: true)

        let stagingRoot = locations.libraryRoot
            .appending(path: "ExportStaging", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let payloadName = WindowsSafeName.component(from: folder.displayName)
        let payloadRoot = stagingRoot.appending(
            path: payloadName.isEmpty ? "PhotoFence" : payloadName,
            directoryHint: .isDirectory
        )
        try fileManager.createDirectory(at: payloadRoot, withIntermediateDirectories: true)

        defer {
            do {
                if fileManager.fileExists(atPath: stagingRoot.path) {
                    try fileManager.removeItem(at: stagingRoot)
                }
            } catch {
                // Export success does not depend on removing an internal staging directory.
            }
        }

        for record in records {
            let source = photoURL(folderID: folderID, fileName: record.fileName)
            guard fileManager.fileExists(atPath: source.path) else {
                throw PhotoFenceError.missingPhotoFile
            }
            let destination = payloadRoot.appending(path: record.fileName)
            do {
                try fileManager.linkItem(at: source, to: destination)
            } catch {
                try fileManager.copyItem(at: source, to: destination)
            }
        }

        try fileManager.copyItem(
            at: manifestURL(for: folderID),
            to: payloadRoot.appending(path: "manifest.json")
        )

        let archiveName = exportFileName(folder: folder, now: now)
        let finalURL = uniqueExportURL(named: archiveName)
        let partialURL = locations.exportRoot.appending(path: ".\(UUID().uuidString).partial.zip")
        do {
            try fileManager.zipItem(
                at: payloadRoot,
                to: partialURL,
                shouldKeepParent: true,
                compressionMethod: .deflate
            )
            try verifyArchive(at: partialURL, folderName: payloadRoot.lastPathComponent, records: records)
            try fileManager.moveItem(at: partialURL, to: finalURL)
        } catch {
            if fileManager.fileExists(atPath: partialURL.path) {
                do {
                    try fileManager.removeItem(at: partialURL)
                } catch {
                    // The original export error is more useful to the caller.
                }
            }
            throw error
        }

        let attributes = try fileManager.attributesOfItem(atPath: finalURL.path)
        let bytes = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        return ExportedArchive(url: finalURL, photoCount: records.count, byteCount: bytes)
    }

    func photoURL(for record: CaptureRecord) -> URL {
        photoURL(folderID: record.folderID, fileName: record.fileName)
    }

    func thumbnailURL(for record: CaptureRecord) -> URL {
        thumbnailURL(folderID: record.folderID, recordID: record.id)
    }

    private func ensureLoaded() throws -> LibrarySnapshot {
        if let cachedSnapshot {
            return cachedSnapshot
        }

        try createBaseDirectories()
        let catalog = try readCatalog()
        var snapshot = LibrarySnapshot(folders: catalog.folders, recordsByFolder: [:])

        for folder in catalog.folders {
            guard let manifest = try readManifest(for: folder.id) else {
                throw PhotoFenceError.libraryCorrupted
            }
            snapshot.recordsByFolder[folder.id] = manifest.photos
        }

        snapshot = try recoverPendingDeletions(in: snapshot)
        snapshot = try recoverPendingCaptures(in: snapshot)
        snapshot.folders = snapshot.folders.map { folder in
            var reconciled = folder
            let records = snapshot.records(for: folder.id)
            reconciled.photoCount = records.count
            reconciled.lastCapturedAt = records.map(\.capturedAt).max()
            reconciled.lastIssuedSequence = max(
                reconciled.lastIssuedSequence,
                records.map(\.sequence).max() ?? 0
            )
            return reconciled
        }
        snapshot.folders.sort { $0.updatedAt > $1.updatedAt }
        cachedSnapshot = snapshot
        return snapshot
    }

    private func recoverPendingDeletions(in source: LibrarySnapshot) throws -> LibrarySnapshot {
        var snapshot = source
        let pendingFiles = try fileManager.contentsOfDirectory(
            at: pendingDeletionRoot,
            includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "json" }

        for pendingFile in pendingFiles {
            guard
                let data = try? Data(contentsOf: pendingFile),
                let deletion = try? decode(PendingDeletion.self, from: data),
                let folderIndex = snapshot.folders.firstIndex(
                    where: { $0.id == deletion.record.folderID }
                )
            else {
                throw PhotoFenceError.libraryCorrupted
            }

            let record = deletion.record
            let photo = photoURL(folderID: record.folderID, fileName: record.fileName)
            let thumbnail = thumbnailURL(folderID: record.folderID, recordID: record.id)
            let trashedPhoto = trashFolderURL(for: record.folderID).appending(
                path: deletion.photoTrashName
            )
            let trashedThumbnail = trashFolderURL(for: record.folderID).appending(
                path: deletion.thumbnailTrashName
            )
            let recordStillExists = snapshot.records(for: record.folderID).contains {
                $0.id == record.id
            }

            if recordStillExists {
                try restoreDeletedFile(
                    original: photo,
                    trashed: trashedPhoto,
                    isRequired: true
                )
                try restoreDeletedFile(
                    original: thumbnail,
                    trashed: trashedThumbnail,
                    isRequired: false
                )
                try fileManager.removeItem(at: pendingFile)
                continue
            }

            let records = snapshot.records(for: record.folderID)
            snapshot.folders[folderIndex].photoCount = records.count
            snapshot.folders[folderIndex].lastCapturedAt = records.map(\.capturedAt).max()
            snapshot.folders[folderIndex].updatedAt = deletion.requestedAt
            try persistManifest(folder: snapshot.folders[folderIndex], records: records)
            try persistCatalog(snapshot.folders)

            for url in [photo, thumbnail, trashedPhoto, trashedThumbnail]
            where fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
            }
            try fileManager.removeItem(at: pendingFile)
        }

        return snapshot
    }

    private func restoreDeletedFile(
        original: URL,
        trashed: URL,
        isRequired: Bool
    ) throws {
        if fileManager.fileExists(atPath: original.path) {
            if fileManager.fileExists(atPath: trashed.path) {
                try fileManager.removeItem(at: trashed)
            }
            return
        }
        if fileManager.fileExists(atPath: trashed.path) {
            try fileManager.moveItem(at: trashed, to: original)
            return
        }
        if isRequired {
            throw PhotoFenceError.libraryCorrupted
        }
    }

    private func recoverPendingCaptures(in source: LibrarySnapshot) throws -> LibrarySnapshot {
        var snapshot = source
        let pendingFiles = try fileManager.contentsOfDirectory(
            at: pendingRoot,
            includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "json" }

        var changedFolderIDs: Set<UUID> = []
        var completedPendingFiles: [(pending: URL, partial: URL)] = []
        for pendingFile in pendingFiles {
            let intent: CaptureIntent
            do {
                intent = try decode(CaptureIntent.self, from: Data(contentsOf: pendingFile))
            } catch {
                throw PhotoFenceError.libraryCorrupted
            }

            guard snapshot.folders.contains(where: { $0.id == intent.folderID }) else {
                throw PhotoFenceError.libraryCorrupted
            }

            let finalURL = photoURL(folderID: intent.folderID, fileName: intent.fileName)
            let partialURL = partialPhotoURL(for: intent)
            if !fileManager.fileExists(atPath: finalURL.path),
               fileManager.fileExists(atPath: partialURL.path) {
                let data = try Data(contentsOf: partialURL)
                do {
                    _ = try jpegProperties(from: data)
                } catch {
                    try fileManager.removeItem(at: partialURL)
                    try fileManager.removeItem(at: pendingFile)
                    continue
                }
                try fileManager.moveItem(at: partialURL, to: finalURL)
            }

            guard fileManager.fileExists(atPath: finalURL.path) else {
                if fileManager.fileExists(atPath: partialURL.path) {
                    try fileManager.removeItem(at: partialURL)
                }
                try fileManager.removeItem(at: pendingFile)
                continue
            }

            var records = snapshot.records(for: intent.folderID)
            if !records.contains(where: { $0.id == intent.id }) {
                let data = try Data(contentsOf: finalURL)
                let properties = try jpegProperties(from: data)
                let record = CaptureRecord(
                    id: intent.id,
                    folderID: intent.folderID,
                    fileName: intent.fileName,
                    capturedAt: intent.capturedAt,
                    timeZoneIdentifier: intent.timeZoneIdentifier,
                    sequence: intent.sequence,
                    pixelWidth: properties.width,
                    pixelHeight: properties.height,
                    byteCount: Int64(data.count),
                    sha256: SHA256.hash(data: data).hexString
                )
                records.append(record)
                records.sort { $0.capturedAt > $1.capturedAt }
                snapshot.recordsByFolder[intent.folderID] = records
                try writeThumbnail(from: data, record: record)
            }
            changedFolderIDs.insert(intent.folderID)
            completedPendingFiles.append((pendingFile, partialURL))
        }

        if !changedFolderIDs.isEmpty {
            for folderID in changedFolderIDs {
                guard let folderIndex = snapshot.folders.firstIndex(where: { $0.id == folderID }) else {
                    continue
                }
                let records = snapshot.records(for: folderID)
                snapshot.folders[folderIndex].photoCount = records.count
                snapshot.folders[folderIndex].lastCapturedAt = records.map(\.capturedAt).max()
                snapshot.folders[folderIndex].updatedAt = records.map(\.capturedAt).max() ?? Date()
                snapshot.folders[folderIndex].lastIssuedSequence = max(
                    snapshot.folders[folderIndex].lastIssuedSequence,
                    records.map(\.sequence).max() ?? 0
                )
                try persistManifest(folder: snapshot.folders[folderIndex], records: records)
            }
            try persistCatalog(snapshot.folders)
        }

        for completed in completedPendingFiles {
            try fileManager.removeItem(at: completed.pending)
            if fileManager.fileExists(atPath: completed.partial.path) {
                try fileManager.removeItem(at: completed.partial)
            }
        }

        return snapshot
    }

    private func readCatalog() throws -> FolderCatalog {
        guard fileManager.fileExists(atPath: catalogURL.path) else {
            return FolderCatalog(folders: [])
        }
        return try decode(FolderCatalog.self, from: Data(contentsOf: catalogURL))
    }

    private func pendingIntents(for folderID: UUID) throws -> [CaptureIntent] {
        try createBaseDirectories()
        return try fileManager.contentsOfDirectory(
            at: pendingRoot,
            includingPropertiesForKeys: nil
        )
        .filter { $0.pathExtension == "json" }
        .compactMap { url in
            guard
                let data = try? Data(contentsOf: url),
                let intent = try? decode(CaptureIntent.self, from: data),
                intent.folderID == folderID
            else {
                return nil
            }
            return intent
        }
    }

    private func readManifest(for folderID: UUID) throws -> FolderManifest? {
        let url = manifestURL(for: folderID)
        guard fileManager.fileExists(atPath: url.path) else {
            return nil
        }
        return try decode(FolderManifest.self, from: Data(contentsOf: url))
    }

    private func persistCatalog(_ folders: [SurveyFolder]) throws {
        try encodedData(FolderCatalog(folders: folders)).write(to: catalogURL, options: .atomic)
    }

    private func persistManifest(folder: SurveyFolder, records: [CaptureRecord]) throws {
        try createFolderDirectories(for: folder.id)
        let manifest = FolderManifest(folder: folder, photos: records)
        try encodedData(manifest).write(to: manifestURL(for: folder.id), options: .atomic)
    }

    private func createBaseDirectories() throws {
        for url in [
            locations.libraryRoot,
            folderRoot,
            thumbnailRoot,
            pendingRoot,
            pendingDeletionRoot,
            trashRoot,
        ] {
            try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    private func createFolderDirectories(for folderID: UUID) throws {
        try createBaseDirectories()
        for url in [
            folderURL(for: folderID),
            thumbnailFolderURL(for: folderID),
            trashFolderURL(for: folderID),
        ] {
            try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    private func jpegProperties(from data: Data) throws -> JPEGProperties {
        guard
            data.starts(with: [0xFF, 0xD8]),
            data.suffix(2).elementsEqual([0xFF, 0xD9]),
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
            let type = CGImageSourceGetType(source),
            UTType(type as String)?.conforms(to: .jpeg) == true,
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
            let height = properties[kCGImagePropertyPixelHeight] as? NSNumber
        else {
            throw PhotoFenceError.invalidJPEG
        }
        return JPEGProperties(width: width.intValue, height: height.intValue)
    }

    private func writeThumbnail(from data: Data, record: CaptureRecord) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw PhotoFenceError.invalidJPEG
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 720,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw PhotoFenceError.invalidJPEG
        }

        let url = thumbnailURL(folderID: record.folderID, recordID: record.id)
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL,
                UTType.jpeg.identifier as CFString,
                1,
                nil
            )
        else {
            throw PhotoFenceError.storageUnavailable
        }

        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.82,
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw PhotoFenceError.storageUnavailable
        }
    }

    private func verifyArchive(
        at url: URL,
        folderName: String,
        records: [CaptureRecord]
    ) throws {
        let archive = try Archive(url: url, accessMode: .read)
        let prefix = "\(folderName)/"
        guard let manifestEntry = archive["\(prefix)manifest.json"] else {
            throw PhotoFenceError.archiveVerificationFailed
        }
        let manifestChecksum = try archive.extract(manifestEntry) { _ in }
        guard manifestChecksum == manifestEntry.checksum else {
            throw PhotoFenceError.archiveVerificationFailed
        }

        for record in records {
            guard let entry = archive["\(prefix)\(record.fileName)"] else {
                throw PhotoFenceError.archiveVerificationFailed
            }

            var byteCount: Int64 = 0
            var hasher = SHA256()
            let checksum = try archive.extract(entry) { chunk in
                byteCount += Int64(chunk.count)
                hasher.update(data: chunk)
            }
            let digest = hasher.finalize().hexString
            guard
                checksum == entry.checksum,
                byteCount == record.byteCount,
                digest == record.sha256
            else {
                throw PhotoFenceError.archiveVerificationFailed
            }
        }
    }

    private func exportFileName(folder: SurveyFolder, now: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now)
        let timestamp = String(
            format: "%04d%02d%02d_%02d%02d%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0,
            components.hour ?? 0,
            components.minute ?? 0,
            components.second ?? 0
        )
        let name = WindowsSafeName.component(from: folder.displayName)
        return "PhotoFence_\(timestamp)_\(name.isEmpty ? "Export" : name).zip"
    }

    private func uniqueExportURL(named fileName: String) -> URL {
        let initial = locations.exportRoot.appending(path: fileName)
        guard fileManager.fileExists(atPath: initial.path) else {
            return initial
        }

        let stem = initial.deletingPathExtension().lastPathComponent
        var sequence = 2
        while true {
            let candidate = locations.exportRoot.appending(path: "\(stem)_\(sequence).zip")
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
            sequence += 1
        }
    }

    private func encodedData<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: data)
    }

    private func removePendingIfPresent(_ id: UUID) throws {
        let url = pendingURL(for: id)
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }

    private var folderRoot: URL {
        locations.libraryRoot.appending(path: "Folders", directoryHint: .isDirectory)
    }

    private var thumbnailRoot: URL {
        locations.libraryRoot.appending(path: "Thumbnails", directoryHint: .isDirectory)
    }

    private var pendingRoot: URL {
        locations.libraryRoot.appending(path: "Pending", directoryHint: .isDirectory)
    }

    private var pendingDeletionRoot: URL {
        locations.libraryRoot.appending(
            path: "PendingDeletions",
            directoryHint: .isDirectory
        )
    }

    private var trashRoot: URL {
        locations.libraryRoot.appending(path: "Trash", directoryHint: .isDirectory)
    }

    private var catalogURL: URL {
        locations.libraryRoot.appending(path: "folders.json")
    }

    private func folderURL(for folderID: UUID) -> URL {
        folderRoot.appending(path: folderID.uuidString, directoryHint: .isDirectory)
    }

    private func photoURL(folderID: UUID, fileName: String) -> URL {
        folderURL(for: folderID).appending(path: fileName)
    }

    private func manifestURL(for folderID: UUID) -> URL {
        folderURL(for: folderID).appending(path: "manifest.json")
    }

    private func partialPhotoURL(for intent: CaptureIntent) -> URL {
        folderURL(for: intent.folderID).appending(path: ".\(intent.id.uuidString).partial")
    }

    private func pendingURL(for intentID: UUID) -> URL {
        pendingRoot.appending(path: "\(intentID.uuidString).json")
    }

    private func pendingDeletionURL(for deletionID: UUID) -> URL {
        pendingDeletionRoot.appending(path: "\(deletionID.uuidString).json")
    }

    private func thumbnailFolderURL(for folderID: UUID) -> URL {
        thumbnailRoot.appending(path: folderID.uuidString, directoryHint: .isDirectory)
    }

    private func thumbnailURL(folderID: UUID, recordID: UUID) -> URL {
        thumbnailFolderURL(for: folderID).appending(path: "\(recordID.uuidString).jpg")
    }

    private func trashFolderURL(for folderID: UUID) -> URL {
        trashRoot.appending(path: folderID.uuidString, directoryHint: .isDirectory)
    }

}

private nonisolated extension Digest {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}

private nonisolated extension CaptureIntent {
    func matchesPersistedIdentity(of other: CaptureIntent) -> Bool {
        id == other.id
            && folderID == other.folderID
            && folderSnapshot.id == other.folderSnapshot.id
            && folderSnapshot.displayName == other.folderSnapshot.displayName
            && folderSnapshot.lineIdentifier == other.folderSnapshot.lineIdentifier
            && folderSnapshot.specimenNumber == other.folderSnapshot.specimenNumber
            && fileName == other.fileName
            && abs(capturedAt.timeIntervalSince(other.capturedAt)) < 1
            && timeZoneIdentifier == other.timeZoneIdentifier
            && sequence == other.sequence
    }
}
